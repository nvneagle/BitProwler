import SwiftUI

struct TorrentActionButton: View {
    let title: LocalizedStringKey
    let icon: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.15))
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundColor(color)
                }
                .frame(width: 50, height: 50)
                
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}