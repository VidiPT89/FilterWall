import SwiftUI

/// Tries a made-up connection against the current rules and shows what would happen, and why.
/// Nothing is sent anywhere: this only asks the rule engine.
struct RuleTesterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var app: AppIdentity?
    @State private var destination = ""
    @State private var portText = "443"
    @State private var proto = TransportProtocol.tcp
    @State private var direction = FlowDirection.outbound

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L.testerTitle.t).font(.fwTitle)
                Text(L.testerSubtitle.t).font(.callout).foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            Divider()
            Form {
                Picker(L.editorApp.t, selection: $app) {
                    Text(L.testerPickApp.t).tag(AppIdentity?.none)
                    ForEach(model.knownApps) { Text($0.name).tag(AppIdentity?.some($0)) }
                }
                .accessibilityIdentifier("tester-app")
                TextField(L.testerDestination.t, text: $destination, prompt: Text(verbatim: "api.example.com"))
                    .font(.fwMono)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("tester-destination")
                TextField(L.editorPort.t, text: $portText, prompt: Text(verbatim: "443"))
                    .font(.fwMono)
                    .accessibilityIdentifier("tester-port")
                Picker(L.editorProtocol.t, selection: $proto) {
                    Text(verbatim: "TCP").tag(TransportProtocol.tcp)
                    Text(verbatim: "UDP").tag(TransportProtocol.udp)
                }
                .pickerStyle(.segmented)
                Picker(L.editorDirection.t, selection: $direction) {
                    Text(L.directionOutbound.t).tag(FlowDirection.outbound)
                    Text(L.directionInbound.t).tag(FlowDirection.inbound)
                }
                .pickerStyle(.segmented)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            Divider()
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                result
                HStack {
                    Spacer()
                    Button(L.testerDone.t) { dismiss() }
                        .buttonStyle(.fwPrimary)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("tester-done")
                }
            }
            .padding(Theme.Space.l)
        }
        .frame(width: 520, height: 480)
        .background(Theme.background)
        .tint(Theme.brand)
        .onAppear { if app == nil { app = model.knownApps.first } }
    }

    private var request: FlowRequest? {
        let text = destination.trimmingCharacters(in: .whitespaces).lowercased()
        guard let app, !text.isEmpty, let port = Int(portText), (1...65535).contains(port) else { return nil }
        if IPAddress(text) != nil {
            return FlowRequest(app: app, host: nil, address: text, port: port, proto: proto, direction: direction)
        }
        guard HostName.isValid(text) else { return nil }
        // A name alone: an address from the documentation range stands in for the one it would resolve to.
        return FlowRequest(app: app, host: text, address: "192.0.2.1", port: port, proto: proto, direction: direction)
    }

    @ViewBuilder
    private var result: some View {
        if let request {
            let decision = model.test(request)
            let color = decision.action.map(Theme.color(for:)) ?? Theme.pending
            VStack(alignment: .leading, spacing: 4) {
                Label(verdictText(decision), systemImage: decision.action.map(Theme.symbol(for:)) ?? "questionmark.circle.fill")
                    .font(.fwHeadline)
                    .foregroundStyle(color)
                Text(explanation(decision))
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.m)
            .fwCard(radius: Theme.Radius.medium, tint: color)
            .animation(.fw(reduceMotion), value: decision)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tester-result")
        } else {
            Label(L.testerIncomplete.t, systemImage: "info.circle")
                .font(.callout)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Space.m)
                .fwCard(radius: Theme.Radius.medium)
                .accessibilityIdentifier("tester-result")
        }
    }

    private func verdictText(_ decision: Decision) -> String {
        switch decision.action {
        case .allow: L.testerAllowed.t
        case .block: L.testerBlocked.t
        case nil: L.testerAsk.t
        }
    }

    private func explanation(_ decision: Decision) -> String {
        let note = decision.wouldBlock ? " " + L.testerMonitorNote.t : ""
        if let rule = model.rule(decision.ruleID) { return L.testerByRule.f(RuleText.sentence(rule)) + note }
        if let list = model.blocklist(decision.blocklistID) { return L.testerByList.f(list.name) + note }
        switch decision.reason {
        case .monitoring: return L.heroMonitoringText.t
        case .defaultAction where decision.wouldBlock:
            return L.testerDefault.f(model.activeProfile.displayName) + note
        case .blockAll: return L.reasonBlockAll.t
        case .paused: return L.heroPausedText.t
        case .system: return L.testerLocal.t
        case .defaultAction: return L.testerDefault.f(model.activeProfile.displayName)
        default: return L.testerNoRule.t
        }
    }
}
