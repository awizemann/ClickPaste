// ClickPaste scripted hand test (developer tool, not part of the app).
//
// Drives a scratch TextEdit document with synthetic clicks and keys and checks what lands in it:
// the pointer menu (Option + right-click and the hotkey), pasting, clipboard restore, Recently
// Used, the fill-in panel, live library changes, and that ordinary right-clicks are left alone.
//
// Run it through Tools/handtest.sh, which builds the app, starts it on a scratch library and
// cleans up. It moves the pointer and types for about a minute: do not touch the Mac meanwhile.
// It needs the Accessibility permission for the terminal (or app) you run it from.
//
// Arguments: <ClickPaste pid> <scratch document path> <scratch library path>
import AppKit
import ApplicationServices

let appPID = pid_t(CommandLine.arguments[1])!
let docURL = URL(fileURLWithPath: CommandLine.arguments[2])
let sentinel = "CLICKPASTE-HANDTEST-SENTINEL"
var failures = 0

func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}
func frontPID() -> pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
func check(_ name: String, _ ok: Bool, _ detail: String = "") {
    if !ok { failures += 1 }
    print("\(ok ? "PASS" : "FAIL")  \(name)\(detail.isEmpty ? "" : "  [\(detail)]")")
}

// Clipboard: keep the user's contents and put them back at the end.
let pb = NSPasteboard.general
let userClipboard: [[(NSPasteboard.PasteboardType, Data)]] = (pb.pasteboardItems ?? []).map { item in
    item.types.compactMap { t in item.data(forType: t).map { (t, $0) } }
}
func restoreUserClipboard() {
    pb.clearContents()
    let items = userClipboard.map { pairs -> NSPasteboardItem in
        let i = NSPasteboardItem(); for (t, d) in pairs { i.setData(d, forType: t) }; return i
    }
    if !items.isEmpty { pb.writeObjects(items) }
}
func finish() -> Never {
    restoreUserClipboard()
    print(failures == 0 ? "RESULT: all checks passed" : "RESULT: \(failures) check(s) failed")
    exit(failures == 0 ? 0 : 1)
}

// Open the scratch document in TextEdit and wait for it to be in front.
let textEditURL = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
let config = NSWorkspace.OpenConfiguration(); config.activates = true
var textEdit: NSRunningApplication?
NSWorkspace.shared.open([docURL], withApplicationAt: textEditURL, configuration: config) { app, _ in textEdit = app }
for _ in 0..<50 where textEdit == nil || frontPID() != textEdit?.processIdentifier { wait(0.2) }
guard let textEdit, frontPID() == textEdit.processIdentifier else { print("ABORT: TextEdit did not come to front"); finish() }
wait(1.0)
let tePID = textEdit.processIdentifier
let teApp = AXUIElementCreateApplication(tePID)

func focused() -> AXUIElement? { attr(teApp, kAXFocusedUIElementAttribute).map { $0 as! AXUIElement } }
func docText() -> String { focused().flatMap { attr($0, kAXValueAttribute) as? String } ?? "<unreadable>" }
func guardFront(_ step: String) {
    if frontPID() != tePID { print("ABORT before \(step): TextEdit is no longer in front"); finish() }
}

guard let area = focused(), (attr(area, kAXRoleAttribute) as? String) == "AXTextArea" else {
    print("ABORT: TextEdit's text area is not focused"); finish()
}
var pos = CGPoint.zero, size = CGSize.zero
AXValueGetValue(attr(area, kAXPositionAttribute) as! AXValue, .cgPoint, &pos)
AXValueGetValue(attr(area, kAXSizeAttribute) as! AXValue, .cgSize, &size)
let point = CGPoint(x: pos.x + size.width / 2, y: pos.y + min(size.height / 2, 200))
print("text area at \(Int(pos.x)),\(Int(pos.y)) size \(Int(size.width))x\(Int(size.height)); clicking at \(Int(point.x)),\(Int(point.y))")

let src = CGEventSource(stateID: .hidSystemState)
func rightClick(_ flags: CGEventFlags) {
    CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    wait(0.15)
    for type in [CGEventType.rightMouseDown, .rightMouseUp] {
        let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: point, mouseButton: .right)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
        wait(0.08)
    }
}
func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
        wait(0.05)
    }
}
let kDown: CGKeyCode = 125, kRight: CGKeyCode = 124, kReturn: CGKeyCode = 36, kEsc: CGKeyCode = 53, kV: CGKeyCode = 9

