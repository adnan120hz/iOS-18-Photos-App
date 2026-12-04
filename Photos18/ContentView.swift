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

// MARK: - Main view
//
// V3 architecture — deliberately simple and robust.
// The V2 build was still broken on device (duplicated sections, floating header,
// "Oakland" over the wrong card, blank white screen). Root cause: too many fragile
// mechanisms interacting — GeometryReader + PreferenceKey scroll tracking,
// .simultaneousGesture drag, .safeAreaInset sticky header, and horizontal
// ScrollViews with no explicit height fed SwiftUI a layout feedback loop.
// V3 removes ALL of that:
// - ONE ScrollView > ONE VStack (EAGER — LazyVStack failed to render the lower
//   sections on device: after Memories the screen went blank white. With only
//   11 sections, eager rendering is cheap and always renders everything).
// - NO GeometryReader, NO PreferenceKey, NO safeAreaInset, NO simultaneousGesture,
//   NO scroll tracking, NO sticky header. The header scrolls away with the grid.
// - Grid + header: header attached via .overlay on the grid (not a manual
//   ZStack), so it can only ever sit on top of the grid, never float elsewhere.
// - EVERY horizontal ScrollView has an EXPLICIT .frame(height:) matching its cards.
// - Every tappable photo/card is a Button (not .onTapGesture).
// - No transparent view ever covers content (nothing can eat touches).

struct ContentView: View {
    @StateObject private var manager = PhotoManager()
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false
    @State private var showingCustomize = false
    @State private var showingSearch = false
    @State private var showingLibrary = false
    @State private var showingDays = false
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []

