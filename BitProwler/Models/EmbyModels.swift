import Foundation

struct EmbyConfig: Equatable {
    let url: String
    let apiKey: String

    var isConfigured: Bool {
        !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct EmbyItemsResponse<T: Decodable>: Decodable {
    let items: [T]
    let totalRecordCount: Int?

    enum CodingKeys: String, CodingKey {
        case items = "Items"
        case totalRecordCount = "TotalRecordCount"
    }
}

struct EmbyIndexItem: Identifiable, Decodable, Equatable {
    let id: String
    let name: String
    let originalTitle: String?
    let type: String
    let productionYear: Int?
    let path: String?
    let providerIds: [String: String]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case originalTitle = "OriginalTitle"
        case type = "Type"
        case productionYear = "ProductionYear"
        case path = "Path"
        case providerIds = "ProviderIds"
    }

    var isSeries: Bool {
        type.caseInsensitiveCompare("Series") == .orderedSame
    }

    var tmdbId: String? {
        providerValue(keys: ["Tmdb", "tmdb", "TMDB"])
    }

    var imdbId: String? {
        guard let raw = providerValue(keys: ["Imdb", "imdb", "IMDB"]) else { return nil }
        return raw.lowercased()
    }

    var tvdbId: String? {
        providerValue(keys: ["Tvdb", "tvdb", "TVDB"])
    }

    private func providerValue(keys: [String]) -> String? {
        guard let providerIds else { return nil }
        for key in keys {
            if let value = providerIds[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Extracts the library folder name (e.g. "MoviesWR" from "/media/MoviesWR/Movie (2025)/file.mkv").
    var libraryFolderName: String? {
        EmbyPathHelper.libraryFolderName(from: path, isSeries: isSeries)
    }
}

struct EmbyItemDetail: Identifiable, Decodable {
    let id: String
    let name: String
    let originalTitle: String?
    let type: String
    let productionYear: Int?
    let path: String?
    let mediaSources: [EmbyMediaSource]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case originalTitle = "OriginalTitle"
        case type = "Type"
        case productionYear = "ProductionYear"
        case path = "Path"
        case mediaSources = "MediaSources"
    }
}

struct EmbyMediaSource: Identifiable, Decodable {
    let id: String?
    let name: String?
    let path: String?
    let size: Int64?
    let container: String?
    let mediaStreams: [EmbyMediaStream]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case path = "Path"
        case size = "Size"
        case container = "Container"
        case mediaStreams = "MediaStreams"
    }

    var stableId: String {
        id ?? path ?? name ?? UUID().uuidString
    }

    var videoStream: EmbyMediaStream? {
        mediaStreams?.first(where: { $0.type?.caseInsensitiveCompare("Video") == .orderedSame })
    }

    var audioStreams: [EmbyMediaStream] {
        mediaStreams?.filter { $0.type?.caseInsensitiveCompare("Audio") == .orderedSame } ?? []
    }

    var subtitleStreams: [EmbyMediaStream] {
        mediaStreams?.filter { $0.type?.caseInsensitiveCompare("Subtitle") == .orderedSame } ?? []
    }

    var resolutionLabel: String {
        guard let video = videoStream else { return "Unknown" }
        let width = video.width ?? 0
        let height = video.height ?? 0
        if width >= 3800 || height >= 2100 { return "4K" }
        if width >= 1900 || height >= 1000 { return "1080p" }
        if width >= 1200 || height >= 700 { return "720p" }
        if height > 0 { return "\(height)p" }
        return "SD"
    }

    var hdrBadges: [String] {
        guard let video = videoStream else { return [] }
        var badges: [String] = []
        let combined = [
            video.videoRangeType ?? "",
            video.videoRange ?? "",
            video.displayTitle ?? "",
            video.title ?? ""
        ].joined(separator: " ").uppercased()

        if combined.contains("DOVI") || combined.contains("DOLBY VISION") || combined.contains("DV") {
            badges.append("DV")
        }
        if combined.contains("HDR10+") || combined.contains("HDR10PLUS") {
            badges.append("HDR10+")
        } else if combined.contains("HDR10") {
            badges.append("HDR10")
        } else if combined.contains("HLG") {
            badges.append("HLG")
        } else if combined.contains("HDR") && badges.isEmpty {
            badges.append("HDR")
        }
        return badges
    }

    var videoCodecLabel: String? {
        guard let codec = videoStream?.codec?.uppercased(), !codec.isEmpty else { return nil }
        switch codec {
        case "HEVC", "H265": return "HEVC"
        case "H264", "AVC": return "H.264"
        default: return codec
        }
    }

    var formattedVideoSummary: String {
        var parts = [resolutionLabel]
        parts.append(contentsOf: hdrBadges)
        if let codec = videoCodecLabel {
            parts.append(codec)
        }
        return parts.joined(separator: " • ")
    }

    var formattedAudioTracks: [String] {
        audioStreams.map { stream in
            let lang = EmbyLanguageHelper.shortCode(from: stream.language ?? stream.displayTitle)
            let codec = EmbyLanguageHelper.codecLabel(from: stream)
            let channels = EmbyLanguageHelper.channelLabel(from: stream)
            var detailParts: [String] = []
            if let codec { detailParts.append(codec) }
            if let channels { detailParts.append(channels) }
            if detailParts.isEmpty {
                return lang
            }
            return "\(lang) • \(detailParts.joined(separator: " "))"
        }
    }

    var uniqueSubtitleLanguages: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for stream in subtitleStreams {
            let code = EmbyLanguageHelper.shortCode(from: stream.language ?? stream.displayTitle)
            if !seen.contains(code) {
                seen.insert(code)
                result.append(code)
            }
        }
        return result
    }

    var folderName: String? {
        EmbyPathHelper.libraryFolderName(from: path, isSeries: false)
    }
}

struct EmbyMediaStream: Decodable {
    let type: String?
    let codec: String?
    let language: String?
    let displayTitle: String?
    let title: String?
    let width: Int?
    let height: Int?
    let videoRange: String?
    let videoRangeType: String?
    let channels: Int?
    let channelLayout: String?
    let profile: String?

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case codec = "Codec"
        case language = "Language"
        case displayTitle = "DisplayTitle"
        case title = "Title"
        case width = "Width"
        case height = "Height"
        case videoRange = "VideoRange"
        case videoRangeType = "VideoRangeType"
        case channels = "Channels"
        case channelLayout = "ChannelLayout"
        case profile = "Profile"
    }
}

