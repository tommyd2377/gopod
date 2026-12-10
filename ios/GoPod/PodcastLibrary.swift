import Foundation
import Combine

struct PodcastFeed: Codable, Identifiable {
    var feedUrl: String
    var title: String
    var description: String?
    var link: String?
    var imageUrl: String?
    var lastFetchedAt: String?
    var id: String { feedUrl }
}

struct ParsedPodcastFeed: Codable {
    var feedUrl: String
    var title: String
    var description: String?
    var link: String?
    var imageUrl: String?
    var episodes: [PodcastEpisode]
    var recentDays: Int?
    var totalEpisodes: Int?
    var nextOffset: Int?
}

struct PlaybackRecord: Codable {
    var dismissed: Bool?
    var played: Bool?
    var progress: Double?
    var duration: Double?
    var updatedAt: String?
    var episode: PodcastEpisode?
}

private struct PodcastBackup: Codable {
    var app: String = "GoPod"
    var version: Int = 1
    var exportedAt: String
    var podcastFeeds: [PodcastFeed]
    var podcastEpisodesCache: [String: ParsedPodcastFeed]
    var podcastPlaybackState: [String: PlaybackRecord]
    var storageRevision: String?
}

private struct PlaybackJournal: Codable {
    var revision: String
    var playback: [String: PlaybackRecord]
}

private struct ArchiveItem {
    var episode: PodcastEpisode
    var date: Date
}

private struct ArchiveCursor {
    var offset = 0
    var exhausted = false
    var buffer: [ArchiveItem] = []
}

private enum LibraryError: LocalizedError {
    case invalidBackup, invalidFeeds, invalidURL, invalidResponse, message(String)

    var errorDescription: String? {
        switch self {
        case .invalidBackup: return "Choose a valid GoPod backup JSON file."
        case .invalidFeeds: return "This backup has invalid podcast feed data."
        case .invalidURL: return "Enter a valid podcast feed URL."
        case .invalidResponse: return "Unable to load this feed."
        case .message(let message): return message
        }
    }
}

@MainActor
final class PodcastLibrary: ObservableObject {
    @Published private(set) var feeds: [PodcastFeed] = [] { didSet { invalidateTimeline() } }
    @Published private(set) var cache: [String: ParsedPodcastFeed] = [:] { didSet { invalidateTimeline() } }
    @Published private(set) var playback: [String: PlaybackRecord] = [:]
    @Published private(set) var persistenceError: String?
    @Published private(set) var importRevision = 0
    @Published private(set) var olderEpisodes: [PodcastEpisode] = [] { didSet { cachedCombinedTimeline = nil } }
    @Published private(set) var olderHasMore = false
    @Published private(set) var olderLoading = false
    @Published private(set) var olderError: String?

    private let storageURL: URL
    private let session: URLSession
    private var feedGenerations: [String: Int] = [:]
    private var libraryGeneration = 0
    private var storageLoadFailed = false
    private var storageRevision: String?
    private var batchingRefreshes = 0
    private var pendingBaseWrite = false
    private var cachedTimeline: [PodcastEpisode]?
    private var cachedTimelineIndex: [String: PodcastEpisode] = [:]
    private var cachedCombinedTimeline: [PodcastEpisode]?
    private var timelineExpiresAt = Date.distantPast
    private var archiveGeneration = 0
    private var archiveCursors: [String: ArchiveCursor] = [:]
    private var archiveSeen: Set<String> = []
    private var archiveInitialized = false
    private var agedRecentEpisodes: [PodcastEpisode] = []
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(storageURL: URL? = nil, session: URLSession = .shared) {
        self.storageURL = storageURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GoPod/library.json")
        self.session = session
        guard FileManager.default.fileExists(atPath: self.storageURL.path) else { return }
        do {
            let backup = try Self.decodeBackup(Data(contentsOf: self.storageURL))
            feeds = backup.podcastFeeds
            cache = Self.prunedCache(backup.podcastEpisodesCache)
            playback = backup.podcastPlaybackState
            olderHasMore = !feeds.isEmpty
            storageRevision = backup.storageRevision
            if let revision = storageRevision,
               let data = try? Data(contentsOf: journalURL),
               let journal = try? decoder.decode(PlaybackJournal.self, from: data), journal.revision == revision {
                playback = journal.playback
            }
        } catch {
            storageLoadFailed = true
            persistenceError = "Unable to load saved GoPod data. Your saved file has been kept."
        }
    }

