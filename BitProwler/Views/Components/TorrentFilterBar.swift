import SwiftUI

/// Horizontally scrolling status chips (All / Downloading / Seeding / Completed / Paused / Errors) with counts.
struct TorrentFilterBar: View {
    @ObservedObject var viewModel: TorrentsViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TorrentStatusFilter.allCases) { filter in
                        chip(for: filter)
                            .id(filter)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .onChange(of: viewModel.statusFilter) { newValue in
                withAnimation { proxy.scrollTo(newValue, anchor: .center) }
            }
        }
        .background(Color(.systemBackground))
    }

    private func chip(for filter: TorrentStatusFilter) -> some View {
        let isSelected = viewModel.statusFilter == filter
        let count = viewModel.count(for: filter)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                viewModel.statusFilter = filter
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: filter.systemImage)
                    .font(.footnote)
                Text(LocalizedStringKey(filter.rawValue))
                    .font(.subheadline.weight(.medium))
                Text("\(count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(isSelected ? Color.white.opacity(0.25) : Color.secondary.opacity(0.2))
                    )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(isSelected ? .white : .primary)
            .background(
                Capsule().fill(isSelected ? Color.accentColor : Color(.secondarySystemFill))
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("torrent_filter_\(filter.rawValue)")
    }
}

/// Sort option + direction + "hide completed" in one toolbar menu.
struct TorrentSortMenu: View {
    @ObservedObject var viewModel: TorrentsViewModel

    var body: some View {
        Menu {
            Section("Sort by") {
                Picker("Sort by", selection: Binding(
                    get: { viewModel.activeSortOption },
                    set: { viewModel.selectSortOption($0) }
                )) {
                    ForEach(TorrentSortOption.allCases) { option in
                        Label(LocalizedStringKey(option.rawValue), systemImage: option.systemImage)
                            .tag(option)
                    }
                }
                .pickerStyle(.inline)
            }
            Section("Order") {
                Picker("Order", selection: $viewModel.sortAscending) {
                    Label("Ascending", systemImage: "arrow.up").tag(true)
                    Label("Descending", systemImage: "arrow.down").tag(false)
                }
                .pickerStyle(.inline)
            }
            Section {
                Toggle(isOn: $viewModel.hideCompleted) {
                    Label("Hide completed", systemImage: "eye.slash")
                }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: viewModel.activeSortOption.systemImage)
                Image(systemName: viewModel.sortAscending ? "arrow.up" : "arrow.down")
                    .font(.caption2.weight(.bold))
            }
        }
        .accessibilityIdentifier("torrents_sort_menu")
    }
}
