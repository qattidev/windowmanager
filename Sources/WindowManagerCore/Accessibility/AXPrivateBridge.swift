import ApplicationServices
import CoreGraphics

@_silgen_name("_AXUIElementGetWindow")
public func _AXUIElementGetWindow(
    _ element: AXUIElement,
    _ windowID: UnsafeMutablePointer<CGWindowID>
) -> AXError

public enum AXPrivateBridge {
    public static func windowID(for element: AXUIElement) -> CGWindowID? {
        var windowID: CGWindowID = 0
        let status = _AXUIElementGetWindow(element, &windowID)
        guard status == .success, windowID != 0 else {
            return nil
        }
        return windowID
    }
}
