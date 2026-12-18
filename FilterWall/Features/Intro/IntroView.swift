import SwiftUI

/// The short opening presentation. It builds the mark, credits the developer and leaves by itself.
struct IntroView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var showsName = false
    @State private var showsCredits = false
    @State private var keyMonitor: Any?

    private static let duration: TimeInterval = 2.9
    private static let buildTime: TimeInterval = 1.25

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            RadialGradient(colors: [Theme.signal.opacity(0.16), Theme.brand.opacity(0.08), .clear],
                           center: .center, startRadius: 10, endRadius: 520)
                .ignoresSafeArea()

            VStack(spacing: Theme.Space.l) {
                Spacer()
                TimelineView(.animation(paused: reduceMotion)) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(start)
                    let linear = reduceMotion ? 1 : min(1, max(0, elapsed / Self.buildTime))
                    // Ease out, so the outline slows as it closes.
                    ShieldMark(progress: 1 - pow(1 - linear, 3))
                        .frame(width: 190, height: 190)
                }
                VStack(spacing: Theme.Space.s) {
                    HStack(spacing: 0) {
                        Text(verbatim: "Filter").foregroundStyle(Theme.text)
                        Text(verbatim: "Wall").foregroundStyle(Theme.brandGradient)
                    }
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    Text(L.introTagline.t)
                        .font(.title3)
                        .foregroundStyle(Theme.textSecondary)
                }
                .opacity(showsName ? 1 : 0)
                .offset(y: showsName || reduceMotion ? 0 : 12)
                .accessibilityElement(children: .combine)
                Spacer()
                VStack(spacing: Theme.Space.s) {
                    Text(verbatim: Links.developer)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .accessibilityIdentifier("intro-developer")
                    Link(destination: Links.website) { Text(verbatim: "https://ividi.dev/") }
                        .accessibilityIdentifier("intro-website")
                    Link(destination: Links.github) { Text(verbatim: "https://github.com/VidiPT89/") }
                        .accessibilityIdentifier("intro-github")
                }
                .font(.callout)
                .tint(Theme.signal)
                .opacity(showsCredits ? 1 : 0)
                .padding(.bottom, Theme.Space.xxl)
            }
            .padding(Theme.Space.xl)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
        .accessibilityAction(named: Text(L.introSkip.t), dismiss)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("intro")
        .onAppear(perform: begin)
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            dismiss()
        }
    }

    private func begin() {
        start = Date()
        withAnimation(.fw(reduceMotion).delay(reduceMotion ? 0 : 0.75)) { showsName = true }
        withAnimation(.easeOut(duration: 0.5).delay(reduceMotion ? 0.1 : 1.15)) { showsCredits = true }
        // Any key skips the presentation.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window?.identifier?.rawValue.contains(WindowID.main) != false else { return event }
            MainActor.assumeIsolated { dismiss() }
            return nil
        }
    }

    private func dismiss() {
        guard model.isIntroVisible else { return }
        model.isIntroVisible = false
    }
}
