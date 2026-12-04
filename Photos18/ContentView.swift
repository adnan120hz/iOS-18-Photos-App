import MapKit
import Photos
import SwiftUI

// MARK: - Thumbnail view (loads a real PHAsset image, gray placeholder while loading)

struct AssetThumbView: View {
    let asset: PHAsset
    let manager: PhotoManager
    let targetSize: CGSize
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.systemGray5)
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .onAppear {
            manager.requestThumbnail(for: asset, targetSize: targetSize) { loaded in
                DispatchQueue.main.async { self.image = loaded }
            }
        }
    }
}

// MARK: - Scroll offset tracking (header turns black once over the white area)

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Main view

struct ContentView: View {
    @StateObject private var manager = PhotoManager()
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false
    @State private var showingCustomize = false
    @State private var showingSearch = false
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var headerOverWhite = false

    private let gridSpacing: CGFloat = 2
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 5)
    }

    private func openDetail(_ asset: PHAsset) {
        selectedAsset = asset
        showingDetail = true
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    // Scroll-offset anchor (top of content)
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ScrollOffsetKey.self,
                            value: proxy.frame(in: .named("photosScroll")).minY
                        )
                    }
                    .frame(height: 0)

                    // ---- Photo grid (Library) ----
                    photoGrid

                    // ---- Collections (white background) ----
                    VStack(alignment: .leading, spacing: 30) {
                        recentDaysSection
                        peoplePetsSection
                        pinnedCollectionsSection
                        memoriesSection
                        tripsSection
                        albumsSection
                        sharedAlbumsSection
                        featuredPhotosSection
                        mediaTypesSection
                        utilitiesSection
                        wallpaperSuggestionsSection

                        customizeButton
                    }
                    .padding(.top, 18)
                    .padding(.bottom, 48)
                    .background(Color.white)
                }
            }
            .coordinateSpace(name: "photosScroll")
            .onPreferenceChange(ScrollOffsetKey.self) { minY in
                // Grid is ~6 rows of square cells; once it has scrolled past the
                // header the header sits over the white collections area.
                let cell = (UIScreen.main.bounds.width - gridSpacing * 4) / 5
                let gridHeight = cell * 6 + gridSpacing * 5
                headerOverWhite = minY < -(gridHeight - 110)
            }

            // ---- Floating header (over the grid) ----
            headerView
        }
        .background(Color.white)
        .sheet(isPresented: $showingCustomize) {
            CustomizeView()
        }
        .sheet(isPresented: $showingSearch) {
            SearchView(manager: manager)
        }
        .fullScreenCover(isPresented: $showingDetail) {
            if let asset = selectedAsset {
                PhotoDetailView(asset: asset, manager: manager)
            }
        }
    }

    // MARK: - Header

    private var headerView: some View {
        let titleColor: Color = headerOverWhite ? .black : .white
        let subColor: Color = headerOverWhite ? .gray : .white.opacity(0.9)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Photos")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(titleColor)
                Text(PhotoManager.itemCountString(manager.assets.count))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(subColor)
            }
            Spacer()
            HStack(spacing: 8) {
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    if !selecting { selectedIDs.removeAll() }
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.black.opacity(0.45))
                .clipShape(Capsule())

                Button {
                    showingSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(Color(red: 0, green: 0.478, blue: 1))
                        .clipShape(Circle())
                }

                Circle()
                    .fill(Color(.systemGray3))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                    )
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 54)
    }

    // MARK: - Photo grid

    private var photoGrid: some View {
        Group {
            if manager.assets.isEmpty {
                // Empty state (access denied / no photos) — never crash.
                ZStack {
                    Color(.systemGray6)
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 36))
                            .foregroundColor(.gray)
                        Text(manager.authorization == .denied || manager.authorization == .restricted
                             ? "Photos access is off. Allow access in Settings to see your library."
                             : "No Photos")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
                .frame(height: 320)
            } else {
                LazyVGrid(columns: columns, spacing: gridSpacing) {
                    ForEach(manager.assets.prefix(30), id: \.localIdentifier) { asset in
                        gridCell(asset)
                    }
                }
            }
        }
    }

    private func gridCell(_ asset: PHAsset) -> some View {
        let cell = (UIScreen.main.bounds.width - gridSpacing * 4) / 5
        return ZStack(alignment: .bottomTrailing) {
            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                .frame(width: cell, height: cell)
            if asset.mediaType == .video {
                Text(PhotoManager.durationString(asset.duration))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                    .padding(4)
            }
            if selecting && selectedIDs.contains(asset.localIdentifier) {
                ZStack {
                    Color.black.opacity(0.25)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.white)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if selecting {
                if selectedIDs.contains(asset.localIdentifier) {
                    selectedIDs.remove(asset.localIdentifier)
                } else {
                    selectedIDs.insert(asset.localIdentifier)
                }
            } else {
                openDetail(asset)
            }
        }
    }

    // MARK: - Section header

    private func sectionHeader(_ title: String, trailing: AnyView? = nil) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.black)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.black)
                .padding(.leading, 2)
            Spacer()
            if let trailing = trailing {
                trailing
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Recent Days

    private var recentDaysSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Recent Days")
            if manager.days.isEmpty {
                emptyRowText
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(manager.days.prefix(8)) { day in
                            if let first = day.assets.first {
                                dayCard(asset: first, label: day.label)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func dayCard(asset: PHAsset, label: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 260, height: 260))
                .frame(width: 112, height: 112)
            Text(label)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onTapGesture { openDetail(asset) }
    }

    // MARK: - People & Pets

    private var peoplePetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("People & Pets")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    // Large group card (first photo)
                    if let group = manager.assets.first {
                        ZStack(alignment: .bottomLeading) {
                            AssetThumbView(asset: group, manager: manager, targetSize: CGSize(width: 480, height: 320))
                                .frame(width: 190, height: 140)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                        .onTapGesture { selectedAsset = group }
                    }
                    // Small portrait cards with names (as in the reference)
                    ForEach(Array(manager.assets.dropFirst().prefix(2).enumerated()), id: \.element.localIdentifier) { index, asset in
                        VStack(spacing: 4) {
                            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                .frame(width: 92, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            Text(index == 0 ? "Amit" : "Maya")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.black)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { openDetail(asset) }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Pinned Collections

    private var pinnedCollectionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Pinned Collections", trailing: AnyView(
                Button("Modify") { showingCustomize = true }
                    .font(.system(size: 15))
                    .foregroundColor(Color(red: 0, green: 0.478, blue: 1))
            ))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    pinnedCard(asset: manager.assets.first, name: "Favorites", icon: "heart.fill")
                    pinnedCard(asset: manager.assets.dropFirst().first, name: "Recently Saved", icon: "arrow.down.to.line")
                    pinnedMapCard
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func pinnedCard(asset: PHAsset?, name: String, icon: String) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                if let asset = asset {
                    AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 260, height: 260))
                        .frame(width: 112, height: 112)
                } else {
                    Color(.systemGray5).frame(width: 112, height: 112)
                }
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                    .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(name)
                .font(.system(size: 12))
                .foregroundColor(.black)
        }
    }

    private var pinnedMapCard: some View {
        VStack(spacing: 6) {
            ZStack {
                MapCardView()
                    .frame(width: 112, height: 112)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Text("Map")
                .font(.system(size: 12))
                .foregroundColor(.black)
        }
    }

    // MARK: - Memories

    private var memoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Memories")
            if let asset = manager.assets.first {
                ZStack(alignment: .bottomLeading) {
                    AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 900, height: 900))
                        .frame(height: 380)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Oakland")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.white)
                        Text("OVER THE YEARS")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1)
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)
                    .padding(16)
                    Image(systemName: "heart")
                        .font(.system(size: 17))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 380)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
                .onTapGesture { openDetail(asset) }
            } else {
                emptyRowText
            }
        }
    }

    // MARK: - Trips

    private var tripsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Trips")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(4).enumerated()), id: \.element.localIdentifier) { _, asset in
                        ZStack(alignment: .bottomLeading) {
                            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 400, height: 300))
                                .frame(width: 170, height: 120)
                            Text("Trip")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                                .padding(8)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                        .onTapGesture { openDetail(asset) }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Albums

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Albums")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    if manager.albums.isEmpty {
                        // Fallback cards from the library (no user albums yet)
                        albumCard(asset: manager.assets.first, name: "Family Weekend", count: manager.assets.count)
                        albumCard(asset: manager.assets.dropFirst().first, name: "Beach", count: max(manager.assets.count / 2, 0))
                    } else {
                        ForEach(manager.albums, id: \.localIdentifier) { collection in
                            let fetch = PHAsset.fetchAssets(in: collection, options: nil)
                            let first = fetch.firstObject
                            albumCard(asset: first, name: collection.localizedTitle ?? "Album", count: fetch.count)
                        }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func albumCard(asset: PHAsset?, name: String, count: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let asset = asset {
                AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 420, height: 300))
                    .frame(width: 190, height: 130)
            } else {
                Color(.systemGray5).frame(width: 190, height: 130)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Text("\(count)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.9))
            }
            .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onTapGesture { if let asset = asset { openDetail(asset) } }
    }

    // MARK: - Shared Albums

    private var sharedAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Shared Albums")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    if manager.sharedAlbums.isEmpty {
                        albumCard(asset: manager.assets.dropFirst(2).first, name: "Shared Album", count: 0)
                    } else {
                        ForEach(manager.sharedAlbums, id: \.localIdentifier) { collection in
                            let fetch = PHAsset.fetchAssets(in: collection, options: nil)
                            albumCard(asset: fetch.firstObject, name: collection.localizedTitle ?? "Shared Album", count: fetch.count)
                        }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Featured Photos

    private var featuredPhotosSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Featured Photos")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(5).enumerated()), id: \.element.localIdentifier) { _, asset in
                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 500, height: 500))
                            .frame(width: 220, height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                            .onTapGesture { openDetail(asset) }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Media Types

    private var mediaTypesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Media Types")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    mediaTypeCard(name: "Videos", asset: manager.firstAsset { $0.mediaType == .video })
                    mediaTypeCard(name: "Selfies", asset: manager.assets.first)
                    mediaTypeCard(name: "Live Photos", asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoLive) })
                    mediaTypeCard(name: "Portrait", asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoDepthEffect) })
                    mediaTypeCard(name: "Panoramas", asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoPanorama) })
                    mediaTypeCard(name: "Slo-mo", asset: manager.firstAsset { $0.mediaSubtypes.contains(.videoHighFrameRate) })
                    mediaTypeCard(name: "Screenshots", asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoScreenshot) })
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func mediaTypeCard(name: String, asset: PHAsset?) -> some View {
        VStack(spacing: 6) {
            ZStack {
                if let asset = asset {
                    AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 260, height: 260))
                        .frame(width: 112, height: 112)
                } else {
                    Color(.systemGray5).frame(width: 112, height: 112)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(name)
                .font(.system(size: 12))
                .foregroundColor(.black)
        }
        .contentShape(Rectangle())
        .onTapGesture { if let asset = asset { openDetail(asset) } }
    }

    // MARK: - Utilities

    private var utilitiesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Utilities")
            VStack(spacing: 0) {
                utilityRow(icon: "eye.slash", name: "Hidden", locked: true)
                utilityRow(icon: "trash", name: "Recently Deleted", locked: true)
                utilityRow(icon: "square.on.square", name: "Duplicates", count: nil)
                utilityRow(icon: "receipt", name: "Receipts", count: nil)
                utilityRow(icon: "doc.text", name: "Recently Saved", count: nil)
                utilityRow(icon: "clock", name: "Recently Viewed", count: nil)
                utilityRow(icon: "map", name: "Map", count: nil)
            }
            .padding(.horizontal, 16)
        }
    }

    private func utilityRow(icon: String, name: String, locked: Bool = false, count: Int? = nil) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
                    .frame(width: 24)
                Text(name)
                    .font(.system(size: 16))
                    .foregroundColor(.black)
                Spacer()
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                if let count = count {
                    Text("\(count)")
                        .font(.system(size: 15))
                        .foregroundColor(.gray)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.gray)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            Divider().padding(.leading, 40)
        }
    }

    // MARK: - Wallpaper Suggestions

    private var wallpaperSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Wallpaper Suggestions")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(3).enumerated()), id: \.element.localIdentifier) { _, asset in
                        ZStack(alignment: .top) {
                            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 300, height: 560))
                                .frame(width: 120, height: 210)
                            Text("09:41")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                                .padding(.top, 14)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .contentShape(Rectangle())
                        .onTapGesture { openDetail(asset) }
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Customize button

    private var customizeButton: some View {
        Button {
            showingCustomize = true
        } label: {
            HStack {
                Spacer()
                Text("Customize & Reorder")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(red: 0, green: 0.478, blue: 1))
                Spacer()
            }
            .padding(.vertical, 14)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var emptyRowText: some View {
        Text("No photos yet")
            .font(.system(size: 14))
            .foregroundColor(.gray)
            .padding(.horizontal, 16)
    }
}

