// Test only. Inspect the foreground NSRunningApplication AND the actual
// composited screen. A window-only capture still shows a hidden app.
import AppKit
import CoreGraphics
import Foundation
import ImageIO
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

// Some macOS desktop sessions expose an invisible display-sized Dock
// surface above the app. Verify it by comparing the application's own
// backing pixels with the same region of the composited display. Never
// substitute a window-only screenshot for the real screen.
func compareScreen(_ file:URL, _ windowID:Int) throws {
    let target = file.deletingLastPathComponent().appendingPathComponent("backing.png")
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
    task.arguments = ["-x","-o","-l",String(windowID),target.path]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Check.capture }
    func pixels(_ url: URL) throws -> (Int,Int,[UInt8]) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
              let img = CGImageSourceCreateImageAtIndex(src,0,nil) else {throw Check.capture}
        let w=img.width, h=img.height
        var bytes = [UInt8](repeating:0,count:w*h*4)
        try bytes.withUnsafeMutableBytes { p in
            guard let context = CGContext(data:p.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {throw Check.capture}
            context.draw(img,in:CGRect(x:0,y:0,width:w,height:h))
        }
        return (w,h,bytes)
    }
    let (w,h,view) = try pixels(target)
    let (x,y,screenPixels) = try pixels(file)
    guard x==w && y==h else {print("Screen/backing size",x,y,w,h);throw Check.capture}
    var diff=0
    for j in 10..<(h-10) {
        for i in 8..<(w-8) {
            let k=4*(j*w+i)
            if (0...2).contains(where:{abs(Int(view[k+$0])-Int(screenPixels[k+$0]))>18}){diff+=1}
        }
    }
    print("Screen/backing differing pixels:",diff,"of",w*h)
    if diff > w*h/700 {throw Check.covered}
}

func frame() throws -> (CGRect, pid_t, Int) {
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
                print("Overlapping window",name,r,"target",rect)
                if name == "Dock" && r.contains(rect) { continue }
                print("Window covered by \(name)")
                throw Check.covered
            }
            guard let wid=window[kCGWindowNumber as String] as? Int else {throw Check.noWindow}
            return (rect, app.processIdentifier, wid)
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
    // A pointing-hand cursor can appear as a 32 px Window Server surface.
    // Move the actual pointer out of the application before checking for
    // overlaps. Keep rejecting every overlapping layer as before.
    guard CGWarpMouseCursorPosition(CGPoint(x:8,y:15)) == .success else {throw Check.input}
    Thread.sleep(forTimeInterval:0.12)
    let (box, pid, wid) = try frame()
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
    try compareScreen(image,wid)
    let observed = try read(image)
    let (after, checkPID, afterID) = try frame()
    guard pid == checkPID && box == after && wid==afterID else { throw Check.wrongApp }
    print("foreground pid=\(pid) frame=\(box) text=\(observed)")
    guard observed.range(of:pattern,options:[.regularExpression,.caseInsensitive]) != nil else {throw Check.wrongText}
    if mode == "paste" || mode == "escape" {
        for down in [true,false] {
            guard let e = CGEvent(keyboardEventSource:nil,virtualKey:mode == "paste" ? 9 : 53,keyDown:down) else {throw Check.input}
            if mode == "paste" {e.flags = .maskCommand}
            e.post(tap:.cghidEventTap)
            Thread.sleep(forTimeInterval:0.08)
        }
    }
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
