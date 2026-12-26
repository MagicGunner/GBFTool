import SwiftUI

enum GameBarPosition: String, CaseIterable {
    case top, bottom, left, right

    static let storageKey = "gameBarPosition"
    var vertical: Bool { self == .left || self == .right }
    var beforePage: Bool { self == .top || self == .left }

    var title: String {
        switch self {
        case .top: "顶部"
        case .bottom: "底部"
        case .left: "左侧"
        case .right: "右侧"
        }
    }
}

struct GameBarPicker: View {
    @AppStorage(GameBarPosition.storageKey) private var position: GameBarPosition = .right

    var body: some View {
        Picker(selection: $position) {
            ForEach(GameBarPosition.allCases, id: \.self) { edge in
                Label(edge.title, systemImage: "rectangle.\(edge.rawValue)third.inset.filled")
                    .tag(edge)
                    .accessibilityIdentifier("position.\(edge.rawValue)")
            }
        } label: {
            Label("菜单栏位置", systemImage: "rectangle.split.3x1")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("barPosition")
    }
}

struct GameBarSize: DynamicProperty {
    @AppStorage("gameBarWidth") var width = 48.0
    @AppStorage("gameBarHeight") var height = 48.0
    static let limits = 44.0...80.0

    func value(vertical: Bool) -> CGFloat {
        min(Self.limits.upperBound, max(Self.limits.lowerBound, vertical ? width : height))
    }

    func binding(vertical: Bool) -> Binding<Double> { vertical ? $width : $height }
}

struct GameBarSlider: View {
    @AppStorage(GameBarPosition.storageKey) private var position: GameBarPosition = .right
    private var size = GameBarSize()

    var body: some View {
        let title = position.vertical ? "菜单栏宽度" : "菜单栏高度"
        let value = size.binding(vertical: position.vertical)
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(size.value(vertical: position.vertical))) pt")
                    .monospacedDigit().foregroundStyle(.secondary)
                Button { value.wrappedValue = 48 } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("恢复默认尺寸")
                .accessibilityIdentifier("resetBarSize")
            }
            Slider(value: value, in: GameBarSize.limits, step: 2)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int(size.value(vertical: position.vertical))) 点")
                .accessibilityIdentifier("barSize")
        }
    }
}

struct BarTrack {
    let length: CGFloat
    let travel: CGFloat

    init(available: CGFloat, thickness: CGFloat, count: Int) {
        let content = thickness + (count > 0 ? 10 + CGFloat(count) * thickness : 0)
        length = min(content, max(0, available))
        travel = max(0, available - length)
    }

    func offset(fraction: Double, translation: CGFloat) -> CGFloat {
        min(travel, max(0, travel * fraction + translation))
    }
}

struct GameShortcutBar<MenuContent: View>: View {
    let items: [GameBookmark]
    let currentRoute: String?
    let position: GameBarPosition
    let open: (URL) -> Void
    let move: (Int, Int) -> Void
    @Binding var lifted: String?
    @Binding var showingMenu: Bool
    @ViewBuilder let menu: () -> MenuContent

    private var size = GameBarSize()
    @State private var translation: CGFloat?
    @AppStorage private var fraction: Double

    init(items: [GameBookmark], currentRoute: String?, position: GameBarPosition,
         open: @escaping (URL) -> Void, move: @escaping (Int, Int) -> Void,
         lifted: Binding<String?>, showingMenu: Binding<Bool>, @ViewBuilder menu: @escaping () -> MenuContent) {
        self.items = items
        self.currentRoute = currentRoute
        self.position = position
        self.open = open
        self.move = move
        _lifted = lifted
        _showingMenu = showingMenu
        self.menu = menu
        _fraction = AppStorage(wrappedValue: position.vertical ? 1 : 0, "barOffset.\(position.rawValue)")
    }

    private var vertical: Bool { position.vertical }
    private var thickness: CGFloat { size.value(vertical: vertical) }