// MARK: - Small live map for the "Map" pinned card

struct MapCardView: View {
    @State private var position = MapCameraPosition.region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
        )
    )

    var body: some View {
        Map(position: $position)
            .disabled(true)
    }
}

// MARK: - Search

struct SearchView: View {
    @ObservedObject var manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [PHAsset] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return Array(manager.assets.prefix(60)) }
        return manager.assets.filter { asset in
            if text.contains("video") && asset.mediaType == .video { return true }
            if text.contains("screenshot") && asset.mediaSubtypes.contains(.photoScreenshot) { return true }
            if text.contains("live") && asset.mediaSubtypes.contains(.photoLive) { return true }
            if text.contains("portrait") && asset.mediaSubtypes.contains(.photoDepthEffect) { return true }
            if text.contains("panorama") && asset.mediaSubtypes.contains(.photoPanorama) { return true }
            if text.contains("slo") && asset.mediaSubtypes.contains(.videoHighFrameRate) { return true }
            if let date = asset.creationDate {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                if formatter.string(from: date).lowercased().contains(text) { return true }
                formatter.dateFormat = "MMMM yyyy"
                if formatter.string(from: date).lowercased().contains(text) { return true }
            }
            return false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 5), spacing: 2) {
                    ForEach(filtered, id: \.localIdentifier) { asset in
                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search photos, people, places")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
