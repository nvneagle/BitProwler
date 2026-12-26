import Foundation
import Combine

@MainActor
class TorrentsViewModel: ObservableObject {
    @Published var torrents: [QBittorrentTorrent] = []
    @Published var isLoading = false
    @Published var error: String?
    
    @Published var searchText = ""
    
    @Published var activeSortOption: TorrentSortOption {
        didSet { saveSortOption() }
    }
    @Published var sortAscending: Bool {
        didSet { userDefaults.set(sortAscending, forKey: sortAscendingKey) }
    }
    @Published var statusFilter: TorrentStatusFilter {
        didSet { userDefaults.set(statusFilter.rawValue, forKey: statusFilterKey) }
    }
    @Published var hideCompleted: Bool {
        didSet { userDefaults.set(hideCompleted, forKey: hideCompletedKey) }
    }
    
    private var timer: Timer?
    private let updateInterval: TimeInterval = 2.0
    private var qbittorrentManager: GenericServerManager<QBittorrentServer>?
    
    private let apiService: QBittorrentAPIService
    private let userDefaults: UserDefaults
    private let sortOptionKey = "torrentsViewSortOption"
    private let sortAscendingKey = "torrentsViewSortAscending"
    private let statusFilterKey = "torrentsViewStatusFilter"
    private let hideCompletedKey = "torrentsViewHideCompleted"
    
    private var searchDebounceTimer: AnyCancellable?
    
    init(apiService: QBittorrentAPIService, userDefaults: UserDefaults = .standard) {
        self.apiService = apiService
        self.userDefaults = userDefaults
        
        let initialSort: TorrentSortOption
        if let savedSortOptionRaw = userDefaults.string(forKey: "torrentsViewSortOption"),
           let savedSortOption = TorrentSortOption(rawValue: savedSortOptionRaw) {
            initialSort = savedSortOption
        } else {
            initialSort = .progress
        }
        self.activeSortOption = initialSort
        if userDefaults.object(forKey: "torrentsViewSortAscending") != nil {
            self.sortAscending = userDefaults.bool(forKey: "torrentsViewSortAscending")
        } else {
            self.sortAscending = initialSort.defaultAscending
        }
        self.statusFilter = userDefaults.string(forKey: "torrentsViewStatusFilter").flatMap(TorrentStatusFilter.init(rawValue:)) ?? .all
        self.hideCompleted = userDefaults.bool(forKey: "torrentsViewHideCompleted")
        
        searchDebounceTimer = $searchText
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { await self?.fetchTorrents() }
            }
    }
    
    func setup(with manager: GenericServerManager<QBittorrentServer>) {
        self.qbittorrentManager = manager
        Task { await fetchTorrents() }
        startTimer()
    }
    
    func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: updateInterval, repeats: true) { [weak self] _ in
            Task { await self?.fetchTorrents(silent: true) }
        }
    }
    
    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    func fetchTorrents(silent: Bool = false) async {
        guard let server = qbittorrentManager?.activeServer else {
            self.error = AppError.serverNotConfigured.errorDescription
            return
        }
        
        if !silent && torrents.isEmpty { isLoading = true }
        
        do {
            let fetchedTorrents = try await apiService.getTorrents(
                on: server,
                filter: searchText,
                sort: nil
            )
            self.torrents = fetchedTorrents
            self.error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        
        if !silent { isLoading = false }
    }
    
    /// Called when the user picks a sort option; resets to that option's natural direction.
    func selectSortOption(_ option: TorrentSortOption) {
        guard option != activeSortOption else { return }
        activeSortOption = option
        sortAscending = option.defaultAscending
    }

    func count(for filter: TorrentStatusFilter) -> Int {
        torrents.filter { filter.matches($0) }.count
    }

    /// Torrents after status filter, "hide completed" and sorting.
    var visibleTorrents: [QBittorrentTorrent] {
        var list = torrents.filter { statusFilter.matches($0) }
        if hideCompleted { list = list.filter { !$0.isCompleted } }
        return sorted(list)
    }

    private func sorted(_ list: [QBittorrentTorrent]) -> [QBittorrentTorrent] {
        let option = activeSortOption
        let ascending = sortAscending
        func cmp<T: Comparable>(_ x: T, _ y: T) -> Int { x < y ? -1 : (x > y ? 1 : 0) }
        func isInfinite(_ eta: Int) -> Bool { eta < 0 || eta >= 8_640_000 }
        return list.sorted { a, b in
            if option == .eta {
                let ia = isInfinite(a.eta), ib = isInfinite(b.eta)
                if ia != ib { return ib }   // unknown ETA always last
            }
            var r: Int
            switch option {
            case .name: r = a.name.localizedStandardCompare(b.name) == .orderedAscending ? -1 : (a.name.localizedStandardCompare(b.name) == .orderedDescending ? 1 : 0)
            case .progress: r = cmp(a.progress, b.progress)
            case .eta: r = cmp(a.eta, b.eta)
            case .dateAdded: r = cmp(a.addedOn, b.addedOn)
            case .ratio: r = cmp(a.ratio, b.ratio)
            case .seeds: r = cmp(a.numSeeds, b.numSeeds)
            case .downloadSpeed: r = cmp(a.downloadSpeed, b.downloadSpeed)
            case .uploadSpeed: r = cmp(a.uploadSpeed, b.uploadSpeed)
            case .size: r = cmp(a.size, b.size)
            case .state: r = cmp(a.state, b.state)
            }
            if r == 0 { return a.name.localizedStandardCompare(b.name) == .orderedAscending }
            return ascending ? r < 0 : r > 0
        }
    }

    private func saveSortOption() {
        userDefaults.set(activeSortOption.rawValue, forKey: sortOptionKey)
    }
}