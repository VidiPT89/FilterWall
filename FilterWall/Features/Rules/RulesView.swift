import SwiftUI
import UniformTypeIdentifiers

struct RulesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var isSearching = false
    @State private var selection = Set<UUID>()
    @State private var isDropTarget = false
    @State private var showsPriority = false

    var body: some View {
        let rules = visibleRules
        let conflicts = model.ruleConflicts
        VStack(spacing: 0) {
            header
            Divider()
            if model.rules.isEmpty {
                EmptyStateView(symbol: "checklist", title: L.rulesEmptyTitle.t, message: L.rulesEmptyText.t,
                               actionTitle: L.rulesNew.t) { model.newRuleDraft() }
            } else if rules.isEmpty {
                EmptyStateView(symbol: "magnifyingglass", title: L.noResultsTitle.t, message: L.noResultsText.t)
            } else {
                List(selection: $selection) {
                    ForEach(rules) { rule in
                        RuleRow(rule: rule, conflict: conflicts[rule.id])
                            .tag(rule.id)
                            .contextMenu { menu(for: rule) }
                    }
                    .onMove { source, destination in
                        // Reordering only makes sense on the unfiltered list.
                        if search.isEmpty { model.moveRules(from: source, to: destination) }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .scrollContentBackground(.hidden)
                .animation(.fw(reduceMotion), value: rules.map(\.id))
                .onDeleteCommand { deleteSelection() }
                .accessibilityIdentifier("rules-list")
            }
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .strokeBorder(Theme.brand, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                    .background(Theme.brand.opacity(0.08))
                    .overlay {
                        Label(L.rulesDropHint.t, systemImage: "plus.app.fill")
                            .font(.fwTitle)
                            .foregroundStyle(Theme.brand)
                    }
                    .padding(Theme.Space.l)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    if let app = model.identity(forAppAt: url) {
                        model.newRuleDraft(app: app)
                    } else {
                        model.notice = AppModel.Notice(text: L.rulesDropNotApp.t, isError: true)
                    }
                }
            }
            return true
        }
        .searchable(text: $search, isPresented: $isSearching, prompt: L.rulesSearch.t)
        .onChange(of: model.searchRequest) { isSearching = true }
    }

    /// The two helper buttons keep their titles while there is room, and shrink to icons when there is not.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            headerRow(isCompact: false)
            headerRow(isCompact: true)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }

    private func headerRow(isCompact: Bool) -> some View {
        let labelStyle = isCompact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon)
        return HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L.rulesHeader.f(model.activeProfile.displayName)).font(.fwHeadline).foregroundStyle(Theme.text)
                Text(L.rulesDefaultLine.f(model.activeProfile.defaultAction.label.lowercased()))
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
            }
            .lineLimit(1)
            .fixedSize()
            Button {
                showsPriority.toggle()
            } label: {
                Label(L.rulesPriorityTitle.t, systemImage: "info.circle").labelStyle(labelStyle)
            }
            .buttonStyle(.fw(.quiet, compact: true))
            .help(L.rulesPriorityTitle.t)
            .popover(isPresented: $showsPriority, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text(L.rulesPriorityTitle.t).font(.fwHeadline)
                    Text(L.rulesPriorityText.t).fixedSize(horizontal: false, vertical: true)
                }
                .padding(Theme.Space.l)
                .frame(width: 360)
            }
            Button {
                model.isTestingRules = true
            } label: {
                Label(L.rulesTest.t, systemImage: "testtube.2").labelStyle(labelStyle)
            }
            .buttonStyle(.fw(.quiet, compact: true))
            .help(L.rulesTest.t)
            .accessibilityIdentifier("rules-test")
            Spacer(minLength: 0)
            DefaultActionPicker()
            if !selection.isEmpty {
                Button(role: .destructive) {
                    deleteSelection()
                } label: {
                    Label(L.delete.t, systemImage: "trash")
                }
                .buttonStyle(.fw(.secondary, compact: true))
                .accessibilityIdentifier("rules-delete")
            }
            Button {
                model.newRuleDraft()
            } label: {
                Label(L.rulesNew.t, systemImage: "plus")
            }
            .buttonStyle(.fw(.primary, compact: true))
            .accessibilityIdentifier("rules-new")
        }
    }

    private var visibleRules: [Rule] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return model.rules }
        return model.rules.filter { rule in
            (rule.app?.name ?? "").localizedCaseInsensitiveContains(needle) || rule.target.value.localizedCaseInsensitiveContains(needle)
                || rule.notes.localizedCaseInsensitiveContains(needle) || RuleText.sentence(rule).localizedCaseInsensitiveContains(needle)
        }
    }

    private func deleteSelection() {
        model.deleteRules(selection)
        selection.removeAll()
    }

    @ViewBuilder
    private func menu(for rule: Rule) -> some View {
        Button(L.edit.t, systemImage: "pencil") { model.editRule(rule) }
        Button(L.duplicate.t, systemImage: "plus.square.on.square") { model.duplicateRule(rule.id) }
        Button(rule.isEnabled ? L.ruleDisable.t : L.ruleEnable.t, systemImage: rule.isEnabled ? "pause.circle" : "play.circle") {
            model.setRule(rule.id, enabled: !rule.isEnabled)
        }
        Divider()
        Button(L.delete.t, systemImage: "trash", role: .destructive) { model.deleteRules([rule.id]) }
    }
}