    private let gridSpacing: CGFloat = 2
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 5)
    }
    private var cellSize: CGFloat {
        (UIScreen.main.bounds.width - gridSpacing * 4) / 5
    }
    private var gridHeight: CGFloat {
        cellSize * 6 + gridSpacing * 5
    }

    private func openDetail(_ asset: PHAsset) {
        selectedAsset = asset
        showingDetail = true
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            // EAGER VStack (not LazyVStack): LazyVStack failed to materialise
            // the sections below Memories on device — the screen went blank
            // white after scrolling past Memories. VStack renders all 11
            // sections up front; the content is small, so this is cheap.
            VStack(spacing: 0) {
                // Header + grid: the header is an .overlay ON the grid, so it
                // can only ever sit on top of the grid and scrolls away WITH
                // it. It cannot float in the middle of the screen or overlap
                // a section, because it is attached to the grid view itself.
                photoGrid
                    .overlay(alignment: .top) { headerBar }

                // Library access: real Photos opens it by swiping down on the
                // grid, but a swipe gesture here fought the ScrollView, so a
                // plain button opens it instead (safe, always works).
                Button {
                    showingLibrary = true
                } label: {
                    HStack {
                        Text("View All Photos")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.blue)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .background(Color(.systemBackground))

                // Collections (system background), each section exactly once.
                // Default order per iOS 18 (How-To Geek): Recent Days, Albums,
                // People & Pets, Memories, Trips, Shared Albums, Pinned Collections,
                // Featured Photos, Media Types, Utilities, Wallpaper Suggestions.
                VStack(alignment: .leading, spacing: 30) {
                    recentDaysSection
                    albumsSection
                    peoplePetsSection
                    memoriesSection
                    tripsSection
                    sharedAlbumsSection
                    pinnedCollectionsSection
                    featuredPhotosSection
                    mediaTypesSection
                    utilitiesSection
                    wallpaperSuggestionsSection

                    customizeButton
                }
                .padding(.top, 18)
                .padding(.bottom, 48)
                .background(Color(.systemBackground))
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingCustomize) {
            CustomizeView()
        }
        .sheet(isPresented: $showingSearch) {
            SearchView(manager: manager)
        }
        .sheet(isPresented: $showingDays) {
            DaysView(manager: manager)
        }
        .fullScreenCover(isPresented: $showingDetail) {
            if let asset = selectedAsset {
                PhotoDetailView(asset: asset, manager: manager)
            }
        }
        .fullScreenCover(isPresented: $showingLibrary) {
            LibraryView(manager: manager, isPresented: $showingLibrary)
        }
    }

    // MARK: - Header bar (over the grid, scrolls with content)

    private var headerBar: some View {
        HStack(alignment: .top) {
            // Title text must NOT eat touches — taps pass through to the grid.
            VStack(alignment: .leading, spacing: 2) {
                Text("Photos")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(.white)
                Text(PhotoManager.itemCountString(manager.assets.count))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
            }
            .allowsHitTesting(false)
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
                        .background(Color.blue)
                        .clipShape(Circle())
                }

                Button {
                    // Avatar = iCloud sync status (placeholder action).
                } label: {
                    Circle()
                        .fill(Color(.systemGray3))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                        )
                }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Photo grid (fixed height = gridHeight)

    private var photoGrid: some View {
        Group {
            if manager.assets.isEmpty {
                // Empty state (access denied / no photos) — never blank, never crash.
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
                .frame(height: gridHeight)
            } else {
                LazyVGrid(columns: columns, spacing: gridSpacing) {
                    ForEach(manager.assets.prefix(30), id: \.localIdentifier) { asset in
                        gridCell(asset)
                    }
                }
                .frame(height: gridHeight)
            }
        }
    }

    private func gridCell(_ asset: PHAsset) -> some View {
        Button {
            if selecting {
                if selectedIDs.contains(asset.localIdentifier) {
                    selectedIDs.remove(asset.localIdentifier)
                } else {
                    selectedIDs.insert(asset.localIdentifier)
                }
            } else {
                openDetail(asset)
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                    .frame(width: cellSize, height: cellSize)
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
        }
        .buttonStyle(.plain)
    }

    // MARK: - Section header

    private func sectionHeader(_ title: String, trailing: AnyView? = nil) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color(.label))
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Color(.label))
                .padding(.leading, 2)
            Spacer()
            if let trailing = trailing {
                trailing
            }
        }
        .padding(.horizontal, 16)
    }

    // Section header as a Button (same look) — used where tapping the header
    // opens a view, e.g. "Recent Days" opens the Days sheet (ref6).

    private func sectionHeaderButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color(.label))
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(.label))
                    .padding(.leading, 2)
                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Recent Days (cards 112 tall)

    private var recentDaysSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeaderButton("Recent Days") { showingDays = true }
            if manager.days.isEmpty {
                emptyRowText
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        // "Recently Saved" is the leftmost card in this row (real Photos).
                        if let saved = manager.assets.first {
                            dayCard(asset: saved, label: "Recently Saved")
                        }
                        ForEach(manager.days.prefix(8)) { day in
                            if let first = day.assets.first(where: { asset in
                                !asset.mediaSubtypes.contains(.photoScreenshot)
                            }) {
                                dayCard(asset: first, label: day.label)
                            } else if let first = day.assets.first {
                                dayCard(asset: first, label: day.label)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 112)
            }
        }
    }

    private func dayCard(asset: PHAsset, label: String) -> some View {
        Button {
            openDetail(asset)
        } label: {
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
        }
        .buttonStyle(.plain)
    }

    // MARK: - Albums (cards 130 tall)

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
            .frame(height: 130)
        }
    }

    private func albumCard(asset: PHAsset?, name: String, count: Int) -> some View {
        Button {
            if let asset = asset { openDetail(asset) }
        } label: {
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
        }
        .buttonStyle(.plain)
    }

    // MARK: - People & Pets (tallest card 140)

    private var peoplePetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("People & Pets")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    // Large group card (first photo)
                    if let group = manager.assets.first {
                        Button {
                            openDetail(group)
                        } label: {
                            AssetThumbView(asset: group, manager: manager, targetSize: CGSize(width: 480, height: 320))
                                .frame(width: 190, height: 140)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                    // Small portrait cards with names (as in the reference)
                    ForEach(Array(manager.assets.dropFirst().prefix(2).enumerated()), id: \.element.localIdentifier) { index, asset in
                        Button {
                            openDetail(asset)
                        } label: {
                            VStack(spacing: 4) {
                                AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                    .frame(width: 92, height: 92)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                Text(index == 0 ? "Amit" : "Maya")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(.label))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 140)
        }
    }

    // MARK: - Memories (single card, 430 tall — NOT a horizontal ScrollView)

    private var memoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Memories")
            if let asset = manager.assets.first {
                Button {
                    openDetail(asset)
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        // Explicit 430 height (same as the card) — never
                        // maxHeight: .infinity, which can break measurement
                        // inside a ScrollView and push later sections off.
                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 900, height: 900))
                            .frame(maxWidth: .infinity, maxHeight: 430)
                        // Title lives INSIDE this card only — never floats elsewhere.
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
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 430)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "heart")
                            .font(.system(size: 17))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                            .padding(14)
                    }
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            } else {
                emptyRowText
            }
        }
    }

    // MARK: - Trips (cards 120 tall)

    private var tripsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Trips")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(4).enumerated()), id: \.element.localIdentifier) { _, asset in
                        Button {
                            openDetail(asset)
                        } label: {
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
                        }
                        .buttonStyle(.plain)
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 120)
        }
    }

    // MARK: - Shared Albums (cards 130 tall)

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
            .frame(height: 130)
        }
    }

    // MARK: - Pinned Collections (default 5: Favorites, Recently Saved, Map, Videos, Screenshots)
    // Cards: image 112 + spacing 6 + label ~15 = 133 -> ScrollView height 134.

    private var pinnedCollectionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Pinned Collections", trailing: AnyView(
                Button("Modify") { showingCustomize = true }
                    .font(.system(size: 15))
                    .foregroundColor(Color.blue)
            ))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    pinnedCard(asset: manager.assets.first, name: "Favorites", icon: "heart.fill")
                    pinnedCard(asset: manager.assets.dropFirst().first, name: "Recently Saved", icon: "arrow.down.to.line")
                    pinnedMapCard
                    pinnedCard(asset: manager.firstAsset { $0.mediaType == .video }, name: "Videos", icon: "video.fill")
                    pinnedCard(asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoScreenshot) }, name: "Screenshots", icon: "camera.viewfinder")
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 134)
        }
    }

    private func pinnedCard(asset: PHAsset?, name: String, icon: String) -> some View {
        Button {
            if let asset = asset { openDetail(asset) }
        } label: {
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
                    .foregroundColor(Color(.label))
            }
        }
        .buttonStyle(.plain)
    }

    private var pinnedMapCard: some View {
        Button {
            // Map opens a map of photo locations (placeholder: no-op for now).
        } label: {
            VStack(spacing: 6) {
                MapCardView()
                    .frame(width: 112, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Text("Map")
                    .font(.system(size: 12))
                    .foregroundColor(Color(.label))
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Featured Photos (cards 220 tall)

    private var featuredPhotosSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Featured Photos")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(5).enumerated()), id: \.element.localIdentifier) { _, asset in
                        Button {
                            openDetail(asset)
                        } label: {
                            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 500, height: 500))
                                .frame(width: 220, height: 220)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 220)
        }
    }

    // MARK: - Media Types (horizontal card row; cards 112 + label = 134)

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
                    mediaTypeCard(name: "Screen Recordings", asset: manager.firstAsset { $0.mediaType == .video })
                    mediaTypeCard(name: "Time-lapse", asset: manager.firstAsset { $0.mediaType == .video })
                    mediaTypeCard(name: "Bursts", asset: manager.assets.first)
                    mediaTypeCard(name: "Animated", asset: manager.firstAsset { $0.mediaSubtypes.contains(.photoLive) })
                    mediaTypeCard(name: "RAW", asset: manager.assets.first)
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 134)
        }
    }

    private func mediaTypeCard(name: String, asset: PHAsset?) -> some View {
        Button {
            if let asset = asset { openDetail(asset) }
        } label: {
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
                    .foregroundColor(Color(.label))
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Utilities (horizontal card row — NOT a vertical list, per real Photos)
    // Cards: image 112 + spacing 6 + label ~15 = 133 -> ScrollView height 134.

    private var utilitiesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Utilities")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    utilityCard(icon: "eye.slash", name: "Hidden", locked: true)
                    utilityCard(icon: "trash", name: "Recently Deleted", locked: true)
                    utilityCard(icon: "square.on.square", name: "Duplicates")
                    utilityCard(icon: "receipt", name: "Receipts")
                    utilityCard(icon: "handwriting", name: "Handwriting")
                    utilityCard(icon: "photo.artframe", name: "Illustrations")
                    utilityCard(icon: "qrcode", name: "QR Codes")
                    utilityCard(icon: "square.and.arrow.down", name: "Recently Saved")
                    utilityCard(icon: "clock", name: "Recently Viewed")
                    utilityCard(icon: "pencil", name: "Recently Edited")
                    utilityCard(icon: "doc.text", name: "Documents")
                    utilityCard(icon: "square.and.arrow.down.on.square", name: "Imports")
                    utilityCard(icon: "map", name: "Map")
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 134)
        }
    }

    private func utilityCard(icon: String, name: String, locked: Bool = false) -> some View {
        Button {
            // Utility categories open their filtered view (placeholder: no-op).
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Color(.systemGray5)
                        .frame(width: 112, height: 112)
                    Image(systemName: icon)
                        .font(.system(size: 28))
                        .foregroundColor(.gray)
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                            .padding(8)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(name)
                    .font(.system(size: 12))
                    .foregroundColor(Color(.label))
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Wallpaper Suggestions (cards 210 tall)

    private var wallpaperSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Wallpaper Suggestions")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(manager.assets.prefix(3).enumerated()), id: \.element.localIdentifier) { _, asset in
                        Button {
                            openDetail(asset)
                        } label: {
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
                        }
                        .buttonStyle(.plain)
                    }
                    if manager.assets.isEmpty { emptyRowText }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 210)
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
                    .foregroundColor(Color.blue)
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

