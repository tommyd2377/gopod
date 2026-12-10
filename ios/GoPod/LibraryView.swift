import SwiftUI
import UIKit

struct LibraryView: View {
    private enum InputField: Hashable { case feed, search }

    @ObservedObject var library: PodcastLibrary
    let player: EpisodePlayer
    @Binding var detail: PodcastEpisode?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var feedInput = ""
    @State private var selectedFeedURL: String?
    @State private var searchInput = ""
    @State private var archiveQuery = ""
    @State private var archive: ParsedPodcastFeed?
    @State private var archiveError: String?
    @State private var requestID = UUID()
    @State private var isLoadingArchive = false
    @State private var isAdding = false
    @State private var isRefreshingAll = false
    @State private var refreshingFeedURLs: Set<String> = []
    @State private var message: String?
    @State private var error: String?
    @State private var allLimit = 40
    @State private var didRefreshOnLaunch = false
    @State private var showsScrollToTop = false
    @State private var showsDetailScrollToTop = false
    @State private var playingEpisodeID: String?
    @State private var detailViewRevision = 0
    @FocusState private var focusedField: InputField?

    private let background = Color(red: 5 / 255, green: 9 / 255, blue: 12 / 255)
    private let surface = Color(red: 19 / 255, green: 25 / 255, blue: 34 / 255)
    private let strongSurface = Color(red: 27 / 255, green: 37 / 255, blue: 51 / 255)
    private let border = Color(red: 42 / 255, green: 53 / 255, blue: 72 / 255)
    private let accent = Color(red: 216 / 255, green: 102 / 255, blue: 1)
    private let warm = Color(red: 1, green: 159 / 255, blue: 125 / 255)
    private let muted = Color(red: 156 / 255, green: 168 / 255, blue: 189 / 255)

    private var selectedFeed: PodcastFeed? {
        library.feeds.first { $0.feedUrl == selectedFeedURL }
    }

