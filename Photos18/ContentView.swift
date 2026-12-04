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

// MARK: - Scroll offset tracking

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Main view
//
// Architecture (fixes the "full bug" report):
// - NO ZStack overlay header. The large header lives INSIDE the ScrollView content,
//   overlaid on the top of the grid (it scrolls WITH the content, never floats in
//   the middle, never covers the Collections).
// - A compact sticky header appears via .safeAreaInset(edge: .top) ONLY once the
//   user has scrolled into the Collections area (white bar, black small title).
// - The ScrollView respects the top safe area, so no card/title ever sits under
//   the status bar once the sticky header is up.
// - Every tappable photo/card is a Button (not .onTapGesture), so taps are reliable.
// - Transparent tracking views get .allowsHitTesting(false) so they never eat touches.

struct ContentView: View {
    @StateObject private var manager = PhotoManager()
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false
    @State private var showingCustomize = false
    @State private var showingSearch = false
    @State private var showingLibrary = false
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var headerOverWhite = false
    @State private var scrollMinY: CGFloat = 0
    @State private var dragStartMinY: CGFloat? = nil

    private let gridSpacing: CGFloat = 2
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 5)
    }

    private func openDetail(_ asset: PHAsset) {
        selectedAsset = asset
        showingDetail = true
    }

    private var gridHeight: CGFloat {
        let cell = (UIScreen.main.bounds.width - gridSpacing * 4) / 5
        return cell * 6 + gridSpacing * 5
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                // Scroll-offset anchor (top of content) — must not eat touches.
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: ScrollOffsetKey.self,
                        value: proxy.frame(in: .named("photosScroll")).minY
                    )
                }
                .frame(height: 0)
                .allowsHitTesting(false)

                // ---- Header + grid: header overlays the top of the grid and
                // scrolls WITH the content (never a fixed overlay). ----
                ZStack(alignment: .top) {
                    photoGrid
                    headerOverlay
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 30)
                        .onChanged { _ in
                            if dragStartMinY == nil {
                                dragStartMinY = scrollMinY
                            }
                        }
                        .onEnded { value in
                            // Swipe DOWN on the grid while at the very top
                            // = open the full Library (like real Photos).
                            // The drag must START at the top, so a long scroll
                            // back to the top does not accidentally open it.
                            let startedAtTop = (dragStartMinY ?? -999) > -20
                            dragStartMinY = nil
                            if startedAtTop && value.translation.height > 90 && abs(value.translation.width) < 80 {
                                showingLibrary = true
                            }
                        }
                )

                // ---- Collections (system background) ----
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
        .coordinateSpace(name: "photosScroll")
        .onPreferenceChange(ScrollOffsetKey.self) { minY in
            scrollMinY = minY
            // Once the grid has scrolled past, the header sits over the white
            // collections area -> show the sticky compact header.
            headerOverWhite = minY < -(gridHeight - 110)
        }
        .safeAreaInset(edge: .top) {
            if headerOverWhite {
                compactHeader
            }
        }
        .background(Color(.systemBackground))
        .animation(.easeInOut(duration: 0.2), value: headerOverWhite)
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
        .fullScreenCover(isPresented: $showingLibrary) {
            LibraryView(manager: manager, isPresented: $showingLibrary)
        }
    }

    // MARK: - Large header (over the grid, scrolls with content)

    private var headerOverlay: some View {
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
        .padding(.top, 54)
    }

    // MARK: - Compact sticky header (white bar, shown once scrolled into Collections)

    private var compactHeader: some View {
        HStack {
            Text("Photos")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color(.label))
            Spacer()
            HStack(spacing: 8) {
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    if !selecting { selectedIDs.removeAll() }
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.blue)
                Button {
                    showingSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                        .background(Color.blue)
                        .clipShape(Circle())
                }
                Circle()
                    .fill(Color(.systemGray3))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 13))
                            .foregroundColor(.white)
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.systemBackground))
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
        return Button {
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

    // MARK: - Recent Days

    private var recentDaysSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Recent Days")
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

    // MARK: - People & Pets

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
        }
    }

    // MARK: - Memories

    private var memoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Memories")
            if let asset = manager.assets.first {
                Button {
                    openDetail(asset)
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 900, height: 900))
                            .frame(height: 430)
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
                    .frame(height: 430)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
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
        }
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

    // MARK: - Pinned Collections (default 5: Favorites, Recently Saved, Map, Videos, Screenshots)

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

    // MARK: - Featured Photos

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
        }
    }

    // MARK: - Media Types (horizontal card row)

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

    // MARK: - Wallpaper Suggestions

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

// MARK: - Full Library view (swipe down from the grid)
//
// Floating bottom toolbar ONLY exists here (not on the main view):
// [Sort & Filter | Years Months All | X]. X returns to the middle position.

struct LibraryView: View {
    @ObservedObject var manager: PhotoManager
    @Binding var isPresented: Bool
    @State private var mode: LibraryMode = .all
    @State private var selectedAsset: PHAsset?
    @State private var showingDetail = false

    private enum LibraryMode: String, CaseIterable {
        case years = "Years"
        case months = "Months"
        case all = "All"
    }

    private let gridSpacing: CGFloat = 2
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 5)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Pinned "Library" header (top-left), like real Photos.
                    Text("Library")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(Color(.label))
                        .padding(.horizontal, 16)
                        .padding(.top, 54)
                        .padding(.bottom, 8)

                    LazyVGrid(columns: columns, spacing: gridSpacing) {
                        ForEach(manager.assets, id: \.localIdentifier) { asset in
                            Button {
                                selectedAsset = asset
                                showingDetail = true
                            } label: {
                                ZStack(alignment: .bottomTrailing) {
                                    AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                        .frame(width: (UIScreen.main.bounds.width - gridSpacing * 4) / 5, height: (UIScreen.main.bounds.width - gridSpacing * 4) / 5)
                                    if asset.mediaType == .video {
                                        Text(PhotoManager.durationString(asset.duration))
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(.white)
                                            .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                                            .padding(4)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 110)
                }
            }
            .background(Color(.systemBackground))

            // Floating bottom toolbar.
            HStack(spacing: 0) {
                Button {
                    // Sort & Filter menu (placeholder: no-op).
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color(.label))
                        .frame(width: 44, height: 44)
                        .background(Color(.systemGray5))
                        .clipShape(Circle())
                }
                Spacer()
                Picker("", selection: $mode) {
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
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .fullScreenCover(isPresented: $showingDetail) {
            if let asset = selectedAsset {
                PhotoDetailView(asset: asset, manager: manager)
            }
        }
    }
}

// MARK: - Search

struct SearchView: View {
    @ObservedObject var manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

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
                                    AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 160, height: 160))
                                        .frame(width: 72, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                            .padding(.horizontal, 16)
                        }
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

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 5), spacing: 2) {
                        ForEach(filtered, id: \.localIdentifier) { asset in
                            AssetThumbView(asset: asset, manager: manager, targetSize: CGSize(width: 220, height: 220))
                                .aspectRatio(1, contentMode: .fit)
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
    }
}