struct EmbyEpisodeItem: Identifiable, Decodable {
    let id: String
    let name: String?
    let indexNumber: Int?
    let parentIndexNumber: Int?
    let path: String?
    let mediaSources: [EmbyMediaSource]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case indexNumber = "IndexNumber"
        case parentIndexNumber = "ParentIndexNumber"
        case path = "Path"
        case mediaSources = "MediaSources"
    }
}

struct EmbySeasonSummary: Identifiable {
    let seasonNumber: Int
    let episodes: [EmbyEpisodeItem]

    var id: Int { seasonNumber }

    var episodeNumbers: [Int] {
        episodes.compactMap(\.indexNumber).sorted()
    }

    var episodeRangeText: String {
        let nums = Array(Set(episodeNumbers)).sorted()
        guard !nums.isEmpty else { return "\(episodes.count) eps" }
        var ranges: [String] = []
        var start = nums[0]
        var prev = nums[0]
        for n in nums.dropFirst() {
            if n == prev + 1 {
                prev = n
            } else {
                ranges.append(formatRange(start, prev))
                start = n
                prev = n
            }
        }
        ranges.append(formatRange(start, prev))
        return ranges.joined(separator: ", ")
    }

    private func formatRange(_ start: Int, _ end: Int) -> String {
        if start == end {
            return String(format: "E%02d", start)
        }
        return String(format: "E%02d–E%02d", start, end)
    }

    var sampleVideoSummary: String? {
        episodes.compactMap { $0.mediaSources?.first?.formattedVideoSummary }.first
    }

    var uniqueAudioLanguages: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ep in episodes {
            for stream in ep.mediaSources?.first?.audioStreams ?? [] {
                let code = EmbyLanguageHelper.shortCode(from: stream.language ?? stream.displayTitle)
                if !seen.contains(code) {
                    seen.insert(code)
                    result.append(code)
                }
            }
        }
        return result
    }

    var uniqueSubtitleLanguages: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ep in episodes {
            for code in ep.mediaSources?.first?.uniqueSubtitleLanguages ?? [] {
                if !seen.contains(code) {
                    seen.insert(code)
                    result.append(code)
                }
            }
        }
        return result
    }
}

