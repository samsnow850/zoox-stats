import Photos
import SwiftUI
import UIKit

/// Saves pictures straight into the Photos library as JPEGs, asking for add-only permission first.
enum PhotoSaver {
    enum Outcome: Equatable { case saved, denied, failed(String) }

    static func save(_ image: UIImage) async -> Outcome {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        guard status == .authorized || status == .limited else {
            print("[Photos] permission denied (\(status.rawValue))")
            return .denied
        }
        guard let data = image.jpegData(compressionQuality: 0.95) else { return .failed("Couldn't make the picture.") }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = "Zoox ride.jpg"
                request.addResource(with: .photo, data: data, options: options)
            }
            print("[Photos] ride card saved")
            return .saved
        } catch {
            print("[Photos] save failed: \(error)")
            return .failed(error.localizedDescription)
        }
    }

    /// A JPEG file of the image, so share targets treat it as a photo.
    static func jpegFile(_ image: UIImage, name: String) -> URL? {
        guard let data = image.jpegData(compressionQuality: 0.95) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).jpg")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            print("[Photos] couldn't write share file: \(error)")
            return nil
        }
    }
}

/// The iOS share sheet with a real photo in it, so "Save Image" shows up next to Messages and the rest.
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Preview of the ride card with Save to Photos and Share buttons.
struct RideCardActions: View {
    let image: UIImage
    @State private var sharing = false
    @State private var saving = false
    @State private var outcome: PhotoSaver.Outcome?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 12) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 300)
                .clipShape(.rect(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                .padding(.vertical, 6)
                .accessibilityLabel("Ride card preview")

            HStack(spacing: 10) {
                Button(action: save) {
                    Label(outcome == .saved ? "Saved" : "Save to Photos", systemImage: outcome == .saved ? "checkmark" : "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                .disabled(saving)
                .accessibilityIdentifier("save-ride-card")

                Button { sharing = true } label: {
                    Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pillQuiet)
                .accessibilityIdentifier("share-ride-card")
            }

            if outcome == .denied {
                VStack(spacing: 8) {
                    Notice(tone: .warn, text: "Photos access is off for this app. Turn on \"Add Photos Only\" in Settings to save ride cards.")
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .buttonStyle(.pillQuiet)
                }
            } else if case let .failed(message) = outcome {
                Notice(tone: .error, text: "Couldn't save: \(message)")
            }
        }
        .onChange(of: image) { outcome = nil }
        .animation(.snappy, value: outcome)
        .sensoryFeedback(.success, trigger: outcome) { _, new in new == .saved }
        .sheet(isPresented: $sharing) {
            ActivitySheet(items: [PhotoSaver.jpegFile(image, name: "Zoox ride").map { $0 as Any } ?? image])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }

    private func save() {
        saving = true
        Task {
            let result = await PhotoSaver.save(image)
            outcome = result
            saving = false
        }
    }
}
