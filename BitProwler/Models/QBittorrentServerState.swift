import Foundation

struct QBittorrentMainDataResponse: Decodable {
    let serverState: QBittorrentServerState?

    enum CodingKeys: String, CodingKey {
        case serverState = "server_state"
    }
}

struct QBittorrentServerState: Decodable, Equatable {
    let dlInfoSpeed: Int64
    let upInfoSpeed: Int64
    let dlInfoData: Int64
    let upInfoData: Int64
    let alltimeDl: Int64
    let alltimeUl: Int64
    let globalRatio: String
    let freeSpaceOnDisk: Int64

    enum CodingKeys: String, CodingKey {
        case dlInfoSpeed = "dl_info_speed"
        case upInfoSpeed = "up_info_speed"
        case dlInfoData = "dl_info_data"
        case upInfoData = "up_info_data"
        case alltimeDl = "alltime_dl"
        case alltimeUl = "alltime_ul"
        case globalRatio = "global_ratio"
        case freeSpaceOnDisk = "free_space_on_disk"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dlInfoSpeed = (try? container.decode(Int64.self, forKey: .dlInfoSpeed)) ?? 0
        upInfoSpeed = (try? container.decode(Int64.self, forKey: .upInfoSpeed)) ?? 0
        dlInfoData = (try? container.decode(Int64.self, forKey: .dlInfoData)) ?? 0
        upInfoData = (try? container.decode(Int64.self, forKey: .upInfoData)) ?? 0
        alltimeDl = (try? container.decode(Int64.self, forKey: .alltimeDl)) ?? 0
        alltimeUl = (try? container.decode(Int64.self, forKey: .alltimeUl)) ?? 0
        if let ratioStr = try? container.decode(String.self, forKey: .globalRatio) {
            globalRatio = ratioStr
        } else if let ratioNum = try? container.decode(Double.self, forKey: .globalRatio) {
            globalRatio = String(format: "%.2f", ratioNum)
        } else {
            globalRatio = "—"
        }
        freeSpaceOnDisk = (try? container.decode(Int64.self, forKey: .freeSpaceOnDisk)) ?? 0
    }
}
