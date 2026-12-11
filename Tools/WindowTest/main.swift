// ClickPaste library window test (developer tool, not part of the app).
//
// Drives the library window with synthetic keys and checks the files on disk: new entry, rename,
// typing with autosave (quotes and dashes left alone), undo and redo, a change on disk showing
// in the editor, and saving on window close (phase A) and on quit (phase B).
// Run it through Tools/handtest.sh.
//
// Arguments: <ClickPaste pid> <scratch library path> <A|B>
import AppKit
import ApplicationServices
let pid = pid_t(CommandLine.arguments[1])!, lib = URL(fileURLWithPath: CommandLine.arguments[2]), phase = CommandLine.arguments[3]
let app = NSRunningApplication(processIdentifier: pid)!
let ax = AXUIElementCreateApplication(pid)
var failed = 0
func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
func check(_ n: String, _ ok: Bool, _ d: String = "") { print((ok ? "PASS  " : "FAIL  ") + n + (ok || d.isEmpty ? "" : "  [\(d)]")); if !ok { failed += 1 } }
func key(_ c: CGKeyCode, _ f: CGEventFlags = []) {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { print("ABORT: ClickPaste is not in front"); exit(3) }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: down)!; e.flags = f; e.post(tap: .cghidEventTap); wait(0.03) }
}
func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, a as CFString, &v); return v }
func find(_ e: AXUIElement, _ role: String, _ depth: Int = 0) -> [AXUIElement] {
    var r: [AXUIElement] = []
    if attr(e, "AXRole") as? String == role { r.append(e) }
    if depth < 25, let kids = attr(e, "AXChildren") as? [AXUIElement] { for k in kids { r += find(k, role, depth + 1) } }
    return r
}
func file(_ p: String) -> String? { try? String(contentsOf: lib.appendingPathComponent(p), encoding: .utf8) }
func textArea() -> AXUIElement? { find(ax, "AXTextArea").first }
app.activate(); wait(1.2)
check("window is open and the app is in front", !find(ax, "AXWindow").isEmpty && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid)
key(45, .maskCommand); wait(1.0)   // Cmd+N
check("New Entry creates Untitled on disk", file("Untitled.txt") != nil)
let focused = attr(ax, "AXFocusedUIElement")
if let f = focused { let fe = f as! AXUIElement
    check("title field has focus after New Entry", attr(fe, "AXRole") as? String == "AXTextField" && attr(fe, "AXValue") as? String == "Untitled", "\(attr(fe, "AXRole") ?? "nil" as AnyObject) \(attr(fe, "AXValue") ?? "nil" as AnyObject)")
} else { check("title field has focus after New Entry", false, "no focused element") }
if phase == "A" {
    for c: CGKeyCode in [45, 31, 17, 14] { key(c) }; key(36); wait(0.9) // "note" Return
    check("typing a title and Return renames the file", file("note.txt") != nil && file("Untitled.txt") == nil)
    guard let ta = textArea() else { check("text editor found", false); exit(1) }
    AXUIElementSetAttributeValue(ta, "AXFocused" as CFString, kCFBooleanTrue); wait(0.4)
    key(4); key(34); key(49); key(33, .maskShift); key(33, .maskShift); key(13); key(4); key(31); key(30, .maskShift); key(30, .maskShift); key(49); key(39, .maskShift); key(27); key(27)
    check("text is not written before typing pauses", file("note.txt") == "", (file("note.txt") ?? "nil").debugDescription)
    wait(1.3)
    check("text autosaves, with quotes and dashes left alone", file("note.txt") == "hi {{who}} \"--", (file("note.txt") ?? "nil").debugDescription)
    key(6, .maskCommand); wait(0.3)
    let afterUndo = attr(ta, "AXValue") as? String ?? ""
    check("Cmd+Z undoes typing", afterUndo != "hi {{who}} \"--", afterUndo.debugDescription)
    key(6, [.maskCommand, .maskShift]); wait(1.2)
    check("Shift+Cmd+Z redoes and the file matches", file("note.txt") == (attr(ta, "AXValue") as? String) , (file("note.txt") ?? "nil").debugDescription)
    try! "changed on disk".write(to: lib.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8); wait(2.5)
    check("a change on disk shows in the editor", attr(ta, "AXValue") as? String == "changed on disk", (attr(ta, "AXValue") as? String ?? "nil").debugDescription)
    key(16); key(13, .maskCommand); wait(0.5) // "y" then Cmd+W at once
    let t = file("note.txt") ?? ""
    check("closing the window right after typing saves the text", t.contains("y") && t.count == 16, t.debugDescription)
    check("window closed", find(ax, "AXWindow").isEmpty)
} else {
    guard let ta = textArea() else { check("text editor found", false); exit(1) }
    AXUIElementSetAttributeValue(ta, "AXFocused" as CFString, kCFBooleanTrue); wait(0.4)
    key(12); app.terminate(); wait(1.5) // "q" then quit at once
    check("quitting right after typing saves the text", file("Untitled.txt") == "q", (file("Untitled.txt") ?? "nil").debugDescription)
    check("app has quit", app.isTerminated)
}
print(failed == 0 ? "RESULT: all checks passed" : "RESULT: \(failed) FAILED"); exit(failed == 0 ? 0 : 1)
