import CoreBluetooth

struct FoundPrinter: Identifiable, Hashable {
    let id: UUID
    let name: String
    var rssi: Int
    /// Short id suffix, so two printers with the same name can be told apart.
    var label: String { "\(name) · \(id.uuidString.suffix(4))" }
}

/// Finds printers, connects and sends a print job. Everything runs on the main thread.
final class CatPrinter: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    /// Latest message about a print job (empty before the first print).
    @Published var status = ""
    /// The latest job failed; status explains why.
    @Published var failed = false
    /// Where the error can be fixed in System Settings (Bluetooth off or not allowed).
    @Published var settingsURL: URL?
    /// Bluetooth has been started. Only on the first search or print, so macOS doesn't ask for access at launch.
    @Published private(set) var started = false
    @Published var busy = false
    /// 0-1 while lines are sent to the printer.
    @Published var progress: Double?
    @Published var found: [FoundPrinter] = []
    @Published var discovering = false
    @Published var showAll = false { didSet { if showAll { discover() } } }
    /// Chosen printer; nil = automatic (first printer with a known name). Remembered between launches.
    @Published var selectedID: UUID? = UserDefaults.standard.string(forKey: "printerID").flatMap(UUID.init) {
        didSet { UserDefaults.standard.set(selectedID?.uuidString, forKey: "printerID") }
    }
    @Published var connectedName: String?

    private static let service = CBUUID(string: "AE30")
    private static let txUUID = CBUUID(string: "AE01")
    private static let rxUUID = CBUUID(string: "AE02")
    /// Cat printers advertise service AF30 or AE30 (X6h: AF30 in the advertisement, AE30 in GATT).
    private static let advertisedServices = [CBUUID(string: "AF30"), CBUUID(string: "AE30")]
    /// Fallback for printers that don't advertise the service. Only the X6h is tested; the rest are known
    /// names from the same printer family with 384 px and the same commands.
    private static let namePrefixes = ["X5", "X6", "X7", "X8", "GB0", "GT0", "MX0", "MX1", "YT0"]
    /// Look like cat printers but use another protocol the app doesn't speak.
    private static let unsupportedPrefixes = ["MXW"]

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var known: [UUID: CBPeripheral] = [:]
    private var tx: CBCharacteristic?
    private var packets: [Data] = []
    private var index = 0
    private var paused = false
    private var scheduled = false
    private var waitingForPower = false
    private var scanning = false  // searching in order to print
    private var scanToken = 0
    private var stopping = false
    private(set) var lastJob: [Data] = []

    override init() {
        super.init()
        if CBManager.authorization == .allowedAlways { start() }
    }

    private func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
        started = true
    }

    // MARK: Search

    /// Searches for 8 seconds and fills the list of printers.
    func discover() {
        guard central?.state == .poweredOn else { return start() }  // poweredOn calls discover()
        found = []
        discovering = true
        updateScan()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.discovering = false
            self?.updateScan()
        }
    }

    private func updateScan() {
        guard let central else { return }
        if discovering || scanning {
            if !central.isScanning { central.scanForPeripherals(withServices: nil) }
        } else if central.isScanning {
            central.stopScan()
        }
    }

    static func isCatPrinter(name: String, services: [CBUUID]) -> Bool {
        let upper = name.uppercased()
        if unsupportedPrefixes.contains(where: upper.hasPrefix) { return false }
        return services.contains(where: advertisedServices.contains) || namePrefixes.contains(where: upper.hasPrefix)
    }

    // MARK: Print

    func print(_ job: [Data]) {
        guard !busy else { return }
        busy = true
        failed = false
        stopping = false
        progress = nil
        lastJob = job
        packets = job
        index = 0
        paused = false
        guard central?.state == .poweredOn else {
            start()
            waitingForPower = true
            status = "Waiting for Bluetooth…"
            return
        }
        connectAndPrint()
    }

    func retry() { print(lastJob) }

    /// Clears "Printed …"/"Stopped" when the strip changes, so the message doesn't go stale.
    func clearResult() { if !busy && !failed && !status.isEmpty { status = "" } }

    /// Stops a job. If the printer is printing, only the job end is sent, so the paper feeds out and can be torn off.
    func stop() {
        guard busy else { return }
        if let p = peripheral, p.state == .connected, tx != nil, index > 0 {
            packets = Array(packets[..<index]) + CatProtocol.jobEnd
            stopping = true
            status = "Stopping…"
        } else {
            waitingForPower = false
            scanning = false
            updateScan()
            if let p = peripheral, tx == nil { peripheral = nil; central.cancelPeripheralConnection(p) }
            busy = false
            status = "Printing stopped."
        }
    }

    private func connectAndPrint() {
        if let p = peripheral, p.state == .connected, tx != nil, selectedID == nil || selectedID == p.identifier {
            return pump()
        }
        if let p = peripheral {  // connected to a different printer than the chosen one
            peripheral = nil
            tx = nil
            central.cancelPeripheralConnection(p)
        }
        if let id = selectedID, let p = known[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first {
            connect(p, name: p.name ?? "printer")
        } else {
            startScan()
        }
    }

    private func startScan() {
        status = selectedID == nil ? "Searching for a printer…" : "Searching for the selected printer…"
        scanning = true
        scanToken += 1
        let token = scanToken
        updateScan()
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.scanning, self.scanToken == token else { return }
            self.scanning = false
            self.updateScan()
            self.fail("No printer found. Is it on and not connected to another phone?")
        }
    }

    private func connect(_ p: CBPeripheral, name: String) {
        scanning = false
        updateScan()
        status = "Connecting to \(name)…"
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    private func fail(_ message: String, settings: String? = nil) {
        status = message
        settingsURL = settings.flatMap(URL.init(string:))
        failed = true
        busy = false
        progress = nil
    }

    // MARK: Central

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if settingsURL != nil { failed = false; settingsURL = nil; status = "" }  // fixed in System Settings
            discover()
            if waitingForPower { waitingForPower = false; connectAndPrint() }
        case .unauthorized:
            waitingForPower = false
            fail("Thermal Print isn’t allowed to use Bluetooth. Turn it on in Privacy & Security → Bluetooth.",
                 settings: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
        case .poweredOff:
            waitingForPower = false
            fail("Bluetooth is off. Turn it on to find your printer.",
                 settings: "x-apple.systempreferences:com.apple.BluetoothSettings")
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? ""
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let printerLike = Self.isCatPrinter(name: name, services: services)
        guard printerLike || (showAll && !name.isEmpty) || p.identifier == selectedID else { return }

        known[p.identifier] = p
        if let i = found.firstIndex(where: { $0.id == p.identifier }) {
            found[i].rssi = rssi.intValue
        } else {
            found.append(FoundPrinter(id: p.identifier, name: name.isEmpty ? "Unknown" : name, rssi: rssi.intValue))
            found.sort { $0.rssi > $1.rssi }
        }

        if scanning, selectedID.map({ $0 == p.identifier }) ?? printerLike {
            connect(p, name: name)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        connectedName = found.first { $0.id == p.identifier }?.name ?? p.name
        p.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }
        peripheral = nil
        let reason = error?.localizedDescription ?? "unknown error"
        fail("Could not connect: \(reason)")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }  // a printer we switched away from ourselves
        peripheral = nil
        tx = nil
        connectedName = nil
        if busy { fail("The connection to the printer was lost.") }
    }

    // MARK: Peripheral

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = p.services?.first(where: { $0.uuid == Self.service }) else {
            return fail("This device is not a supported printer (service AE30 is missing).")
        }
        p.discoverCharacteristics([Self.txUUID, Self.rxUUID], for: service)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for char in service.characteristics ?? [] {
            if char.uuid == Self.txUUID { tx = char }
            if char.uuid == Self.rxUUID { p.setNotifyValue(true, for: char) }
        }
        guard tx != nil else { return fail("The printer is missing characteristic AE01.") }
        pump()
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor char: CBCharacteristic, error: Error?) {
        // The printer asks for a pause (51 78 AE .. 10) when its buffer is full, and to continue (.. 00) afterwards.
        guard let data = char.value.map(Array.init), data.count > 6, data[2] == 0xAE else { return }
        paused = data[6] == 0x10
        pump()
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) {
        pump()
    }

    /// Sends one packet at a time, 10 ms apart, which proved reliable on the X6h.
    private func pump() {
        guard busy, !paused, !scheduled, let p = peripheral, let tx else { return }
        if index >= packets.count {
            status = stopping ? "Printing stopped." : "Printed. Tear off the strip."
            busy = false
            progress = nil
            return
        }
        guard p.canSendWriteWithoutResponse else { return }  // peripheralIsReady calls again
        p.writeValue(packets[index], for: tx, type: .withoutResponse)
        index += 1
        if index % 20 == 0 {
            progress = Double(index) / Double(packets.count)
            if !stopping { status = "Printing… \(index * 100 / packets.count) %" }
        }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { [weak self] in
            self?.scheduled = false
            self?.pump()
        }
    }
}
