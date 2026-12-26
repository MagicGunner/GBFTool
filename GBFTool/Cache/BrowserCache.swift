import Combine
import WebKit

@MainActor
final class BrowserCache: ObservableObject {
    // Manage only WebKit's HTTP caches and our isolated asset cache.
    static let dataTypes: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]

    @Published private(set) var domains: [String] = []
    @Published private(set) var isBusy = false
    @Published private(set) var usage = (hits: 0, misses: 0, joined: 0, memoryBytes: 0, diskBytes: 0)
    var hasData: Bool {
        !domains.isEmpty || usage.diskBytes > 0 || usage.memoryBytes > 0 || usage.misses > 0
    }

    private let store: WKWebsiteDataStore
    private let assets: AssetCache?

    init(store: WKWebsiteDataStore, assets: AssetCache? = nil) {
        self.store = store
        self.assets = assets
    }

    func refresh() async {
        await update(clearing: false)
    }

    func clear() async {
        await update(clearing: true)
    }

    private func update(clearing: Bool) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        if clearing {
            await assets?.clear()
            await store.removeData(ofTypes: Self.dataTypes, modifiedSince: .distantPast)
        }
        if let assets { usage = await assets.stats() }
        // A live web view may already have cached new responses during removal.
        let records = await store.dataRecords(ofTypes: Self.dataTypes)
        domains = Self.displayNames(records.map(\.displayName))
    }

    static func displayNames(_ names: [String]) -> [String] {
        Set(names.filter { !$0.isEmpty }).sorted()
    }
}
