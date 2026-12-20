/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import Combine
import ContentBlockerConverter
import Foundation
import WebKit

public struct FilterListRecord: Codable, Equatable, Sendable {
    public var ruleCount: Int
    public var bytes: Int
    public var etag: String?
    public var httpLastModified: String?
    /// The list's own "Last modified" header, if it has one.
    public var listLastModified: Date?
    public var fetchedAt: Date
}

public struct FilterGroupStats: Codable, Equatable, Sendable {
    public var activeRules: Int
    public var blockingRules: Int
    public var hidingRules: Int
    public var exceptionRules: Int
    /// Scriptlets and extended CSS, which need an engine WebKit doesn't have.
    public var unsupportedRules: Int
    public var invalidRules: Int
    public var discardedRules: Int
    public var compiledAt: Date
}

public struct FilterListState: Codable, Equatable, Sendable {
    public var lastCheck: Date?
    public var lastSuccess: Date?
    public var lastError: String?
    public var records: [String: FilterListRecord] = [:]
    public var groups: [String: FilterGroupStats] = [:]

    public init() {}
}

public enum FilterListFetchResult: Sendable {
    case updated(text: String, etag: String?, lastModified: String?)
    case notModified
}

public protocol FilterListFetching: Sendable {
    func fetch(_ url: URL, etag: String?, lastModified: String?) async throws -> FilterListFetchResult
}

public struct URLSessionFilterListFetcher: FilterListFetching {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration)
    }

    public func fetch(_ url: URL, etag: String?, lastModified: String?) async throws -> FilterListFetchResult {
        var request = URLRequest(url: url)
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let lastModified { request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FilterListError.badResponse(url.host ?? "") }
        if http.statusCode == 304 { return .notModified }
        guard http.statusCode == 200, let text = String(data: data, encoding: .utf8) else {
            throw FilterListError.badResponse("\(url.host ?? "") returned \(http.statusCode)")
        }
        return .updated(
            text: text,
            etag: http.value(forHTTPHeaderField: "ETag"),
            lastModified: http.value(forHTTPHeaderField: "Last-Modified")
        )
    }
}

public enum FilterListError: LocalizedError, Equatable {
    case badResponse(String)
    case notAFilterList(String)
    case compileFailed(String)

    public var errorDescription: String? {
        switch self {
        case .badResponse(let detail): return "Download failed: \(detail)"
        case .notAFilterList(let name): return "\(name) didn’t look like a filter list"
        case .compileFailed(let name): return "Couldn’t install the \(name) rules"
        }
    }
}

/// Downloads uBlock Origin's default lists, converts them on the device with AdGuard's
/// converter and installs them as WebKit content rule lists. Nothing is bundled with the app.
@MainActor
public final class FilterListManager: ObservableObject {
    public static let shared = FilterListManager()

    public static let checkInterval: TimeInterval = 24 * 60 * 60
    public static let staleAfter: TimeInterval = 7 * 24 * 60 * 60
    private static let minimumRulesPerList = 50