    var allEpisodes: [PodcastEpisode] {
        if let cachedTimeline, Date() < timelineExpiresAt { return cachedTimeline }
        let previousTimeline = cachedTimeline
        let episodes = feeds.flatMap { feed in
            (cache[feed.feedUrl]?.episodes ?? []).map { enrich($0, feed: feed) }
        }
        let cutoff = Date().addingTimeInterval(-14 * 86_400)
        var unique: [String: (PodcastEpisode, Date)] = [:]
        for episode in episodes {
            let date = Self.episodeDate(episode.pubDate)
            if date >= cutoff && unique[episode.id] == nil { unique[episode.id] = (episode, date) }
        }
        let timeline = unique.values.sorted {
            $0.1 == $1.1 ? $0.0.title.localizedCompare($1.0.title) == .orderedAscending : $0.1 > $1.1
        }.map(\.0)
        if archiveInitialized, let previousTimeline {
            agedRecentEpisodes.append(contentsOf: previousTimeline.filter { unique[$0.id] == nil })
        }
        cachedCombinedTimeline = nil
        cachedTimeline = timeline
        cachedTimelineIndex = Dictionary(uniqueKeysWithValues: timeline.map { ($0.id, $0) })
        timelineExpiresAt = unique.values.map { $0.1.addingTimeInterval(14 * 86_400) }.min() ?? .distantFuture
        return timeline
    }

