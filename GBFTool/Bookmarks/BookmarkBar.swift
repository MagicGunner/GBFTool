import SwiftUI

struct BookmarkBar<Accessory: View>: View {
    let items: [GameBookmark]
    var currentRoute: String? = nil
    var compact = false
    var accessoryEdge: HorizontalEdge = .trailing
    let open: (URL) -> Void
    @ViewBuilder let accessory: () -> Accessory

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var scaledHeight: CGFloat = 44
    private var height: CGFloat { min(60, max(44, scaledHeight)) }
    private var inset: CGFloat { compact ? 0 : 4 }

    var body: some View {
        HStack(spacing: 12) {
            if accessoryEdge == .leading { control }
            if !items.isEmpty {
                shortcuts
                    .padding(inset)
                    .backgroundSurface()
            } else {
                Spacer(minLength: 0)
            }
            if accessoryEdge == .trailing { control }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 2 : 6)
    }

    private var control: some View {
        accessory()
            .font(.system(size: 20, weight: .semibold))
            .frame(width: height + 2 * inset, height: height + 2 * inset)
            .backgroundSurface()
    }

    private var shortcuts: some View {
        GeometryReader { proxy in
            let width = max(height + 4, proxy.size.width / CGFloat(max(items.count, 1)))
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(items) { item in
                            shortcut(item)
                                .frame(width: width, height: height)
                                .id(item.route)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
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
        .frame(height: height)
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
