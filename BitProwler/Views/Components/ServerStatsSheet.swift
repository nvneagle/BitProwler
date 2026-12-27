import SwiftUI

struct ServerStatsSheet: View {
    let apiService: QBittorrentAPIService
    let server: QBittorrentServer?

    @Environment(\.dismiss) private var dismiss
    @State private var stats: QBittorrentServerState?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if server == nil {
                    ContentUnavailableView(
                        "No Server",
                        systemImage: "server.rack",
                        description: Text("Configure a qBittorrent server in Settings.")
                    )
                } else if isLoading && stats == nil {
                    ProgressView("Loading stats...")
                } else if let errorMessage, stats == nil {
                    ContentUnavailableView {
                        Label("Unable to Load Stats", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try Again") {
                            Task { await loadStats() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if let stats {
                    List {
                        Section("Transfer Speed") {
                            statRow(
                                icon: "arrow.down.circle.fill",
                                color: .blue,
                                title: "Download Speed",
                                value: formatSpeed(stats.dlInfoSpeed)
                            )
                            statRow(
                                icon: "arrow.up.circle.fill",
                                color: .green,
                                title: "Upload Speed",
                                value: formatSpeed(stats.upInfoSpeed)
                            )
                        }

                        Section("Storage & Totals") {
                            statRow(
                                icon: "internaldrive.fill",
                                color: .purple,
                                title: "Free Space",
                                value: formatBytes(stats.freeSpaceOnDisk)
                            )
                            statRow(
                                icon: "arrow.down.to.line",
                                color: .blue,
                                title: "Total Download",
                                value: formatBytes(stats.alltimeDl),
                                subtitle: "Session: \(formatBytes(stats.dlInfoData))"
                            )
                            statRow(
                                icon: "arrow.up.to.line",
                                color: .green,
                                title: "Total Upload",
                                value: formatBytes(stats.alltimeUl),
                                subtitle: "Session: \(formatBytes(stats.upInfoData))"
                            )
                            statRow(
                                icon: "arrow.left.arrow.right",
                                color: .orange,
                                title: "Total Ratio",
                                value: stats.globalRatio
                            )
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Server Info")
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
            while !Task.isCancelled {
                await loadStats()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func statRow(
        icon: String,
        color: Color,
        title: String,
        value: String,
        subtitle: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundColor(.primary)
        }
    }

    @MainActor
    private func loadStats() async {
        guard let server else {
            isLoading = false
            return
        }
        do {
            let fetched = try await apiService.getServerState(on: server)
            stats = fetched
            errorMessage = nil
        } catch {
            if stats == nil {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func formatSpeed(_ bytesPerSecond: Int64) -> String {
        "\(formatBytes(bytesPerSecond))/s"
    }
}
