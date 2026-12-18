import SwiftUI

/// One connection on one line: who, where, how much and what happened to it.
struct FlowRow: View {
    let flow: Flow
    let now: Date
    var showsApp = true

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if showsApp { AppIconView(app: flow.app, size: 26) }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    if showsApp {
                        Text(flow.app.name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        if !flow.app.isSigned {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(Theme.pending)
                                .help(L.unsignedWarning.t)
                                .accessibilityLabel(L.unsignedWarning.t)
                        }
                    }
                    Image(systemName: flow.direction.symbol)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel(flow.direction.label)
                }
                Text(verbatim: "\(flow.displayHost):\(flow.port)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.s)
            Text(flow.proto.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 30)
            Text(Format.bytes(flow.bytesIn + flow.bytesOut))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())
                .frame(width: 66, alignment: .trailing)
            Text(Format.duration(flow.duration(now: now)))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 70, alignment: .trailing)
            VerdictBadge(state: flow.state)
                .frame(width: 96, alignment: .trailing)
        }
        .opacity(flow.isOpen || flow.state == .pending ? 1 : 0.62)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.flowAccessibility.f(flow.app.name, flow.displayHost, flow.port, flow.state.label))
    }
}

struct ConnectionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var isSearching = false
    @State private var grouping = Grouping.none
    @State private var sorting = Sorting.newest
    @State private var verdict: FlowState?
    @State private var frozen: [Flow]?
    @State private var showsInspector = false

    enum Grouping: String, CaseIterable {
        case none, app, host
    }

    enum Sorting: String, CaseIterable {
        case newest, app, host, data
    }

    var body: some View {
        @Bindable var model = model
        let flows = visibleFlows
        VStack(spacing: 0) {
            controls
            Divider()
            if flows.isEmpty {
                EmptyStateView(symbol: search.isEmpty && verdict == nil ? "point.3.connected.trianglepath.dotted" : "magnifyingglass",
                               title: search.isEmpty && verdict == nil ? L.connectionsEmptyTitle.t : L.noResultsTitle.t,
                               message: search.isEmpty && verdict == nil ? L.connectionsEmptyText.t : L.noResultsText.t)
            } else {
                list(flows)
            }
        }
        .searchable(text: $search, isPresented: $isSearching, prompt: L.connectionsSearch.t)
        .onChange(of: model.searchRequest) { isSearching = true }
        .onChange(of: model.selectedFlowID) { _, new in
            if new != nil { showsInspector = true }
        }
        .inspector(isPresented: $showsInspector) {
            FlowInspector(flow: model.flow(model.selectedFlowID))
                .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showsInspector.toggle()
                } label: {
                    Label(L.inspectorToggle.t, systemImage: "sidebar.trailing")
                }
                .help(L.inspectorToggle.t)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: Theme.Space.m) {
            Picker(L.connectionsVerdict.t, selection: $verdict) {
                Text(L.filterAll.t).tag(FlowState?.none)
                ForEach(FlowState.allCases, id: \.self) { Text($0.label).tag(FlowState?.some($0)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("connections-verdict")

            if let key = model.focusedAppKey, let app = model.flows.last(where: { $0.app.key == key })?.app {
                Button {
                    model.focusedAppKey = nil
                } label: {
                    HStack(spacing: 5) {
                        AppIconView(app: app, size: 16)
                        Text(app.name)
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary)
                    }
                }
                .buttonStyle(.fw(.secondary, compact: true))
                .help(L.connectionsClearApp.t)
                .accessibilityLabel(L.connectionsClearApp.t)
            }
            Spacer()
            Text(L.connectionsCount.f(visibleFlows.count))
                .lineLimit(1)
                .fixedSize()
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())

            Menu {
                Picker(L.connectionsGroup.t, selection: $grouping) {
                    Text(L.groupNone.t).tag(Grouping.none)
                    Text(L.groupApp.t).tag(Grouping.app)
                    Text(L.groupHost.t).tag(Grouping.host)
                }
                Picker(L.connectionsSort.t, selection: $sorting) {
                    Text(L.sortNewest.t).tag(Sorting.newest)
                    Text(L.sortApp.t).tag(Sorting.app)
                    Text(L.sortHost.t).tag(Sorting.host)
                    Text(L.sortData.t).tag(Sorting.data)
                }
            } label: {
                Label(L.connectionsArrange.t, systemImage: "arrow.up.arrow.down")
            }
            .fixedSize()
            .accessibilityIdentifier("connections-arrange")

            Button {
                frozen = frozen == nil ? model.flows : nil
            } label: {
                Label(frozen == nil ? L.connectionsPause.t : L.connectionsResume.t,
                      systemImage: frozen == nil ? "pause.circle" : "play.circle.fill")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.fw(frozen == nil ? .secondary : .primary, compact: true))
            .help(L.connectionsPauseHelp.t)
            .accessibilityIdentifier("connections-pause")
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }

    /// Newest first unless another order is chosen; frozen while the list is paused.
    private var visibleFlows: [Flow] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        var result = (frozen ?? model.flows).filter { flow in
            if let verdict, flow.state != verdict { return false }
            if let key = model.focusedAppKey, flow.app.key != key { return false }
            if needle.isEmpty { return true }
            return flow.app.name.localizedCaseInsensitiveContains(needle) || flow.displayHost.localizedCaseInsensitiveContains(needle)
                || flow.address.contains(needle) || String(flow.port) == needle
        }
        switch sorting {
        case .newest: result.reverse()
        case .app: result.sort { ($0.app.name, $1.startedAt) < ($1.app.name, $0.startedAt) }
        case .host: result.sort { ($0.displayHost, $1.startedAt) < ($1.displayHost, $0.startedAt) }
        case .data: result.sort { $0.bytesIn + $0.bytesOut > $1.bytesIn + $1.bytesOut }
        }
        return result
    }

    @ViewBuilder
    private func list(_ flows: [Flow]) -> some View {
        @Bindable var model = model
        List(selection: $model.selectedFlowID) {
            if grouping == .none {
                ForEach(flows) { flow in
                    row(flow, showsApp: true)
                }
            } else {
                let groups = Dictionary(grouping: flows) { grouping == .app ? $0.app.key : $0.displayHost }
                let order = groups.keys.sorted { (groups[$0]?.count ?? 0, $1) > (groups[$1]?.count ?? 0, $0) }
                ForEach(order, id: \.self) { key in
                    if let members = groups[key], let first = members.first {
                        Section {
                            ForEach(members) { row($0, showsApp: grouping == .host) }
                        } header: {
                            HStack(spacing: Theme.Space.s) {
                                if grouping == .app { AppIconView(app: first.app, size: 18) }
                                Text(grouping == .app ? first.app.name : first.displayHost).font(.fwHeadline)
                                Text(Format.count(members.count)).foregroundStyle(Theme.textSecondary).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
        .scrollContentBackground(.hidden)
        .animation(frozen == nil ? .fw(reduceMotion) : nil, value: flows.first?.id)
        .accessibilityIdentifier("connections-list")
    }

    private func row(_ flow: Flow, showsApp: Bool) -> some View {
        FlowRow(flow: flow, now: model.now, showsApp: showsApp)
            .padding(.vertical, 3)
            .tag(flow.id)
            .contextMenu {
                Button(L.flowCreateRule.t, systemImage: "plus.circle") { model.draftRule(from: flow) }
                Button(L.flowCopyHost.t, systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(flow.displayHost, forType: .string)
                }
                Button(L.flowShowApp.t, systemImage: "line.3.horizontal.decrease.circle") { model.focusedAppKey = flow.app.key }
            }
    }
}

/// Everything about one connection, and the way to turn it into a rule.
struct FlowInspector: View {
    @Environment(AppModel.self) private var model
    let flow: Flow?

    var body: some View {
        if let flow {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    HStack(spacing: Theme.Space.m) {
                        AppIconView(app: flow.app, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(flow.app.name).font(.fwTitle).foregroundStyle(Theme.text)
                            VerdictBadge(state: flow.state)
                        }
                    }
                    group(L.inspectorDestination.t) {
                        field(L.inspectorHost.t, flow.host ?? "–")
                        field(L.inspectorAddress.t, flow.address)
                        field(L.inspectorPort.t, "\(flow.port)")
                        field(L.inspectorProtocol.t, flow.proto.label)
                        field(L.inspectorDirection.t, flow.direction.label)
                    }
                    group(L.inspectorActivity.t) {
                        field(L.inspectorStarted.t, Format.dateTime(flow.startedAt))
                        field(L.inspectorDuration.t, Format.duration(flow.duration(now: model.now)))
                        field(L.inspectorReceived.t, Format.bytes(flow.bytesIn))
                        field(L.inspectorSent.t, Format.bytes(flow.bytesOut))
                        field(L.inspectorStatus.t, flow.isOpen ? L.inspectorOpen.t : L.inspectorClosed.t)
                    }
                    group(L.inspectorDecision.t) {
                        field(L.inspectorReason.t, flow.reason.label)
                        if let rule = model.rule(flow.ruleID) {
                            Text(RuleText.sentence(rule)).font(.callout).foregroundStyle(Theme.text)
                            Button(L.inspectorOpenRule.t) {
                                model.section = .rules
                                model.editRule(rule)
                            }
                            .buttonStyle(.fw(.secondary, compact: true))
                        }
                        if let list = model.blocklist(flow.blocklistID) {
                            field(L.navBlocklists.t, list.name)
                        }
                    }
                    group(L.inspectorSignature.t) {
                        field(L.inspectorIdentifier.t, flow.app.signingID)
                        field(L.inspectorTeam.t, flow.app.teamID ?? "–")
                        if let path = flow.app.path { field(L.inspectorPath.t, path) }
                        if !flow.app.isSigned {
                            Label(L.unsignedWarning.t, systemImage: "exclamationmark.triangle.fill")
                                .font(.callout)
                                .foregroundStyle(Theme.pending)
                        }
                    }
                    Button {
                        model.draftRule(from: flow)
                    } label: {
                        Label(L.flowCreateRule.t, systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.fwPrimary)
                    .accessibilityIdentifier("inspector-create-rule")
                }
                .padding(Theme.Space.l)
            }
        } else {
            EmptyStateView(symbol: "cursorarrow.click.2", title: L.inspectorEmptyTitle.t, message: L.inspectorEmptyText.t)
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            VStack(alignment: .leading, spacing: Theme.Space.s) { content() }
                .padding(Theme.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fwCard(radius: Theme.Radius.medium)
        }
    }

    private func field(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.callout).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: Theme.Space.m)
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