private struct RuleRow: View {
    @Environment(AppModel.self) private var model
    let rule: Rule
    var conflict: RuleEngine.Conflict?

    private var usageText: String {
        guard let usage = model.usage(of: rule.id), usage.count > 0, let last = usage.lastUsed else { return L.ruleUsedNever.t }
        return L.ruleUsed.f(usage.count, Format.duration(max(0, model.now.timeIntervalSince(last))))
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Toggle(L.ruleEnabled.t, isOn: Binding(get: { rule.isEnabled }, set: { model.setRule(rule.id, enabled: $0) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .accessibilityLabel(L.ruleEnabled.t)
            if let app = rule.app {
                AppIconView(app: app, size: 28)
            } else {
                Image(systemName: "square.grid.2x2.fill")
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(RuleText.sentence(rule)).font(.callout.weight(.medium)).foregroundStyle(Theme.text).lineLimit(2)
                HStack(spacing: 6) {
                    Chip(text: rule.action.label, symbol: Theme.symbol(for: rule.action), color: Theme.color(for: rule.action))
                    if rule.lifetime != .forever { Chip(text: RuleText.lifetime(rule.lifetime), symbol: "timer", color: Theme.pending) }
                    if !rule.notes.isEmpty {
                        Text(rule.notes).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                    Text(usageText).font(.caption).foregroundStyle(Theme.textSecondary.opacity(0.75)).lineLimit(1)
                }
                if let conflict {
                    Label(conflict.isDuplicate ? L.ruleConflictDuplicate.t : L.ruleConflictOverridden.t,
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.pending)
                        .accessibilityIdentifier("rule-conflict")
                }
            }
            Spacer()
            Button {
                model.editRule(rule)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.fw(.quiet, compact: true))
            .help(L.edit.t)
            .accessibilityLabel(L.edit.t)
            .accessibilityIdentifier("rule-edit")
        }
        .padding(.vertical, 4)
        .opacity(rule.isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
    }
}

/// Creates or edits one rule, with a plain-language preview of what it will do.
struct RuleEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let draft: RuleDraft

    @State private var app: AppIdentity?
    @State private var action = RuleAction.block
    @State private var targetKind = RuleTarget.Kind.any
    @State private var targetValue = ""
    @State private var portText = ""
    @State private var proto: TransportProtocol?
    @State private var direction: FlowDirection?
    @State private var lifetime = RuleLifetime.Kind.forever
    @State private var expiry = Date().addingTimeInterval(3600)
    @State private var isEnabled = true
    @State private var notes = ""
    @State private var didLoad = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(draft.isNew ? L.editorNewTitle.t : L.editorEditTitle.t).font(.fwTitle)
                Spacer()
            }
            .padding(Theme.Space.l)
            Divider()
            Form {
                Section {
                    Picker(L.editorApp.t, selection: $app) {
                        Text(L.editorAnyApp.t).tag(AppIdentity?.none)
                        ForEach(appChoices) { Text($0.name).tag(AppIdentity?.some($0)) }
                    }
                    .accessibilityIdentifier("editor-app")
                    LabeledContent("") {
                        Button(L.editorChooseApp.t) { chooseApp() }
                    }
                    Picker(L.editorAction.t, selection: $action) {
                        ForEach(RuleAction.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("editor-action")
                }
                Section(L.editorDestination.t) {
                    Picker(L.editorTarget.t, selection: $targetKind) {
                        Text(L.targetAny.t).tag(RuleTarget.Kind.any)
                        Text(L.targetHost.t).tag(RuleTarget.Kind.host)
                        Text(L.targetDomain.t).tag(RuleTarget.Kind.domain)
                        Text(L.targetAddresses.t).tag(RuleTarget.Kind.addresses)
                    }
                    .accessibilityIdentifier("editor-target-kind")
                    if targetKind != .any {
                        TextField(targetPrompt, text: $targetValue, prompt: Text(verbatim: targetExample))
                            .font(.fwMono)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("editor-target-value")
                        if !targetValue.isEmpty, !isTargetValid {
                            Label(L.editorTargetInvalid.t, systemImage: "exclamationmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.blocked)
                        }
                    }
                    TextField(L.editorPort.t, text: $portText, prompt: Text(L.editorPortPrompt.t))
                        .font(.fwMono)
                        .accessibilityIdentifier("editor-port")
                    if !portText.isEmpty, PortRange(portText) == nil {
                        Label(L.editorPortInvalid.t, systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.blocked)
                    }
                    Picker(L.editorProtocol.t, selection: $proto) {
                        Text(L.editorAny.t).tag(TransportProtocol?.none)
                        Text(verbatim: "TCP").tag(TransportProtocol?.some(.tcp))
                        Text(verbatim: "UDP").tag(TransportProtocol?.some(.udp))
                    }
                    Picker(L.editorDirection.t, selection: $direction) {
                        Text(L.editorAny.t).tag(FlowDirection?.none)
                        Text(L.directionOutbound.t).tag(FlowDirection?.some(.outbound))
                        Text(L.directionInbound.t).tag(FlowDirection?.some(.inbound))
                    }
                }
                Section(L.editorDuration.t) {
                    Picker(L.editorDuration.t, selection: $lifetime) {
                        Text(L.lifetimeForever.t).tag(RuleLifetime.Kind.forever)
                        Text(L.lifetimeOnce.t).tag(RuleLifetime.Kind.once)
                        Text(L.lifetimeUntilQuit.t).tag(RuleLifetime.Kind.untilQuit)
                        Text(L.lifetimePeriod.t).tag(RuleLifetime.Kind.until)
                    }
                    .labelsHidden()
                    if lifetime == .until {
                        DatePicker(L.editorExpires.t, selection: $expiry, in: Date()...)
                        HStack {
                            ForEach([(L.period1h, 3600.0), (L.period1d, 86400.0), (L.period1w, 604_800.0)], id: \.1) { label, seconds in
                                Button(label.t) { expiry = Date().addingTimeInterval(seconds) }
                            }
                        }
                    }
                    Toggle(L.ruleEnabled.t, isOn: $isEnabled)
                    TextField(L.editorNotes.t, text: $notes, axis: .vertical)
                        .lineLimit(1...3)
                        .accessibilityIdentifier("editor-notes")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Divider()
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Label {
                    Text(RuleText.sentence(built)).font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: Theme.symbol(for: action)).foregroundStyle(Theme.color(for: action))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Space.m)
                .fwCard(radius: Theme.Radius.medium, tint: Theme.color(for: action))
                .accessibilityIdentifier("editor-preview")
                if app == nil, targetKind == .any, portText.isEmpty, proto == nil, direction == nil {
                    Label(action == .block ? L.editorBroadBlock.t : L.editorBroadAllow.t, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.pending)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("editor-broad-warning")
                }
                HStack {
                    if !draft.isNew {
                        // Deleting can be undone from the notice that follows, so it needs no confirmation.
                        Button(L.delete.t, systemImage: "trash") {
                            model.deleteRules([draft.rule.id])
                            dismiss()
                        }
                        .buttonStyle(.fw(.destructive, compact: false))
                        .accessibilityIdentifier("editor-delete")
                    }
                    Spacer()
                    Button(L.cancel.t) { dismiss() }
                        .buttonStyle(.fwSecondary)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("editor-cancel")
                    Button(L.save.t) {
                        model.save(built)
                        dismiss()
                    }
                    .buttonStyle(.fwPrimary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isValid)
                    .accessibilityIdentifier("editor-save")
                }
            }
            .padding(Theme.Space.l)
        }
        .frame(width: 540, height: 640)
        .background(Theme.background)
        .tint(Theme.brand)
        .onAppear(perform: load)
    }

    private var appChoices: [AppIdentity] {
        var apps = model.knownApps
        if let app, !apps.contains(app) { apps.insert(app, at: 0) }
        return apps
    }

    private var targetPrompt: String {
        switch targetKind {
        case .any: ""
        case .host: L.targetHost.t
        case .domain: L.targetDomain.t
        case .addresses: L.targetAddresses.t
        }
    }

    private var targetExample: String {
        switch targetKind {
        case .any: ""
        case .host: "api.example.com"
        case .domain: "example.com"
        case .addresses: "192.168.1.0/24"
        }
    }

    private var isTargetValid: Bool {
        switch targetKind {
        case .any: true
        case .host: HostName.isValid(targetValue)
        case .domain: HostName.isValid(RuleTarget.make(.domain, targetValue).value)
        case .addresses: IPRange(targetValue) != nil
        }
    }

    private var isValid: Bool {
        isTargetValid && (portText.isEmpty || PortRange(portText) != nil)
    }

    private var built: Rule {
        var rule = draft.rule
        rule.app = app
        rule.action = action
        rule.target = RuleTarget.make(targetKind, targetValue)
        rule.ports = PortRange(portText)
        rule.proto = proto
        rule.direction = direction
        rule.lifetime = switch lifetime {
        case .forever: .forever
        case .once: .once
        case .untilQuit: .untilQuit
        case .until: .until(expiry)
        }
        rule.isEnabled = isEnabled
        rule.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return rule
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        let rule = draft.rule
        app = rule.app
        action = rule.action
        targetKind = rule.target.kind
        targetValue = rule.target.value
        portText = rule.ports?.text ?? ""
        proto = rule.proto
        direction = rule.direction
        lifetime = rule.lifetime.kind
        if case .until(let date) = rule.lifetime { expiry = date }
        isEnabled = rule.isEnabled
        notes = rule.notes
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let identity = model.identity(forAppAt: url) else { return }
        app = identity
    }
}
