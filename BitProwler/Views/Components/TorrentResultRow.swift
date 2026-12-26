import SwiftUI

struct TorrentResultRow: View {
    let result: TorrentResult
    @State private var showingDetail = false
    @EnvironmentObject var container: AppContainer
    @State private var isAdding = false
    @State private var alertMessage: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(result.title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        StatItem(icon: "arrow.up.circle.fill", value: "\(result.seeders)", color: .green)
                        StatItem(icon: "arrow.down.circle.fill", value: "\(result.leechers)", color: .orange)
                    }
                    if let age = RelativeAge.string(fromPublishDate: result.publishDate) {
                        StatItem(icon: "calendar", value: age, color: .secondary)
                            .accessibilityIdentifier("result_publish_age_\(result.id)")
                    }
                }
                
                Spacer()
                
                Button {
                    Task { await addToQBit() }
                } label: {
                    if isAdding { ProgressView() }
                    else { Label("Add to qBitt", systemImage: "plus.circle.fill").font(.caption.weight(.semibold)) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isAdding || result.primaryDownloadLink == nil)
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    StatItem(icon: "tray.full.fill", value: formatSize(result.size), color: .secondary)
                    
                    Text(result.indexer)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.1))
                        .foregroundColor(.accentColor)
                        .cornerRadius(6)
                }
            }
            .font(.footnote)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(10)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .contentShape(Rectangle())
        .onTapGesture {
            showingDetail = true
        }
        .sheet(isPresented: $showingDetail) {
            let viewModel = TorrentDetailViewModel(
                result: result,
                qbittorrentManager: container.qbittorrentManager,
                apiService: container.qbittorrentService
            )
            TorrentDetailView(result: result, viewModel: viewModel)
        }
        .alert("qBittorrent", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(alertMessage ?? "") }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("torrent_result_row_\(result.id)")
    }
    
    private func addToQBit() async {
        guard let server = container.qbittorrentManager.activeServer, let url = result.primaryDownloadLink else {
            alertMessage = "No qBittorrent server configured."
            return
        }
        isAdding = true
        defer { isAdding = false }
        do {
            try await container.qbittorrentService.addTorrent(url: url, on: server)
            alertMessage = "Added to qBittorrent."
        } catch {
            alertMessage = "Failed: \(error.localizedDescription)"
        }
    }

    private func formatSize(_ size: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }
}