    private var displayedEpisodes: [PodcastEpisode] {
        if selectedFeedURL == nil {
            let timeline = library.combinedEpisodes
            return library.olderEpisodes.isEmpty ? Array(timeline.prefix(allLimit)) : timeline
        }
        if let archive { return archive.episodes }
        guard isLoadingArchive || archiveError != nil, let selectedFeedURL else { return [] }
        let recent = library.allEpisodes.filter { $0.feedUrl == selectedFeedURL }
        guard !archiveQuery.isEmpty else { return recent }
        return recent.filter {
            $0.title.localizedCaseInsensitiveContains(archiveQuery) ||
            ($0.description ?? "").localizedCaseInsensitiveContains(archiveQuery)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Color.clear.frame(height: 0).id("library-top")
                            .background {
                                if #unavailable(iOS 18) {
                                    GeometryReader { geometry in
                                        Color.clear.preference(key: LibraryOffsetKey.self, value: 20 - geometry.frame(in: .named("library-scroll")).minY)
                                    }
                                }
                            }
                        header
                        feedForm
                        GoPodBackupControls(library: library, player: player)
                        if let notice = error ?? library.persistenceError {
                            noticeText(notice, color: .red)
                        } else if let message {
                            noticeText(message, color: .green)
                        }
                        showsSection
                        episodesSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .trackLibraryScroll { showsScrollToTop = $0 }
                .opacity(detail == nil ? 1 : 0)
                .allowsHitTesting(detail == nil)
                .accessibilityHidden(detail != nil)
                if let detail {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            Color.clear.frame(height: 0).id("detail-top")
                                .background {
                                    if #unavailable(iOS 18) {
                                        GeometryReader { geometry in
                                            Color.clear.preference(key: DetailOffsetKey.self, value: 20 - geometry.frame(in: .named("detail-scroll")).minY)
                                        }
                                    }
                                }
                            episodeDetail(detail)
                        }
                            .padding(.horizontal, 16)
                            .padding(.top, 20)
                            .padding(.bottom, 24)
                            .frame(maxWidth: 760, alignment: .leading)
                            .frame(maxWidth: .infinity)
                    }
                    .trackDetailScroll { showsDetailScrollToTop = $0 }
                    .id("\(detail.id)-\(detailViewRevision)")
                }
            }
            .background(background.ignoresSafeArea())
            .onReceive(player.$isPlaying.combineLatest(player.$episode)
                .map { playing, episode in playing ? episode?.id : nil }
                .removeDuplicates()) { playingEpisodeID = $0 }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                GoPodPlayerBar(
                    player: player,
                    showsTop: detail == nil ? showsScrollToTop : showsDetailScrollToTop,
                    onTop: {
                        focusedField = nil
                        let topID = detail == nil ? "library-top" : "detail-top"
                        withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo(topID, anchor: .top) }
                    },
                    onEpisode: { episode in openDetail(episode) }
                )
            }
            .task {
                guard !didRefreshOnLaunch else { return }
                didRefreshOnLaunch = true
                let failures = await library.refreshStaleFeeds()
                if !failures.isEmpty { error = refreshFailureMessage(failures.count) }
            }
            .onChange(of: library.feeds.map(\.feedUrl)) { _, feedURLs in
                if let selectedFeedURL, !feedURLs.contains(selectedFeedURL) { selectFeed(nil) }
            }
            .onChange(of: library.importRevision) { _, _ in
                focusedField = nil
                detail = nil
                message = nil
                error = nil
                selectFeed(nil)
                proxy.scrollTo("library-top", anchor: .top)
            }
            .onChange(of: detail?.id) { _, newValue in
                showsDetailScrollToTop = false
                if newValue != nil { focusedField = nil }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                eyebrow("Local RSS player")
                HStack(spacing: 9) {
                    Image("EpisodeArt")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)
                    Text("GoPod").foregroundStyle(accent)
                        .font(.system(size: 42, weight: .heavy))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("GoPod")
                .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Menu {
                    Link("Support", destination: URL(string: "https://github.com/tommyd2377/gopod/blob/codex/iphone-app-store/ios/AppStore/pages/support.md")!)
                    Link("Privacy Policy", destination: URL(string: "https://github.com/tommyd2377/gopod/blob/codex/iphone-app-store/ios/AppStore/pages/privacy.md")!)
                } label: {
                    Label("Help", systemImage: "questionmark.circle").font(.subheadline)
                        .frame(minHeight: 44)
                }
                .tint(muted)
                Button(isRefreshingAll ? "Refreshing..." : "Refresh All") { refreshAll() }
                    .buttonStyle(SecondaryLibraryButton())
                    .disabled(isRefreshingAll || library.feeds.isEmpty)
            }
        }
    }

    private var feedForm: some View {
        VStack(spacing: 12) {
            TextField("Paste podcast RSS feed URL", text: $feedInput)
                .focused($focusedField, equals: .feed)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(addFeed)
                .libraryField()
                .accessibilityLabel("Podcast RSS feed URL")
            Button(action: addFeed) {
                Text(isAdding ? "Adding..." : "Add Feed").frame(maxWidth: .infinity)
            }
                .buttonStyle(PrimaryLibraryButton())
                .disabled(isAdding || feedInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .frame(maxWidth: .infinity)
        }
    }

    private var showsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Shows").font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(library.feeds.count)").foregroundStyle(muted).fontWeight(.bold)
            }
            if library.feeds.count > 8 {
                VStack(alignment: .leading, spacing: 7) {
                    Text("JUMP TO SHOW").font(.caption.weight(.heavy)).foregroundStyle(muted)
                    Picker("Jump to show", selection: Binding(
                        get: { selectedFeedURL ?? "" },
                        set: { selectFeed($0.isEmpty ? nil : $0) }
                    )) {
                        Text("All Episodes (\(library.combinedEpisodes.count))").tag("")
                        ForEach(library.feeds) { feed in Text(feed.title).tag(feed.feedUrl) }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .background(strongSurface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.46)))
                }
            }
            Button { selectFeed(nil) } label: {
                showCard(title: "All Episodes", subtitle: "\(library.combinedEpisodes.count) episodes", imageURL: nil, fallback: "All", selected: selectedFeedURL == nil)
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(library.feeds) { feed in
                        VStack(alignment: .leading, spacing: 6) {
                            Button { selectFeed(feed.feedUrl) } label: {
                                showCard(title: feed.title, subtitle: feedEpisodeLabel(feed), imageURL: feed.imageUrl, fallback: String(feed.title.prefix(2)), selected: selectedFeedURL == feed.feedUrl)
                            }
                            .buttonStyle(.plain)
                            HStack(spacing: 20) {
                                Button(refreshingFeedURLs.contains(feed.feedUrl) ? "..." : "Refresh") { refreshFeed(feed.feedUrl) }
                                    .disabled(refreshingFeedURLs.contains(feed.feedUrl))
                                    .foregroundStyle(accent)
                                Button("Remove") { removeFeed(feed) }.foregroundStyle(warm)
                            }
                            .font(.subheadline.weight(.bold))
                            .padding(.leading, 8)
                            .frame(minHeight: 34)
                        }
                        .frame(width: 280)
                    }
                }
            }
        }
    }

    private func showCard(title: String, subtitle: String, imageURL: String?, fallback: String, selected: Bool) -> some View {
        HStack(spacing: 12) {
            PodcastArt(imageURL: imageURL, fallback: fallback, size: 54)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline.weight(.heavy)).lineLimit(1)
                Text(subtitle).font(.subheadline.weight(.semibold)).foregroundStyle(muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .background(selected ? strongSurface : surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? accent.opacity(0.75) : border))
        .contentShape(Rectangle())
    }

    private var episodesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if selectedFeedURL == nil && !library.continueListening.isEmpty {
                Text("Continue Listening").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(library.continueListening) { episode in continueRow(episode) }
                }
                .padding(.bottom, 4)
            }

            VStack(alignment: .leading, spacing: 5) {
                eyebrow(selectedFeed?.title ?? "All Episodes")
                Text(episodesHeading).font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                if !library.feeds.isEmpty {
                    Text(episodeListDescription)
                        .font(.subheadline).foregroundStyle(muted)
                }
            }

            if selectedFeed != nil { archiveSearch }
            if library.feeds.isEmpty {
                emptyState("Add your first podcast RSS feed.")
            } else if isLoadingArchive {
                ProgressView(archiveQuery.isEmpty ? "Loading episodes..." : "Searching this show’s RSS feed...").tint(accent)
            } else if let archiveError, selectedFeedURL != nil {
                noticeText(archiveError, color: .red)
                Button("Try again") { loadArchive(offset: archive?.nextOffset ?? 0, query: archiveQuery) }
                    .buttonStyle(SecondaryLibraryButton())
            } else if displayedEpisodes.isEmpty {
                emptyState(archiveQuery.isEmpty ? (selectedFeed == nil ? "No episodes published in the last 14 days." : "No episodes found in this feed.") : "No matching episodes in this show’s RSS feed.")
            }

            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(displayedEpisodes) { episode in episodeCard(episode) }
            }

            if selectedFeedURL == nil {
                if let olderError = library.olderError { noticeText(olderError, color: .red) }
                if displayedEpisodes.count < library.combinedEpisodes.count {
                    Button("Show more") { allLimit += 40 }
                        .buttonStyle(SecondaryLibraryButton()).frame(maxWidth: .infinity)
                } else if !library.feeds.isEmpty && library.olderHasMore {
                    Button(library.olderLoading ? "Loading episodes..." : "Load older episodes") {
                        Task { await library.loadOlderEpisodes() }
                    }
                    .buttonStyle(SecondaryLibraryButton())
                    .disabled(library.olderLoading)
                    .frame(maxWidth: .infinity)
                }
            } else if let nextOffset = archive?.nextOffset {
                Button(isLoadingArchive ? "Loading episodes..." : (archiveQuery.isEmpty ? "Load older episodes" : "Show more results")) {
                    loadArchive(offset: nextOffset, query: archiveQuery)
                }
                .buttonStyle(SecondaryLibraryButton())
                .disabled(isLoadingArchive)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var episodesHeading: String {
        if isLoadingArchive && archive == nil { return archiveQuery.isEmpty ? "Loading episodes" : "Searching episodes" }
        let count = selectedFeedURL == nil ? library.combinedEpisodes.count : archive?.totalEpisodes ?? displayedEpisodes.count
        return "\(count) \(archiveQuery.isEmpty ? (count == 1 ? "episode" : "episodes") : (count == 1 ? "result" : "results"))"
    }

    private var episodeListDescription: String {
        if !archiveQuery.isEmpty { return "Results for “\(archiveQuery)”" }
        if selectedFeed != nil { return "Browse this show’s available episodes, newest first." }
        return library.olderEpisodes.isEmpty ? "New episodes from the last 14 days." : "Episodes from your shows, newest first."
    }

    private var archiveSearch: some View {
        HStack(spacing: 8) {
            TextField("Search this show", text: $searchInput)
                .focused($focusedField, equals: .search)
                .submitLabel(.search)
                .onSubmit(searchArchive)
                .libraryField()
            Button("Search", action: searchArchive)
                .buttonStyle(PrimaryLibraryButton())
                .disabled(searchInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoadingArchive)
            if !archiveQuery.isEmpty {
                Button("Clear") { searchInput = ""; loadArchive(offset: 0, query: "") }
                    .buttonStyle(SecondaryLibraryButton())
            }
        }
    }

    private func continueRow(_ episode: PodcastEpisode) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PodcastArt(imageURL: episode.imageUrl ?? episode.showImageUrl, fallback: String((episode.showTitle ?? "Podcast").prefix(2)), size: 44)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(episode.title).font(.subheadline.weight(.heavy)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(episode.showTitle ?? "Podcast") · \(episodeProgress(episode))").font(.caption).foregroundStyle(muted)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                HStack {
                    episodePlayButton(episode)
                    Button("Remove") { library.dismissEpisode(episode) }
                        .buttonStyle(SecondaryLibraryButton())
                        .accessibilityLabel("Remove \(episode.title) from Continue Listening")
                }
            }
        }
        .padding(12)
        .background {
            Button { openDetail(episode) } label: {
                RoundedRectangle(cornerRadius: 18).fill(surface).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("View details for \(episode.title)")
            .accessibilityValue("\(episode.showTitle ?? "Podcast"), \(episodeProgress(episode))")
            .accessibilityIdentifier("episode.continue.detail")
        }
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(border).allowsHitTesting(false) }
    }

    private func episodeCard(_ episode: PodcastEpisode) -> some View {
        Button { openDetail(episode) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    PodcastArt(imageURL: episode.imageUrl ?? episode.showImageUrl, fallback: String((episode.showTitle ?? "Podcast").prefix(2)), size: 62)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(episode.showTitle ?? "Podcast").font(.subheadline.weight(.bold)).foregroundStyle(accent).lineLimit(2)
                        Text(episodeDate(episode.pubDate)).font(.caption).foregroundStyle(muted)
                        Text(episodeProgress(episode)).font(.caption).foregroundStyle(muted)
                        if library.playback[episode.id]?.played == true {
                            Text("Played").font(.caption.weight(.bold)).foregroundStyle(accent)
                        }
                    }
                    Spacer(minLength: 0)
                    Color.clear.frame(width: 46, height: 46)
                }
                Text(episode.title).font(.headline.weight(.bold))
                let description = descriptionText(episode.description)
                if !description.isEmpty {
                    Text(description).font(.subheadline).foregroundStyle(muted).lineLimit(3)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).stroke(border).allowsHitTesting(false) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("View details for \(episode.title)")
        .accessibilityValue("\(episode.showTitle ?? "Podcast"), \(episodeDate(episode.pubDate)), \(episodeProgress(episode))")
        .accessibilityIdentifier("episode.card.detail")
        .overlay(alignment: .topTrailing) {
            episodePlayButton(episode).padding(16)
        }
    }

    private func episodeDetail(_ episode: PodcastEpisode) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Button { detail = nil } label: { Label("Back", systemImage: "arrow.left") }
                .buttonStyle(PrimaryLibraryButton())
            HStack(alignment: .top, spacing: 12) {
                PodcastArt(imageURL: episode.imageUrl ?? episode.showImageUrl, fallback: String((episode.showTitle ?? "Podcast").prefix(2)), size: 76)
                VStack(alignment: .leading, spacing: 6) {
                    eyebrow(episode.showTitle ?? "Podcast")
                    Text(episodeDate(episode.pubDate)).font(.caption).foregroundStyle(muted)
                    Text(episodeProgress(episode)).font(.caption).foregroundStyle(muted)
                    if library.playback[episode.id]?.played == true {
                        Text("Played").font(.caption.weight(.bold)).foregroundStyle(accent)
                    }
                }
                Spacer(minLength: 0)
                episodePlayButton(episode)
            }
            Text(episode.title).font(.title.weight(.heavy)).accessibilityAddTraits(.isHeader)
            let description = descriptionText(episode.description)
            Text(description.isEmpty ? "No description available for this episode." : description)
                .font(.body).foregroundStyle(muted).textSelection(.enabled)
        }
    }

    private func episodePlayButton(_ episode: PodcastEpisode) -> some View {
        let playing = playingEpisodeID == episode.id
        return Button {
            if player.episode?.id == episode.id && player.isPlaying {
                player.togglePlayback()
            } else {
                let record = library.playback[episode.id]
                player.play(episode, from: record?.played == true ? 0 : record?.progress ?? 0)
            }
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.headline).frame(width: 46, height: 46)
        }
        .buttonStyle(PrimaryLibraryButton(compact: true))
        .accessibilityLabel("\(playing ? "Pause" : "Play") \(episode.title)")
        .accessibilityIdentifier("episode.row.playPause")
    }

    private func episodeProgress(_ episode: PodcastEpisode) -> String {
        let record = library.playback[episode.id]
        let progress = record?.progress ?? 0
        let duration = record?.duration ?? parseDuration(episode.duration)
        return "\(formattedTime(progress)) / \(duration > 0 ? formattedTime(duration) : "—") listened"
    }

    private func openDetail(_ episode: PodcastEpisode) {
        focusedField = nil
        showsDetailScrollToTop = false
        detailViewRevision += 1
        detail = episode
        guard episode.description?.isEmpty != false, let feedURL = episode.feedUrl else { return }
        Task {
            if let full = try? await library.fetchEpisode(feedURL: feedURL, id: episode.id), detail?.id == episode.id, detail?.feedUrl == feedURL {
                detail = full
            }
        }
    }

    private func addFeed() {
        focusedField = nil
        let url = feedInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !isAdding else { return }
        isAdding = true
        error = nil
        Task {
            do {
                if let parsedURL = URL(string: url), let link = GoPodEpisodeLink(url: parsedURL) {
                    detail = try await library.fetchEpisode(feedURL: link.feedURL, id: link.episodeID)
                    feedInput = ""
                } else {
                    let savedURL = try await library.addFeed(url: url)
                    feedInput = ""
                    message = "Feed added."
                    selectFeed(savedURL)
                }
            } catch is CancellationError {
                // The library was replaced while the request was in flight.
            } catch { self.error = error.localizedDescription }
            isAdding = false
        }
    }

    private func refreshAll() {
        guard !isRefreshingAll else { return }
        isRefreshingAll = true
        error = nil
        Task {
            let failures = await library.refreshAll()
            if !failures.isEmpty { error = refreshFailureMessage(failures.count) }
            else { message = "Feeds refreshed." }
            isRefreshingAll = false
            if selectedFeedURL != nil { loadArchive(offset: 0, query: archiveQuery) }
        }
    }

    private func refreshFeed(_ feedURL: String) {
        guard !refreshingFeedURLs.contains(feedURL) else { return }
        refreshingFeedURLs.insert(feedURL)
        error = nil
        Task {
            do {
                try await library.refreshFeed(feedURL)
                message = "Feed refreshed."
                if selectedFeedURL == feedURL { loadArchive(offset: 0, query: archiveQuery) }
            } catch { self.error = "Could not refresh this show. Try refreshing again." }
            refreshingFeedURLs.remove(feedURL)
        }
    }

    private func removeFeed(_ feed: PodcastFeed) {
        if player.episode?.feedUrl == feed.feedUrl { player.stop() }
        library.removeFeed(feed.feedUrl)
        if selectedFeedURL == feed.feedUrl { selectFeed(nil) }
        message = "Removed \(feed.title)."
        error = nil
    }

    private func selectFeed(_ feedURL: String?) {
        requestID = UUID()
        selectedFeedURL = feedURL
        searchInput = ""
        archiveQuery = ""
        archive = nil
        archiveError = nil
        isLoadingArchive = false
        allLimit = 40
        if feedURL != nil { loadArchive(offset: 0, query: "") }
    }

    private func searchArchive() {
        focusedField = nil
        let query = searchInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        loadArchive(offset: 0, query: query)
    }

    private func loadArchive(offset: Int, query: String) {
        guard let feedURL = selectedFeedURL else { return }
        let currentRequest = UUID()
        requestID = currentRequest
        isLoadingArchive = true
        archiveError = nil
        if offset == 0 { archive = nil; archiveQuery = query }
        Task {
            do {
                let page = try await library.fetchArchive(feedURL: feedURL, offset: offset, query: query)
                guard requestID == currentRequest else { return }
                if offset > 0, let previous = archive {
                    var combined = previous.episodes
                    var keys = Set(combined.map(\.id))
                    for episode in page.episodes where keys.insert(episode.id).inserted { combined.append(episode) }
                    var merged = page
                    merged.episodes = combined
                    archive = merged
                } else { archive = page }
            } catch {
                guard requestID == currentRequest else { return }
                archiveError = error.localizedDescription
            }
            if requestID == currentRequest { isLoadingArchive = false }
        }
    }

    private func feedEpisodeLabel(_ feed: PodcastFeed) -> String {
        if refreshingFeedURLs.contains(feed.feedUrl) { return "Refreshing..." }
        guard let cached = library.cache[feed.feedUrl] else { return "Not loaded" }
        let count = cached.totalEpisodes ?? cached.episodes.count
        return "\(count) \(count == 1 ? "episode" : "episodes")"
    }

    private func refreshFailureMessage(_ count: Int) -> String {
        "Could not refresh \(count) \(count == 1 ? "show" : "shows"). Try refreshing again."
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption.weight(.heavy)).tracking(0.6).foregroundStyle(accent)
    }

    private func noticeText(_ text: String, color: Color) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
    }

    private func emptyState(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(muted).padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct LibraryOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct DetailOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct PodcastArt: View {
    let imageURL: String?
    let fallback: String
    let size: CGFloat
    private let accent = Color(red: 216 / 255, green: 102 / 255, blue: 1)

    var body: some View {
        AsyncImage(url: imageURL.flatMap(URL.init(string:))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Text(fallback.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(accent.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size > 50 ? 14 : 10))
        .accessibilityHidden(true)
    }
}

struct PrimaryLibraryButton: ButtonStyle {
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.heavy)).foregroundStyle(.white)
            .padding(.horizontal, compact ? 0 : 16)
            .frame(minHeight: compact ? 46 : 50)
            .background(Color(red: 216 / 255, green: 102 / 255, blue: 1).opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: compact ? 14 : 18))
    }
}

