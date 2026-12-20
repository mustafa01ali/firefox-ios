/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import Foundation

/// The hosts that the downloaded lists block outright (`||host^` rules), by group.
/// Used to count what the lists block, since WebKit doesn't report blocked requests.
public final class BlockedHostIndex: @unchecked Sendable {
    private let lock = NSLock()
    private var hosts: [String: String] = [:]
    private var enabled = true

    public init() {}

    /// The group that blocks `host` or one of its parent domains, or nil.
    public func group(forHost host: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard enabled, !hosts.isEmpty else { return nil }
        var candidate = Substring(host.lowercased())
        while true {
            if let group = hosts[String(candidate)] { return group }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = candidate[candidate.index(after: dot)...]
        }
    }

    public var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return hosts.isEmpty
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return hosts.count
    }

    func setEnabled(_ value: Bool) {
        lock.lock()
        enabled = value
        lock.unlock()
    }

    func replace(group: String, with newHosts: Set<String>) {
        lock.lock()
        hosts = hosts.filter { $0.value != group }
        for host in newHosts where hosts[host] == nil { hosts[host] = group }
        lock.unlock()
    }

    /// Hosts blocked by plain `||host^` rules, minus hosts with a matching exception.
    /// Rules with options other than third-party or important are skipped, since they only block some requests.
    static func hosts(in rules: [String]) -> Set<String> {
        var blocked = Set<String>()
        var allowed = Set<String>()
        for rule in rules {
            let isException = rule.hasPrefix("@@")
            let body = isException ? rule.dropFirst(2) : Substring(rule)
            guard body.hasPrefix("||"), let host = host(in: body.dropFirst(2)) else { continue }
            if isException { allowed.insert(host) } else { blocked.insert(host) }
        }
        return blocked.subtracting(allowed)
    }

    private static let allowedOptions: Set<Substring> = ["third-party", "3p", "important"]

    private static func host(in body: Substring) -> String? {
        guard let caret = body.firstIndex(of: "^") else { return nil }
        let host = body[..<caret]
        let rest = body[body.index(after: caret)...]
        if !rest.isEmpty {
            guard rest.first == "$" else { return nil }
            let options = rest.dropFirst().split(separator: ",")
            guard options.allSatisfy({ allowedOptions.contains($0) }) else { return nil }
        }
        guard host.contains("."), host.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }) else { return nil }
        return host.lowercased()
    }
}
