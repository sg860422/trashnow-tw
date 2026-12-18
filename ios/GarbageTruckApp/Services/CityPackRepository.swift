import Foundation

/// On-demand per-city pack loader with local file cache and bundled offline seed fallback.
/// Downloads only the active municipality (200–600 KB) to keep storage and cellular usage minimal.
actor CityPackRepository {
    static let shared = CityPackRepository()

    private let decoder = JSONDecoder()
    private let fileManager = FileManager.default

    private var cacheDirectory: URL {
        let dir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrashNowPacks", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func loadStops(for city: CityCode) async -> [TrashStop] {
        // 1. Try cached city pack on disk
        let cachedURL = cacheDirectory.appendingPathComponent("\(city.rawValue).json")
        if let data = try? Data(contentsOf: cachedURL),
           let stops = try? decoder.decode([TrashStop].self, from: data),
           !stops.isEmpty {
            // Refresh silently in background if remote CDN is configured
            Task.detached(priority: .utility) { [weak self] in
                await self?.refreshRemoteStopsIfNeeded(for: city)
            }
            return stops
        }

        // 2. Try remote CDN if configured
        if let remoteStops = await fetchRemoteStops(for: city), !remoteStops.isEmpty {
            return remoteStops
        }

        // 3. Always succeed offline using bundled 6-city seed JSON
        return loadBundledJSON(named: city.rawValue, as: [TrashStop].self) ?? []
    }

    func loadHolidays() async -> [HolidayRecord] {
        if let base = AppConfig.staticBaseURL {
            let url = base.appendingPathComponent("holidays.json")
            if let (data, resp) = try? await URLSession.shared.data(from: url),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let parsed = try? decoder.decode([HolidayRecord].self, from: data),
               !parsed.isEmpty {
                AppGroupStore.shared.saveCachedHolidays(parsed)
                return parsed
            }
        }

        let cached = AppGroupStore.shared.loadCachedHolidays()
        if !cached.isEmpty { return cached }

        let bundled = loadBundledJSON(named: "holidays", as: [HolidayRecord].self) ?? []
        if !bundled.isEmpty {
            AppGroupStore.shared.saveCachedHolidays(bundled)
        }
        return bundled
    }

    func loadRecycleItems() async -> [RecycleItem] {
        let cachedURL = cacheDirectory.appendingPathComponent("recycle_items.json")
        if let data = try? Data(contentsOf: cachedURL),
           let items = try? decoder.decode([RecycleItem].self, from: data),
           !items.isEmpty {
            return items
        }

        if let base = AppConfig.staticBaseURL {
            let url = base.appendingPathComponent("recycle_items.json")
            if let (data, resp) = try? await URLSession.shared.data(from: url),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let items = try? decoder.decode([RecycleItem].self, from: data),
               !items.isEmpty {
                try? data.write(to: cachedURL, options: .atomic)
                return items
            }
        }

        return loadBundledJSON(named: "recycle_items", as: [RecycleItem].self) ?? []
    }

    // MARK: - Private Helpers

    private func refreshRemoteStopsIfNeeded(for city: CityCode) async {
        _ = await fetchRemoteStops(for: city)
    }

    private func fetchRemoteStops(for city: CityCode) async -> [TrashStop]? {
        guard let base = AppConfig.staticBaseURL else { return nil }
        let url = base.appendingPathComponent("stops/\(city.rawValue).json")
        do {
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let stops = try decoder.decode([TrashStop].self, from: data)
            if !stops.isEmpty {
                let cachedURL = cacheDirectory.appendingPathComponent("\(city.rawValue).json")
                try? data.write(to: cachedURL, options: .atomic)
            }
            return stops
        } catch {
            return nil
        }
    }

    private func loadBundledJSON<T: Decodable>(named name: String, as type: T.Type) -> T? {
        let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Seed")
            ?? Bundle.main.url(forResource: name, withExtension: "json")
        guard let fileURL = url, let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? decoder.decode(T.self, from: data)
    }
}