// MARK: - Full Library view
//
// Per user refs (ref1 middle, ref5, ref7):
// - Header overlays the grid: big white "Library" + DATE RANGE subtitle
//   ("Jul 8, 2024" / "Jul 8–9, 2024"), Select gray pill, blue Search circle,
//   round avatar. Header only shows in All mode (Years/Months show just cards,
//   like ref1 right).
// - Floating bottom toolbar ONLY exists here: [Sort & Filter menu |
//   Years Months All segmented | X]. The sort/filter menu actually works
//   (Sort by Recently Added / Date Captured; Filter All / Photos / Videos /
//   Screenshots) — ref7.
// - Years mode: full-width cards with the year top-left (ref1 right); Months
//   mode: same by month. Tapping a card filters the All grid to that period
//   (chip above the toolbar clears it).
// (The swipe-down gesture that opened it was removed in V3; the view is kept
// and will be re-wired to a button once the main layout is proven stable.)

struct LibraryView: View {
    @ObservedObject var manager: PhotoManager
    @Binding var isPresented: Bool
    @State private var mode: LibraryMode = .all
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false
    @State private var showingSearch = false
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var sortOrder: SortOrder = .recentlyAdded
    @State private var filter: LibraryFilter = .all
    @State private var periodKey: String? = nil