    var continueListening: [PodcastEpisode] {
        _ = allEpisodes
        let cached = cachedTimelineIndex
        return playback.compactMap { key, record -> (PodcastEpisode, Date)? in
            guard record.played != true, record.dismissed != true, (record.progress ?? 0) > 0,
                  let episode = cached[key] ?? record.episode else { return nil }
            return (episode, Self.episodeDate(record.updatedAt))
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    var combinedEpisodes: [PodcastEpisode] {
        let recent = allEpisodes
        if let cachedCombinedTimeline { return cachedCombinedTimeline }
        if olderEpisodes.isEmpty && agedRecentEpisodes.isEmpty { return recent }
        var unique: [String: (PodcastEpisode, Date)] = [:]
        for episode in recent + agedRecentEpisodes + olderEpisodes where unique[episode.id] == nil {
            unique[episode.id] = (episode, Self.episodeDate(episode.pubDate))
        }
        let combined = unique.values.sorted {
            $0.1 == $1.1 ? $0.0.title.localizedCompare($1.0.title) == .orderedAscending : $0.1 > $1.1
        }.map(\.0)
        cachedCombinedTimeline = combined
        return combined
    }

    @discardableResult
    func addFeed(url: String) async throws -> String {
        let requestURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsedURL = URLComponents(string: requestURL),
              ["http", "https"].contains(parsedURL.scheme?.lowercased() ?? ""),
              parsedURL.host != nil else { throw LibraryError.invalidURL }
        let generation = libraryGeneration
        let result = try await requestFeed(feedURL: requestURL)
        guard generation == libraryGeneration else { throw CancellationError() }
        let existingIndex = feeds.firstIndex { $0.feedUrl == result.feedUrl }
        let feed = makeFeed(result)
        if let existingIndex { feeds[existingIndex] = feed } else { feeds.append(feed) }
        feeds.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        cache[result.feedUrl] = Self.prune(result)
        persist()
        return result.feedUrl
    }

    func refreshFeed(_ feedURL: String) async throws {
        guard feeds.contains(where: { $0.feedUrl == feedURL }) else { return }
        let generation = (feedGenerations[feedURL] ?? 0) + 1
        feedGenerations[feedURL] = generation
        let currentLibrary = libraryGeneration
        let result = try await requestFeed(feedURL: feedURL)
        guard libraryGeneration == currentLibrary, feedGenerations[feedURL] == generation,
              let index = feeds.firstIndex(where: { $0.feedUrl == feedURL }) else { return }
        // Keep the saved feed identity stable even if a server reports a different URL.
        var updated = makeFeed(result)
        updated.feedUrl = feedURL
        feeds[index] = updated
        cache[feedURL] = Self.prune(result)
        persist()
    }

    func refreshAll() async -> [String] {
        let urls = feeds.map(\.feedUrl)
        return await refreshURLs(urls)
    }

    private func refreshURLs(_ urls: [String]) async -> [String] {
        batchingRefreshes += 1
        defer {
            batchingRefreshes -= 1
            if batchingRefreshes == 0 && pendingBaseWrite { persist() }
        }
        var failures: [String] = []
        for start in stride(from: 0, to: urls.count, by: 4) {
            let batch = Array(urls[start..<min(start + 4, urls.count)])
            let failed = await withTaskGroup(of: String?.self, returning: [String].self) { group in
                for url in batch {
                    group.addTask { @MainActor in
                        do { try await self.refreshFeed(url); return nil }
                        catch { return url }
                    }
                }
                var result: [String] = []
                for await failure in group { if let failure { result.append(failure) } }
                return result
            }
            failures.append(contentsOf: failed)
        }
        return failures
    }

    func refreshStaleFeeds() async -> [String] {
        let cutoff = Date().addingTimeInterval(-15 * 60)
        let urls = feeds.filter { feed in
            guard cache[feed.feedUrl]?.recentDays == 14, let date = Self.isoDate(feed.lastFetchedAt) else { return true }
            return date < cutoff
        }.map(\.feedUrl)
        return await refreshURLs(urls)
    }

    func fetchArchive(feedURL: String, offset: Int, query: String) async throws -> ParsedPodcastFeed {
        var result = try await requestFeed(feedURL: feedURL, view: "archive", offset: offset, query: query)
        let feed = feeds.first { $0.feedUrl == feedURL } ?? makeFeed(result)
        result.episodes = result.episodes.map { enrich($0, feed: feed) }
        return result
    }

    func loadOlderEpisodes() async {
        guard !olderLoading else { return }
        let recent = allEpisodes
        guard olderHasMore else { return }
        let generation = archiveGeneration
        if !archiveInitialized {
            archiveSeen = Set(recent.map(\.id))
            archiveCursors = [:]
            for feed in feeds { archiveCursors[feed.feedUrl] = ArchiveCursor() }
            archiveInitialized = true
        }
        olderLoading = true
        olderError = nil
        var additions: [PodcastEpisode] = []
        var failedFeeds: Set<String> = []
        defer {
            if generation == archiveGeneration {
                if !additions.isEmpty { olderEpisodes.append(contentsOf: additions) }
                olderLoading = false
            }
        }

        while additions.count < 40 {
            // Each feed must have a head item before choosing the globally newest one.
            var included: Set<String> = []
            let empty = feeds.map(\.feedUrl).filter { url in
                guard let cursor = archiveCursors[url] else { return false }
                return cursor.buffer.isEmpty && !cursor.exhausted && !failedFeeds.contains(url) && included.insert(url).inserted
            }
            for start in stride(from: 0, to: empty.count, by: 4) {
                let batch = Array(empty[start..<min(start + 4, empty.count)])
                let results = await withTaskGroup(of: (String, Int, Result<ParsedPodcastFeed, Error>).self) { group in
                    for url in batch {
                        guard let offset = archiveCursors[url]?.offset else { continue }
                        group.addTask { @MainActor in
                            do { return (url, offset, .success(try await self.fetchArchive(feedURL: url, offset: offset, query: ""))) }
                            catch { return (url, offset, .failure(error)) }
                        }
                    }
                    var results: [(String, Int, Result<ParsedPodcastFeed, Error>)] = []
                    for await result in group { results.append(result) }
                    return results
                }
                guard generation == archiveGeneration else { return }
                for (url, offset, result) in results {
                    switch result {
                    case .success(let page):
                        guard page.nextOffset == nil || (page.nextOffset! > offset && !page.episodes.isEmpty) else {
                            failedFeeds.insert(url)
                            continue
                        }
                        archiveCursors[url]?.buffer = page.episodes.compactMap { episode in
                            guard !archiveSeen.contains(episode.id) else { return nil }
                            return ArchiveItem(episode: episode, date: Self.episodeDate(episode.pubDate))
                        }
                        archiveCursors[url]?.exhausted = page.nextOffset == nil
                        if let nextOffset = page.nextOffset { archiveCursors[url]?.offset = nextOffset }
                    case .failure:
                        failedFeeds.insert(url)
                    }
                }
                if !failedFeeds.isEmpty {
                    olderError = "Unable to load some episodes. Try again."
                }
            }

            // A page may consist entirely of already-visible episodes. Fetch that
            // feed's next page before comparing the other feeds' heads.
            if archiveCursors.contains(where: { url, cursor in
                cursor.buffer.isEmpty && !cursor.exhausted && !failedFeeds.contains(url)
            }) { continue }

            let heads = feeds.compactMap { feed -> (String, ArchiveItem)? in
                guard let item = archiveCursors[feed.feedUrl]?.buffer.first else { return nil }
                return (feed.feedUrl, item)
            }
            guard let newest = heads.min(by: {
                $0.1.date == $1.1.date
                    ? $0.1.episode.title.localizedCompare($1.1.episode.title) == .orderedAscending
                    : $0.1.date > $1.1.date
            }) else {
                olderHasMore = archiveCursors.values.contains { !$0.exhausted || !$0.buffer.isEmpty }
                return
            }
            archiveCursors[newest.0]?.buffer.removeFirst()
            if archiveSeen.insert(newest.1.episode.id).inserted { additions.append(newest.1.episode) }
        }
        olderHasMore = archiveCursors.values.contains { !$0.exhausted || !$0.buffer.isEmpty }
    }

    func fetchEpisode(feedURL: String, id: String) async throws -> PodcastEpisode {
        let result = try await requestFeed(feedURL: feedURL, view: "episode", episodeID: id)
        guard let episode = result.episodes.first, episode.id == id else { throw LibraryError.message("This episode could not be found in the show’s RSS feed.") }
        let feed = feeds.first { $0.feedUrl == feedURL } ?? makeFeed(result)
        return enrich(episode, feed: feed)
    }

    func removeFeed(_ feedURL: String) {
        feedGenerations[feedURL, default: 0] += 1
        let episodeIDs = Set(continueListening.filter { $0.feedUrl == feedURL }.map(\.id))
        feeds.removeAll { $0.feedUrl == feedURL }
        cache.removeValue(forKey: feedURL)
        for key in playback.keys where episodeIDs.contains(key) || playback[key]?.episode?.feedUrl == feedURL {
            playback[key]?.dismissed = true
        }
        persist()
    }

    func dismissEpisode(_ episode: PodcastEpisode) {
        guard var record = playback[episode.id] else { return }
        record.dismissed = true
        playback[episode.id] = record
        persistPlayback()
    }

    func markResumed(_ episode: PodcastEpisode) {
        guard var record = playback[episode.id], record.dismissed == true else { return }
        record.dismissed = false
        playback[episode.id] = record
        persistPlayback()
    }

    func recordPlayback(_ episode: PodcastEpisode, position: Double, duration: Double, completed: Bool) {
        guard position.isFinite, duration.isFinite else { return }
        var record = playback[episode.id] ?? PlaybackRecord()
        record.played = completed
        record.progress = floor(max(0, position))
        record.duration = duration > 0 ? floor(duration) : record.duration
        record.updatedAt = Self.timestamp()
        record.episode = completed || position <= 0 ? nil : episode
        playback[episode.id] = record
        persistPlayback()
    }

    func exportData() throws -> Data {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot())
    }

    func importData(_ data: Data, beforeCommit: () -> Void = {}) throws {
        let backup = try Self.decodeBackup(data)
        beforeCommit()
        // Write first so a failed import leaves the in-memory library unchanged.
        let revision = UUID().uuidString
        var storedBackup = backup
        storedBackup.storageRevision = revision
        try write(storedBackup)
        libraryGeneration += 1
        feedGenerations.removeAll()
        feeds = backup.podcastFeeds.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        cache = Self.prunedCache(backup.podcastEpisodesCache)
        playback = backup.podcastPlaybackState
        storageRevision = revision
        storageLoadFailed = false
        persistenceError = nil
        importRevision += 1
    }

    private func requestFeed(feedURL: String, view: String? = nil, offset: Int? = nil, query: String? = nil, episodeID: String? = nil) async throws -> ParsedPodcastFeed {
        var components = URLComponents(string: "https://podcast-app-livid.vercel.app/api/feed")!
        var items = [URLQueryItem(name: "url", value: feedURL)]
        if let view { items.append(URLQueryItem(name: "view", value: view)) }
        if let offset { items.append(URLQueryItem(name: "offset", value: String(offset))) }
        if let query, !query.isEmpty { items.append(URLQueryItem(name: "q", value: query)) }
        if let episodeID { items.append(URLQueryItem(name: "id", value: episodeID)) }
        components.queryItems = items
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw LibraryError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw LibraryError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw LibraryError.message(message ?? "Unable to load this feed.")
        }
        return try decoder.decode(ParsedPodcastFeed.self, from: data)
    }