    var body: some View {
        GeometryReader { proxy in
            let space = vertical ? proxy.size.height : proxy.size.width
            let track = BarTrack(available: space, thickness: thickness, count: items.count)
            let start = track.offset(fraction: fraction, translation: translation ?? 0)
            let stack = vertical ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            stack {
                if !vertical { handle(track) }
                if !items.isEmpty {
                    ShortcutStrip(items: items, currentRoute: currentRoute, vertical: vertical, slot: thickness,
                                  open: open, move: move, lifted: $lifted)
                        .clipShape(Capsule())
                        .backgroundSurface()
                }
                if vertical { handle(track) }
            }
            .frame(width: vertical ? thickness : track.length, height: vertical ? track.length : thickness)
            .offset(x: vertical ? 0 : start, y: vertical ? start : 0)
        }
        .padding(vertical ? .vertical : .horizontal, 12)
        .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
    }

    private func handle(_ track: BarTrack) -> some View {
        BarHandle(vertical: vertical, movable: track.travel > 0, thickness: thickness,
                  translation: $translation, showingMenu: $showingMenu) { shift in
            guard track.travel > 0 else { return }
            fraction = track.offset(fraction: fraction, translation: shift) / track.travel
        }
        .frame(width: thickness, height: thickness)
        .backgroundSurface()
        .scaleEffect(translation == nil ? 1 : 1.06)
        .popover(isPresented: $showingMenu) {
            menu().presentationCompactAdaptation(.popover)
        }
    }
}

// A recognized hold cancels UIButton's touchUpInside, so a drag never opens the popover.
private struct BarHandle: UIViewRepresentable {
    let vertical: Bool
    let movable: Bool
    let thickness: CGFloat
    @Binding var translation: CGFloat?
    @Binding var showingMenu: Bool
    let commit: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.accessibilityIdentifier = "browserMenu"
        button.accessibilityLabel = "更多"
        button.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        button.addTarget(context.coordinator, action: #selector(Coordinator.tap), for: .touchUpInside)
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.35
        button.addGestureRecognizer(hold)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.handle = self
        button.setPreferredSymbolConfiguration(.init(pointSize: min(26, thickness * 0.42), weight: .semibold),
                                               forImageIn: .normal)
    }

    @MainActor
    final class Coordinator: NSObject {
        var handle: BarHandle
        private var origin: CGFloat?
        init(_ handle: BarHandle) { self.handle = handle }

        @objc func tap() { handle.showingMenu = true }

        @objc func hold(_ gesture: UILongPressGestureRecognizer) {
            let point = gesture.location(in: gesture.view?.window)
            let coordinate = handle.vertical ? point.y : point.x
            switch gesture.state {
            case .began where handle.movable:
                origin = coordinate
                handle.translation = 0
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .changed:
                if let origin { handle.translation = coordinate - origin }
            case .ended, .cancelled, .failed:
                if gesture.state == .ended, let origin { handle.commit(coordinate - origin) }
                handle.translation = nil
                origin = nil
            default: break
            }
        }
    }
}

struct BookmarkBar<Accessory: View>: View {
    let items: [GameBookmark]
    let open: (URL) -> Void
    @ViewBuilder let accessory: () -> Accessory

    @ScaledMetric(relativeTo: .headline) private var scaledHeight: CGFloat = 44
    private var height: CGFloat { min(60, max(44, scaledHeight)) }
    var body: some View {
        HStack(spacing: 12) {
            if items.isEmpty {
                Spacer(minLength: 0)
            } else {
                shortcuts.padding(4).backgroundSurface()
            }
            accessory()
                .font(.system(size: 20, weight: .semibold))
                .frame(width: height + 8, height: height + 8)
                .backgroundSurface()
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var shortcuts: some View {
        GeometryReader { proxy in
            let width = max(height + 4, proxy.size.width / CGFloat(max(items.count, 1)))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        Button {
                            if let url = item.url { open(url) }
                        } label: {
                            Text(item.shortcut)
                                .font(.headline.weight(.medium))
                                .frame(width: width, height: height)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.name)
                        .accessibilityIdentifier("shortcut.\(item.route)")
                        .contextMenu {
                            Button(item.name, systemImage: "bookmark") {
                                if let url = item.url { open(url) }
                            }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .clipShape(Capsule())
            .accessibilityIdentifier("bookmarkBar")
        }
        .frame(height: height)
    }
}

private extension View {
    @ViewBuilder func backgroundSurface() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            glassEffect(.regular, in: Capsule())
        } else {
            materialSurface
        }
        #else
        materialSurface
        #endif
    }

    var materialSurface: some View {
        background(.regularMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(.quaternary, lineWidth: 0.5).allowsHitTesting(false) }
    }
}