/// Whether an app currently shows a menu, as far as the accessibility tree tells.
func menuCount(_ pid: pid_t) -> Int {
    let app = AXUIElementCreateApplication(pid)
    let kids = (attr(app, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    var n = kids.filter { (attr($0, kAXRoleAttribute) as? String) == "AXMenu" }.count
    if let f = attr(app, kAXFocusedUIElementAttribute), let role = attr(f as! AXUIElement, kAXRoleAttribute) as? String, role.hasPrefix("AXMenu") { n += 1 }
    return n
}


let libraryURL = URL(fileURLWithPath: CommandLine.arguments[3])
func typeKeys(_ codes: [CGKeyCode]) { for c in codes { key(c); wait(0.04) } }
let kTab: CGKeyCode = 48
let alice: [CGKeyCode] = [0, 37, 34, 8, 14]
func textEditMenuPaste(_ flags: CGEventFlags) -> String {
    rightClick(flags); wait(0.8)
    typeKeys([35, 0, 1, 17, 14]); wait(0.3); key(kReturn); wait(0.8)
    return docText()
}
func openByClick() { guardFront("option right-click"); rightClick(.maskAlternate); wait(0.7) }
func openByHotkey() { guardFront("hotkey"); key(kV, [.maskControl, .maskAlternate]); wait(0.7) }
var expected = ""
func expectAppended(_ name: String, _ addition: String) {
    expected += addition
    check(name, docText() == expected, docText().debugDescription)
    expected = docText() == expected ? expected : docText()
}

pb.clearContents(); pb.setString(sentinel, forType: .string)
check("document starts empty", docText() == "")

// 1. Real library from disk: Alpha > One.
openByClick(); key(kDown); wait(0.15); key(kRight); wait(0.3); key(kReturn); wait(1.4)
expectAppended("entry from the library folder is pasted", "first entry")

// 2. Recently Used: One is now the first selectable item.
openByHotkey(); key(kDown); wait(0.15); key(kReturn); wait(1.4)
expectAppended("Recently Used section offers the last entry first", "first entry")

// 3. Entry with blanks: panel appears, typing goes to it, TextEdit stays in front.
openByClick(); key(kDown); wait(0.1); key(kDown); wait(0.15); key(kRight); wait(0.3); key(kDown); wait(0.15); key(kReturn); wait(1.0)
check("TextEdit stays in front while the fill-in panel is open", frontPID() == tePID)
check("nothing pasted before the panel is confirmed", docText() == expected, docText().debugDescription)
typeKeys(alice); wait(0.3)
check("typing went to the panel, not the document", docText() == expected, docText().debugDescription)
key(kReturn); wait(1.6)
expectAppended("filled-in text is pasted (typed value + default)", "ssh alice@example.com")
check("clipboard restored after fill-in paste", pb.string(forType: .string) == sentinel)
check("TextEdit in front after fill-in paste", frontPID() == tePID)

// 4. Remembered value: Two is now first in Recently Used; just press Return in the panel.
openByHotkey(); key(kDown); wait(0.15); key(kReturn); wait(1.0)
key(kReturn); wait(1.6)
expectAppended("last value for a blank is remembered", "ssh alice@example.com")

// 5. Tab moves to the second field; typing there replaces the default.
openByClick(); key(kDown); wait(0.15); key(kReturn); wait(1.0)
key(kTab); wait(0.2); typeKeys([11, 28]); wait(0.2); key(kReturn); wait(1.6) // "b8"
let afterTab = docText()
check("Tab reaches the second field and its value is used", afterTab == expected + "ssh alice@b8" || afterTab == expected + "ssh alice@example.comb8", afterTab.debugDescription)
print("second-field behaviour: \(afterTab.hasSuffix("@b8") ? "typing replaced the pre-filled value" : "typing appended to the pre-filled value")")
expected = afterTab

// 6. Escape cancels: nothing pasted.
openByClick(); key(kDown); wait(0.15); key(kReturn); wait(1.0)
key(kEsc); wait(0.8)
check("Esc in the panel pastes nothing", docText() == expected, docText().debugDescription)

// 7. Triggering the menu while a panel is open closes the panel; focus returns to TextEdit.
openByClick(); key(kDown); wait(0.15); key(kReturn); wait(1.0)
key(kV, [.maskControl, .maskAlternate]); wait(0.8)
key(kEsc); wait(0.8)
typeKeys([6, 6]); wait(0.4) // "zz" should land in the document
expectAppended("after panel and menu are dismissed, typing goes to TextEdit again", "zz")

// 8. A file added on disk shows up in the menu without restarting.
try! "zed body\n".write(to: libraryURL.appendingPathComponent("Alpha/Zed.txt"), atomically: true, encoding: .utf8)
wait(2.0)
openByClick(); key(kDown); wait(0.1); key(kDown); wait(0.1); key(kDown); wait(0.15); key(kRight); wait(0.3); key(kDown); wait(0.1); key(kDown); wait(0.15); key(kReturn); wait(1.4)
expectAppended("a file added on disk appears in the menu and pastes", "zed body")

// 9. Plain right-click still belongs to TextEdit.
guardFront("plain right-click")
let after9 = textEditMenuPaste([])
check("plain right-click still reaches TextEdit", after9 == expected + sentinel, after9.debugDescription)

finish()
