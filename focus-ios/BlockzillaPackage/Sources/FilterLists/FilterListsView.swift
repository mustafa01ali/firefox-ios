/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import DesignSystem
import SwiftUI

public struct FilterListsView: View {
    @ObservedObject private var manager: FilterListManager

    public init(manager: FilterListManager = .shared) {
        self.manager = manager
    }

    public var body: some View {
        Form {
            toggleSection
            statusSection
            Section {
                updateButton
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            if manager.isInstalled { rulesSection }
            listsSection
        }
        .navigationTitle("Blocklists")
        .tint(.accent)
    }

    // MARK: - Sections

    private var toggleSection: some View {
        Section {
            Toggle("Use uBlock Origin lists", isOn: $manager.isEnabled)
                .accessibilityIdentifier("FilterLists.toggle")
        } footer: {
            Text("Blocks ads, trackers and malware with the lists uBlock Origin turns on by default. Works alongside Ghost’s built-in tracker blocking.")
        }
    }

    private var statusSection: some View {
        Section {
            statusRow
            if let error = manager.state.lastError, !manager.isUpdating {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("FilterLists.error")
            }
        } footer: {
            Text("Ghost checks for new lists once a day.")
        }
    }

    private var rulesSection: some View {
        Section {
            statRow("Active rules", manager.totalActiveRules, emphasized: true)
            statRow("Blocking", total(\.blockingRules))
            statRow("Hiding page elements", total(\.hidingRules))
            statRow("Exceptions", total(\.exceptionRules))
            statRow("Not supported yet", total(\.unsupportedRules))
            if total(\.invalidRules) > 0 { statRow("Couldn’t convert", total(\.invalidRules)) }
            if total(\.discardedRules) > 0 { statRow("Over WebKit’s limit", total(\.discardedRules)) }
        } header: {
            Text("Rules")
        } footer: {
            Text("“Not supported yet” are scriptlets and advanced hiding rules, which need more than WebKit’s built-in blocker. “Couldn’t convert” are rules written for other browsers’ engines. Ghost skips both for now.")
        }
    }

    private var listsSection: some View {
        Section {
            ForEach(FilterListGroup.allSources) { source in
                listRow(source)
            }
        } header: {
            Text("Lists")
        } footer: {
            Text("Downloaded straight from each list’s publisher and converted on this iPhone with AdGuard’s open-source converter.")
        }
    }

    // MARK: - Rows

    private var statusRow: some View {
        HStack(spacing: 12) {
            Image(systemName: statusSymbol)
                .font(.title2)
                .foregroundStyle(statusColor)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.body.weight(.semibold))
                    .accessibilityIdentifier("FilterLists.status")
                Text(statusDetail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var updateButton: some View {
        let button = Button {
            Task { await manager.update(force: true) }
        } label: {
            HStack(spacing: 8) {
                if manager.isUpdating {
                    ProgressView()
                        .tint(Color(uiColor: .systemBackground))
                } else {
                    Image(systemName: "arrow.clockwise")
                }
                Text(manager.isUpdating ? (manager.progress ?? "Updating…") : "Update Now")
            }
            .font(.body.weight(.semibold))
            // The accent is light in the dark theme and dark in the light theme, so the label
            // takes the opposite of the background to stay readable on it.
            .foregroundStyle(Color(uiColor: .systemBackground))
            .frame(maxWidth: .infinity, minHeight: 34)
        }
        .disabled(manager.isUpdating)
        .accessibilityIdentifier("FilterLists.updateNow")

        if #available(iOS 26, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }

    private func statRow(_ title: String, _ value: Int, emphasized: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.formatted())
                .font(emphasized ? .body.weight(.semibold).monospacedDigit() : .body.monospacedDigit())
                .foregroundStyle(emphasized ? .primary : .secondary)
        }
    }

    private func listRow(_ source: FilterListSource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(source.name)
            if let record = manager.state.records[source.id] {
                Text(listDetail(record))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Text("Not downloaded yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Text

    private func total(_ keyPath: KeyPath<FilterGroupStats, Int>) -> Int {
        manager.state.groups.values.map { $0[keyPath: keyPath] }.reduce(0, +)
    }

    private var statusSymbol: String {
        if manager.isUpdating { return "arrow.triangle.2.circlepath" }
        if !manager.isInstalled { return "arrow.down.circle" }
        if manager.isStale { return "exclamationmark.triangle.fill" }
        return "checkmark.shield.fill"
    }

    private var statusColor: Color {
        if manager.isUpdating || !manager.isInstalled { return .accent }
        return manager.isStale ? .orange : .green
    }

    private var statusTitle: String {
        if manager.isUpdating { return "Updating…" }
        if !manager.isInstalled { return "Not installed yet" }
        if manager.isStale, let success = manager.state.lastSuccess {
            return "Not updated in \(Self.relative(success, unitsStyle: .full, dropAgo: true))"
        }
        if manager.isStale { return "Updates are failing" }
        return manager.isEnabled ? "Up to date" : "Up to date, turned off"
    }

    private var statusDetail: String {
        var parts: [String] = []
        if let success = manager.state.lastSuccess {
            parts.append("Updated \(Self.relative(success))")
        }
        if let check = manager.state.lastCheck, check.timeIntervalSince(manager.state.lastSuccess ?? .distantPast) > 60 {
            parts.append("checked \(Self.relative(check))")
        }
        return parts.isEmpty ? "Tap Update Now to download the lists." : parts.joined(separator: ", ")
    }

    private func listDetail(_ record: FilterListRecord) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(record.bytes), countStyle: .file)
        let changed = record.listLastModified ?? record.fetchedAt
        return "\(record.ruleCount.formatted()) rules · \(size) · changed \(Self.relative(changed))"
    }

    private static func relative(_ date: Date, unitsStyle: RelativeDateTimeFormatter.UnitsStyle = .full, dropAgo: Bool = false) -> String {
        let interval = date.timeIntervalSinceNow
        if !dropAgo, interval > -60 { return "just now" }
        if dropAgo {
            let formatter = DateComponentsFormatter()
            formatter.unitsStyle = .full
            formatter.maximumUnitCount = 1
            formatter.allowedUnits = [.day, .hour, .minute]
            return formatter.string(from: -interval) ?? ""
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = unitsStyle
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