    private func makeFeed(_ parsed: ParsedPodcastFeed) -> PodcastFeed {
        PodcastFeed(feedUrl: parsed.feedUrl, title: parsed.title, description: parsed.description,
                    link: parsed.link, imageUrl: parsed.imageUrl, lastFetchedAt: Self.timestamp())
    }

    private func enrich(_ episode: PodcastEpisode, feed: PodcastFeed) -> PodcastEpisode {
        var episode = episode
        episode.feedUrl = feed.feedUrl
        episode.showTitle = feed.title
        episode.showImageUrl = feed.imageUrl
        return episode
    }

    private func invalidateTimeline() {
        cachedTimeline = nil
        cachedTimelineIndex = [:]
        cachedCombinedTimeline = nil
        timelineExpiresAt = .distantPast
        resetOlderArchive()
    }

    private func resetOlderArchive() {
        archiveGeneration += 1
        archiveInitialized = false
        archiveCursors = [:]
        archiveSeen = []
        agedRecentEpisodes = []
        olderEpisodes = []
        olderHasMore = !feeds.isEmpty
        olderLoading = false
        olderError = nil
    }

    private func snapshot() -> PodcastBackup {
        PodcastBackup(exportedAt: Self.timestamp(), podcastFeeds: feeds,
                      podcastEpisodesCache: Self.prunedCache(cache), podcastPlaybackState: playback)
    }

