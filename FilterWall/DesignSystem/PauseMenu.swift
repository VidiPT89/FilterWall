import SwiftUI

/// Pause for a while, or resume. A timed pause ends by itself and shows the time left.
struct PauseMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isLarge = false
    var showsTitle = true

    var body: some View {
        let isPaused = model.protection == .paused
        Group {
            if isPaused {
                Button {
                    withAnimation(.fw(reduceMotion)) { model.setPaused(false) }
                } label: {
                    Label(title, systemImage: "play.fill")
                        .contentTransition(.numericText())
                }
                .buttonStyle(.fw(.primary, compact: !isLarge))
            } else {
                Menu {
                    Button(L.pause5.t) { pause(.minutes5) }
                    Button(L.pause15.t) { pause(.minutes15) }
                    Button(L.pause60.t) { pause(.hour) }
                    Divider()
                    Button(L.pauseUntilResumed.t) { pause(.untilResumed) }
                } label: {
                    Label(L.pauseProtection.t, systemImage: "pause.fill")
                        .labelStyle(showsTitle ? AnyLabelStyle(.titleAndIcon) : AnyLabelStyle(.iconOnly))
                }
                .menuStyle(.button)
                .buttonStyle(.fw(.secondary, compact: !isLarge))
                .fixedSize()
            }
        }
        .disabled(model.saved.isBlockAll)
        .help(L.pauseHelp.t)
        .accessibilityIdentifier("pause-menu")
        .accessibilityValue(isPaused ? L.statusPaused.t : L.off.t)
    }

    private var title: String {
        guard let remaining = model.pauseRemaining else { return L.resumeProtection.t }
        return showsTitle ? L.resumeIn.f(Format.clock(remaining)) : Format.clock(remaining)
    }

    private func pause(_ length: PauseLength) {
        withAnimation(.fw(reduceMotion)) { model.pause(for: length) }
    }
}

/// Lets a label style be chosen at run time.
struct AnyLabelStyle: LabelStyle {
    private let build: (Configuration) -> AnyView

    init(_ style: some LabelStyle) {
        build = { AnyView(Label($0).labelStyle(style)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        build(configuration)
    }
}

/// The PT / EN switch kept in sight at the bottom of the sidebar.
struct LanguageSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Language.allCases, id: \.self) { language in
                let isOn = model.preferences.language == language
                Button {
                    model.setLanguage(language)
                } label: {
                    Text(verbatim: language == .pt ? "PT" : "EN")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(isOn ? Color.white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background {
                            if isOn { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.brandGradient) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.displayName)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("language-" + language.rawValue)
            }
        }
        .padding(3)
        .fwCard(radius: Theme.Radius.small)
        .help(L.settingsLanguage.t)
    }
}
