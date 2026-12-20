/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import XCTest
@testable import FilterLists

final class FilterListPreprocessorTests: XCTestCase {
    func testConditions() {
        let env = FilterListPreprocessor.defaultEnvironment
        XCTAssertTrue(FilterListPreprocessor.evaluate("env_safari", environment: env))
        XCTAssertFalse(FilterListPreprocessor.evaluate("!env_mobile", environment: env))
        XCTAssertTrue(FilterListPreprocessor.evaluate("(ext_ublock || adguard)", environment: env))
        XCTAssertFalse(FilterListPreprocessor.evaluate("cap_html_filtering && env_safari", environment: env))
        XCTAssertTrue(FilterListPreprocessor.evaluate("!cap_html_filtering", environment: env))
        XCTAssertFalse(FilterListPreprocessor.evaluate("unknown_token", environment: env))
    }

    func testNestedBlocksAndComments() {
        let text = """
        ! Title: test
        [Adblock Plus 2.0]
        a
        !#if env_firefox
        b
        !#if env_safari
        c
        !#endif
        !#else
        d
        !#if !env_mobile
        e
        !#else
        f
        !#endif
        !#endif
        # hosts comment
        ##.ad-banner

        g
        """
        XCTAssertEqual(FilterListPreprocessor.rules(from: text), ["a", "d", "f", "##.ad-banner", "g"])
    }

    func testListLastModified() {
        let text = "! Title: x\n! Last modified: Sun, 20 Dec 2026 11:07:15 +0000\n||ads.example^"
        let date = FilterListManager.listLastModified(in: text)
        XCTAssertEqual(date?.timeIntervalSince1970, 1_797_764_835)
    }
}

final class MockFilterListFetcher: FilterListFetching, @unchecked Sendable {
    var responses: [String: Result<FilterListFetchResult, Error>] = [:]
    var requests: [(url: URL, etag: String?)] = []
    let lock = NSLock()

    func fetch(_ url: URL, etag: String?, lastModified: String?) async throws -> FilterListFetchResult {
        lock.lock()
        requests.append((url, etag))
        let response = responses[url.absoluteString] ?? .success(.notModified)
        lock.unlock()
        return try response.get()
    }

    static func list(_ domains: ClosedRange<Int>, prefix: String) -> String {
        "! Title: \(prefix)\n" + domains.map { "||\(prefix)\($0).example^" }.joined(separator: "\n")
    }
}

