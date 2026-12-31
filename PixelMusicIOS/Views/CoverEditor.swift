import SwiftUI
import PhotosUI

struct CoverEditor: View {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var selection: PhotosPickerItem?
    @State private var source: UIImage?
    @State private var scale = 1.0
    @State private var x = 0.5
    @State private var y = 0.5
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                PhotosPicker("Choose artwork", selection: $selection, matching: .images)
                if let source {
                    preview(source).frame(maxWidth: .infinity)
                    Slider(value: $scale, in: 1...3).accessibilityLabel("Zoom")
                    Slider(value: $x, in: 0...1).accessibilityLabel("Horizontal position")
                    Slider(value: $y, in: 0...1).accessibilityLabel("Vertical position")
                    Button("Use crop") {
                        let renderer = ImageRenderer(content: preview(source))
                        renderer.scale = 4
                        image = renderer.uiImage
                        if image != nil { dismiss() } else { failed = true }
                    }
                }
                if failed { Text("Could not load artwork. Try another photo.") }
            }.navigationTitle("Crop artwork")
            .toolbar { Button("Cancel") { dismiss() } }
            .task(id: selection) {
                guard let selection else { return }
                let data = try? await selection.loadTransferable(type: Data.self)
                guard !Task.isCancelled else { return }
                source = data.flatMap { UIImage(data: $0) }
                failed = source == nil
                x = 0.5; y = 0.5; scale = 1
            }
        }
    }

    private func preview(_ photo: UIImage) -> some View {
        let factor = 240 * scale / max(1, min(photo.size.width, photo.size.height))
        let width = photo.size.width * factor
        let height = photo.size.height * factor
        return Image(uiImage: photo).resizable().frame(width: width, height: height)
            .offset(x: (width - 240) * (0.5 - x), y: (height - 240) * (0.5 - y))
            .frame(width: 240, height: 240).clipped()
    }
}
