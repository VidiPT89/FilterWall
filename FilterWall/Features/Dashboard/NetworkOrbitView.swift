import SwiftUI

/// The Mac in the centre, active apps in orbit and traffic running along the links in the colour of its verdict.
/// A blocked connection hits the barrier ring and fades out.
struct NetworkOrbitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var hoveredKey: String?

    private struct Node: Identifiable {
        let app: AppIdentity
        var flows: [Flow]
        var id: String { app.key }
    }

    private static let maxNodes = 10
    private static let window: TimeInterval = 45

    var body: some View {
        let nodes = activeNodes()
        GeometryReader { geometry in
            let size = geometry.size
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let orbit = min(size.width * 0.42, size.height * 0.40)
            let positions = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { index, node in
                (node.id, Self.position(index: index, count: nodes.count, center: center, radius: orbit, size: size))
            })

            ZStack {
                TimelineView(.animation(minimumInterval: 1 / 60, paused: isPaused)) { timeline in
                    Canvas { context, _ in
                        draw(&context, nodes: nodes, positions: positions, center: center, orbit: orbit, time: timeline.date)
                    }
                }
                centre.position(center)
                ForEach(nodes) { node in
                    if let point = positions[node.id] {
                        nodeView(node).position(point)
                    }
                }
                if nodes.isEmpty {
                    Text(L.orbitEmpty.t)
                        .font(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .position(x: center.x, y: center.y + 70)
                }
            }
            .animation(.fw(reduceMotion), value: nodes.map(\.id))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L.orbitTitle.t)
    }

    private var isPaused: Bool {
        reduceMotion || scenePhase != .active || controlActiveState == .inactive
    }

    private var centre: some View {
        ZStack {
            Circle().fill(Theme.surfaceRaised).frame(width: 62, height: 62)
            Circle().strokeBorder(ringColor.opacity(0.8), lineWidth: 2).frame(width: 62, height: 62)
            Image(systemName: model.saved.isBlockAll ? "lock.laptopcomputer" : "laptopcomputer")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Theme.text)
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(L.orbitThisMac.t)
    }

    private var ringColor: Color {
        switch model.protection {
        case .protected: Theme.brand
        case .monitoring: Theme.signal
        case .paused: Theme.pending
        case .blockAll: Theme.blocked
        }
    }

    private func nodeView(_ node: Node) -> some View {
        let isHovered = hoveredKey == node.id
        let isDimmed = hoveredKey != nil && !isHovered
        let blocked = node.flows.filter { $0.state == .blocked }.count
        return Button {
            model.focusedAppKey = node.id
            model.section = .connections
        } label: {
            VStack(spacing: 3) {
                AppIconView(app: node.app, size: isHovered ? 40 : 34)
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                Text(node.app.name)
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Theme.surface.opacity(0.9)))
                    .frame(maxWidth: 110)
            }
            .opacity(isDimmed ? 0.35 : 1)
            .animation(.fwSnappy, value: hoveredKey)
        }
        .buttonStyle(.plain)
        .onHover { hoveredKey = $0 ? node.id : (hoveredKey == node.id ? nil : hoveredKey) }
        .help(L.orbitNodeHelp.f(node.app.name, node.flows.count, blocked))
        .accessibilityLabel(node.app.name)
        .accessibilityValue(L.orbitNodeHelp.f(node.app.name, node.flows.count, blocked))
        .accessibilityHint(L.orbitNodeHint.t)
        .transition(.scale(scale: 0.5).combined(with: .opacity))
    }

    // MARK: Data

    /// Apps with recent traffic, busiest first, in a stable order.
    private func activeNodes() -> [Node] {
        let cutoff = model.now.addingTimeInterval(-Self.window)
        var byKey: [String: Node] = [:]
        for flow in model.flows.suffix(260) where flow.isOpen || flow.startedAt >= cutoff {
            byKey[flow.app.key, default: Node(app: flow.app, flows: [])].flows.append(flow)
        }
        let busiest = byKey.values.sorted { ($0.flows.count, $1.app.name) > ($1.flows.count, $0.app.name) }.prefix(Self.maxNodes)
        return busiest.sorted { $0.app.name < $1.app.name }
    }

    private static func position(index: Int, count: Int, center: CGPoint, radius: CGFloat, size: CGSize) -> CGPoint {
        let angle = -Double.pi / 2 + 2 * Double.pi * Double(index) / Double(max(count, 1))
        // An ellipse fills a wide card better than a circle.
        let stretch = min(1.9, max(1, size.width / max(size.height, 1) * 0.85))
        return CGPoint(x: center.x + cos(angle) * radius * stretch, y: center.y + sin(angle) * radius)
    }

    // MARK: Drawing

    private func draw(_ context: inout GraphicsContext, nodes: [Node], positions: [String: CGPoint], center: CGPoint,
                      orbit: CGFloat, time: Date) {
        let barrier = min(orbit * 0.42, 86)
        let seconds = time.timeIntervalSinceReferenceDate
        let pulse = reduceMotion ? 0.5 : (sin(seconds * 2) + 1) / 2
        let ring = Path(ellipseIn: CGRect(x: center.x - barrier, y: center.y - barrier, width: barrier * 2, height: barrier * 2))
        context.stroke(ring, with: .color(ringColor.opacity(0.22 + 0.14 * pulse)),
                       style: StrokeStyle(lineWidth: model.saved.isBlockAll ? 4 : 1.5, dash: model.saved.isBlockAll ? [] : [3, 5]))

        for node in nodes {
            guard let point = positions[node.id] else { continue }
            let isDimmed = hoveredKey != nil && hoveredKey != node.id
            let isHighlighted = hoveredKey == node.id
            var link = Path()
            link.move(to: point)
            link.addLine(to: center)
            context.stroke(link, with: .color(Theme.stroke.opacity(isHighlighted ? 4 : (isDimmed ? 0.5 : 1.6))),
                           lineWidth: isHighlighted ? 1.6 : 1)
            guard !reduceMotion else { continue }

            for flow in node.flows.suffix(12) {
                let age = time.timeIntervalSince(flow.startedAt)
                let color = Theme.color(for: flow.state)
                let alpha = isDimmed ? 0.25 : 1.0
                let inbound = flow.direction == .inbound
                // Each flow gets its own pace so packets do not move in lockstep.
                let lane = Double(abs(flow.id.hashValue % 1000)) / 1000

                if flow.state == .blocked {
                    guard age < 1.6 else { continue }
                    let reach = barrier / max(distance(point, center), 1)
                    let stop = inbound ? reach : 1 - reach
                    let travel = min(1, age / 0.7)
                    let progress = (inbound ? 1 : 0) + ((inbound ? stop - 1 : stop)) * travel
                    let position = Self.lerp(point, center, progress)
                    if travel < 1 {
                        dot(&context, at: position, radius: 3.2, color: color.opacity(alpha))
                    } else {
                        // The packet breaks against the barrier.
                        let burst = (age - 0.7) / 0.9
                        let radius = 4 + 16 * burst
                        let circle = Path(ellipseIn: CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2))
                        context.stroke(circle, with: .color(color.opacity((1 - burst) * alpha)), lineWidth: 2)
                    }
                } else if flow.isOpen {
                    let speed = flow.state == .pending ? 0 : 0.35 + lane * 0.4
                    var progress = flow.state == .pending ? 0.22 : (age * speed + lane).truncatingRemainder(dividingBy: 1)
                    if inbound { progress = 1 - progress }
                    let position = Self.lerp(point, center, progress)
                    dot(&context, at: position, radius: flow.state == .pending ? 3.6 : 2.6, color: color.opacity(alpha))
                    let tail = Self.lerp(point, center, progress + (inbound ? 0.05 : -0.05))
                    var trail = Path()
                    trail.move(to: tail)
                    trail.addLine(to: position)
                    context.stroke(trail, with: .color(color.opacity(0.35 * alpha)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
    }

    private func dot(_ context: inout GraphicsContext, at point: CGPoint, radius: CGFloat, color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
                     with: .color(color))
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
        let clamped = min(1, max(0, t))
        return CGPoint(x: a.x + (b.x - a.x) * clamped, y: a.y + (b.y - a.y) * clamped)
    }
}