struct EmbyMatch: Identifiable {
    let id = UUID()
    let items: [EmbyIndexItem]
    let parsedSeason: Int?
    let parsedEpisode: Int?

    var primaryItem: EmbyIndexItem { items[0] }
    var isSeries: Bool { primaryItem.isSeries }
}

enum EmbyPathHelper {
    static func libraryFolderName(from path: String?, isSeries: Bool) -> String? {
        guard let path, !path.isEmpty else { return nil }
        let normalized = path.replacingOccurrences(of: "\\", with: "/")
        let components = normalized.split(separator: "/").map(String.init)
        guard components.count >= 2 else { return components.last }

        if isSeries {
            // /media/TV Shows/Show Name (2025) -> "TV Shows"
            return components[components.count - 2]
        } else {
            // /media/MoviesWR/Movie Name (2025)/Movie.mkv -> "MoviesWR"
            // /media/MoviesWR/Movie.mkv -> "MoviesWR"
            if components.count >= 3 {
                let parent = components[components.count - 2]
                let grandParent = components[components.count - 3]
                // If parent looks like a movie folder with a year or matches file stem, use grandParent
                if parent.contains("(") && parent.contains(")") {
                    return grandParent
                }
                return parent
            }
            return components[components.count - 2]
        }
    }
}

enum EmbyLanguageHelper {
    private static let map: [String: String] = [
        "eng": "EN", "english": "EN", "en": "EN",
        "ger": "DE", "deu": "DE", "german": "DE", "deutsch": "DE", "de": "DE",
        "vie": "VI", "vietnamese": "VI", "vi": "VI",
        "fre": "FR", "fra": "FR", "french": "FR", "fr": "FR",
        "spa": "ES", "spanish": "ES", "es": "ES",
        "ita": "IT", "italian": "IT", "it": "IT",
        "jpn": "JA", "japanese": "JA", "ja": "JA",
        "kor": "KO", "korean": "KO", "ko": "KO",
        "chi": "ZH", "zho": "ZH", "chinese": "ZH", "zh": "ZH",
        "rus": "RU", "russian": "RU", "ru": "RU",
        "por": "PT", "portuguese": "PT", "pt": "PT",
        "dut": "NL", "nld": "NL", "dutch": "NL", "nl": "NL",
        "pol": "PL", "polish": "PL", "pl": "PL",
        "und": "UND"
    ]

    static func shortCode(from raw: String?) -> String {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "UND"
        }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let mapped = map[lower] { return mapped }
        if let firstWord = lower.split(separator: " ").first.map(String.init), let mapped = map[firstWord] {
            return mapped
        }
        return String(raw.prefix(3)).uppercased()
    }

    static func codecLabel(from stream: EmbyMediaStream) -> String? {
        let display = (stream.displayTitle ?? "").uppercased()
        let profile = (stream.profile ?? "").uppercased()
        let codec = (stream.codec ?? "").uppercased()

        if display.contains("ATMOS") || profile.contains("ATMOS") {
            if codec.contains("TRUEHD") { return "TrueHD Atmos" }
            if codec.contains("EAC3") { return "EAC3 Atmos" }
            return "Atmos"
        }
        if profile.contains("DTS-HD MA") || display.contains("DTS-HD MA") {
            return "DTS-HD MA"
        }
        if profile.contains("DTS:X") || display.contains("DTS:X") {
            return "DTS:X"
        }
        guard !codec.isEmpty else { return nil }
        switch codec {
        case "EAC3": return "EAC3"
        case "AC3": return "AC3"
        case "TRUEHD": return "TrueHD"
        case "DCA", "DTS": return "DTS"
        case "AAC": return "AAC"
        case "FLAC": return "FLAC"
        case "OPUS": return "Opus"
        default: return codec
        }
    }

    static func channelLabel(from stream: EmbyMediaStream) -> String? {
        if let layout = stream.channelLayout, !layout.isEmpty {
            if layout.contains("7.1") { return "7.1" }
            if layout.contains("5.1") { return "5.1" }
            if layout.lowercased() == "stereo" { return "2.0" }
            if layout.lowercased() == "mono" { return "1.0" }
        }
        if let ch = stream.channels {
            switch ch {
            case 8: return "7.1"
            case 6: return "5.1"
            case 2: return "2.0"
            case 1: return "1.0"
            default: return "\(ch)ch"
            }
        }
        return nil
    }
}
