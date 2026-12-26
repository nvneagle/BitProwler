import Foundation

enum TorrentSortOption: String, CaseIterable, Identifiable, SortOptionable, Codable {
    case name = "Name"
    case progress = "Progress"
    case eta = "ETA"
    case dateAdded = "Date Added"
    case ratio = "Ratio"
    case seeds = "Seeds"
    case downloadSpeed = "Download Speed"
    case uploadSpeed = "Upload Speed"
    case size = "Size"
    case state = "State"

    var id: String { self.rawValue }

    var apiKey: String {
        switch self {
        case .name: return "name"
        case .progress: return "progress"
        case .eta: return "eta"
        case .dateAdded: return "added_on"
        case .ratio: return "ratio"
        case .seeds: return "num_seeds"
        case .downloadSpeed: return "dlspeed"
        case .uploadSpeed: return "upspeed"
        case .size: return "size"
        case .state: return "state"
        }
    }

    var systemImage: String {
        switch self {
        case .name: return "textformat.abc"
        case .progress: return "chart.bar.fill"
        case .eta: return "clock"
        case .dateAdded: return "calendar.badge.plus"
        case .ratio: return "arrow.up.arrow.down.circle"
        case .seeds: return "person.2.fill"
        case .downloadSpeed: return "arrow.down"
        case .uploadSpeed: return "arrow.up"
        case .size: return "tray.full.fill"
        case .state: return "tag.fill"
        }
    }

    /// Natural direction when the option is first picked.
    var defaultAscending: Bool {
        switch self {
        case .name, .eta, .state: return true
        default: return false
        }
    }
}
