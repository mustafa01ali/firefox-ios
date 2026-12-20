/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import Foundation

/// One downloadable filter list. The set mirrors what uBlock Origin turns on by default.
public struct FilterListSource: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: URL

    public init(id: String, name: String, url: URL) {
        self.id = id
        self.name = name
        self.url = url
    }
}

/// Lists are compiled in groups, because WebKit caps each compiled list at 150,000 rules
/// and exception rules only undo blocks from the same compiled list.
public struct FilterListGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let sources: [FilterListSource]
}

public extension FilterListSource {
    private static func cdn(_ path: String) -> URL {
        URL(string: "https://ublockorigin.github.io/uAssetsCDN/\(path)")!
    }

    static let ublockAds = FilterListSource(id: "ublock-filters", name: "uBlock filters – Ads", url: cdn("filters/filters.min.txt"))
    static let ublockQuickFixes = FilterListSource(id: "ublock-quick-fixes", name: "uBlock filters – Quick fixes", url: cdn("filters/quick-fixes.min.txt"))
    static let ublockUnbreak = FilterListSource(id: "ublock-unbreak", name: "uBlock filters – Unbreak", url: cdn("filters/unbreak.min.txt"))
    static let ublockPrivacy = FilterListSource(id: "ublock-privacy", name: "uBlock filters – Privacy", url: cdn("filters/privacy.min.txt"))
    static let ublockBadware = FilterListSource(id: "ublock-badware", name: "uBlock filters – Badware risks", url: cdn("filters/badware.min.txt"))
    static let easyList = FilterListSource(id: "easylist", name: "EasyList", url: URL(string: "https://ublockorigin.github.io/uAssets/thirdparties/easylist.txt")!)
    static let easyPrivacy = FilterListSource(id: "easyprivacy", name: "EasyPrivacy", url: URL(string: "https://ublockorigin.github.io/uAssets/thirdparties/easyprivacy.txt")!)
    static let peterLowe = FilterListSource(
        id: "plowe",
        name: "Peter Lowe’s ad and tracking server list",
        url: URL(string: "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&mimetype=plaintext")!
    )
    static let urlhaus = FilterListSource(
        id: "urlhaus",
        name: "Online Malicious URL Blocklist",
        url: URL(string: "https://malware-filter.gitlab.io/urlhaus-filter/urlhaus-filter-agh-online.txt")!
    )
}

public extension FilterListGroup {
    public static let ads = FilterListGroup(
        id: "ghost-ads",
        name: "Ads",
        sources: [.ublockAds, .ublockQuickFixes, .ublockUnbreak, .easyList]
    )
    public static let privacy = FilterListGroup(
        id: "ghost-privacy",
        name: "Privacy and security",
        sources: [.ublockPrivacy, .easyPrivacy, .ublockBadware, .peterLowe, .urlhaus, .ublockUnbreak]
    )
    static let all: [FilterListGroup] = [.ads, .privacy]

    /// Every list once, in display order.
    static var allSources: [FilterListSource] {
        var seen = Set<String>()
        return all.flatMap(\.sources).filter { seen.insert($0.id).inserted }
    }
}
