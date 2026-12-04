import CoreLocation
import Photos
import SwiftUI

/// Full-screen photo viewer, matching iOS 18 Photos:
/// date + location top-left, Edit in the bottom toolbar (not top-right),
/// circular gray-outline buttons, X to close (no back arrow).
struct PhotoDetailView: View {
    let asset: PHAsset
    let manager: PhotoManager
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var isFavorite = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
            }

            VStack {
                // Top bar: date + location (left), X + more (right)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let date = asset.creationDate {
                            Text(date, style: .date)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Text(timeString(date))
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.85))
                        }
                        if let location = asset.location {
                            Text(locationString(location))
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                    Spacer()
                    HStack(spacing: 12) {
                        circleButton(systemName: "ellipsis") {}
                        circleButton(systemName: "xmark") { dismiss() }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 54)

                Spacer()

                // Bottom toolbar: Edit (slider icon), Share, Delete, Favorite, Info
                HStack(spacing: 28) {
                    toolbarButton(systemName: "slider.horizontal.3") {}
                    toolbarButton(systemName: "square.and.arrow.up") {}
                    toolbarButton(systemName: "trash") { dismiss() }
                    toolbarButton(systemName: isFavorite ? "heart.fill" : "heart") {
                        isFavorite.toggle()
                    }
                    toolbarButton(systemName: "info.circle") {}
                }
                .padding(.bottom, 34)
            }
        }
        .onAppear {
            manager.requestFullImage(for: asset) { loaded in
                DispatchQueue.main.async { self.image = loaded }
            }
        }
    }

    private func circleButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
        }
    }

    private func toolbarButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
        }
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func locationString(_ location: CLLocation) -> String {
        String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
    }
}
