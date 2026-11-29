import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("Preview") {
                PreviewPane(item: model.previewItem, radius: model.radius)
            }
            Section("Corner Radius") {
                RadiusControl()
            }
            Section("Output") {
                OutputControl()
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Preview

private struct PreviewPane: View {
    let item: QueueItem?
    let radius: Int

    private struct Key: Equatable {
        let itemID: UUID?
        let radius: Int
    }

    @State private var base: (itemID: UUID, image: CGImage)?
    @State private var rounded: CGImage?
    @State private var failedToLoad = false
    @State private var showOriginal = false

    var body: some View {
        VStack(spacing: 10) {
            canvas
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8, style: .continuous))

            if item?.info != nil {
                Picker("Preview mode", selection: $showOriginal) {
                    Text("Rounded").tag(false)
                    Text("Original").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Compare the rounded result with the original image")
            }

            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .task(id: Key(itemID: item?.id, radius: radius)) { await updatePreview() }
    }

    @ViewBuilder
    private var canvas: some View {
        if let item {
            if let image = showOriginal ? base?.image : (rounded ?? base?.image) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .background { Checkerboard(squareSize: 6) }
                    .padding(12)
                    .accessibilityElement()
                    .accessibilityLabel(showOriginal
                        ? String(localized: "Original \(item.fileName)")
                        : String(localized: "\(item.fileName) with \(radius) pixel rounded corners"))
            } else if item.info == nil || failedToLoad {
                placeholder("Preview Unavailable", systemImage: "exclamationmark.triangle",
                            detail: item.error?.localizedDescription)
            } else {
                ProgressView().controlSize(.small)
            }
        } else {
            placeholder("No Image Selected", systemImage: "photo",
                        detail: String(localized: "Select an image in the queue to preview it."))
        }
    }

    private func placeholder(_ title: LocalizedStringKey, systemImage: String, detail: String?) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
    }

    private var caption: String? {
        guard let info = item?.info else { return nil }
        var lines = ["\(info.pixelWidth) × \(info.pixelHeight) px · \(info.formatName)"]
        let effective = RoundedCornerRenderer.clampedRadius(Double(radius), width: info.pixelWidth, height: info.pixelHeight)
        if Int(effective) < radius {
            lines.append(String(localized: "Radius limited to \(Int(effective)) px for this image."))
        }
        if info.isAnimatedGIF {
            lines.append(String(localized: "Animated GIF: only the first frame is exported."))
        }
        return lines.joined(separator: "\n")
    }

    /// Renders a downscaled copy with the export renderer, scaling the radius proportionally.
    private func updatePreview() async {
        guard let item, let info = item.info else {
            base = nil
            rounded = nil
            return
        }
        if base?.itemID != item.id {
            rounded = nil
            failedToLoad = false
            let url = item.url
            let image = await Task.detached(priority: .userInitiated) {
                ImageDecoder.orientedThumbnail(of: url, maxPixelSize: 1024)
            }.value
            guard !Task.isCancelled else { return }
            guard let image else {
                base = nil
                failedToLoad = true
                return
            }
            base = (item.id, image)
        }
        guard let image = base?.image else { return }

        let fullRadius = RoundedCornerRenderer.clampedRadius(
            Double(radius), width: info.pixelWidth, height: info.pixelHeight
        )
        let scaledRadius = fullRadius * Double(image.width) / Double(info.pixelWidth)
        let result = await Task.detached(priority: .userInitiated) {
            try? RoundedCornerRenderer.render(image, radius: scaledRadius)
        }.value
        guard !Task.isCancelled else { return }
        rounded = result
    }
}

// MARK: - Radius

private struct RadiusControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let value = Binding<Int>(get: { model.radius }, set: { model.setRadius($0) })
        let sliderValue = Binding<Double>(
            get: { Double(min(model.radius, AppModel.sliderRange.upperBound)) },
            set: { model.setRadius(Int($0.rounded())) }
        )

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Slider(
                    value: sliderValue,
                    in: Double(AppModel.sliderRange.lowerBound)...Double(AppModel.sliderRange.upperBound)
                ) {
                    Text("Corner radius")
                } minimumValueLabel: {
                    Text("0").font(.caption2).foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("100").font(.caption2).foregroundStyle(.secondary)
                }
                .labelsHidden()
                .accessibilityValue("\(model.radius) pixels")

                TextField("Radius in pixels", value: value, format: .number.grouping(.never))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 50)
                    .help("Exact radius in image pixels (0–\(AppModel.fieldRange.upperBound))")
                Text("px")
                    .foregroundStyle(.secondary)
                Stepper("Radius", value: value, in: AppModel.fieldRange)
                    .labelsHidden()
                    .accessibilityLabel("Adjust radius by one pixel")
            }

            HStack(alignment: .firstTextBaseline) {
                Text("Measured in image pixels. \(AppModel.defaultRadius) px ≈ 20 pt on a Retina (2×) screenshot.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if model.radius != AppModel.defaultRadius {
                    Button("Reset") { model.setRadius(AppModel.defaultRadius) }
                        .controlSize(.small)
                        .help("Reset to \(AppModel.defaultRadius) px")
                }
            }
        }
        .disabled(model.isProcessing)
    }
}

// MARK: - Output

private struct OutputControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: model.outputFolder == nil ? "arrow.uturn.down.square" : "folder.fill")
                    .font(.title3)
                    .foregroundStyle(model.outputFolder == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if let folder = model.outputFolder {
                        Text(folder.lastPathComponent)
                            .lineLimit(1)
                        Text((folder.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .help(folder.path)
                    } else {
                        Text("Next to each original")
                        Text("Each image is saved in its own folder.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.outputFolder.map { String(localized: "Output folder: \($0.lastPathComponent)") }
                ?? String(localized: "Output: next to each original image"))

            HStack {
                Button(model.outputFolder == nil ? String(localized: "Choose Folder…") : String(localized: "Change…")) { model.chooseOutputFolder() }
                    .help("Save all rounded images into one folder (⌥⌘O)")
                if model.outputFolder != nil {
                    Button("Use Original Folders") { model.setOutputFolder(nil) }
                        .help("Save each rounded image next to its original")
                }
            }

            Text("Saved as PNG with “-rounded” added to the name. Existing files are never replaced; a number is added instead.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(model.isProcessing)
    }
}
