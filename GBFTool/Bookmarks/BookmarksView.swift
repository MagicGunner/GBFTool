import SwiftUI

struct BookmarksView: View {
    @ObservedObject var store: BookmarkStore
    let currentURL: URL?
    let onOpen: (URL) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var sorting = false
    @State private var route = ""
    @State private var name = ""
    @State private var naming = false

    var body: some View {
        NavigationStack {
            List {
                if currentURL != nil && !sorting { currentPage }
                if !sorting {
                    Section {
                        GameBarPicker()
                        GameBarSlider()
                    } footer: {
                        Text("在游戏页长按「…」沿边拖动菜单栏，长按书签拖动排序。")
                    }
                }
                if store.items.isEmpty {
                    ContentUnavailableView("暂无书签", systemImage: "bookmark",
                        description: Text("在游戏菜单栏点「…」，选择「管理书签」即可收藏常用页面。"))
                } else {
                    Section {
                        ForEach(store.items) { item in
                            row(item)
                        }
                        .onDelete(perform: store.delete)
                        .onMove(perform: store.move)
                    } footer: {
                        Text(sorting ? "拖动右侧手柄调整顺序。" : "轻点图钉可在菜单栏显示或隐藏书签，向左滑动可删除。")
                    }
                }
            }
            .environment(\.editMode, .constant(sorting ? .active : .inactive))
            .navigationTitle("书签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(sorting ? "结束排序" : "排序") {
                        withAnimation { sorting.toggle() }
                    }
                    .disabled(store.items.count < 2 && !sorting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("done")
                }
            }
            .alert(store.items.contains { $0.route == route } ? "重命名书签" : "添加书签",
                   isPresented: $naming) {
                TextField("书签名称", text: $name)
                Button("保存") { store.save(route: route, name: name) }
                    .disabled(!(1...48).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count))
                Button("取消", role: .cancel) {}
            } message: {
                Text("\(GameBookmark.displayPath(route))\n名称最多 48 个字。")
            }
            .alert("书签", isPresented: Binding(get: { store.errorMessage != nil },
                                              set: { if !$0 { store.errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
        .tint(.blue)
    }

    @ViewBuilder private var currentPage: some View {
        if let currentURL, let path = GameBookmark.route(for: currentURL) {
            let existing = store.items.first { $0.route == path }
            Section {
                Button {
                    edit(existing ?? GameBookmark(route: path, name: GameBookmark.suggestedName(path)))
                } label: {
                    Label(existing == nil ? "收藏当前页" : "已收藏，编辑名称",
                          systemImage: existing == nil ? "bookmark" : "bookmark.fill")
                }
                .accessibilityIdentifier("bookmarkCurrent")
            } footer: {
                Text(GameBookmark.displayPath(path))
            }
        } else {
            Text("此页面无法收藏。登录、支付、含敏感信息的链接及外部网站不会保存。")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func row(_ item: GameBookmark) -> some View {
        HStack {
            Button {
                guard let url = item.url else { return }
                dismiss()
                onOpen(url)
            } label: {
                HStack(spacing: 12) {
                    Text(item.shortcut)
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 36, height: 36)
                        .background(.tint.opacity(0.1), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).foregroundStyle(.primary)
                        Text(GameBookmark.displayPath(item.route)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(sorting)
            if !sorting {
                Button { store.togglePin(item) } label: {
                    Image(systemName: item.showsInBar ? "pin.fill" : "pin")
                        .foregroundStyle(item.showsInBar ? Color.accentColor : .secondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.showsInBar ? "从菜单栏隐藏\(item.name)" : "在菜单栏显示\(item.name)")
                .accessibilityIdentifier("pin.\(item.route)")
                Button { edit(item) } label: {
                    Image(systemName: "pencil").frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("重命名\(item.name)")
            }
        }
    }

    private func edit(_ item: GameBookmark) {
        route = item.route
        name = item.name
        naming = true
    }
}
