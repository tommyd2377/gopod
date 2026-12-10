import SwiftUI

@main
struct GoPodApp: App {
    @StateObject private var library: PodcastLibrary
    @StateObject private var player: EpisodePlayer
    @State private var detail: PodcastEpisode?

    init() {
        let library = PodcastLibrary()
        _library = StateObject(wrappedValue: library)
        _player = StateObject(wrappedValue: EpisodePlayer(library: library))
    }

    var body: some Scene {
        WindowGroup {
            LibraryView(library: library, player: player, detail: $detail)
                .preferredColorScheme(.dark)
        }
    }
}

// Existing web links can be pasted into the iPhone app's URL field.
struct GoPodEpisodeLink {
    let feedURL: String
    let episodeID: String

    init?(url: URL) {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https",
              parts.host?.lowercased() == "podcast-app-livid.vercel.app",
              parts.path == "/" || parts.path.isEmpty else { return nil }
        // The web app uses URLSearchParams form encoding (+ means space).
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%20")
        guard let query = parts.queryItems,
              let feed = query.first(where: { $0.name == "feed" })?.value, !feed.isEmpty,
              let id = query.first(where: { $0.name == "episode" })?.value, !id.isEmpty else { return nil }
        feedURL = feed
        episodeID = id
    }
}

struct GoPodPlayerBar: View {
    @ObservedObject var player: EpisodePlayer
    let showsTop: Bool
    let onTop: () -> Void
    let onEpisode: (PodcastEpisode) -> Void
    @State private var scrubPosition: Double?

    private let accent = Color(red: 216 / 255, green: 102 / 255, blue: 1)

    var body: some View {
        if let episode = player.episode {
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Button {
                        onEpisode(episode)
                    } label: {
                        HStack {
                            PodcastArt(imageURL: episode.imageUrl ?? episode.showImageUrl,
                                       fallback: String((episode.showTitle ?? episode.title).prefix(2)), size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(episode.showTitle ?? "GoPod")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(accent)
                                Text(episode.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View details for \(episode.title)")
                    topButton
                        .opacity(showsTop ? 1 : 0)
                        .allowsHitTesting(showsTop)
                        .accessibilityHidden(!showsTop)
                }

                HStack(spacing: 8) {
                    Text(formattedTime(scrubPosition ?? player.position))
                        .accessibilityIdentifier("episode.elapsed")
                    Slider(value: Binding(
                        get: { min(scrubPosition ?? player.position, max(1, player.duration)) },
                        set: { scrubPosition = $0 }
                    ), in: 0...max(1, player.duration), onEditingChanged: { editing in
                        if !editing, let position = scrubPosition {
                            player.seek(to: position)
                            scrubPosition = nil
                        }
                    })
                    .disabled(player.duration <= 0)
                    .accessibilityLabel("Playback position")
                    .accessibilityValue(formattedTime(scrubPosition ?? player.position))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: player.skip(by: 5)
                        case .decrement: player.skip(by: -5)
                        @unknown default: break
                        }
                    }
                    .accessibilityIdentifier("episode.timeline")
                    Text(player.duration > 0 ? formattedTime(player.duration) : "–:––")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

                HStack(spacing: 24) {
                    skipButton(forward: false)
                    Button(action: player.togglePlayback) {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundStyle(.black)
                            .frame(width: 64, height: 44)
                            .background {
                                if #available(iOS 26, *) {
                                    Capsule().fill(.clear)
                                        .glassEffect(.regular.tint(accent).interactive(), in: .capsule)
                                } else {
                                    Capsule().fill(accent)
                                }
                            }
                    }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                    .accessibilityIdentifier("episode.playPause")
                    skipButton(forward: true)
                }
                .buttonStyle(.plain)
                if let error = player.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .tint(accent)
            .background(Color(red: 19 / 255, green: 25 / 255, blue: 34 / 255))
            .overlay(alignment: .top) { Divider() }
            .onChange(of: episode.id) { scrubPosition = nil }
        } else if showsTop || player.errorMessage != nil {
            HStack {
                if let error = player.errorMessage {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
                Spacer(minLength: 0)
                if showsTop { topButton }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private var topButton: some View {
        Button(action: onTop) {
            Label("Top", systemImage: "arrow.up")
        }
        .buttonStyle(PrimaryLibraryButton())
        .accessibilityLabel("Scroll to top")
        .accessibilityIdentifier("scrollToTop")
    }

    private func skipButton(forward: Bool) -> some View {
        Button {
            player.skip(by: forward ? 30 : -30)
        } label: {
            Image(systemName: forward ? "goforward.30" : "gobackward.30")
                .font(.title2).frame(width: 48, height: 44)
        }
        .disabled(player.duration <= 0)
        .accessibilityLabel(forward ? "Forward 30 seconds" : "Back 30 seconds")
        .accessibilityIdentifier(forward ? "episode.forward" : "episode.backward")
    }
}
