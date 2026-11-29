import SwiftUI

/// Bottom bar: progress while processing, a summary afterwards, otherwise queue status.
struct StatusBarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            content
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 34)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private var content: some View {
        if model.isProcessing {
            processing
        } else if let batch = model.batch, batch.isFinished {
            summary(batch)
        } else if model.isScanning {
            ProgressView().controlSize(.small)
            Text("Scanning for images…")
                .foregroundStyle(.secondary)
            Spacer()
        } else if let notice = model.notice {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(notice)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(notice)
            Spacer()
            dismissButton { model.notice = nil }
        } else {
            idle
        }
    }

    @ViewBuilder
    private var processing: some View {
        let progress = model.batchProgress
        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            .frame(width: 140)
            .accessibilityLabel("Overall progress")
        Text("Processing \(min(progress.done + 1, progress.total)) of \(progress.total)")
            .monospacedDigit()
        if let name = model.currentItem?.fileName {
            Text(name)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        Spacer()
        counts(completed: model.batch?.completed ?? 0, failed: model.batch?.failed ?? 0)
    }

    @ViewBuilder
    private func summary(_ batch: BatchSummary) -> some View {
        let hasFailures = batch.failed > 0
        Image(systemName: hasFailures ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .foregroundStyle(hasFailures ? .orange : .green)
            .accessibilityHidden(true)
        Text(summaryText(batch))
            .lineLimit(1)
        Spacer()
        if !batch.outputs.isEmpty {
            let folders = batch.outputFolders
            if folders.count == 1 {
                Button("Show in Finder") { model.revealOutputs() }
                    .controlSize(.small)
            } else {
                Menu("Show in Finder") {
                    Button("All Rounded Images") { model.revealOutputs() }
                    Divider()
                    ForEach(folders, id: \.self) { folder in
                        Button((folder.path as NSString).abbreviatingWithTildeInPath) {
                            model.revealOutputs(in: folder)
                        }
                    }
                }
                .controlSize(.small)
                .fixedSize()
                .help("Rounded images were saved in \(folders.count) folders")
            }
        }
        dismissButton { model.dismissBatchSummary() }
    }

    private func summaryText(_ batch: BatchSummary) -> String {
        let done = "\(batch.completed) \(batch.completed == 1 ? "image" : "images") rounded"
        let failed = batch.failed > 0 ? ", \(batch.failed) failed" : ""
        let remaining = model.queuedCount > 0 ? " · \(model.queuedCount) still queued" : ""
        return (batch.wasStopped ? "Stopped. " : "Done. ") + done + failed + remaining
    }

    @ViewBuilder
    private var idle: some View {
        if model.items.isEmpty {
            Text("Add images to get started")
                .foregroundStyle(.secondary)
        } else {
            let queued = model.queuedCount
            Text(queued == 0 ? "Nothing left to process" : "\(queued) ready to process")
                .foregroundStyle(.secondary)
            if model.failedCount > 0 {
                Text("· \(model.failedCount) failed")
                    .foregroundStyle(.orange)
            }
        }
        Spacer()
        Label(
            model.outputFolder.map { "Saving to \($0.lastPathComponent)" } ?? "Saving next to originals",
            systemImage: model.outputFolder == nil ? "arrow.uturn.down" : "folder"
        )
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func counts(completed: Int, failed: Int) -> some View {
        HStack(spacing: 10) {
            Label("\(completed)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel("\(completed) completed")
            if failed > 0 {
                Label("\(failed)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("\(failed) failed")
            }
        }
        .monospacedDigit()
    }

    private func dismissButton(_ action: @escaping () -> Void) -> some View {
        Button("Dismiss", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Dismiss")
    }
}
