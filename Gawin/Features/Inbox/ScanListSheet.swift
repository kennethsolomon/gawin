import PhotosUI
import SwiftUI
import UIKit

struct ScanListSheet: View {
    var onAdd: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var phase: ScanPhase = .picking
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .picking:
                    pickingView
                case .loading:
                    loadingView
                case .confirming(let items):
                    confirmingView(items: items)
                case .error(let message):
                    errorView(message: message)
                }
            }
            .navigationTitle("Scan List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task { await loadAndScan(item: item) }
        }
        .sheet(isPresented: $showCamera) {
            CameraPickerView { image in
                showCamera = false
                Task { await scanImage(image) }
            }
        }
    }

    // MARK: - Phases

    private var pickingView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text("Import a list")
                    .font(.title2.bold())
                Text("Take a photo or choose an image of any checklist, grocery list, or to-do list.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            VStack(spacing: 12) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Choose from Library", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)

                Button {
                    showCamera = true
                } label: {
                    Label("Take Photo", systemImage: "camera")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .padding(.horizontal)
            }

            Spacer()
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .scaleEffect(1.5)
            Text("Extracting items…")
                .foregroundStyle(.secondary)
            Button("Cancel") {
                phase = .picking
                selectedPhotoItem = nil
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    @ViewBuilder
    private func confirmingView(items: [ScanListSheet.ExtractedItem]) -> some View {
        let binding = Binding<[ExtractedItem]>(
            get: {
                if case .confirming(let i) = phase { return i }
                return []
            },
            set: { phase = .confirming($0) }
        )
        let checkedCount = items.filter(\.isSelected).count

        VStack(spacing: 0) {
            List {
                Section {
                    ForEach(binding) { $item in
                        Toggle(isOn: $item.isSelected) {
                            Text(item.title)
                        }
                    }
                } header: {
                    Text("\(items.count) item\(items.count == 1 ? "" : "s") found")
                }
            }

            Button {
                let titles = items.filter(\.isSelected).map(\.title)
                onAdd(titles)
                dismiss()
            } label: {
                Text(checkedCount == 0 ? "No Items Selected" : "Add \(checkedCount) Task\(checkedCount == 1 ? "" : "s")")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(checkedCount == 0)
            .padding()
        }
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            Button("Try Again") {
                phase = .picking
                selectedPhotoItem = nil
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    // MARK: - Image Processing

    private func loadAndScan(item: PhotosPickerItem) async {
        phase = .loading
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw ImageScanError.parseError
            }
            let resized = resizedJPEG(from: data) ?? data
            let titles = try await ImageScanService().extractItems(from: resized)
            let extracted = titles.map { ExtractedItem(title: $0) }
            phase = extracted.isEmpty ? .error("No items were found in this image.") : .confirming(extracted)
        } catch {
            phase = .error((error as? ImageScanError)?.errorDescription ?? error.localizedDescription)
        }
    }

    private func scanImage(_ image: UIImage) async {
        phase = .loading
        do {
            let data = resizedJPEG(from: image) ?? (image.jpegData(compressionQuality: 0.8) ?? Data())
            let titles = try await ImageScanService().extractItems(from: data)
            let extracted = titles.map { ExtractedItem(title: $0) }
            phase = extracted.isEmpty ? .error("No items were found in this image.") : .confirming(extracted)
        } catch {
            phase = .error((error as? ImageScanError)?.errorDescription ?? error.localizedDescription)
        }
    }

    private func resizedJPEG(from data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return resizedJPEG(from: image)
    }

    private func resizedJPEG(from image: UIImage) -> Data? {
        let maxDimension: CGFloat = 1024
        let size = image.size
        guard size.width > maxDimension || size.height > maxDimension else {
            return image.jpegData(compressionQuality: 0.8)
        }
        let scale = maxDimension / max(size.width, size.height)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

// MARK: - Supporting Types

extension ScanListSheet {
    enum ScanPhase {
        case picking
        case loading
        case confirming([ExtractedItem])
        case error(String)
    }

    struct ExtractedItem: Identifiable {
        let id = UUID()
        var title: String
        var isSelected: Bool = true
    }
}

// MARK: - Camera Picker

private struct CameraPickerView: UIViewControllerRepresentable {
    var onCapture: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var onCapture: (UIImage) -> Void
        init(onCapture: @escaping (UIImage) -> Void) { self.onCapture = onCapture }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                onCapture(image)
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
