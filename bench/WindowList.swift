// Lists on-screen windows as "id<TAB>owner<TAB>title", for bench/capture_real.py to find the editor's window.
import CoreGraphics

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for window in windows {
    let id = window[kCGWindowNumber as String] as? Int ?? 0
    let owner = window[kCGWindowOwnerName as String] as? String ?? ""
    let title = window[kCGWindowName as String] as? String ?? ""
    print("\(id)\t\(owner)\t\(title)")
}
