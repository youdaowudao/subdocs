// Test only. Inspect the foreground NSRunningApplication AND the actual
// composited screen. A window-only capture still shows a hidden app.
import AppKit
import CoreGraphics
import Foundation
import Vision

let args = CommandLine.arguments
let expected = URL(fileURLWithPath: args[1]).resolvingSymlinksInPath().standardizedFileURL.path
let image = URL(fileURLWithPath: args[2])
let pattern = args[3]
let mode = args.count > 4 ? args[4] : "check"

func screen(_ path: URL, _ rect: CGRect? = nil) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    var params = ["-x"]
    if let r = rect {
        params += ["-R", "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"]
    }
    task.arguments = params + [path.path]
    try task.run()
    task.waitUntilExit()
    if task.terminationStatus != 0 { throw Check.capture }
}
enum Check: Error { case wrongApp, noWindow, covered, offscreen, capture, wrongText, input, missedBlocker }

func frame() throws -> (CGRect, pid_t) {
    guard let app = NSWorkspace.shared.frontmostApplication,
          app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == expected,
          !app.isHidden, !app.isTerminated else { throw Check.wrongApp }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
    var covers: [(CGRect,String)] = []
    for window in list {
        guard let owner = window[kCGWindowOwnerPID as String] as? Int,
              let raw = window[kCGWindowBounds as String] as? [String:Any],
              let rect = CGRect(dictionaryRepresentation:raw as CFDictionary),
              (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
              rect.width > 4, rect.height > 4 else {continue}
        if owner == Int(app.processIdentifier) && rect.width >= 330 && rect.height >= 320 &&
          (window[kCGWindowLayer as String] as? Int) == 0 {
            guard CGDisplayBounds(CGMainDisplayID()).contains(rect) else { throw Check.offscreen }
            for (r, name) in covers where r.intersects(rect.insetBy(dx: 2, dy: 2)) {
                print("Window covered by \(name)")
                throw Check.covered
            }
            return (rect, app.processIdentifier)
        }
        covers.append((rect,window[kCGWindowOwnerName as String] as? String ?? "?"))
    }
    throw Check.noWindow
}

func read(_ file: URL) throws -> String {
    let vision = VNRecognizeTextRequest()
    vision.recognitionLevel = .accurate
    vision.recognitionLanguages = ["zh-Hans","en-US"]
    vision.usesLanguageCorrection = false
    vision.minimumTextHeight = 0.008
    try VNImageRequestHandler(url:file,options:[:]).perform([vision])
    return (vision.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:" ").replacingOccurrences(of: " ", with:"")
}

func run() throws {
    let (box, pid) = try frame()
    if mode == "obstruct" {
        // This non-activating test window leaves the helper in the foreground.
        // The same guard used for the positive cases must reject it.
        NSApplication.shared.setActivationPolicy(.accessory)
        let panel = NSPanel(contentRect:NSRect(x:box.midX-100,y:CGDisplayBounds(CGMainDisplayID()).height-box.midY-80,width:200,height:160),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.level = .floating
        panel.backgroundColor = .systemOrange
        panel.hidesOnDeactivate = false
        panel.orderFrontRegardless()
        defer {panel.orderOut(nil)}
        RunLoop.current.run(until:Date().addingTimeInterval(0.5))
        try screen(image)
        do { _ = try frame() } catch Check.covered {print("PASS intentionally obstructed foreground window rejected");return}
        throw Check.missedBlocker
    }
    try screen(image, box)
    let observed = try read(image)
    let (after, checkPID) = try frame()
    guard pid == checkPID && box == after else { throw Check.wrongApp }
    print("foreground pid=\(pid) frame=\(box) text=\(observed)")
    guard observed.range(of:pattern,options:[.regularExpression,.caseInsensitive]) != nil else {throw Check.wrongText}
    if mode == "click" {
        let x = Double(args[5])!, y = Double(args[6])!
        let p = CGPoint(x:x < 0 ? box.maxX + x : box.minX + x, y:y < 0 ? box.maxY + y : box.minY + y)
        guard box.contains(p) else {throw Check.input}
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
            guard let e = CGEvent(mouseEventSource:nil,mouseType:type, mouseCursorPosition:p,mouseButton:.left) else {throw Check.input}
            e.post(tap:.cghidEventTap)
            Thread.sleep(forTimeInterval:0.08)
        }
    }
}
do { try run() }
catch {
    try? screen(image.deletingLastPathComponent().appendingPathComponent("blocked-desktop.png"))
    print("FAIL \(error)")
    exit(1)
}
