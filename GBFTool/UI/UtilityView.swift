import SwiftUI

enum UtilitySheet: String, Identifiable {
    case bookmarks = "书签"
    case about = "关于 GBFTool"
    case cache = "资源缓存"
    var id: Self { self }
}

struct UtilityView: View {
    let item: UtilitySheet
    @ObservedObject var cache: BrowserCache
    let active: Bool?
    @AppStorage("accelerateAssets") private var accelerate = true
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        NavigationStack {
            Group {
                if item == .cache {
                    List { cacheControls }
                        .task { await cache.refresh() }
                        .refreshable { await cache.refresh() }
                } else {
                    List { about }
                }
            }
            .navigationTitle(item.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("done")
                }
            }
        }
        .tint(.blue)
    }

    @ViewBuilder private var cacheControls: some View {
        if #available(iOS 18.4, *) {
            Section {
                Toggle(isOn: $accelerate) {
                    Label("本地素材加速", systemImage: "bolt.fill")
                }
                .accessibilityIdentifier("accelerate")
                if let active {
                    LabeledContent("当前网页", value: active ? "已加载加速规则" : "WebKit 原生缓存")
                }
            } footer: {
                Text("仅缓存游戏 CDN 的图片和音频。若素材显示异常，可关闭加速并返回起始页重新进入游戏。开关在下次进入时生效。")
            }
            Section {
                HStack {
                    metric("缓存命中", cache.usage.hits)
                    Divider()
                    metric("回源请求", cache.usage.misses)
                    Divider()
                    metric("合并请求", cache.usage.joined)
                }
                .padding(.vertical, 6)
                .accessibilityIdentifier("assetMetrics")
                LabeledContent("内存缓存", value: size(cache.usage.memoryBytes))
                LabeledContent("磁盘缓存", value: size(cache.usage.diskBytes))
            } header: {
                Text("素材加速")
            } footer: {
                Text("计数从本次启动或上次清理开始，不含 WebKit 自身命中。内存上限 32 MiB，磁盘上限 512 MiB。下拉刷新。")
            }
        } else {
            Section {
                Label("WebKit 自动管理", systemImage: "externaldrive.fill")
                Text("系统按网站规则缓存网页资源。独立素材加速需要 iOS 18.4 或更高版本。")
            }
        }
        Section {
            if cache.domains.isEmpty {
                Text(cache.isBusy ? "正在读取缓存…" : "暂无缓存记录").foregroundStyle(.secondary)
            } else {
                ForEach(cache.domains, id: \.self) { domain in
                    Text(domain).font(.callout).textSelection(.enabled)
                }
            }
        } header: {
            HStack {
                Text("WebKit 缓存站点")
                Spacer()
                if cache.isBusy { ProgressView().controlSize(.small) }
            }
        } footer: {
            Text("记录按站点汇总，不代表文件数量或占用空间。下拉可刷新。")
        }
        Section {
            Button("清除网页缓存", role: .destructive) { confirmClear = true }
                .disabled(cache.isBusy || !cache.hasData)
                .accessibilityIdentifier("clearCache")
        } footer: {
            Text(cleared ? "已完成清理。打开的网页可能重新生成缓存。" : "清除本地素材和 WebKit HTTP 缓存，保留书签、Cookie 和网站存储。")
        }
        .confirmationDialog("清除网页缓存？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清除缓存", role: .destructive) {
                Task {
                    await cache.clear()
                    cleared = true
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("下次访问时，网站可能需要重新下载图片和音频。")
        }
    }

    @ViewBuilder private var about: some View {
        Section {
            Label("GBFTool", systemImage: "safari").font(.title2.bold())
            Text("非官方网页浏览工具，与 Cygames 无关联。点击「进入游戏」或打开书签后访问游戏网站。")
        }
        Section("浏览与隐私") {
            Text("网页由系统 WebKit 加载。App 不注入脚本、不修改游戏内容、不代替你操作，也不单独记录账号或战斗数据。")
            Text("开启素材加速时，部分图片和音频由 App 直接从游戏 CDN 获取。书签名称和游戏页面路径保存在本机。")
            Text("登录状态可能随网站数据保留。如需退出账号，请使用网站提供的退出功能。")
        }
        Section("账号提示") {
            Text("第三方浏览器的兼容性和账号安全无法保证。请遵守游戏服务条款，登录前核对域名。如有顾虑，请使用官方支持的 Safari 或 SkyLeap。")
        }
    }

    private func size(_ bytes: Int) -> String {
        bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func metric(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 6) {
            Text(value.formatted()).font(.title3.bold().monospacedDigit()).foregroundStyle(.tint)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
