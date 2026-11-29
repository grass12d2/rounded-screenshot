import SwiftUI

struct QueueListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            ForEach(model.items) { item in
                QueueRow(item: item)
                    .tag(item.id)
                    .contextMenu { contextMenu(for: item) }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand { model.removeSelected() }
        .accessibilityLabel("Queue")
    }

    @ViewBuilder
    private func contextMenu(for item: QueueItem) -> some View {
        Button("Show Original in Finder") { model.reveal(item.url) }
        if let output = item.outputURL {
            Button("Show Rounded Image in Finder") { model.reveal(output) }
        }
        if item.status != .queued, item.status != .processing, item.info != nil {
            Button(item.outputURL == nil ? String(localized: "Retry") : String(localized: "Process Again")) { model.requeue(item) }
        }
        Divider()
        Button("Remove from Queue", role: .destructive) {
            model.remove(model.selection.contains(item.id) ? model.selection : [item.id])
        }
        .disabled(item.status == .processing)
    }
}

struct QueueRow: View {
    @Environment(AppModel.self) private var model
    let item: QueueItem
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 12) {
            Thumbnail(image: item.thumbnail)
                .task(id: item.id) { await item.loadThumbnailIfNeeded() }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.fileName)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 0) {
                    if let info = item.info {
                        Text(Self.summary(of: info) + " · ")
                            .fixedSize()
                    }
                    Text(item.folderDisplayPath)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .help(item.folderDisplayPath)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                if let message = statusMessage {
                    Text(message.text)
                        .font(.callout)
                        .foregroundStyle(message.isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isHovering, item.status != .processing {
                Button("Remove", systemImage: "xmark.circle.fill") { model.remove([item.id]) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Remove from queue")
            }
            StatusBadge(status: item.status)
        }
        .padding(.vertical, 5)
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Remove from Queue") { model.remove([item.id]) }
    }

    static func summary(of info: ImageInfo) -> String {
        "\(info.pixelWidth) × \(info.pixelHeight) · " + (info.isAnimatedGIF ? String(localized: "GIF (first frame only)") : info.formatName)
    }

    private var statusMessage: (text: String, isError: Bool)? {
        switch item.status {
        case .failed(let error): (error.localizedDescription, true)
        case .completed(let output): (String(localized: "Saved as \(output.lastPathComponent)"), false)
        default: nil
        }
    }
}

private struct Thumbnail: View {
    let image: CGImage?

    var body: some View {
        ZStack {
            Checkerboard(squareSize: 4)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(.separator, lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}

struct StatusBadge: View {
    let status: QueueItem.Status

    var body: some View {
        Group {
            switch status {
            case .queued:
                Text("Queued")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .processing:
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Processing")
            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("Completed")
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Failed")
            }
        }
        .frame(minWidth: 52, alignment: .trailing)
        .help(helpText)
    }

    private var helpText: String {
        switch status {
        case .queued: String(localized: "Waiting to be processed")
        case .processing: String(localized: "Processing…")
        case .completed: String(localized: "Completed")
        case .failed(let error): error.localizedDescription
        }
    }
}
