import SwiftUI

/// Subtle checkerboard that makes transparent pixels visible.
struct Checkerboard: View {
    var squareSize: CGFloat = 8
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let (light, dark) = colors
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))
            var path = Path()
            let columns = Int((size.width / squareSize).rounded(.up))
            let rows = Int((size.height / squareSize).rounded(.up))
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    path.addRect(CGRect(x: CGFloat(column) * squareSize, y: CGFloat(row) * squareSize,
                                        width: squareSize, height: squareSize))
                }
            }
            context.fill(path, with: .color(dark))
        }
        .accessibilityHidden(true)
    }

    private var colors: (Color, Color) {
        colorScheme == .dark
            ? (Color(white: 0.20), Color(white: 0.15))
            : (Color(white: 1.00), Color(white: 0.89))
    }
}
