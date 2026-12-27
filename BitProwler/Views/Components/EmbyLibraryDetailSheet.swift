import SwiftUI

struct EmbyLibraryDetailSheet: View {
    let match: EmbyMatch
    let torrentTitle: String

    @EnvironmentObject var embyManager: EmbyLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var movieDetails: [EmbyItemDetail] = []
    @State private var seasons: [EmbySeasonSummary] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading Emby details...")
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label("Unable to Load Details", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try Again") {
                            Task { await loadDetails() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if match.isSeries {
                    seriesContent
                } else {
                    movieContent
                }
            }
            .navigationTitle("In Emby Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            await loadDetails()
        }
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(match.primaryItem.name)
                            .font(.headline)
                        HStack(spacing: 8) {
                            if let year = match.primaryItem.productionYear {
                                Text(String(year))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Text(match.isSeries ? "TV Show" : "Movie")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.15))
                                .foregroundColor(.green)
                                .cornerRadius(5)
                            if let folder = match.primaryItem.libraryFolderName {
                                Label(folder, systemImage: "folder.fill")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var movieContent: some View {
        List {
            headerSection

            let allSources: [(item: EmbyItemDetail, source: EmbyMediaSource)] = movieDetails.flatMap { detail in
                (detail.mediaSources ?? []).map { (detail, $0) }
            }

            if allSources.isEmpty {
                Section("Files") {
                    Text("No media stream details reported by Emby.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            } else {
                ForEach(Array(allSources.enumerated()), id: \.offset) { index, entry in
                    let source = entry.source
                    Section(allSources.count > 1 ? "Version \(index + 1)" : "Media Info") {
                        detailRow(icon: "tv.fill", color: .blue, title: "Video", value: source.formattedVideoSummary)

                        if let size = source.size, size > 0 {
                            detailRow(icon: "internaldrive.fill", color: .purple, title: "File Size", value: formatBytes(size))
                        }

                        if let folder = source.folderName ?? entry.item.path.flatMap({ EmbyPathHelper.libraryFolderName(from: $0, isSeries: false) }) {
                            VStack(alignment: .leading, spacing: 4) {
                                detailRow(icon: "folder.fill", color: .orange, title: "Folder", value: folder)
                                if let fullPath = source.path ?? entry.item.path {
                                    Text(fullPath)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(2)
                                }
                            }
                        }

                        if !source.formattedAudioTracks.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Audio Tracks", systemImage: "speaker.wave.2.fill")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                ForEach(Array(source.formattedAudioTracks.enumerated()), id: \.offset) { _, track in
                                    Text(track)
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.accentColor.opacity(0.12))
                                        .foregroundColor(.accentColor)
                                        .cornerRadius(6)
                                }
                            }
                            .padding(.vertical, 2)
                        }

                        if !source.uniqueSubtitleLanguages.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Subtitles", systemImage: "captions.bubble.fill")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(source.uniqueSubtitleLanguages, id: \.self) { lang in
                                            Text(lang)
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Color.secondary.opacity(0.15))
                                                .cornerRadius(6)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var seriesContent: some View {
        List {
            headerSection

            if let targetSeason = match.parsedSeason {
                let matchingSeason = seasons.first(where: { $0.seasonNumber == targetSeason })
                let hasTargetEpisode: Bool = {
                    guard let ep = match.parsedEpisode else { return matchingSeason != nil }
                    return matchingSeason?.episodeNumbers.contains(ep) ?? false
                }()

                Section("Torrent Match") {
                    HStack(spacing: 10) {
                        Image(systemName: hasTargetEpisode ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundColor(hasTargetEpisode ? .green : .orange)
                        if let ep = match.parsedEpisode {
                            let label = String(format: "S%02dE%02d", targetSeason, ep)
                            Text(hasTargetEpisode ? "You already have \(label)" : "\(label) is not in your library yet")
                                .font(.subheadline.weight(.medium))
                        } else {
                            let label = String(format: "S%02d", targetSeason)
                            if let matchingSeason {
                                Text("You have \(label) (\(matchingSeason.episodes.count) eps: \(matchingSeason.episodeRangeText))")
                                    .font(.subheadline.weight(.medium))
                            } else {
                                Text("\(label) is not in your library yet")
                                    .font(.subheadline.weight(.medium))
                            }
                        }
                    }
                }
            }

            Section("Owned Seasons (\(seasons.count))") {
                if seasons.isEmpty {
                    Text("No episodes found in Emby.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(seasons) { season in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(season.seasonNumber == 0 ? "Specials" : String(format: "Season %02d", season.seasonNumber))
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(season.episodes.count) eps (\(season.episodeRangeText))")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.secondary)
                            }

                            if let video = season.sampleVideoSummary {
                                Text(video)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }

                            HStack(spacing: 12) {
                                if !season.uniqueAudioLanguages.isEmpty {
                                    Label(season.uniqueAudioLanguages.joined(separator: ", "), systemImage: "speaker.wave.2.fill")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                if !season.uniqueSubtitleLanguages.isEmpty {
                                    Label(season.uniqueSubtitleLanguages.joined(separator: ", "), systemImage: "captions.bubble.fill")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func detailRow(icon: String, color: Color, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 20)
            Text(title)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }

    @MainActor
    private func loadDetails() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if match.isSeries {
                let episodes = try await embyManager.service.fetchSeriesEpisodes(
                    seriesId: match.primaryItem.id,
                    config: embyManager.config
                )
                let grouped = Dictionary(grouping: episodes, by: { $0.parentIndexNumber ?? 0 })
                seasons = grouped
                    .map { EmbySeasonSummary(seasonNumber: $0.key, episodes: $0.value) }
                    .sorted { $0.seasonNumber < $1.seasonNumber }
            } else {
                let ids = match.items.map(\.id)
                movieDetails = try await embyManager.service.fetchItemDetails(
                    itemIds: ids,
                    config: embyManager.config
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
