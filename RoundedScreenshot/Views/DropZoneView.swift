import SwiftUI

/// Empty-state drop target shown when the queue is empty.
struct DropZoneView: View {
    @Environment(AppModel.self) private var model
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 14) {
            if model.isScanning {
                ProgressView()
                    .controlSize(.large)
                    .padding(.bottom, 4)
                Text("Looking for images…")
                    .font(.title3.weight(.medium))
            } else {
                Image(systemName: isTargeted ? "arrow.down.circle" : "photo.on.rectangle.angled")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(height: 56)

                VStack(spacing: 6) {
                    Text("Drop Screenshots or Folders")
                        .font(.title2.weight(.semibold))
                    Text("Images get transparent rounded corners and are saved as PNG.\nFolders are scanned recursively. Originals are never changed.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 10) {
                    Button("Add Images…") { model.presentAddImages() }
                    Button("Add Folder…") { model.presentAddFolder() }
                }
                .controlSize(.large)
                .padding(.top, 6)

                Text(SupportedImageTypes.displayList.replacingOccurrences(of: ", ", with: " · "))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.07) : .clear)
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    isTargeted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.separator),
                    style: StrokeStyle(lineWidth: isTargeted ? 2 : 1.5, dash: [7, 6])
                )
        }
        .padding(20)
        .animation(.easeOut(duration: 0.15), value: isTargeted)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Drop area. Drop images or folders here to add them to the queue.")
    }
}
