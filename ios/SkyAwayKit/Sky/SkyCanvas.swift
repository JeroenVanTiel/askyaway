// SwiftUI sky renderer for sky art v3. SkyScene (SkyAwayCore) builds the same scene as the web renderer
// (web/src/lib/sky-svg.ts, checked by SkySceneTests); this file only paints it and plays its motion.
// Time runs as in the web page: `time` seconds after the still frame (STILL in sky.v3.json), the frame
// widgets and Reduce Motion show. Group opacity is applied per shape (no offscreen layers); the only
// overlapping see-through group is the sun or moon in fog, where the difference is not visible.
import SwiftUI

/// One sky frame. `time` is seconds of motion after the still frame; nil draws the still frame.
public struct SkyCanvas: View {
    let tree: SkyPaintTree
    public var time: TimeInterval?

    public init(sky: SkyExpected, shape: SkyShape = .tall, ground: SkyGround = .default, scrim: SkyScrim = .none,
                time: TimeInterval? = nil) {
        tree = SkyPaintTree(sky: sky, shape: shape, ground: ground, scrim: scrim)
        self.time = time
    }

    /// `scrim: true` is the full card shade (text from top to bottom).
    public init(sky: SkyExpected, shape: SkyShape = .tall, ground: SkyGround = .default, scrim: Bool,
                time: TimeInterval? = nil) {
        self.init(sky: sky, shape: shape, ground: ground, scrim: scrim ? .card : .none, time: time)
    }

    init(tree: SkyPaintTree, time: TimeInterval?) {
        self.tree = tree
        self.time = time
    }

    public var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            tree.draw(in: &context, size: size, at: SkyArt.shared.design.stillS + (time ?? 0))
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Animated sky that respects the reduced-motion setting. It starts on the still frame. Give it an
/// accessibility label at the call site (the panel's "Name, City, HH:mm, N degrees, summary", NFR-005).
public struct AnimatedSky: View {
    public var sky: SkyExpected
    public var shape: SkyShape
    public var ground: SkyGround
    public var scrim: SkyScrim
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    public init(sky: SkyExpected, shape: SkyShape = .tall, ground: SkyGround = .default, scrim: SkyScrim = .none) {
        self.sky = sky
        self.shape = shape
        self.ground = ground
        self.scrim = scrim
    }

    /// `scrim: true` is the full card shade (text from top to bottom).
    public init(sky: SkyExpected, shape: SkyShape = .tall, ground: SkyGround = .default, scrim: Bool) {
        self.init(sky: sky, shape: shape, ground: ground, scrim: scrim ? .card : .none)
    }

    public var body: some View {
        let tree = SkyPaintTree(sky: sky, shape: shape, ground: ground, scrim: scrim)
        if reduceMotion {
            SkyCanvas(tree: tree, time: nil)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                SkyCanvas(tree: tree, time: timeline.date.timeIntervalSince(start))
            }
        }
    }
}

/// The scene with its paths built once, ready to paint at any moment.
struct SkyPaintTree {
    struct Node {
        var node: SkyDrawNode
        var path: Path?
        var children: [Node]
    }

    let width: Double
    let height: Double
    let root: Node

    init(sky: SkyExpected, shape: SkyShape, ground: SkyGround, scrim: SkyScrim) {
        let scene = SkyScene.build(SkyView(sky), art: .shared, shape: shape, land: ground.land, seed: ground.seed, scrim: scrim)
        let drawing = SkyDrawing(scene)
        width = drawing.width
        height = drawing.height
        root = Self.prepare(drawing.root)
    }

    private static func prepare(_ n: SkyDrawNode) -> Node {
        Node(node: n, path: n.shape.map(path), children: n.children.map(prepare))
    }

    static func path(_ shape: SkyDrawNode.Shape) -> Path {
        switch shape {
        case let .rect(x, y, w, h, rx):
            let r = min(rx, w / 2, h / 2)
            return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r), style: .circular)
        case let .circle(cx, cy, r):
            return Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        case let .line(x1, y1, x2, y2):
            var p = Path()
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
            return p
        case let .path(ops):
            var p = Path()
            for op in ops {
                switch op {
                case let .move(x, y): p.move(to: CGPoint(x: x, y: y))
                case let .line(x, y): p.addLine(to: CGPoint(x: x, y: y))
                case let .quad(cx, cy, x, y): p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
                case let .cubic(ax, ay, bx, by, x, y):
                    p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
                case .close: p.closeSubpath()
                }
            }
            return p
        }
    }

    /// Paints the frame at document time `t`, filling the view and keeping the bottom edge and the
    /// horizontal centre (SVG "xMidYMax slice").
    func draw(in context: inout GraphicsContext, size: CGSize, at t: Double) {
        let scale = max(size.width / width, size.height / height)
        context.translateBy(x: (size.width - width * scale) / 2, y: size.height - height * scale)
        context.scaleBy(x: scale, y: scale)
        paint(root, context, t, opacity: 1)
    }

    private func paint(_ n: Node, _ parent: GraphicsContext, _ t: Double, opacity: Double) {
        let op = opacity * n.node.opacity(at: t)
        guard op > 0.001 else { return }
        var ctx = parent
        let tr = n.node.translation(at: t)
        if tr.x != 0 || tr.y != 0 { ctx.translateBy(x: tr.x, y: tr.y) }
        if tr.scale != 1 { ctx.scaleBy(x: tr.scale, y: tr.scale) }
        guard var path = n.path else {
            for child in n.children { paint(child, ctx, t, opacity: op) }
            return
        }
        // Hail falls by animating the circle's centre.
        if case let .circle(_, cy0, _)? = n.node.shape, case let .circle(_, cy, _)? = n.node.shape(at: t), cy != cy0 {
            path = path.offsetBy(dx: 0, dy: cy - cy0)
        }
        switch n.node.fill {
        case let .color(hex, alpha)?:
            ctx.fill(path, with: .color(SkyColor.color(hex, opacity: alpha * op)))
        case let .gradient(stops)?:
            let box = path.boundingRect
            let gradient = Gradient(stops: stops.map {
                .init(color: SkyColor.color($0.hex, opacity: $0.opacity * op), location: $0.offset)
            })
            ctx.fill(path, with: .linearGradient(gradient, startPoint: CGPoint(x: box.minX, y: box.minY),
                                                 endPoint: CGPoint(x: box.minX, y: box.maxY)))
        case nil:
            break
        }
        if let s = n.node.stroke {
            ctx.stroke(path, with: .color(SkyColor.color(s.hex, opacity: s.opacity * op)),
                       style: StrokeStyle(lineWidth: s.width, lineCap: s.roundCap ? .round : .butt,
                                          lineJoin: s.roundJoin ? .round : .miter))
        }
    }
}
