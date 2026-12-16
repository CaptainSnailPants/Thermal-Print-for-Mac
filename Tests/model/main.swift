// Selvtest af lærredets fortryd, flyt og dupliker. Køres af ./build.sh test.
import CoreBluetooth
import Foundation

let undo = UndoManager()
undo.groupsByEvent = false
let m = Model()
precondition(m.items.isEmpty, "the app opens with empty paper")
m.items = [Item(kind: .text, text: "Hello!")]
m.undo = undo
func step(_ f: () -> Void) { undo.beginUndoGrouping(); f(); undo.endUndoGrouping() }

let original = m.items.map(\.id)
m.selection = m.items[0].id
step { m.duplicate() }
precondition(m.items.count == 2 && m.items[1].id != m.items[0].id, "duplicate adds a copy with a new id")
step { m.nudge(-100, 5) }
precondition(m.items[1].x == 0, "nudge clamps to the left edge")
step { m.deleteSelected() }
precondition(m.items.map(\.id) == original && m.selection == nil)

undo.undo()  // fortryd slet
precondition(m.items.count == 2 && m.selection == m.items[1].id, "undo restores the item and the selection")
undo.undo(); undo.undo()  // fortryd flyt og dupliker
precondition(m.items.map(\.id) == original)
undo.redo()
precondition(m.items.count == 2, "redo duplicates again")

m.apply(presets[2])
precondition(m.preset == presets[2])
m.level = 9
precondition(m.preset == nil, "a changed darkness is Custom")
// En ny tekst, der forlades tom, fjernes uden at efterlade et fortryd-trin.
let fresh = UndoManager()
let t = Model()
t.undo = fresh
t.addText()
precondition(t.items.count == 1 && t.editing != nil)
t.editing = nil
precondition(t.items.isEmpty && !fresh.canUndo, "empty new text leaves no undo step")

// Rækkefølge kan kun byttes med et element af samme slags.
t.items = [Item(kind: .text)]
t.selection = t.items[0].id
precondition(!t.canReorder)
// Printergenkendelse: på servicen, på kendte navne, men ikke modeller med en anden protokol.
precondition(CatPrinter.isCatPrinter(name: "X6h-0000", services: []))
precondition(CatPrinter.isCatPrinter(name: "", services: [CBUUID(string: "AF30")]), "found by advertised service")
precondition(CatPrinter.isCatPrinter(name: "gt01", services: []))
precondition(!CatPrinter.isCatPrinter(name: "MXW01", services: [CBUUID(string: "AE30")]), "MXW uses another protocol")
precondition(!CatPrinter.isCatPrinter(name: "AirPods", services: []))
print("modeltest ok")
