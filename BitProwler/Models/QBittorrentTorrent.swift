import Foundation

struct QBittorrentTorrent: Identifiable, Codable {
    var name: String
    var size: Int64
    var progress: Double
    var downloadSpeed: Int64
    var uploadSpeed: Int64
    var state: String
    var hash: String
    var numSeeds: Int
    var numLeechs: Int
    var ratio: Double
    var eta: Int
    var savePath: String
    var addedOn: Int64
    var completionOn: Int64

    var id: String { hash }

    var isCompleted: Bool { progress >= 1.0 }

    enum CodingKeys: String, CodingKey {
        case name, size, progress, state, hash, ratio, eta
        case downloadSpeed = "dlspeed"
        case uploadSpeed = "upspeed"
        case numSeeds = "num_seeds"
        case numLeechs = "num_leechs"
        case savePath = "save_path"
        case addedOn = "added_on"
        case completionOn = "completion_on"
    }

    init(name: String, size: Int64, progress: Double, downloadSpeed: Int64, uploadSpeed: Int64, state: String, hash: String, numSeeds: Int, numLeechs: Int, ratio: Double, eta: Int, savePath: String, addedOn: Int64 = 0, completionOn: Int64 = 0) {
        self.name = name
        self.size = size
        self.progress = progress
        self.downloadSpeed = downloadSpeed
        self.uploadSpeed = uploadSpeed
        self.state = state
        self.hash = hash
        self.numSeeds = numSeeds
        self.numLeechs = numLeechs
        self.ratio = ratio
        self.eta = eta
        self.savePath = savePath
        self.addedOn = addedOn
        self.completionOn = completionOn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        size = try c.decode(Int64.self, forKey: .size)
        progress = try c.decode(Double.self, forKey: .progress)
        downloadSpeed = try c.decode(Int64.self, forKey: .downloadSpeed)
        uploadSpeed = try c.decode(Int64.self, forKey: .uploadSpeed)
        state = try c.decode(String.self, forKey: .state)
        hash = try c.decode(String.self, forKey: .hash)
        numSeeds = try c.decode(Int.self, forKey: .numSeeds)
        numLeechs = try c.decode(Int.self, forKey: .numLeechs)
        ratio = try c.decode(Double.self, forKey: .ratio)
        eta = try c.decode(Int.self, forKey: .eta)
        savePath = try c.decode(String.self, forKey: .savePath)
        addedOn = try c.decodeIfPresent(Int64.self, forKey: .addedOn) ?? 0
        completionOn = try c.decodeIfPresent(Int64.self, forKey: .completionOn) ?? 0
    }
}