    private enum LibraryMode: String, CaseIterable {
        case years = "Years"
        case months = "Months"
        case all = "All"
    }

    private enum SortOrder: Hashable {
        case recentlyAdded
        case dateCaptured
    }

    private enum LibraryFilter: Hashable {
        case all
        case photos
        case videos
        case screenshots
    }

    private let gridSpacing: CGFloat = 2
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 5)
    }
    private var cellSize: CGFloat {
        (UIScreen.main.bounds.width - gridSpacing * 4) / 5
    }

    // Switching modes via the segmented control clears the period filter.
    private var modeBinding: Binding<LibraryMode> {
        Binding(get: { mode }, set: { newMode in mode = newMode; periodKey = nil })
    }

    // "Jul 8, 2024" for one day, "Jul 8–9, 2024" for a same-month range,
    // "Jul 8 – Aug 9, 2024" same year, full range otherwise (ref5, ref7).
    private func libraryDateRange() -> String {
        let dates = manager.assets.compactMap { $0.creationDate }
        guard let newest = dates.max(), let oldest = dates.min() else { return "" }
        let calendar = Calendar.current
        let formatter = DateFormatter()
        if calendar.isDate(oldest, inSameDayAs: newest) {
            formatter.dateFormat = "MMM d, yyyy"
            return formatter.string(from: newest)
        }
        let oldYear = calendar.component(.year, from: oldest)
        let newYear = calendar.component(.year, from: newest)
        if oldYear == newYear {
            if calendar.component(.month, from: oldest) == calendar.component(.month, from: newest) {
                formatter.dateFormat = "MMM d"
                let start = formatter.string(from: oldest)
                let endDay = calendar.component(.day, from: newest)
                return "\(start)–\(endDay), \(newYear)"
            }
            formatter.dateFormat = "MMM d"
            return "\(formatter.string(from: oldest)) – \(formatter.string(from: newest)), \(newYear)"
        }
        formatter.dateFormat = "MMM d, yyyy"
        return "\(formatter.string(from: oldest)) – \(formatter.string(from: newest))"
    }

    private var yearGroups: [(year: Int, assets: [PHAsset])] {
        var buckets: [Int: [PHAsset]] = [:]
        for asset in manager.assets {
            if let date = asset.creationDate {
                buckets[Calendar.current.component(.year, from: date), default: []].append(asset)
            }
        }
        return buckets.keys.sorted(by: >).map { (year: $0, assets: buckets[$0] ?? []) }
    }

    private var monthGroups: [(key: String, label: String, assets: [PHAsset])] {
        var buckets: [String: [PHAsset]] = [:]
        var labels: [String: String] = [:]
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        for asset in manager.assets {
            guard let date = asset.creationDate else { continue }
            let cal = Calendar.current
            let key = String(format: "%04d-%02d", cal.component(.year, from: date), cal.component(.month, from: date))
            buckets[key, default: []].append(asset)
            labels[key] = formatter.string(from: date)
        }
        return buckets.keys.sorted(by: >).map { (key: $0, label: labels[$0] ?? $0, assets: buckets[$0] ?? []) }
    }

    private var periodLabel: String {
        guard let key = periodKey else { return "" }
        if key.count == 4 { return key }
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return key }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        if let date = Calendar.current.date(from: components) {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMMM yyyy"
            return formatter.string(from: date)
        }
        return key
    }

    private var displayedAssets: [PHAsset] {
        var list = manager.assets
        if let key = periodKey {
            list = list.filter { asset in
                guard let date = asset.creationDate else { return false }
                let cal = Calendar.current
                if key.count == 4 {
                    guard let year = Int(key) else { return false }
                    return cal.component(.year, from: date) == year
                }
                let parts = key.split(separator: "-")
                guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return false }
                return cal.component(.year, from: date) == year && cal.component(.month, from: date) == month
            }
        }
        switch filter {
        case .photos:
            list = list.filter { $0.mediaType == .image }
        case .videos:
            list = list.filter { $0.mediaType == .video }
        case .screenshots:
            list = list.filter { $0.mediaSubtypes.contains(.photoScreenshot) }
        case .all:
            break
        }
        switch sortOrder {
        case .recentlyAdded:
            return list.sorted { ($0.creationDate ?? Date.distantPast) > ($1.creationDate ?? Date.distantPast) }
        case .dateCaptured:
            return list.sorted { ($0.creationDate ?? Date.distantPast) < ($1.creationDate ?? Date.distantPast) }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.vertical, showsIndicators: false) {
                if mode == .all {
                    ZStack(alignment: .top) {
                        LazyVGrid(columns: columns, spacing: gridSpacing) {
                            ForEach(displayedAssets, id: \.localIdentifier) { asset in
                                Button {
                                    if selecting {
                                        if selectedIDs.contains(asset.localIdentifier) {
                                            selectedIDs.remove(asset.localIdentifier)
                                        } else {
                                            selectedIDs.insert(asset.localIdentifier)
                                        }
                                    } else {
                                        selectedAsset = asset
                                        showingDetail = true
                                    }
                                } label: {
                                    ZStack(alignment: .bottomTrailing) {
                                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                            .frame(width: cellSize, height: cellSize)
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
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 110)
                        libraryHeader
                    }
                } else if mode == .years {
                    yearCards
                } else {
                    monthCards
                }
            }
            .background(Color(.systemBackground))

            // Bottom stack: active-period chip (if any) + floating toolbar.
            VStack(spacing: 10) {
                if periodKey != nil {
                    Button {
                        periodKey = nil
                    } label: {
                        HStack(spacing: 6) {
                            Text(periodLabel)
                                .font(.system(size: 14, weight: .semibold))
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Color(.label))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Floating bottom toolbar.
                HStack(spacing: 0) {
                    Menu {
                        Picker("Sort by", selection: $sortOrder) {
                            Text("Recently Added").tag(SortOrder.recentlyAdded)
                            Text("Date Captured").tag(SortOrder.dateCaptured)
                        }
                        Picker("Filter", selection: $filter) {
                            Text("All Items").tag(LibraryFilter.all)
                            Text("Photos").tag(LibraryFilter.photos)
                            Text("Videos").tag(LibraryFilter.videos)
                            Text("Screenshots").tag(LibraryFilter.screenshots)
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color(.label))
                            .frame(width: 44, height: 44)
                            .background(Color(.systemGray5))
                            .clipShape(Circle())
                    }
                    Spacer()
                    Picker("", selection: modeBinding) {
                        ForEach(LibraryMode.allCases, id: \.self) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                    Spacer()
                    Button {
                        isPresented = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(Color(.label))
                            .frame(width: 36, height: 36)
                            .background(Color(.systemGray5))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(Color(.systemBackground))
                        .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 2)
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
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

    // MARK: - Library header (All mode only: white title over the grid, ref1/ref5/ref7)

    private var libraryHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Library")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(.white)
                Text(libraryDateRange())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
            }
            .allowsHitTesting(false)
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
                        .background(Color.blue)
                        .clipShape(Circle())
                }

                Button {
                    // Avatar = iCloud sync status (placeholder action).
                } label: {
                    Circle()
                        .fill(Color(.systemGray3))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                        )
                }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Years / Months cards (ref1 right)

    private var yearCards: some View {
        VStack(spacing: 12) {
            ForEach(yearGroups, id: \.year) { group in
                Button {
                    periodKey = "\(group.year)"
                    mode = .all
                } label: {
                    ZStack(alignment: .topLeading) {
                        if let first = group.assets.first {
                            AssetThumbView(asset: first, manager: manager, targetSize: CGSize(width: 900, height: 700))
                                .frame(height: 300)
                        } else {
                            Color(.systemGray5).frame(height: 300)
                        }
                        Text("\(group.year)")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)
                            .padding(16)
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            if yearGroups.isEmpty { emptyLibraryText }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 110)
    }

    private var monthCards: some View {
        VStack(spacing: 12) {
            ForEach(monthGroups, id: \.key) { group in
                Button {
                    periodKey = group.key
                    mode = .all
                } label: {
                    ZStack(alignment: .topLeading) {
                        if let first = group.assets.first {
                            AssetThumbView(asset: first, manager: manager, targetSize: CGSize(width: 900, height: 600))
                                .frame(height: 220)
                        } else {
                            Color(.systemGray5).frame(height: 220)
                        }
                        Text(group.label)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)
                            .padding(16)
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            if monthGroups.isEmpty { emptyLibraryText }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 110)
    }

    private var emptyLibraryText: some View {
        Text("No photos yet")
            .font(.system(size: 14))
            .foregroundColor(.gray)
            .padding(.top, 32)
    }
}

// MARK: - Search

struct SearchView: View {
    @ObservedObject var manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false

    private let suggestions = ["Photos", "Videos", "Screenshots", "Selfies", "Favorites", "Live Photos", "Portrait", "Panoramas", "Slo-mo"]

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
            if text.contains("favorite") { return false }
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
                VStack(alignment: .leading, spacing: 16) {
                    // Recently searched (thumbnails on top).
                    if !manager.assets.isEmpty {
                        Text("Recently Searched")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color(.label))
                            .padding(.horizontal, 16)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(manager.assets.prefix(6), id: \.localIdentifier) { asset in
                                    Button {
                                        selectedAsset = asset
                                        showingDetail = true
                                    } label: {
                                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 160, height: 160))
                                            .frame(width: 72, height: 72)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .frame(height: 72)
                    }

                    // Suggestion chips above the results.
                    Text("Suggestions")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color(.label))
                        .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { word in
                                Button {
                                    query = word
                                } label: {
                                    Text(word)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(Color.blue)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(Color(.systemGray5))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .frame(height: 36)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 5), spacing: 2) {
                        ForEach(filtered, id: \.localIdentifier) { asset in
                            Button {
                                selectedAsset = asset
                                showingDetail = true
                            } label: {
                                AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                    .aspectRatio(1, contentMode: .fit)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 8)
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
        .fullScreenCover(isPresented: $showingDetail) {
            if let asset = selectedAsset {
                PhotoDetailView(asset: asset, manager: manager)
            }
        }
    }
}

// MARK: - Days sheet (ref6 middle)
//
// Opened by tapping the "Recent Days" section header. 3-column grid of day
// cards with full date labels, "Days" title + blue X close button.

struct DaysView: View {
    @ObservedObject var manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Days")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(.label))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.leading, 30)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.blue)
                        .frame(width: 30, height: 30)
                        .background(Color(.systemGray5))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ScrollView {
                if manager.days.isEmpty {
                    Text("No photos yet")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .padding(.top, 32)
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(manager.days) { day in
                            if let first = day.assets.first {
                                Button {
                                    selectedAsset = first
                                    showingDetail = true
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        AssetThumbView(asset: first, manager: manager, targetSize: CGSize(width: 260, height: 260))
                                            .aspectRatio(1, contentMode: .fit)
                                        Text(day.fullLabel)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(.white)
                                            .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                                            .padding(8)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
        }
        .background(Color(.systemBackground))
        .fullScreenCover(isPresented: $showingDetail) {
            if let asset = selectedAsset {
                PhotoDetailView(asset: asset, manager: manager)
            }
        }
    }
}
