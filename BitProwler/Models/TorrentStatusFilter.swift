import Foundation

enum TorrentStatusFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case downloading = "Downloading"
    case seeding = "Seeding"
    case completed = "Completed"
    case paused = "Paused"
    case errored = "Errors"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .all: return "tray.full"
        case .downloading: return "arrow.down.circle"
        case .seeding: return "arrow.up.circle"
        case .completed: return "checkmark.circle"
        case .paused: return "pause.circle"
        case .errored: return "exclamationmark.triangle"
        }
    }

    func matches(_ torrent: QBittorrentTorrent) -> Bool {
        let state = TorrentState(from: torrent.state)
        switch self {
        case .all:
            return true
        case .downloading:
            switch state {
            case .downloading, .forcedDL, .stalledDL, .queuedDL, .metaDL, .checkingDL: return true
            default: return false
            }
        case .seeding:
            switch state {
            case .uploading, .forcedUP, .stalledUP, .queuedUP, .checkingUP: return true
            default: return false
            }
        case .completed:
            return torrent.isCompleted
        case .paused:
            return state.isPaused
        case .errored:
            return state == .error || state == .missingFiles
        }
    }
}
