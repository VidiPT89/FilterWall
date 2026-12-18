import SwiftUI

/// Every app that used the network or has rules, with what it did and how it is treated.
struct AppsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var isSearching = false
    @State private var filter = Filter.all
    @State private var order = Order.recent

    enum Filter: String, CaseIterable {
        case all, allowed, blocked, asking
    }

    enum Order: String, CaseIterable {
        case recent, name, data, blocked
    }

    var body: some View {
        let items = visibleItems
        VStack(spacing: 0) {
            controls(count: items.count)
            Divider()
            if model.appActivity.isEmpty {
                EmptyStateView(symbol: "square.grid.2x2", title: L.appsEmptyTitle.t, message: L.appsEmptyText.t)
            } else if items.isEmpty {
                EmptyStateView(symbol: "magnifyingglass", title: L.noResultsTitle.t, message: L.noResultsText.t)
            } else {
                List {
                    ForEach(items, id: \.app.key) { item in
                        AppRow(app: item.app, activity: item.activity, policy: model.policy(for: item.app))
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .scrollContentBackground(.hidden)
                .animation(.fw(reduceMotion), value: items.map(\.app.key))
                .accessibilityIdentifier("apps-list")
            }
        }
        .searchable(text: $search, isPresented: $isSearching, prompt: L.appsSearch.t)
        .onChange(of: model.searchRequest) { isSearching = true }
    }

    private func controls(count: Int) -> some View {
        HStack(spacing: Theme.Space.m) {
            Picker(L.appsFilter.t, selection: $filter) {
                Text(L.filterAll.t).tag(Filter.all)
                Text(L.appsFilterAllowed.t).tag(Filter.allowed)
                Text(L.appsFilterBlocked.t).tag(Filter.blocked)
                Text(L.appsFilterAsking.t).tag(Filter.asking)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("apps-filter")
            Spacer()
            Text(L.appsCount.f(count))
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
            Picker(L.connectionsArrange.t, selection: $order) {
                Text(L.appsSortRecent.t).tag(Order.recent)
                Text(L.sortApp.t).tag(Order.name)
                Text(L.sortData.t).tag(Order.data)
                Text(L.appsSortBlocked.t).tag(Order.blocked)
            }
            .fixedSize()
            .accessibilityIdentifier("apps-sort")
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }

    private var visibleItems: [(app: AppIdentity, activity: AppActivity)] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        var items = model.appActivity.filter { item in
            if !needle.isEmpty, !item.app.name.localizedCaseInsensitiveContains(needle),
               !item.app.signingID.localizedCaseInsensitiveContains(needle) { return false }
            switch (filter, model.policy(for: item.app)) {
            case (.all, _), (.allowed, .always(.allow)), (.blocked, .always(.block)), (.asking, .ask): return true
            default: return false
            }
        }
        switch order {
        case .recent: break
        case .name: items.sort { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
        case .data: items.sort { $0.activity.bytes > $1.activity.bytes }
        case .blocked: items.sort { $0.activity.blocked > $1.activity.blocked }
        }
        return items
    }
}

private struct AppRow: View {
    @Environment(AppModel.self) private var model
    let app: AppIdentity
    let activity: AppActivity
    let policy: AppPolicy

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            AppIconView(app: app, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    if !app.isSigned {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.pending)
                            .help(L.unsignedWarning.t)
                            .accessibilityLabel(L.unsignedWarning.t)
                    }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Theme.Space.s)
            if activity.connections > 0 {
                HStack(spacing: Theme.Space.s) {
                    Label(Format.count(activity.allowed), systemImage: Theme.symbol(for: .allow)).foregroundStyle(Theme.allowed)
                        .help(L.stateAllowed.t)
                    Label(Format.count(activity.blocked), systemImage: Theme.symbol(for: .block))
                        .foregroundStyle(activity.blocked > 0 ? Theme.blocked : Theme.textSecondary.opacity(0.6))
                        .help(L.stateBlocked.t)
                }
                .font(.caption.weight(.semibold).monospacedDigit())
                .frame(width: 120, alignment: .trailing)
                Text(Format.bytes(activity.bytes))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 70, alignment: .trailing)
            }
            policyMenu
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button(L.appsShowConnections.t, systemImage: "point.3.connected.trianglepath.dotted") {
                model.focusedAppKey = app.key
                model.section = .connections
            }
            Button(L.appsNewRule.t, systemImage: "plus") {
                model.section = .rules
                model.newRuleDraft(app: app)
            }
            if let path = app.path {
                Button(L.flowShowInFinder.t, systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: AppIconCache.enclosingBundle(of: path))])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(app.name)
        .accessibilityValue(policyText + ", " + detail)
    }

    private var detail: String {
        guard activity.connections > 0, let last = activity.lastSeen else { return L.appsNoActivity.t }
        let ago = Format.duration(max(0, model.now.timeIntervalSince(last)))
        return L.appsDetail.f(activity.hosts.count, ago)
    }

    private var policyText: String {
        switch policy {
        case .ask: model.saved.isSilent ? L.appsPolicyDefault.f(model.activeProfile.defaultAction.label.lowercased()) : L.appsPolicyAsk.t
        case .always(.allow): L.appsPolicyAllow.t
        case .always(.block): L.appsPolicyBlock.t
        case .custom(let rules): L.appsPolicyCustom.f(rules)
        }
    }

    private var policyColor: Color {
        switch policy {
        case .ask: Theme.pending
        case .always(let action): Theme.color(for: action)
        case .custom: Theme.signal
        }
    }

    private var policySymbol: String {
        switch policy {
        case .ask: "questionmark.circle.fill"
        case .always(let action): Theme.symbol(for: action)
        case .custom: "slider.horizontal.3"
        }
    }

    private var policyMenu: some View {
        Menu {
            Button(L.appsSetAllow.t, systemImage: Theme.symbol(for: .allow)) { model.setPolicy(.allow, for: app) }
            Button(L.appsSetBlock.t, systemImage: Theme.symbol(for: .block)) { model.setPolicy(.block, for: app) }
            Button(L.appsSetAsk.t, systemImage: "questionmark.circle") { model.setPolicy(nil, for: app) }
            Divider()
            Button(L.appsNewRule.t, systemImage: "plus") {
                model.section = .rules
                model.newRuleDraft(app: app)
            }
        } label: {
            Label(policyText, systemImage: policySymbol)
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .foregroundStyle(policyColor)
                .lineLimit(1)
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .frame(width: 190, alignment: .trailing)
        .accessibilityIdentifier("app-policy")
    }
}
