import SwiftUI

extension ShapeStyle where Self == Color {
    static var ocean: Color { Color(red: 0.03, green: 0.37, blue: 0.72) }
    static var ink: Color { Color(red: 0.09, green: 0.19, blue: 0.32) }
}

struct HomeView: View {
    @ObservedObject var cache: BrowserCache
    let bookmarks: [GameBookmark]
    let play: (URL) -> Void
    @Binding var sheet: UtilitySheet?
    @AppStorage("accelerateAssets") private var accelerate = true
    private var accelerated: Bool {
        if #available(iOS 18.4, *) { return accelerate }
        return false
    }
    private var cacheSummary: String {
        guard accelerated else { return "\(cache.domains.count) 个站点" }
        let bytes = cache.usage.diskBytes
        return bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
    @Environment(\.colorScheme) private var scheme
    private var surface: Color { Color(uiColor: .systemBackground) }
    private var titleColor: Color { scheme == .dark ? .white : .ink }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { layout in
            let size = layout.size
            let wide = size.width > 600 && size.width > size.height
            let artWidth = wide ? size.width * 0.48 : size.width
            let artHeight = wide ? size.height : min(size.height * (artWidth > 600 ? 0.65 : 0.57), artWidth * 1.14)
            let stack = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))

            ScrollView(showsIndicators: false) {
                stack {
                    hero(wide: wide, safeTop: layout.safeAreaInsets.top)
                        .frame(width: artWidth, height: artHeight)
                    actions
                        .padding(.horizontal, wide ? 20 : 28)
                        .padding(.bottom, wide ? 12 : 6)
                        .frame(maxWidth: 510)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BookmarkBar(items: bookmarks, open: play) {
                Button { sheet = .bookmarks } label: {
                    Image(systemName: "bookmark")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Circle())
                }
                .accessibilityLabel("管理书签")
                .accessibilityIdentifier("bookmarks")
            }
            .background(surface)
        }
        .background(surface.ignoresSafeArea())
    }

    private let sky = Color(red: 0.04, green: 0.42, blue: 0.82)

    private func hero(wide: Bool, safeTop: CGFloat) -> some View {
        GeometryReader { geo in
            let height = geo.size.height
            let imageHeight = min(height, geo.size.width * 1.02)
            ZStack(alignment: .top) {
                sky
                Image("Sky")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: imageHeight, alignment: .top)
                    .clipped()
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [sky, sky.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: imageHeight * 0.11)
                    }
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [surface.opacity(0), surface], startPoint: .top, endPoint: .bottom)
                            .frame(height: height * (scheme == .dark ? 0.32 : 0.23))
                    }
                    .frame(height: height, alignment: .bottom)
                    .accessibilityHidden(true)
                if wide {
                    LinearGradient(colors: [surface.opacity(0), surface], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 36).frame(maxWidth: .infinity, alignment: .trailing)
                }
                HStack(spacing: 8) {
                    Image(systemName: "safari").font(.system(size: 25, weight: .medium))
                    Text("GBFTool")
                        .font(.system(size: 23, weight: .bold, design: .serif))
                    Spacer()
                    Button { sheet = .about } label: {
                        Image(systemName: "info.circle").font(.system(size: 21, weight: .medium))
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.13), in: Circle())
                    }
                    .accessibilityLabel("关于 GBFTool")
                    .accessibilityIdentifier("about")
                }
                .foregroundStyle(.white)
                .padding(.leading, 23)
                .padding(.trailing, wide ? 35 : 20)
                .padding(.top, 5)
            }
            .background(alignment: .top) {
                sky
                    .frame(height: safeTop + 1).offset(y: -safeTop)
            }
            .accessibilityElement(children: .contain)
        }
    }

    private var actions: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ornament
                Text("GRANBLUE FANTASY")
                    .font(.system(size: 11, weight: .bold, design: .serif)).tracking(2.1)
                    .fixedSize()
                ornament.rotationEffect(.degrees(180))
            }
            .foregroundStyle(scheme == .dark ? Color.orange : Color(red: 0.59, green: 0.42, blue: 0.18))
            .padding(.bottom, 9)
            Text("碧蓝幻想")
                .font(.custom("SongtiSC-Bold", size: 40, relativeTo: .largeTitle))
                .tracking(4)
                .foregroundStyle(titleColor)
                .accessibilityAddTraits(.isHeader)
            Label("game.granbluefantasy.jp", systemImage: "lock.fill")
                .labelStyle(.titleAndIcon)
                .font(.subheadline)
                .foregroundStyle(titleColor.opacity(0.71))
                .padding(.top, 7)
            Button { play(NavigationPolicy.homeURL) } label: {
                Label("进入游戏", systemImage: "paperplane.fill")
                    .font(.headline)
                    .padding(.vertical, 17)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.white)
                    .background(LinearGradient(colors: [Color(red: 0.03, green: 0.49, blue: 0.84), .ocean],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 17))
                    .shadow(color: .ocean.opacity(0.23), radius: 10, y: 5)
            }
            .accessibilityIdentifier("play")
            .padding(.top, 22)
            Button { sheet = .cache } label: {
                HStack(spacing: 13) {
                    Image(systemName: accelerated ? "bolt.fill" : "externaldrive.fill")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 38, height: 38)
                        .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("资源缓存").font(.body.weight(.medium)).foregroundStyle(titleColor)
                        Text(accelerated ? "本地素材加速已开启" : "WebKit 自动管理").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if cache.isBusy {
                        ProgressView()
                    } else if !typeSize.isAccessibilitySize {
                        Text(cacheSummary)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                }
                .padding(16)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 17))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cache")
            .padding(.top, 14)
        }
        .padding(.vertical, 10)
    }

    private var ornament: some View {
        HStack(spacing: 3) {
            LinearGradient(colors: [.clear, Color(red: 0.67, green: 0.49, blue: 0.24)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 32, height: 1)
            Rectangle().frame(width: 5, height: 5).rotationEffect(.degrees(45))
        }
        .accessibilityHidden(true)
    }
}
