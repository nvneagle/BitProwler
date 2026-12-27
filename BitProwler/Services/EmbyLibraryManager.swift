import Foundation
import Combine

@MainActor
final class EmbyLibraryManager: ObservableObject {
    @Published var serverURL: String
    @Published var apiKey: String
    @Published private(set) var items: [EmbyIndexItem] = []
    @Published private(set) var isIndexing = false
    @Published private(set) var hasLoadedIndex = false
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var lastError: String?

    let service: EmbyService
    private let keychainService: KeychainProtocol
    private let userDefaults: UserDefaults

    private let urlKey = "embyServerURL"
    private let apiKeyKeychainKey = "embyServerApiKey"
    private let apiKeyFallbackKey = "embyServerApiKeyFallback"

    // Fast lookup tables
    private var byTmdbId: [String: [EmbyIndexItem]] = [:]
    private var byImdbId: [String: [EmbyIndexItem]] = [:]
    private var byTvdbId: [String: [EmbyIndexItem]] = [:]
    private var byNormalizedTitle: [String: [EmbyIndexItem]] = [:]
    private var byCompactTitle: [String: [EmbyIndexItem]] = [:]
    private var byYear: [Int: [(item: EmbyIndexItem, normTitle: String)]] = [:]

    var config: EmbyConfig {
        EmbyConfig(url: serverURL, apiKey: apiKey)
    }

    var isConfigured: Bool {
        config.isConfigured
    }

    var movieCount: Int {
        items.filter { !$0.isSeries }.count
    }

    var seriesCount: Int {
        items.filter { $0.isSeries }.count
    }

    init(
        service: EmbyService = EmbyService(),
        keychainService: KeychainProtocol,
        userDefaults: UserDefaults = .standard
    ) {
        self.service = service
        self.keychainService = keychainService
        self.userDefaults = userDefaults

        self.serverURL = userDefaults.string(forKey: urlKey) ?? ""
        self.apiKey = keychainService.get(key: apiKeyKeychainKey)
            ?? userDefaults.string(forKey: apiKeyFallbackKey)
            ?? ""

        if isConfigured {
            Task { await refreshIndex() }
        }
    }

    func saveConfiguration(url: String, apiKey: String) async {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        self.serverURL = trimmedURL
        self.apiKey = trimmedKey

        userDefaults.set(trimmedURL, forKey: urlKey)
        do {
            try keychainService.save(key: apiKeyKeychainKey, value: trimmedKey)
            userDefaults.removeObject(forKey: apiKeyFallbackKey)
        } catch {
            userDefaults.set(trimmedKey, forKey: apiKeyFallbackKey)
        }

        if isConfigured {
            await refreshIndex()
        } else {
            clearIndex()
        }
    }

    func removeConfiguration() {
        serverURL = ""
        apiKey = ""
        userDefaults.removeObject(forKey: urlKey)
        userDefaults.removeObject(forKey: apiKeyFallbackKey)
        try? keychainService.delete(key: apiKeyKeychainKey)
        clearIndex()
    }

    private func clearIndex() {
        items = []
        hasLoadedIndex = false
        lastSyncDate = nil
        lastError = nil
        byTmdbId = [:]
        byImdbId = [:]
        byTvdbId = [:]
        byNormalizedTitle = [:]
        byCompactTitle = [:]
        byYear = [:]
    }

