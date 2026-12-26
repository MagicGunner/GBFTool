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

struct BookmarkBar<Accessory: View>: View {
    let items: [GameBookmark]
    var currentRoute: String? = nil
    var position: GameBarPosition? = nil
    let open: (URL) -> Void
    @ViewBuilder let accessory: () -> Accessory

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var scaledHeight: CGFloat = 44
    private var height: CGFloat { min(60, max(44, scaledHeight)) }
    private var compact: Bool { position != nil }
    private var vertical: Bool { position?.vertical == true }
    private var inset: CGFloat { compact ? 0 : 4 }
    private var axis: Axis.Set { vertical ? .vertical : .horizontal }
    private var slot: CGFloat { height + 4 }

    var body: some View {
        if vertical {
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                if !items.isEmpty {
                    shortcuts
                        .frame(width: height)
                        .frame(maxHeight: slot * CGFloat(items.count))
                        .backgroundSurface()
                }
                control
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 12)
        } else {
            HStack(spacing: 12) {
                if compact { control }
                if !items.isEmpty {
                    shortcuts
                        .frame(height: height)
                        .padding(inset)
                        .backgroundSurface()
                } else {
                    Spacer(minLength: 0)
                }
                if !compact { control }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 16)
            .padding(.vertical, compact ? 2 : 6)
        }
    }

    private var control: some View {
        accessory()
            .font(.system(size: 20, weight: .semibold))
            .frame(width: height + 2 * inset, height: height + 2 * inset)
            .backgroundSurface()
    }

    private var shortcuts: some View {
        GeometryReader { proxy in
            let width = vertical ? height : max(slot, proxy.size.width / CGFloat(max(items.count, 1)))
            let stack = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            ScrollViewReader { reader in
                ScrollView(axis, showsIndicators: false) {
                    stack {
                        ForEach(items) { item in
                            shortcut(item)
                                .frame(width: width, height: vertical ? slot : height)
                                .id(item.route)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: axis)
                .clipShape(Capsule())
                .accessibilityIdentifier("bookmarkBar")
                .onChange(of: currentRoute, initial: true) { _, route in
                    guard let route, items.contains(where: { $0.route == route }) else { return }
                    withAnimation(reduceMotion ? nil : .snappy) {
                        reader.scrollTo(route)
                    }
                }
            }
        }
    }

    private func shortcut(_ item: GameBookmark) -> some View {
        let selected = item.route == currentRoute
        return Button {
            if let url = item.url { open(url) }
        } label: {
            Text(item.shortcut)
                .font(.headline.weight(selected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(selected ? Color.white : .primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if selected {
                        Capsule().fill(Color.ocean.gradient)
                            .padding(.vertical, compact ? 3 : 0)
                            .padding(.horizontal, 2)
                            .frame(maxWidth: 86)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityIdentifier("shortcut.\(item.route)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button {
                if let url = item.url { open(url) }
            } label: {
                Label(item.name, systemImage: "bookmark")
            }
        }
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
