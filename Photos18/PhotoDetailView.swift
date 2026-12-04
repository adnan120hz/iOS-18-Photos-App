import CoreLocation
import Photos
import SwiftUI

/// Full-screen photo viewer, matching iOS 18 Photos (spec V2):
/// - Bottom toolbar order: Share | Favorite | Info | Edit | Delete.
///   Plain white SF Symbols, NO gray circles on the toolbar.
/// - No permanent date/location at top-left; metadata lives in the Info panel
///   (tap Info, or swipe up). Tapping the photo toggles the chrome.
/// - Top-right: ••• menu (Copy, Duplicate, Hide, Slideshow, Add to Album).
///   Top-left: X (gray circle) to close.

struct PhotoDetailView: View {
    let asset: PHAsset
    let manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var isFavorite = false
    @State private var chromeHidden = false
    @State private var showingInfo = false
    @State private var showingEditor = false
    @State private var showingMenu = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
                    .onTapGesture { chromeHidden.toggle() }
            } else {
                ProgressView()
                    .tint(.white)
            }

            if !chromeHidden {
                VStack {
                    // Top bar: X (left) to close, ••• (right) for the menu.
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.black.opacity(0.4))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                        }
                        Spacer()
                        Button {
                            showingMenu = true
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.black.opacity(0.4))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 16)
                    // 8pt: the safe area already clears the status bar; 54
                    // double-counted it and pushed X halfway down (same bug
                    // as the old main header).
                    .padding(.top, 8)

                    Spacer()

                    // Bottom toolbar: Share | Favorite | Info | Edit | Delete.
                    // Plain white icons, no circles (per spec V2).
                    HStack(spacing: 34) {
                        toolbarButton(systemName: "square.and.arrow.up") {
                            // Share sheet (placeholder: no-op).
                        }
                        toolbarButton(systemName: isFavorite ? "heart.fill" : "heart") {
                            isFavorite.toggle()
                        }
                        toolbarButton(systemName: "info.circle") {
                            showingInfo = true
                        }
                        toolbarButton(systemName: "slider.horizontal.3") {
                            showingEditor = true
                        }
                        toolbarButton(systemName: "trash") {
                            dismiss()
                        }
                    }
                    // 8pt: the safe area already clears the home indicator;
                    // 34 double-counted it and floated the toolbar too high.
                    .padding(.bottom, 8)
                }
            }
        }
        .onAppear {
            manager.requestFullImage(for: asset) { loaded in
                DispatchQueue.main.async { self.image = loaded }
            }
        }
        .sheet(isPresented: $showingInfo) {
            InfoPanelView(asset: asset)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingEditor) {
            if let image = image {
                PhotoEditorView(image: image)
            }
        }
        .confirmationDialog("Photo", isPresented: $showingMenu) {
            Button("Copy") {}
            Button("Duplicate") {}
            Button("Hide") {}
            Button("Slideshow") {}
            Button("Add to Album") {}
            Button("Cancel", role: .cancel) {}
        }
    }

    private func toolbarButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 21))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
        }
    }
}

// MARK: - Info panel (metadata: date, location, camera)

struct InfoPanelView: View {
    let asset: PHAsset
    @Environment(\.dismiss) private var dismiss
    @State private var placeName: String?

    var body: some View {
        NavigationStack {
            List {
                if let date = asset.creationDate {
                    Section("Date") {
                        Text(date, style: .date)
                        Text(date, style: .time)
                    }
                }
                if let location = asset.location {
                    Section("Location") {
                        Text(placeName ?? locationString(location))
                            .onAppear { reverseGeocode(location) }
                    }
                }
                Section("Details") {
                    Text(asset.mediaType == .video ? "Video" : "Photo")
                    if asset.mediaType == .video {
                        Text("Duration: \(PhotoManager.durationString(asset.duration))")
                    }
                    Text("Dimensions: \(asset.pixelWidth) × \(asset.pixelHeight)")
                }
            }
            .navigationTitle("Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func locationString(_ location: CLLocation) -> String {
        String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
    }

    // Show a place name (e.g. "San Francisco, California") instead of raw
    // coordinates. Falls back to coordinates when geocoding fails/offline.
    private func reverseGeocode(_ location: CLLocation) {
        CLGeocoder().reverseGeocodeLocation(location) { placemarks, _ in
            guard let placemark = placemarks?.first else { return }
            let parts = [placemark.locality, placemark.administrativeArea].compactMap { $0 }
            let name = parts.joined(separator: ", ")
            if !name.isEmpty {
                DispatchQueue.main.async { self.placeName = name }
            }
        }
    }
}

// MARK: - Simple editor (Adjust: brightness/contrast; Filters: presets)

struct PhotoEditorView: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var brightness: Double = 0
    @State private var contrast: Double = 1
    @State private var selectedFilter = "Original"

    private let filters = ["Original", "Vivid", "Mono", "Warm", "Cool"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .brightness(brightness)
                    .contrast(contrast)
                    .saturation(selectedFilter == "Mono" ? 0 : (selectedFilter == "Vivid" ? 1.4 : 1))
                    .frame(maxHeight: .infinity)
                    .background(Color.black)

                VStack(spacing: 16) {
                    // Adjust sliders.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Brightness")
                            .font(.system(size: 14, weight: .semibold))
                        Slider(value: $brightness, in: -0.5...0.5)
                        Text("Contrast")
                            .font(.system(size: 14, weight: .semibold))
                        Slider(value: $contrast, in: 0.5...1.5)
                    }
                    .padding(.horizontal, 20)

                    // Filter presets.
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(filters, id: \.self) { name in
                                Button {
                                    selectedFilter = name
                                    if name == "Original" { brightness = 0; contrast = 1 }
                                    if name == "Warm" { brightness = 0.05; contrast = 1.05 }
                                    if name == "Cool" { brightness = 0.02; contrast = 1.02 }
                                } label: {
                                    Text(name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(selectedFilter == name ? .white : Color(.label))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(selectedFilter == name ? Color.blue : Color(.systemGray5))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.vertical, 16)
                .background(Color(.systemBackground))
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
