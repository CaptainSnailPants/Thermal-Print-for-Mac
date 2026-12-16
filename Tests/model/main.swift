// Self-test of canvas undo, nudge and duplicate. Run by ./build.sh test.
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

undo.undo()  // undo delete
precondition(m.items.count == 2 && m.selection == m.items[1].id, "undo restores the item and the selection")
undo.undo(); undo.undo()  // undo nudge and duplicate
precondition(m.items.map(\.id) == original)
undo.redo()
precondition(m.items.count == 2, "redo duplicates again")

m.apply(presets[2])
precondition(m.preset == presets[2])
m.level = 9
precondition(m.preset == nil, "a changed darkness is Custom")
// A new text left empty is removed without leaving an undo step.
let fresh = UndoManager()
let t = Model()
t.undo = fresh
t.addText()
precondition(t.items.count == 1 && t.editing != nil)
t.editing = nil
precondition(t.items.isEmpty && !fresh.canUndo, "empty new text leaves no undo step")

// Order can only be swapped with an item of the same kind.
t.items = [Item(kind: .text)]
t.selection = t.items[0].id
precondition(!t.canReorder)
// Printer detection: by service, by known names, but not models with another protocol.
precondition(CatPrinter.isCatPrinter(name: "X6h-0000", services: []))
precondition(CatPrinter.isCatPrinter(name: "", services: [CBUUID(string: "AF30")]), "found by advertised service")
precondition(CatPrinter.isCatPrinter(name: "gt01", services: []))
precondition(!CatPrinter.isCatPrinter(name: "MXW01", services: [CBUUID(string: "AE30")]), "MXW uses another protocol")
precondition(!CatPrinter.isCatPrinter(name: "AirPods", services: []))
print("modeltest ok")
