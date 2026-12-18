import SwiftUI

/// The shield outline, in a unit square.
struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: point(0.5, 0.03))
        path.addCurve(to: point(0.93, 0.2), control1: point(0.64, 0.13), control2: point(0.8, 0.18))
        path.addCurve(to: point(0.5, 0.97), control1: point(0.95, 0.56), control2: point(0.8, 0.82))
        path.addCurve(to: point(0.07, 0.2), control1: point(0.2, 0.82), control2: point(0.05, 0.56))
        path.addCurve(to: point(0.5, 0.03), control1: point(0.2, 0.18), control2: point(0.36, 0.13))
        path.closeSubpath()
        return path
    }
}

/// The FilterWall mark: a shield whose filter bars let traffic through, hold it back or shut completely.
struct ShieldMark: View {
    enum Mode: Equatable {
        case protected, watching, paused, blockAll, inactive
    }

    var mode: Mode = .protected
    /// 0 draws nothing, 1 draws the whole mark. Animate it to build the logo.
    var progress: CGFloat = 1
    var isAnimated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                glow(side)
                ShieldShape()
                    .fill(LinearGradient(colors: [Theme.surfaceRaised, Theme.background], startPoint: .top, endPoint: .bottom))
                    .opacity(Double(min(1, progress * 1.6)))
                bars(side)
                    .mask(ShieldShape().padding(side * 0.1))
                ShieldShape()
                    .trim(from: 0, to: max(0, progress * 1.25 - 0.25))
                    .stroke(accent.opacity(0.9), style: StrokeStyle(lineWidth: side * 0.014, lineCap: .round))
                    .padding(side * 0.085)
                ShieldShape()
                    .trim(from: 0, to: progress)
                    .stroke(rimGradient, style: StrokeStyle(lineWidth: side * 0.045, lineCap: .round, lineJoin: .round))
                glyph(side)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.fw(reduceMotion), value: mode)
        .accessibilityHidden(true)
    }

    private var isMoving: Bool {
        isAnimated && !reduceMotion && scenePhase == .active && progress >= 1
    }

    private var accent: Color {
        switch mode {
        case .protected: Theme.brand
        case .watching: Theme.signal
        case .paused: Theme.pending
        case .blockAll: Theme.blocked
        case .inactive: Theme.inactive
        }
    }

    private var rimGradient: LinearGradient {
        let colors: [Color] = switch mode {
        case .protected: [Theme.signal, Theme.signal.opacity(0.55), Theme.amber]
        case .watching: [Theme.signal, Theme.signal.opacity(0.5)]
        case .paused: [Theme.pending, Theme.inactive]
        case .blockAll: [Theme.blocked, Theme.brand]
        case .inactive: [Theme.inactive, Theme.inactive.opacity(0.5)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func glow(_ side: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let phase = isMoving ? (sin(timeline.date.timeIntervalSinceReferenceDate * 1.6) + 1) / 2 : 0.5
            ShieldShape()
                .fill(accent)
                .blur(radius: side * (0.10 + 0.05 * phase))
                .opacity((mode == .inactive ? 0.08 : 0.22 + 0.16 * phase) * Double(progress))
                .scaleEffect(mode == .protected ? 1 + 0.025 * phase : 1)
        }
    }

    /// The filter: bars that open, tighten or shut, with traffic running through them.
    private func bars(_ side: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !isMoving)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let count = 6
                let top = size.height * 0.27, bottom = size.height * 0.74
                let gap = (bottom - top) / CGFloat(count - 1)
                let thickness: CGFloat = switch mode {
                case .blockAll: gap * 1.05
                case .paused, .inactive: gap * 0.12
                case .protected, .watching: gap * 0.34
                }
                for row in 0..<count {
                    let y = top + CGFloat(row) * gap
                    let shown = min(1, max(0, progress * 2 - 0.6 - CGFloat(row) * 0.06))
                    let bar = CGRect(x: size.width * 0.14, y: y - thickness / 2, width: size.width * 0.72 * shown, height: thickness)
                    context.fill(Path(roundedRect: bar, cornerRadius: thickness / 2),
                                 with: .color(accent.opacity(mode == .blockAll ? 0.55 : 0.28)))
                    guard mode != .blockAll, mode != .inactive, progress >= 1 else { continue }
                    // One packet per lane; every third lane is stopped at the filter.
                    let speed = 0.32 + Double(row % 3) * 0.09
                    let travel = isMoving ? (time * speed + Double(row) * 0.37).truncatingRemainder(dividingBy: 1) : 0.45
                    let isStopped = row % 3 == 1 && mode == .protected
                    let reach = isStopped ? min(travel, 0.5) : travel
                    let fade = isStopped && travel > 0.5 ? max(0, 1 - (travel - 0.5) * 4) : 1
                    let x = size.width * (0.12 + 0.76 * reach)
                    let radius = size.width * 0.022
                    // While watching, the lane that would be stopped is only marked and runs on.
                    let isMarked = row % 3 == 1 && mode == .watching
                    let color = isStopped ? Theme.blocked : (mode == .paused || isMarked ? Theme.pending : Theme.allowed)
                    context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(color.opacity(fade)))
                    let tail = CGRect(x: x - radius * 5, y: y - radius * 0.45, width: radius * 4.4, height: radius * 0.9)
                    context.fill(Path(roundedRect: tail, cornerRadius: radius * 0.45), with: .color(color.opacity(0.35 * fade)))
                }
            }
        }
    }

    @ViewBuilder
    private func glyph(_ side: CGFloat) -> some View {
        let name: String? = switch mode {
        case .blockAll: "lock.fill"
        case .paused: "pause.fill"
        case .inactive: "power"
        case .watching: "eye.fill"
        case .protected: nil
        }
        if let name, progress >= 1 {
            Image(systemName: name)
                .font(.system(size: side * 0.24, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: accent, radius: side * 0.05)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        }
    }
}
