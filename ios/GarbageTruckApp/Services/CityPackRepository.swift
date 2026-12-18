import Foundation

/// High-performance, off-main-thread per-city pack loader with in-memory cache,
/// on-disk cache, and instant bundled seed fallback.
actor CityPackRepository {
    static let shared = CityPackRepository()

    private let fileManager = FileManager.default
    private var memoryCache: [CityCode: [TrashStop]] = [:]

    private var cacheDirectory: URL {
        let dir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrashNowPacks", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// Loads stops for `city` strictly off the main thread.
    /// Returns immediately from memory/disk cache when available, refreshing remote CDN quietly in background.
    func loadStops(for city: CityCode) async -> [TrashStop] {
        if let cached = memoryCache[city], !cached.isEmpty {
            return cached
        }

        let cachedURL = cacheDirectory.appendingPathComponent("\(city.rawValue).json")
        if let diskStops = await decodeFromDiskOffMain(url: cachedURL), !diskStops.isEmpty {
            memoryCache[city] = diskStops
            Task.detached(priority: .utility) { [weak self] in
                await self?.refreshRemoteStops(for: city)
            }
            return diskStops
        }

        // First-ever launch for this city: try remote CDN with a short timeout so we get full stops quickly
        if let remoteStops = await fetchRemoteStops(for: city), !remoteStops.isEmpty {
            memoryCache[city] = remoteStops
            return remoteStops
        }

        let seedStops = loadBundledJSON(named: city.rawValue, as: [TrashStop].self) ?? []
        memoryCache[city] = seedStops
        return seedStops
    }

    /// Fast seed-only fallback so the UI can paint instantly while a large remote city pack is downloading.
    func loadSeedStops(for city: CityCode) -> [TrashStop] {
        if let cached = memoryCache[city], !cached.isEmpty {
            return cached
        }
        return loadBundledJSON(named: city.rawValue, as: [TrashStop].self) ?? []
    }

    func loadHolidays() async -> [HolidayRecord] {
        let cached = AppGroupStore.shared.loadCachedHolidays()
        if !cached.isEmpty {
            Task.detached(priority: .utility) { [weak self] in
                await self?.refreshRemoteHolidays()
            }
            return cached
        }

        if let remote = await fetchRemoteHolidays(), !remote.isEmpty {
            return remote
        }

        let bundled = loadBundledJSON(named: "holidays", as: [HolidayRecord].self) ?? []
        if !bundled.isEmpty {
            AppGroupStore.shared.saveCachedHolidays(bundled)
        }
        return bundled
    }

    func loadRecycleItems() async -> [RecycleItem] {
        let cachedURL = cacheDirectory.appendingPathComponent("recycle_items.json")
        if let data = try? Data(contentsOf: cachedURL),
           let items = try? JSONDecoder().decode([RecycleItem].self, from: data),
           !items.isEmpty {
            return items
        }

        if let base = AppConfig.staticBaseURL {
            let url = base.appendingPathComponent("recycle_items.json")
            if let (data, resp) = try? await URLSession.shared.data(from: url),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let items = try? JSONDecoder().decode([RecycleItem].self, from: data),
               !items.isEmpty {
                try? data.write(to: cachedURL, options: .atomic)
                return items
            }
        }

        return loadBundledJSON(named: "recycle_items", as: [RecycleItem].self) ?? []
    }

    // MARK: - Private Helpers

    private func decodeFromDiskOffMain(url: URL) async -> [TrashStop]? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode([TrashStop].self, from: data)
        }.value
    }

    private func refreshRemoteStops(for city: CityCode) async {
        if let stops = await fetchRemoteStops(for: city), !stops.isEmpty {
            memoryCache[city] = stops
        }
    }

    private func fetchRemoteStops(for city: CityCode) async -> [TrashStop]? {
        guard let base = AppConfig.staticBaseURL else { return nil }
        let url = base.appendingPathComponent("stops/\(city.rawValue).json")
        do {
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.cachePolicy = .returnCacheDataElseLoad
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let stops = await Task.detached(priority: .userInitiated) {
                try? JSONDecoder().decode([TrashStop].self, from: data)
            }.value
            if let stops, !stops.isEmpty {
                let cachedURL = cacheDirectory.appendingPathComponent("\(city.rawValue).json")
                try? data.write(to: cachedURL, options: .atomic)
                return stops
            }
            return nil
        } catch {
            return nil
        }
    }

    private func refreshRemoteHolidays() async {
        _ = await fetchRemoteHolidays()
    }

    private func fetchRemoteHolidays() async -> [HolidayRecord]? {
        guard let base = AppConfig.staticBaseURL else { return nil }
        let url = base.appendingPathComponent("holidays.json")
        if let (data, resp) = try? await URLSession.shared.data(from: url),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let parsed = try? JSONDecoder().decode([HolidayRecord].self, from: data),
           !parsed.isEmpty {
            AppGroupStore.shared.saveCachedHolidays(parsed)
            return parsed
        }
        return nil
    }

    private func loadBundledJSON<T: Decodable>(named name: String, as type: T.Type) -> T? {
        let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Seed")
            ?? Bundle.main.url(forResource: name, withExtension: "json")
        guard let fileURL = url, let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
