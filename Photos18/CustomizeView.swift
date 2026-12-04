import SwiftUI

/// "Customize & Reorder" sheet — matches the iOS 18 Photos sheet:
/// Reset (blue, top-left), X (gray circle, top-right), big bold title,
/// gray subtitle, rows with blue checkmark + bold name + drag handle.
struct CustomizeView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var items: [CollectionItem] = [
        CollectionItem(name: "Recent Days", enabled: true),
        CollectionItem(name: "People & Pets", enabled: true),
        CollectionItem(name: "Pinned Collections", enabled: true),
        CollectionItem(name: "Memories", enabled: true),
        CollectionItem(name: "Trips", enabled: true),
        CollectionItem(name: "Albums", enabled: true),
        CollectionItem(name: "Shared Albums", enabled: true),
        CollectionItem(name: "Featured Photos", enabled: true),
        CollectionItem(name: "Media Types", enabled: true),
        CollectionItem(name: "Utilities", enabled: true),
        CollectionItem(name: "Wallpaper Suggestions", enabled: true),
    ]

    struct CollectionItem: Identifiable {
        let id = UUID()
        var name: String
        var enabled: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top row: Reset (left) / X (right)
            HStack {
                Button("Reset") {
                    items = items.map { CollectionItem(name: $0.name, enabled: true) }
                }
                .font(.system(size: 16))
                .foregroundColor(Color(red: 0, green: 0.478, blue: 1))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.gray)
                        .frame(width: 30, height: 30)
                        .background(Color(.systemGray5))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            // Title + subtitle
            Text("Customize & Reorder")
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(.black)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            Text("Reorder or hide collections to personalize your view.")
                .font(.system(size: 15))
                .foregroundColor(.gray)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 10)

            // Rows (drag to reorder, tap checkmark to show/hide)
            List {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        Button {
                            if let index = items.firstIndex(where: { $0.id == item.id }) {
                                items[index].enabled.toggle()
                            }
                        } label: {
                            Image(systemName: item.enabled ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundColor(item.enabled
                                    ? Color(red: 0, green: 0.478, blue: 1)
                                    : Color(.systemGray3))
                        }
                        .buttonStyle(.plain)
                        Text(item.name)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.black)
                        Spacer()
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    }
                    .padding(.vertical, 6)
                    .listRowSeparator(.hidden)
                }
                .onMove { source, destination in
                    items.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, .constant(.active))
        }
        .background(Color.white)
    }
}