private struct SecondaryLibraryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.heavy)).foregroundStyle(.white)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(Color(red: 19 / 255, green: 25 / 255, blue: 34 / 255).opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(red: 42 / 255, green: 53 / 255, blue: 72 / 255)))
    }
}

private extension View {
    @ViewBuilder
    func trackLibraryScroll(onChange: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18, *) {
            self.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 520
            } action: { _, passedThreshold in
                onChange(passedThreshold)
            }
        } else {
            self.coordinateSpace(name: "library-scroll")
                .onPreferenceChange(LibraryOffsetKey.self) { onChange($0 > 520) }
        }
    }

    @ViewBuilder
    func trackDetailScroll(onChange: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18, *) {
            self.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 520
            } action: { _, passedThreshold in
                onChange(passedThreshold)
            }
        } else {
            self.coordinateSpace(name: "detail-scroll")
                .onPreferenceChange(DetailOffsetKey.self) { onChange($0 > 520) }
        }
    }

    func libraryField() -> some View {
        self.padding(.horizontal, 16).frame(minHeight: 52)
            .background(Color(red: 19 / 255, green: 25 / 255, blue: 34 / 255), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(red: 42 / 255, green: 53 / 255, blue: 72 / 255)))
    }
}

func formattedTime(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    let total = Int(max(0, min(seconds, Double(Int.max / 2))))
    if total >= 3600 {
        return "\(total / 3600):" + String(format: "%02d:%02d", total % 3600 / 60, total % 60)
    }
    return "\(total / 60):" + String(format: "%02d", total % 60)
}

