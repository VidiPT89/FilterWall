import SwiftUI

// MARK: Buttons

/// The shared press and hover behaviour of every custom button.
struct FWButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive, positive, quiet }

    var kind: Kind = .secondary
    var isCompact = false

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, kind: kind, isCompact: isCompact)
    }

    private struct StyledLabel: View {
        let configuration: Configuration
        let kind: Kind
        let isCompact: Bool
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.small + 2, style: .continuous)
            configuration.label
                .font(.system(isCompact ? .callout : .body, design: .rounded, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, isCompact ? 10 : 16)
                .padding(.vertical, isCompact ? 5 : 8)
                .foregroundStyle(foreground)
                .background { shape.fill(fill) }
                .overlay { shape.strokeBorder(Theme.stroke, lineWidth: kind == .secondary ? 1 : 0) }
                .brightness(isHovering ? 0.06 : 0)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .animation(.fwSnappy, value: configuration.isPressed)
                .animation(.fwSnappy, value: isHovering)
                .onHover { isHovering = $0 }
                .contentShape(shape)
        }

        private var foreground: Color {
            switch kind {
            case .primary, .destructive, .positive: .white
            case .secondary, .quiet: Theme.text
            }
        }

        private var fill: AnyShapeStyle {
            switch kind {
            case .primary: AnyShapeStyle(Theme.brandGradient)
            case .destructive: AnyShapeStyle(Theme.blocked)
            case .positive: AnyShapeStyle(Theme.allowed)
            case .secondary: AnyShapeStyle(Theme.surfaceRaised)
            case .quiet: AnyShapeStyle(Theme.text.opacity(isHovering ? 0.08 : 0))
            }
        }
    }
}

extension ButtonStyle where Self == FWButtonStyle {
    static var fwPrimary: FWButtonStyle { FWButtonStyle(kind: .primary) }
    static var fwSecondary: FWButtonStyle { FWButtonStyle(kind: .secondary) }
    static var fwDestructive: FWButtonStyle { FWButtonStyle(kind: .destructive) }
    static var fwQuiet: FWButtonStyle { FWButtonStyle(kind: .quiet) }
    static func fw(_ kind: FWButtonStyle.Kind, compact: Bool) -> FWButtonStyle { FWButtonStyle(kind: kind, isCompact: compact) }
}

// MARK: Badges

/// A verdict as icon, text and colour together, so colour is never the only cue.
struct VerdictBadge: View {
    let state: FlowState
    var isCompact = false

    var body: some View {
        let color = Theme.color(for: state)
        HStack(spacing: 4) {
            Image(systemName: Theme.symbol(for: state))
                .symbolEffect(.pulse, isActive: state == .pending)
            if !isCompact { Text(state.label) }
        }
        .font(.system(.caption, design: .rounded, weight: .semibold))
        .foregroundStyle(color)
        .padding(.horizontal, isCompact ? 0 : 8)
        .padding(.vertical, isCompact ? 0 : 3)
        .background { if !isCompact { Capsule().fill(color.opacity(0.14)) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.label)
    }
}

struct DemoBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "theatermasks.fill")
            Text(L.demoBadge.t)
        }
        .font(.system(.caption, design: .rounded, weight: .bold))
        .foregroundStyle(Theme.pending)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.pending.opacity(0.16)))
        .overlay(Capsule().strokeBorder(Theme.pending.opacity(0.5), lineWidth: 1))
        .help(L.demoExplanation.t)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("demo-badge")
        .accessibilityLabel(L.demoBadge.t + ". " + L.demoExplanation.t)
    }
}

struct Chip: View {
    let text: String
    var symbol: String?
    var color: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.system(.caption, design: .rounded, weight: .medium))
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

// MARK: Tiles and headers

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.fwHeadline).foregroundStyle(Theme.text)
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    let color: Color
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(color.opacity(0.14)))
                Spacer()
            }
            Text(value)
                .font(.fwNumber)
                .foregroundStyle(Theme.text)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title).font(.callout).foregroundStyle(Theme.textSecondary).lineLimit(1)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary.opacity(0.8)).lineLimit(1)
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fwCard()
        .fwHoverLift()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A drawn empty state: never a blank screen.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            ZStack {
                Circle().fill(Theme.brand.opacity(0.10)).frame(width: 96, height: 96)
                Circle().strokeBorder(Theme.brand.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    .frame(width: 124, height: 124)
                    .rotationEffect(.degrees(appeared && !reduceMotion ? 360 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 40).repeatForever(autoreverses: false), value: appeared)
                Image(systemName: symbol)
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(Theme.brandGradient)
            }
            .padding(.bottom, Theme.Space.s)
            Text(title).font(.fwTitle).foregroundStyle(Theme.text)
            Text(message)
                .font(.body)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.fwPrimary).padding(.top, Theme.Space.s)
            }
        }
        .padding(Theme.Space.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 8)
        .onAppear { withAnimation(.fw(reduceMotion)) { appeared = true } }
    }
}

// MARK: Small drawings

/// A live line of recent traffic.
struct Sparkline: View {
    let values: [Double]
    var color: Color = Theme.brand

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let peak = max(values.max() ?? 1, 1)
            let step = size.width / CGFloat(values.count - 1)
            var line = Path()
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: CGFloat(index) * step, y: size.height - 2 - CGFloat(value / peak) * (size.height - 4))
                if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.35), color.opacity(0)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// A ring that empties as time runs out.
struct CountdownRing: View {
    let deadline: Date
    let total: TimeInterval
    var color: Color = Theme.pending

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let remaining = max(0, deadline.timeIntervalSince(timeline.date))
            ZStack {
                Circle().stroke(color.opacity(0.2), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: total > 0 ? remaining / total : 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(remaining.rounded(.up)))")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.text)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.alertCountdown.f(Int(remaining.rounded(.up))))
        }
        .frame(width: 30, height: 30)
    }
}

/// A label and a control on one row, used across settings and editors.
struct FormRow<Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Theme.text)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Theme.Space.m)
            content
        }
    }
}
