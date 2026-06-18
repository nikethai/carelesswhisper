import AppKit
import Core

/// Bridges live `AXUIElement` trees into testable value-type snapshots
/// and provides low-level traversal helpers for participant readers.
///
/// All methods are synchronous and must be called from a context where
/// AX calls are permitted (typically dispatched off main thread).
enum AXHelper {

    // MARK: - Browser Identifiers

    static let chromeBundleID = "com.google.Chrome"
    static let safariBundleID = "com.apple.Safari"

    // MARK: - App Lookup

    /// Returns the running application `AXUIElement` for `bundleID`, or `nil`.
    static func appElement(bundleID: String) -> AXUIElement? {
        guard let app = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bundleID })
        else { return nil }
        return AXUIElementCreateApplication(app.processIdentifier)
    }

    // MARK: - Window Queries

    /// Returns the main (key) window of `app`, if any.
    static func mainWindow(_ app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &value) == .success
        else { return nil }
        return (value as! AXUIElement?)
    }

    /// Returns all windows of `app`.
    static func windows(_ app: AXUIElement) -> [AXUIElement] {
        copyAttributeArray(app, kAXWindowsAttribute) ?? []
    }

    /// Finds the first window whose title contains `substring`.
    static func findWindow(
        app: AXUIElement,
        titleContains substring: String
    ) -> AXUIElement? {
        for window in windows(app) {
            if let title = copyAttributeString(window, kAXTitleAttribute),
               title.localizedCaseInsensitiveContains(substring) {
                return window
            }
        }
        return nil
    }

    // MARK: - Raw AX Traversal

    /// Recursively collects `kAXValueAttribute` strings from descendants of
    /// `root` whose `kAXRoleAttribute` is in `targetRoles`.
    ///
    /// Stops descending once `maxDepth` levels have been visited.
    static func collectTitles(
        from root: AXUIElement,
        targetRoles: Set<String>,
        maxDepth: Int
    ) -> [String] {
        var names = [String]()
        collectTitles(from: root, targetRoles: targetRoles, depth: maxDepth, into: &names)
        return names
    }

    private static func collectTitles(
        from element: AXUIElement,
        targetRoles: Set<String>,
        depth: Int,
        into names: inout [String]
    ) {
        guard depth > 0 else { return }

        let role = copyAttributeString(element, kAXRoleAttribute) ?? ""
        if targetRoles.contains(role),
           let value = copyAttributeString(element, kAXValueAttribute),
           !value.isEmpty {
            names.append(value)
        }

        guard let children = copyAttributeArray(element, kAXChildrenAttribute) else { return }
        for child in children {
            collectTitles(from: child, targetRoles: targetRoles, depth: depth - 1, into: &names)
        }
    }

    // MARK: - Snapshot Conversion

    /// Recursively converts a live `AXUIElement` tree into an `AXElement`
    /// value-type snapshot. Caps depth at `maxDepth`.
    static func snapshot(_ element: AXUIElement, maxDepth: Int = 15) -> AXElement {
        let role = copyAttributeString(element, kAXRoleAttribute) ?? "AXUnknown"
        let title = copyAttributeString(element, kAXTitleAttribute)
        let value = copyAttributeString(element, kAXValueAttribute)
        let subrole = copyAttributeString(element, kAXSubroleAttribute)
        let description = copyAttributeString(element, kAXDescriptionAttribute)

        var children = [AXElement]()
        if maxDepth > 0, let rawChildren = copyAttributeArray(element, kAXChildrenAttribute) {
            children.reserveCapacity(rawChildren.count)
            for child in rawChildren {
                children.append(snapshot(child, maxDepth: maxDepth - 1))
            }
        }

        return AXElement(
            role: role,
            title: title,
            value: value,
            subrole: subrole,
            description: description,
            children: children
        )
    }

    /// Convenience: finds a browser window and returns its full snapshot.
    static func browserWindowSnapshot(
        bundleID: String,
        titleContains substring: String,
        maxDepth: Int = 15
    ) -> AXElement? {
        guard let app = appElement(bundleID: bundleID),
              let window = findWindow(app: app, titleContains: substring)
        else { return nil }
        return snapshot(window, maxDepth: maxDepth)
    }
}

// MARK: - Private AXUIElement Helpers

private func copyAttributeString(_ element: AXUIElement, _ attribute: String) -> String? {
    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    guard result == .success, let str = value as? String else { return nil }
    return str
}

private func copyAttributeArray(_ element: AXUIElement, _ attribute: String) -> [AXUIElement]? {
    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    guard result == .success, let arr = value as? [AXUIElement] else { return nil }
    return arr
}
