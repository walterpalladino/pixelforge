// Prints "id x y width height" of the largest on-screen window of a process,
// for the Amiga emulator check (tools/check_amiga_amiberry.gd), which captures
// that window with `screencapture -l id`. Exits 1 when the process has none yet.
// Built by the check with swiftc (Xcode's command line tools).
//
// Usage: amiga_window PID

import CoreGraphics
import Foundation

guard CommandLine.arguments.count > 1, let pid = Int(CommandLine.arguments[1]) else {
    FileHandle.standardError.write("Usage: amiga_window PID\n".data(using: .utf8)!)
    exit(2)
}
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    as? [[String: Any]] ?? []
var best: (id: Int, rect: CGRect)? = nil
for info in windows where (info[kCGWindowOwnerPID as String] as? Int) == pid {
    guard let id = info[kCGWindowNumber as String] as? Int,
          let bounds = info[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
    let rect = CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0,
                      width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
    if best == nil || rect.width * rect.height > best!.rect.width * best!.rect.height {
        best = (id, rect)
    }
}
guard let found = best else { exit(1) }
print(found.id, Int(found.rect.minX), Int(found.rect.minY), Int(found.rect.width), Int(found.rect.height))