    func refreshIndex() async {
        guard isConfigured else { return }
        isIndexing = true
        lastError = nil
        defer { isIndexing = false }

        do {
            let fetched = try await service.fetchLibraryIndex(config: config)
            items = fetched
            rebuildLookupTables(from: fetched)
            hasLoadedIndex = true
            lastSyncDate = Date()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func rebuildLookupTables(from items: [EmbyIndexItem]) {
        var tmdb: [String: [EmbyIndexItem]] = [:]
        var imdb: [String: [EmbyIndexItem]] = [:]
        var tvdb: [String: [EmbyIndexItem]] = [:]
        var titles: [String: [EmbyIndexItem]] = [:]
        var compactTitles: [String: [EmbyIndexItem]] = [:]
        var yearBuckets: [Int: [(item: EmbyIndexItem, normTitle: String)]] = [:]

        func indexTitle(_ raw: String, item: EmbyIndexItem) {
            let norm = ReleaseTitleParser.normalize(raw)
            guard !norm.isEmpty else { return }
            if !(titles[norm]?.contains(where: { $0.id == item.id }) ?? false) {
                titles[norm, default: []].append(item)
            }
            let compact = ReleaseTitleParser.compact(norm)
            if compact.count >= 4 && !(compactTitles[compact]?.contains(where: { $0.id == item.id }) ?? false) {
                compactTitles[compact, default: []].append(item)
            }
            if let year = item.productionYear, norm.count >= 5 {
                yearBuckets[year, default: []].append((item: item, normTitle: norm))
            }
        }

        for item in items {
            if let id = item.tmdbId {
                tmdb[id, default: []].append(item)
            }
            if let id = item.imdbId {
                imdb[id, default: []].append(item)
            }
            if let id = item.tvdbId {
                tvdb[id, default: []].append(item)
            }
            indexTitle(item.name, item: item)
            if let original = item.originalTitle, original != item.name {
                indexTitle(original, item: item)
            }
        }

        byTmdbId = tmdb
        byImdbId = imdb
        byTvdbId = tvdb
        byNormalizedTitle = titles
        byCompactTitle = compactTitles
        byYear = yearBuckets
    }

    func match(for result: TorrentResult) -> EmbyMatch? {
        guard hasLoadedIndex, !items.isEmpty else { return nil }

        let parsed = ReleaseTitleParser.parse(result.title)

        // 1. TMDB ID match
        if let tmdbId = result.tmdbId, tmdbId > 0, let found = byTmdbId[String(tmdbId)], !found.isEmpty {
            return EmbyMatch(items: found, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
        }

        // 2. IMDb ID match
        if let imdbId = result.formattedImdbId, let found = byImdbId[imdbId], !found.isEmpty {
            return EmbyMatch(items: found, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
        }

        // 3. TVDB ID match
        if let tvdbId = result.tvdbId, tvdbId > 0, let found = byTvdbId[String(tvdbId)], !found.isEmpty {
            return EmbyMatch(items: found, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
        }

        // 4. Title + Year fallback across all parsed candidates (primary, bilingual splits, parenthesized titles)
        for candidate in parsed.candidateTitles {
            let candidates = byNormalizedTitle[candidate]
                ?? {
                    let compact = ReleaseTitleParser.compact(candidate)
                    return compact.count >= 4 ? byCompactTitle[compact] : nil
                }()

            guard let candidates, !candidates.isEmpty else { continue }

            // If torrent has a season/episode marker, prefer Series
            let typeFiltered: [EmbyIndexItem]
            if parsed.season != nil {
                let seriesOnly = candidates.filter(\.isSeries)
                typeFiltered = seriesOnly.isEmpty ? candidates : seriesOnly
            } else {
                typeFiltered = candidates
            }

            if let torrentYear = parsed.year {
                let exactYear = typeFiltered.filter { $0.productionYear == torrentYear }
                if !exactYear.isEmpty {
                    return EmbyMatch(items: exactYear, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
                }
                let closeYear = typeFiltered.filter {
                    guard let y = $0.productionYear else { return false }
                    return abs(y - torrentYear) <= 1
                }
                if !closeYear.isEmpty {
                    return EmbyMatch(items: closeYear, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
                }
                continue
            }

            return EmbyMatch(items: typeFiltered, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
        }

        // 5. Year-scoped fallback (only when a year is present and stages 1-4 didn't match):
        //    a) whole-word substring match anywhere in the full normalized torrent title
        //    b) 1-character typo tolerance on candidate titles (length >= 6)
        if let torrentYear = parsed.year {
            let paddedFull = " \(ReleaseTitleParser.normalize(result.title)) "
            let yearsToCheck = [torrentYear, torrentYear - 1, torrentYear + 1]

            for year in yearsToCheck {
                guard let bucket = byYear[year], !bucket.isEmpty else { continue }
                let filteredBucket: [(item: EmbyIndexItem, normTitle: String)]
                if parsed.season != nil {
                    let seriesOnly = bucket.filter { $0.item.isSeries }
                    filteredBucket = seriesOnly.isEmpty ? bucket : seriesOnly
                } else {
                    filteredBucket = bucket
                }

                // 5a. Whole-word substring anywhere in the torrent title (prefer longest title match)
                var bestLength = 0
                var substringMatches: [EmbyIndexItem] = []
                for entry in filteredBucket {
                    guard entry.normTitle.count >= 5 else { continue }
                    if paddedFull.contains(" \(entry.normTitle) ") {
                        if entry.normTitle.count > bestLength {
                            bestLength = entry.normTitle.count
                            substringMatches = [entry.item]
                        } else if entry.normTitle.count == bestLength,
                                  !substringMatches.contains(where: { $0.id == entry.item.id }) {
                            substringMatches.append(entry.item)
                        }
                    }
                }
                if !substringMatches.isEmpty {
                    return EmbyMatch(items: substringMatches, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
                }

                // 5b. 1-character typo tolerance (e.g. "Ender's Games" vs "Ender's Game")
                var typoMatches: [EmbyIndexItem] = []
                for candidate in parsed.candidateTitles where candidate.count >= 6 {
                    for entry in filteredBucket where entry.normTitle.count >= 6 {
                        if ReleaseTitleParser.isWithinOneEdit(candidate, entry.normTitle),
                           !typoMatches.contains(where: { $0.id == entry.item.id }) {
                            typoMatches.append(entry.item)
                        }
                    }
                }
                if !typoMatches.isEmpty {
                    return EmbyMatch(items: typoMatches, parsedSeason: parsed.season, parsedEpisode: parsed.episode)
                }
            }
        }

        return nil
    }
}

struct ParsedReleaseTitle {
    let candidateTitles: [String]
    let year: Int?
    let season: Int?
    let episode: Int?
}

enum ReleaseTitleParser {
    private static let seasonEpisodeRegex = try! NSRegularExpression(
        pattern: #"(?i)\bS(\d{1,2})(?:E(\d{1,3}))?\b"#,
        options: []
    )
    private static let altSeasonRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:Season|Staffel|Saison)[\s._-]*(\d{1,2})\b"#,
        options: []
    )
    private static let yearRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s._(\[-])((?:19|20)\d{2})(?:$|[\s._)\]-])"#,
        options: []
    )
    private static let stopTokensRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(2160p|1080p|720p|480p|4k|uhd|hdr|hdr10|hdr10plus|dv|dovi|webrip|web-dl|webdl|bluray|blu-ray|bdrip|brrip|remux|hdtv|dvdrip|multi|german|french|vff|vf2|vfq|truefrench|subfrench|english|vietnamese|vie|dl|dubbed|repack|proper|unrated|extended|directors|imax|x264|x265|h264|h265|hevc|avc|ddp|eac3|ac3|dts|truehd|atmos|10bit|complete|integrale)\b"#,
        options: []
    )
    private static let parenRegex = try! NSRegularExpression(
        pattern: #"\(([^()]{2,80})\)"#,
        options: []
    )

    static func parse(_ rawTitle: String) -> ParsedReleaseTitle {
        let nsTitle = rawTitle as NSString
        let fullRange = NSRange(location: 0, length: nsTitle.length)

        var cutIndex = nsTitle.length
        var season: Int?
        var episode: Int?
        var year: Int?

        if let match = seasonEpisodeRegex.firstMatch(in: rawTitle, range: fullRange) {
            cutIndex = min(cutIndex, match.range.location)
            if match.range(at: 1).location != NSNotFound {
                season = Int(nsTitle.substring(with: match.range(at: 1)))
            }
            if match.range(at: 2).location != NSNotFound {
                episode = Int(nsTitle.substring(with: match.range(at: 2)))
            }
        } else if let match = altSeasonRegex.firstMatch(in: rawTitle, range: fullRange) {
            cutIndex = min(cutIndex, match.range.location)
            if match.range(at: 1).location != NSNotFound {
                season = Int(nsTitle.substring(with: match.range(at: 1)))
            }
        }

        // Find the last valid year before quality tags
        let yearMatches = yearRegex.matches(in: rawTitle, range: fullRange)
        for match in yearMatches {
            let yearRange = match.range(at: 1)
            if yearRange.location > 0, let parsedYear = Int(nsTitle.substring(with: yearRange)),
               (1920...2035).contains(parsedYear) {
                year = parsedYear
                if match.range.location < cutIndex {
                    cutIndex = match.range.location
                }
            }
        }

        if let stopMatch = stopTokensRegex.firstMatch(in: rawTitle, range: fullRange) {
            if stopMatch.range.location < cutIndex {
                cutIndex = stopMatch.range.location
            }
        }

        let titlePrefix = cutIndex > 0 ? nsTitle.substring(to: cutIndex) : rawTitle

        var candidates: [String] = []
        var seen = Set<String>()
        func addCandidate(_ raw: String) {
            let norm = normalize(raw)
            guard norm.count >= 2, !seen.contains(norm) else { return }
            // Skip pure years like "2013"
            if norm.allSatisfy(\.isNumber) { return }
            seen.insert(norm)
            candidates.append(norm)
        }

        // 1. Full prefix
        addCandidate(titlePrefix)

        // 2. Bilingual / dual title splits ("La stratégie Ender - Ender's game" or "A / B")
        for separator in [" - ", " / ", " | "] {
            if titlePrefix.contains(separator) {
                for part in titlePrefix.components(separatedBy: separator) {
                    addCandidate(part)
                }
            }
        }

        // 3. Parenthesized alternate titles anywhere in the release name (e.g. "(Ender's Game)")
        let parenMatches = parenRegex.matches(in: rawTitle, range: fullRange)
        for match in parenMatches {
            let inner = nsTitle.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            addCandidate(inner)
        }

        return ParsedReleaseTitle(
            candidateTitles: candidates,
            year: year,
            season: season,
            episode: episode
        )
    }

    static func normalize(_ input: String) -> String {
        let stripped = input
            .replacingOccurrences(of: "\\'", with: "")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "\u{2018}", with: "")
            .replacingOccurrences(of: "`", with: "")
        let folded = stripped
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "&", with: " and ")
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    static func compact(_ normalized: String) -> String {
        normalized.replacingOccurrences(of: " ", with: "")
    }

    /// Returns true if two strings differ by at most 1 insertion, deletion, or substitution.
    static func isWithinOneEdit(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return true }
        let a = Array(lhs)
        let b = Array(rhs)
        let diff = abs(a.count - b.count)
        guard diff <= 1 else { return false }

        var i = 0
        var j = 0
        var edits = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] {
                i += 1
                j += 1
            } else {
                edits += 1
                if edits > 1 { return false }
                if a.count > b.count {
                    i += 1
                } else if b.count > a.count {
                    j += 1
                } else {
                    i += 1
                    j += 1
                }
            }
        }
        if i < a.count || j < b.count {
            edits += 1
        }
        return edits <= 1
    }
}