@MainActor
final class FilterListManagerTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defaults = UserDefaults(suiteName: UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeManager(_ fetcher: MockFilterListFetcher) -> FilterListManager {
        FilterListManager(directory: directory, fetcher: fetcher, defaults: defaults, now: { [unowned self] in self.clock })
    }

    private func allLists(_ fetcher: MockFilterListFetcher) {
        for (index, source) in FilterListGroup.allSources.enumerated() {
            let text = MockFilterListFetcher.list((index * 100)...(index * 100 + 60), prefix: source.id)
            fetcher.responses[source.url.absoluteString] = .success(.updated(text: text, etag: "\"v1\"", lastModified: nil))
        }
    }

    func testFirstUpdateInstallsBothGroups() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let manager = makeManager(fetcher)
        XCTAssertTrue(manager.needsCheck)
        XCTAssertFalse(manager.isInstalled)

        await manager.update(force: false)

        XCTAssertNil(manager.state.lastError)
        XCTAssertEqual(manager.state.lastSuccess, clock)
        XCTAssertEqual(Set(manager.state.groups.keys), ["ghost-ads", "ghost-privacy"])
        XCTAssertGreaterThan(manager.totalActiveRules, 0)
        XCTAssertEqual(manager.state.records.count, FilterListGroup.allSources.count)
        let lists = await manager.compiledLists()
        XCTAssertEqual(lists.count, 2)
        XCTAssertFalse(manager.needsCheck)
    }

    func testUnchangedListsUseConditionalRequestsAndKeepRules() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let manager = makeManager(fetcher)
        await manager.update(force: false)
        let compiledAt = manager.state.groups["ghost-ads"]?.compiledAt

        fetcher.responses = [:] // every list now answers 304
        fetcher.requests = []
        clock += FilterListManager.checkInterval
        XCTAssertTrue(manager.needsCheck)
        await manager.update(force: false)

        XCTAssertTrue(fetcher.requests.allSatisfy { $0.etag == "\"v1\"" })
        XCTAssertEqual(manager.state.groups["ghost-ads"]?.compiledAt, compiledAt)
        XCTAssertEqual(manager.state.lastSuccess, clock)
    }

    func testForceUpdateIgnoresETags() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let manager = makeManager(fetcher)
        await manager.update(force: false)
        fetcher.requests = []
        await manager.update(force: true)
        XCTAssertEqual(fetcher.requests.count, FilterListGroup.allSources.count)
        XCTAssertTrue(fetcher.requests.allSatisfy { $0.etag == nil })
    }

    func testFailedDownloadKeepsLastGoodRulesAndGoesStale() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let manager = makeManager(fetcher)
        await manager.update(force: false)
        let rules = manager.totalActiveRules
        let lastSuccess = manager.state.lastSuccess

        for source in FilterListGroup.allSources {
            fetcher.responses[source.url.absoluteString] = .failure(URLError(.notConnectedToInternet))
        }
        clock += FilterListManager.staleAfter
        await manager.update(force: false)

        XCTAssertEqual(manager.totalActiveRules, rules)
        XCTAssertEqual(manager.state.lastSuccess, lastSuccess)
        XCTAssertNotNil(manager.state.lastError)
        XCTAssertTrue(manager.isStale)
        let lists = await manager.compiledLists()
        XCTAssertEqual(lists.count, 2)
    }

    func testRejectsPagesThatAreNotFilterLists() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let source = FilterListSource.easyList
        fetcher.responses[source.url.absoluteString] = .success(.updated(text: "<html>Sign in to Wi-Fi</html>", etag: nil, lastModified: nil))
        let manager = makeManager(fetcher)
        await manager.update(force: false)
        XCTAssertNil(manager.state.records[source.id])
        XCTAssertTrue(manager.state.lastError?.contains("EasyList") ?? false)
    }

    func testStatePersistsAcrossLaunches() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        await makeManager(fetcher).update(force: false)
        let relaunched = makeManager(MockFilterListFetcher())
        XCTAssertTrue(relaunched.isInstalled)
        XCTAssertEqual(relaunched.state.lastSuccess, clock)
        let lists = await relaunched.compiledLists()
        XCTAssertEqual(lists.count, 2)
    }

    func testToggleOffReturnsNoLists() async {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        let manager = makeManager(fetcher)
        await manager.update(force: false)
        var changes = 0
        manager.onListsChanged = { changes += 1 }
        manager.isEnabled = false
        let lists = await manager.compiledLists()
        XCTAssertTrue(lists.isEmpty)
        XCTAssertEqual(changes, 1)
    }

    func testHostIndexTakesOnlyWholeHostRules() {
        let hosts = BlockedHostIndex.hosts(in: [
            "||doubleclick.net^",
            "||ads.example.com^$third-party",
            "||script.example^$script",
            "||track.example.org/pixel",
            "@@||allowed.example^",
            "||allowed.example^",
            "##.banner"
        ])
        XCTAssertEqual(hosts, ["doubleclick.net", "ads.example.com"])
    }

    func testHostIndexMatchesSubdomainsAndRespectsToggle() {
        let index = BlockedHostIndex()
        index.replace(group: "ghost-ads", with: ["doubleclick.net"])
        XCTAssertEqual(index.group(forHost: "stats.g.doubleclick.net"), "ghost-ads")
        XCTAssertNil(index.group(forHost: "notdoubleclick.net"))
        index.setEnabled(false)
        XCTAssertNil(index.group(forHost: "doubleclick.net"))
    }

    func testUpdateBuildsHostIndexThatSurvivesRelaunch() async throws {
        let fetcher = MockFilterListFetcher()
        allLists(fetcher)
        await makeManager(fetcher).update(force: false)

        let relaunched = makeManager(MockFilterListFetcher())
        for _ in 0..<50 where relaunched.hostIndex.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        let source = FilterListGroup.ads.sources[0]
        XCTAssertNotNil(relaunched.hostIndex.group(forHost: "sub.\(source.id)1.example"))
    }
}