    @Published public private(set) var state: FilterListState
    @Published public private(set) var isUpdating = false
    @Published public private(set) var progress: String?
    @Published public var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            hostIndex.setEnabled(isEnabled)
            onListsChanged?()
        }
    }

    /// Called on the main actor after compiled lists change or the toggle flips.
    public var onListsChanged: (() -> Void)?

    /// Hosts the installed lists block, for counting blocked trackers. Safe to read from any thread.
    public nonisolated let hostIndex = BlockedHostIndex()

    private static let enabledKey = "ghost.filterLists.enabled"
    private let directory: URL
    private let fetcher: FilterListFetching
    private let defaults: UserDefaults
    private let now: () -> Date
    private lazy var store: WKContentRuleListStore? = {
        let url = directory.appendingPathComponent("compiled", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return WKContentRuleListStore(url: url)
    }()

    public init(
        directory: URL? = nil,
        fetcher: FilterListFetching = URLSessionFilterListFetcher(),
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GhostFilterLists", isDirectory: true)
        self.directory = base
        self.fetcher = fetcher
        self.defaults = defaults
        self.now = now
        self.isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        try? FileManager.default.createDirectory(at: base.appendingPathComponent("raw", isDirectory: true), withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: base.appendingPathComponent("state.json")),
           let saved = try? JSONDecoder().decode(FilterListState.self, from: data) {
            state = saved
        } else {
            state = FilterListState()
        }
        hostIndex.setEnabled(isEnabled)
        loadHostIndex()
    }

    // MARK: - Status

    public var needsCheck: Bool {
        guard let lastCheck = state.lastCheck else { return true }
        return now().timeIntervalSince(lastCheck) >= Self.checkInterval
    }

    public var isStale: Bool {
        guard let lastSuccess = state.lastSuccess else { return state.lastCheck != nil }
        return now().timeIntervalSince(lastSuccess) >= Self.staleAfter
    }

    public var isInstalled: Bool { !state.groups.isEmpty }

    public var totalActiveRules: Int { state.groups.values.map(\.activeRules).reduce(0, +) }

    // MARK: - Rule lists for web views

    /// The compiled lists to add to a web view, or none if the toggle is off or nothing is installed yet.
    public func compiledLists() async -> [WKContentRuleList] {
        guard isEnabled, let store else { return [] }
        var lists: [WKContentRuleList] = []
        for group in FilterListGroup.all where state.groups[group.id] != nil {
            if let list = await lookUp(group.id, in: store) { lists.append(list) }
        }
        return lists
    }

    private func lookUp(_ identifier: String, in store: WKContentRuleListStore) async -> WKContentRuleList? {
        await withCheckedContinuation { continuation in
            store.lookUpContentRuleList(forIdentifier: identifier) { list, _ in
                continuation.resume(returning: list)
            }
        }
    }

    // MARK: - Updating

    public func updateIfNeeded() {
        guard needsCheck else { return }
        Task { await update(force: false) }
    }

    /// Downloads changed lists and reinstalls the groups they belong to.
    /// `force` downloads everything again and reinstalls every group.
    public func update(force: Bool) async {
        guard !isUpdating else { return }
        isUpdating = true
        progress = "Downloading lists…"
        defer {
            isUpdating = false
            progress = nil
        }

        var errors: [String] = []
        var changed = Set<String>()
        var texts: [String: String] = [:]

        for (source, result) in await fetchAll(force: force) {
            switch result {
            case .success(.notModified):
                break
            case let .success(.updated(text, etag, lastModified)):
                if let error = store(text, for: source, etag: etag, lastModified: lastModified) {
                    errors.append(error)
                } else {
                    texts[source.id] = text
                    changed.insert(source.id)
                }
            case let .failure(error):
                errors.append("\(source.name): \(error.localizedDescription)")
            }
        }

        for group in FilterListGroup.all {
            let groupChanged = force || group.sources.contains { changed.contains($0.id) } || state.groups[group.id] == nil
            guard groupChanged else { continue }
            var rules: [String] = []
            for source in group.sources {
                guard let text = texts[source.id] ?? (try? String(contentsOf: rawURL(source), encoding: .utf8)) else { continue }
                rules += FilterListPreprocessor.rules(from: text)
            }
            guard !rules.isEmpty else { continue }
            progress = "Installing \(group.name.lowercased()) rules…"
            do {
                state.groups[group.id] = try await install(group, rules: rules)
            } catch {
                errors.append(error.localizedDescription)
            }
        }

        let finished = now()
        state.lastCheck = finished
        if errors.isEmpty {
            state.lastSuccess = finished
            state.lastError = nil
        } else {
            state.lastError = errors.joined(separator: "\n")
        }
        save()
        if !changed.isEmpty || force { onListsChanged?() }
    }

    /// Fetches every list at once. Unless forced, lists already on disk use conditional requests.
    private func fetchAll(force: Bool) async -> [(FilterListSource, Result<FilterListFetchResult, Error>)] {
        struct Request { let source: FilterListSource; let etag: String?; let lastModified: String? }
        let requests = FilterListGroup.allSources.map { source -> Request in
            let record = state.records[source.id]
            let cached = !force && FileManager.default.fileExists(atPath: rawURL(source).path)
            return Request(source: source, etag: cached ? record?.etag : nil, lastModified: cached ? record?.httpLastModified : nil)
        }
        let fetcher = self.fetcher
        return await withTaskGroup(of: (FilterListSource, Result<FilterListFetchResult, Error>).self) { group in
            for request in requests {
                group.addTask {
                    do {
                        let result = try await fetcher.fetch(request.source.url, etag: request.etag, lastModified: request.lastModified)
                        return (request.source, .success(result))
                    } catch {
                        return (request.source, .failure(error))
                    }
                }
            }
            var results: [(FilterListSource, Result<FilterListFetchResult, Error>)] = []
            for await result in group { results.append(result) }
            return results
        }
    }

    /// Saves a downloaded list and its record. Returns an error message if it isn't a filter list.
    private func store(_ text: String, for source: FilterListSource, etag: String?, lastModified: String?) -> String? {
        let ruleCount = FilterListPreprocessor.rules(from: text).count
        guard ruleCount >= Self.minimumRulesPerList else {
            return FilterListError.notAFilterList(source.name).localizedDescription
        }
        try? text.write(to: rawURL(source), atomically: true, encoding: .utf8)
        state.records[source.id] = FilterListRecord(
            ruleCount: ruleCount,
            bytes: text.utf8.count,
            etag: etag,
            httpLastModified: lastModified,
            listLastModified: Self.listLastModified(in: text),
            fetchedAt: now()
        )
        return nil
    }

    private func install(_ group: FilterListGroup, rules: [String]) async throws -> FilterGroupStats {
        let (result, hosts) = await Task.detached(priority: .utility) {
            (
                ContentBlockerConverter().convertArray(
                    rules: rules, safariVersion: SafariVersion.autodetect(), advancedBlocking: true
                ),
                BlockedHostIndex.hosts(in: rules)
            )
        }.value
        guard let store else { throw FilterListError.compileFailed(group.name) }
        let json = result.safariRulesJSON
        let compiled: Bool = await withCheckedContinuation { continuation in
            store.compileContentRuleList(forIdentifier: group.id, encodedContentRuleList: json) { list, _ in
                continuation.resume(returning: list != nil)
            }
        }
        guard compiled else { throw FilterListError.compileFailed(group.name) }
        try? hosts.sorted().joined(separator: "\n").write(to: hostsURL(group.id), atomically: true, encoding: .utf8)
        hostIndex.replace(group: group.id, with: hosts)
        let hiding = json.components(separatedBy: "\"css-display-none\"").count - 1
        let exceptions = json.components(separatedBy: "\"ignore-previous-rules\"").count - 1
        return FilterGroupStats(
            activeRules: result.safariRulesCount,
            blockingRules: max(0, result.safariRulesCount - hiding - exceptions),
            hidingRules: hiding,
            exceptionRules: exceptions,
            unsupportedRules: result.advancedRulesCount,
            invalidRules: result.errorsCount,
            discardedRules: result.discardedSafariRules,
            compiledAt: now()
        )
    }

    // MARK: - Storage

    /// Loads each group's saved hosts, or builds them from the downloaded lists if they predate the index.
    private func loadHostIndex() {
        let groups = FilterListGroup.all.filter { state.groups[$0.id] != nil }
        let jobs = groups.map { group in
            (group.id, hostsURL(group.id), group.sources.map(rawURL))
        }
        let index = hostIndex
        Task.detached(priority: .utility) {
            for (id, hostsURL, rawURLs) in jobs {
                if let text = try? String(contentsOf: hostsURL, encoding: .utf8) {
                    index.replace(group: id, with: Set(text.split(separator: "\n").map(String.init)))
                    continue
                }
                let rules = rawURLs.flatMap { url in
                    (try? String(contentsOf: url, encoding: .utf8)).map { FilterListPreprocessor.rules(from: $0) } ?? []
                }
                let hosts = BlockedHostIndex.hosts(in: rules)
                try? hosts.sorted().joined(separator: "\n").write(to: hostsURL, atomically: true, encoding: .utf8)
                index.replace(group: id, with: hosts)
            }
        }
    }

    private func hostsURL(_ groupID: String) -> URL {
        directory.appendingPathComponent("hosts-\(groupID).txt")
    }

    private func rawURL(_ source: FilterListSource) -> URL {
        directory.appendingPathComponent("raw", isDirectory: true).appendingPathComponent("\(source.id).txt")
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: directory.appendingPathComponent("state.json"), options: .atomic)
    }

    nonisolated static func listLastModified(in text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        for line in text.split(separator: "\n", maxSplits: 40, omittingEmptySubsequences: true).prefix(40) {
            guard line.hasPrefix("! Last modified:") else { continue }
            let value = line.dropFirst("! Last modified:".count).trimmingCharacters(in: .whitespaces)
            return formatter.date(from: value)
        }
        return nil
    }
}
