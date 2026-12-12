// Runs only on a disposable hosted Apple Silicon desktop. Screenshot and
// recognize the composited screen. Never click a position inferred from an
// earlier image or type into an authentication prompt.
import AppKit
import Foundation
import Vision

let args = CommandLine.arguments
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
      args.count == 3 else {exit(2)}
let dest = URL(fileURLWithPath:args[1])
let action = args[2]
let capture = Process()
capture.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
capture.arguments = ["-x",dest.path]
try capture.run()
capture.waitUntilExit()
guard capture.terminationStatus == 0 else {exit(2)}

let recognition = VNRecognizeTextRequest()
recognition.recognitionLevel = .accurate
recognition.recognitionLanguages = ["en-US","zh-Hans"]
try VNImageRequestHandler(url:dest,options:[:]).perform([recognition])
let lines = (recognition.results ?? []).compactMap { result -> (String, CGRect)? in
    guard let text = result.topCandidates(1).first else {return nil}
    return (text.string.lowercased().replacingOccurrences(of:" ",with:""),result.boundingBox)
}
let text = lines.map{$0.0}.joined(separator:" ")
let flat = text.replacingOccurrences(of:" ",with:"")
let display = CGDisplayBounds(CGMainDisplayID())
let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
print("front=\(front) observed=\(text)")
if flat.contains("damaged") || flat.contains("已损坏") || flat.contains("willdamage") {exit(20)}
let notOpened = flat.contains("notopened") || flat.contains("未打开") || flat.contains("无法打开")
let unverified = flat.contains("couldnotverify") || flat.contains("isnotabletoverify") || flat.contains("无法验证")
let product = flat.contains("usegood") || flat.contains("接入助手")
func click(_ labels: [String]) {
    var matches = lines.filter { labels.contains($0.0) }
    if action == "confirm" {
        // Settings still shows a second "Open Anyway" behind the alert.
        // Require the foreground button between Trash and Done, never the
        // obscured button in the background pane.
        guard let top = lines.first(where:{["movetotrash","移到废纸篓"].contains($0.0)})?.1,
              let bottom = lines.first(where:{["done","完成"].contains($0.0)})?.1 else { exit(10) }
        matches = matches.filter { $0.1.midY < top.midY && $0.1.midY > bottom.midY && abs($0.1.midX-bottom.midX) < 0.04 }
    }
    guard matches.count==1 else {exit(10)}
    let rect = matches[0].1
    let p = CGPoint(x:rect.midX*display.width,y:(1-rect.midY)*display.height)
    print("visible button=\(matches[0].0) position=\(p)")
    for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        guard let event=CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:p,mouseButton:.left) else {exit(2)}
        event.post(tap:.cghidEventTap)
        Thread.sleep(forTimeInterval:0.08)
    }
}
switch action {
case "codex", "image":
    guard front=="com.apple.Safari", flat.contains("testimportkeys"),
          flat.contains("importcodex"), flat.contains("importimage") else {exit(10)}
    click([action=="codex" ? "importcodex" : "importimage"])
case "importPrompt":
    if front=="com.usegoodai.codex-config" {exit(11)}
    guard front=="com.apple.Safari", product, flat.contains("cancel") || flat.contains("取消") else {exit(10)}
    click(["open","打开","allow","允许"])
case "python":
    guard flat.contains("python") && flat.contains("localnetworks") && flat.contains("finddevices") else {exit(10)}
    click(["don’tallow","don'tallow","dontallow"])
case "dismiss":
    guard product && notOpened && unverified else {exit(10)}
    click(["done","完成"])
case "after":
    if notOpened && unverified {exit(10)}
case "settings":
    guard front=="com.apple.systempreferences", !notOpened, product,
          flat.contains("blocked") || flat.contains("已阻止") || flat.contains("已阻止打开") else {exit(10)}
    click(["openanyway","仍要打开"])
case "confirm":
    guard front=="com.apple.systempreferences" && product && unverified && (flat.contains("openanyway") || flat.contains("仍要打开")) else {exit(10)}
    click(["openanyway","仍要打开"])
case "scroll":
    guard front=="com.apple.systempreferences", !notOpened,
          flat.contains("privacy&security") || flat.contains("隐私与安全") else {exit(10)}
    let p=CGPoint(x:display.width*0.65,y:display.height*0.6)
    let mouse=CGEvent(mouseEventSource:nil,mouseType:.mouseMoved,mouseCursorPosition:p,mouseButton:.left)
    mouse?.post(tap:.cghidEventTap)
    Thread.sleep(forTimeInterval:0.2)
    CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:-22,wheel2:0,wheel3:0)?.post(tap:.cghidEventTap)
case "auth":
    // A password label in the underlying settings window is not a challenge.
    guard front == "com.apple.LocalAuthentication.UIAgent",
          flat.contains("administrator") || flat.contains("管理员"),
          flat.contains("password") || flat.contains("密码"),
          flat.contains("cancel") || flat.contains("取消") else {exit(10)}
default: exit(2)
}
