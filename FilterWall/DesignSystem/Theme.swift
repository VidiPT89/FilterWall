import SwiftUI

/// Colour, spacing and motion tokens. Views use these and never loose values.
enum Theme {
    static let brand = Color("Brand")
    static let amber = Color("Amber")
    static let signal = Color("Signal")
    static let background = Color("Background")
    static let surface = Color("Surface")
    static let surfaceRaised = Color("SurfaceRaised")
    static let stroke = Color("Stroke")
    static let text = Color("TextPrimary")
    static let textSecondary = Color("TextSecondary")
    static let allowed = Color("Allowed")
    static let blocked = Color("Blocked")
    static let pending = Color("Pending")
    static let inactive = Color("Inactive")

    static let brandGradient = LinearGradient(colors: [amber, brand], startPoint: .topLeading, endPoint: .bottomTrailing)

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 36
    }

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 18
    }

    static func color(for state: FlowState) -> Color {
        switch state {
        case .allowed: allowed
        case .blocked: blocked
        case .pending: pending
        }
    }

    static func symbol(for state: FlowState) -> String {
        switch state {
        case .allowed: "checkmark.circle.fill"
        case .blocked: "xmark.octagon.fill"
        case .pending: "hourglass.circle.fill"
        }
    }

    static func color(for action: RuleAction) -> Color {
        action == .allow ? allowed : blocked
    }

    static func symbol(for action: RuleAction) -> String {
        action == .allow ? "checkmark.circle.fill" : "xmark.octagon.fill"
    }
}

extension Animation {
    static let fwSpring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    static let fwSnappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
    static let fwFade = Animation.easeInOut(duration: 0.25)

    /// The spring, or a plain fade when the user asked for less motion.
    static func fw(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .fwFade : .fwSpring
    }
}

extension AnyTransition {
    static func fwRise(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 10)).combined(with: .scale(scale: 0.98)),
            removal: .opacity)
    }
}

extension Font {
    static let fwTitle = Font.system(.title2, design: .rounded, weight: .bold)
    static let fwHeadline = Font.system(.headline, design: .rounded, weight: .semibold)
    static let fwNumber = Font.system(size: 30, weight: .bold, design: .rounded).monospacedDigit()
    static let fwMono = Font.system(.callout, design: .monospaced)
}

/// A raised surface with a hairline border. Respects Increase Contrast and Reduce Transparency.
struct CardBackground: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = Theme.Radius.large
    var isTranslucent = false
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if isTranslucent && !reduceTransparency {
                    shape.fill(.ultraThinMaterial)
                } else {
                    shape.fill(Theme.surface)
                }
            }
            .background {
                if let tint { shape.fill(tint.opacity(isTranslucent ? 0.05 : 0.10)) }
            }
            .overlay {
                shape.strokeBorder((tint ?? Theme.stroke).opacity(tint == nil ? (contrast == .increased ? 3 : 1) : 0.45),
                                   lineWidth: contrast == .increased ? 1.5 : 1)
            }
            .clipShape(shape)
    }
}

extension View {
    func fwCard(radius: CGFloat = Theme.Radius.large, translucent: Bool = false, tint: Color? = nil) -> some View {
        modifier(CardBackground(radius: radius, isTranslucent: translucent, tint: tint))
    }

    /// Lifts slightly while the pointer is over the view.
    func fwHoverLift() -> some View {
        modifier(HoverLift())
    }
}

private struct HoverLift: ViewModifier {
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovering && !reduceMotion ? 1.012 : 1)
            .shadow(color: .black.opacity(isHovering ? 0.18 : 0), radius: 14, y: 6)
            .animation(.fwSnappy, value: isHovering)
            .onHover { isHovering = $0 }
    }
}