    private func persist() {
        guard !storageLoadFailed else { return }
        if batchingRefreshes > 0 { pendingBaseWrite = true; return }
        do {
            var backup = snapshot()
            let revision = UUID().uuidString
            backup.storageRevision = revision
            try write(backup)
            storageRevision = revision
            pendingBaseWrite = false
            persistenceError = nil
        }
        catch {
            pendingBaseWrite = true
            persistenceError = "Unable to save GoPod data. Changes are still available in this session."
        }
    }

    private var journalURL: URL { storageURL.deletingLastPathComponent().appendingPathComponent("playback.json") }

    private func persistPlayback() {
        guard !storageLoadFailed else { return }
        if pendingBaseWrite && batchingRefreshes == 0 { persist() }
        guard let revision = storageRevision else { persist(); return }
        do {
            let data = try encoder.encode(PlaybackJournal(revision: revision, playback: playback))
            try data.write(to: journalURL, options: .atomic)
            if !pendingBaseWrite { persistenceError = nil }
        } catch {
            persistenceError = "Unable to save GoPod data. Changes are still available in this session."
        }
    }

    private func write(_ backup: PodcastBackup) throws {
        let data = try encoder.encode(backup)
        try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: storageURL, options: .atomic)
    }

    private static func decodeBackup(_ data: Data) throws -> PodcastBackup {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawFeeds = object["podcastFeeds"] as? [Any] else { throw LibraryError.invalidBackup }
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ value: Any, as type: T.Type) -> T? {
            guard JSONSerialization.isValidJSONObject(value), let encoded = try? JSONSerialization.data(withJSONObject: value) else { return nil }
            return try? decoder.decode(type, from: encoded)
        }
        let feeds = rawFeeds.compactMap { decode($0, as: PodcastFeed.self) }
        guard feeds.count == rawFeeds.count else { throw LibraryError.invalidFeeds }
        var cache: [String: ParsedPodcastFeed] = [:]
        for (key, value) in object["podcastEpisodesCache"] as? [String: Any] ?? [:] {
            if let parsed = decode(value, as: ParsedPodcastFeed.self) { cache[key] = parsed }
        }
        var playback: [String: PlaybackRecord] = [:]
        for (key, value) in object["podcastPlaybackState"] as? [String: Any] ?? [:] {
            if let parsed = decode(value, as: PlaybackRecord.self),
               parsed.episode == nil || (parsed.episode?.feedUrl != nil && parsed.episode?.showTitle != nil) {
                playback[key] = parsed
            }
        }
        return PodcastBackup(exportedAt: object["exportedAt"] as? String ?? timestamp(), podcastFeeds: feeds,
                             podcastEpisodesCache: prunedCache(cache), podcastPlaybackState: playback,
                             storageRevision: object["storageRevision"] as? String)
    }

    private static func prunedCache(_ cache: [String: ParsedPodcastFeed]) -> [String: ParsedPodcastFeed] {
        cache.mapValues(prune)
    }

    private static func prune(_ feed: ParsedPodcastFeed) -> ParsedPodcastFeed {
        var feed = feed
        let cutoff = Date().addingTimeInterval(-14 * 86_400)
        feed.episodes = feed.episodes.filter { episodeDate($0.pubDate) >= cutoff }
        return feed
    }

    private static let isoFormatter = ISO8601DateFormatter()
    private static let fractionalISOFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let rssFormatters: [DateFormatter] = [
        "EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss Z",
        "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z"
    ].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
    private static func timestamp() -> String { isoFormatter.string(from: Date()) }
    private static func isoDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        return fractionalISOFormatter.date(from: value) ?? isoFormatter.date(from: value)
    }
    static func episodeDate(_ value: String?) -> Date {
        guard let value else { return .distantPast }
        if let date = isoDate(value) { return date }
        for formatter in rssFormatters {
            if let date = formatter.date(from: value) { return date }
        }
        return .distantPast
    }
}