private func parseDuration(_ value: String?) -> Double {
    guard let value else { return 0 }
    let parts = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
    guard !parts.isEmpty && parts.count <= 3 else { return 0 }
    let numbers = parts.compactMap { Double($0) }
    guard numbers.count == parts.count, numbers.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return 0 }
    return numbers.reduce(0) { $0 * 60 + $1 }
}

@MainActor private func episodeDate(_ value: String?) -> String {
    guard let value, !value.isEmpty else { return "Unknown date" }
    let date = PodcastLibrary.episodeDate(value)
    return date == .distantPast ? value : date.formatted(date: .abbreviated, time: .omitted)
}

private func descriptionText(_ html: String?) -> String {
    guard let html, !html.isEmpty else { return "" }
    let separated = html.replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|li|h[1-6])>", with: "\n\n", options: .regularExpression)
    let stripped = separated.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
    var decoded = stripped
    let numericEntities = try? NSRegularExpression(pattern: "&#(x[0-9a-f]+|[0-9]+);", options: .caseInsensitive)
    let matches = numericEntities?.matches(in: decoded, range: NSRange(decoded.startIndex..., in: decoded)) ?? []
    for match in matches.reversed() {
        guard let range = Range(match.range, in: decoded), let valueRange = Range(match.range(at: 1), in: decoded) else { continue }
        let value = String(decoded[valueRange])
        let number = value.lowercased().hasPrefix("x") ? UInt32(value.dropFirst(), radix: 16) : UInt32(value)
        if let number, number > 0, let scalar = UnicodeScalar(number) {
            decoded.replaceSubrange(range, with: String(scalar))
        }
    }
    for (entity, character) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " ")] {
        decoded = decoded.replacingOccurrences(of: entity, with: character, options: .caseInsensitive)
    }
    return decoded.replacingOccurrences(of: "[^\\S\\n]+", with: " ", options: .regularExpression)
        .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
        .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
