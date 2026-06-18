import Foundation

/// Lightweight, `Sendable` snapshot of a single accessibility tree node.
///
/// `AXUIElement` is non-sendable and main-thread-bound. This value type lets us
/// capture a subtree once and pass it freely — including into test code that has
/// no access to the live accessibility server.
public struct AXElement: Equatable, Sendable {
    public var role: String
    public var title: String?
    public var value: String?
    public var subrole: String?
    public var description: String?
    public var children: [AXElement]

    public init(
        role: String,
        title: String? = nil,
        value: String? = nil,
        subrole: String? = nil,
        description: String? = nil,
        children: [AXElement] = []
    ) {
        self.role = role
        self.title = title
        self.value = value
        self.subrole = subrole
        self.description = description
        self.children = children
    }
}

// MARK: - Tree Queries

extension AXElement {
    /// Breadth-first search returning the first element whose `role` matches.
    public func firstChild(withRole role: String) -> AXElement? {
        var queue: [AXElement] = children
        while !queue.isEmpty {
            let el = queue.removeFirst()
            if el.role == role { return el }
            queue.append(contentsOf: el.children)
        }
        return nil
    }

    /// All descendant `staticText` elements whose `value` is non-empty.
    public func allStaticTextValues() -> [String] {
        var result = [String]()
        collectStaticTextValues(into: &result)
        return result
    }

    private func collectStaticTextValues(into result: inout [String]) {
        if role == "AXStaticText", let v = value, !v.isEmpty {
            result.append(v)
        }
        for child in children {
            child.collectStaticTextValues(into: &result)
        }
    }

    /// All descendant elements whose `role` matches.
    public func allDescendants(withRole role: String) -> [AXElement] {
        var result = [AXElement]()
        collectDescendants(withRole: role, into: &result)
        return result
    }

    private func collectDescendants(withRole role: String, into result: inout [AXElement]) {
        if self.role == role { result.append(self) }
        for child in children {
            child.collectDescendants(withRole: role, into: &result)
        }
    }
}
