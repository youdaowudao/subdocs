// Disposable Mac runner only. Use the visible Allow button for this app's Terminal request.
import CoreGraphics
import Foundation
import Vision

guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
      ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else { exit(2) }

let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["en-US", "zh-Hans"]
try VNImageRequestHandler(url: URL(fileURLWithPath: CommandLine.arguments[1])).perform([request])
let rows = (request.results ?? []).compactMap { row -> (String, CGRect)? in
    guard let text = row.topCandidates(1).first?.string else { return nil }
    return (text, row.boundingBox)
}
let text = rows.map { $0.0 }.joined(separator: " ")
let buttons = rows.filter { $0.0 == "Allow" }
guard text.contains("Codex国产模型导入"), text.contains("access to control"),
      text.contains("Terminal"), buttons.count == 1 else {
    print("No matching permission prompt")
    exit(0)
}
let box = buttons[0].1
let screen = CGDisplayBounds(CGMainDisplayID())
let point = CGPoint(x: screen.width * box.midX, y: screen.height * (1 - box.midY))
for type in [CGEventType.leftMouseDown, .leftMouseUp] {
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                              mouseButton: .left) else { exit(3) }
    event.setIntegerValueField(.mouseEventClickState, value: 1)
    event.post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.1)
}
print("Clicked Allow on the domestic importer Terminal request")
