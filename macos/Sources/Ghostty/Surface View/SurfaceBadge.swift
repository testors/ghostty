import SwiftUI

extension Ghostty {
    /// The name of a terminal in large translucent text at the top right of its surface.
    ///
    /// The text is drawn above the terminal, so the terminal's own text shows through it.
    struct SurfaceBadge: View {
        let text: String
        let color: Color
        let opacity: Double

        /// The font size of a short badge. A badge too long for `maxSize` at this size shrinks to fit.
        let fontSize: CGFloat

        /// The smallest a long badge shrinks to, as a fraction of `fontSize`, before it's truncated.
        private static let minimumScale: CGFloat = 0.25

        /// The largest fraction of the surface that the badge covers. These are iTerm2's defaults.
        private static let maxSize = CGSize(width: 0.5, height: 0.2)

        /// The trailing inset keeps the badge clear of the scroller.
        private static let insets = EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 16)

        var body: some View {
            GeometryReader { geo in
                Text(verbatim: text)
                    .font(.system(size: fontSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(Self.minimumScale)
                    .foregroundStyle(color.opacity(opacity))
                    .frame(
                        maxWidth: geo.size.width * Self.maxSize.width,
                        maxHeight: geo.size.height * Self.maxSize.height,
                        alignment: .topTrailing)
                    .padding(Self.insets)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            .allowsHitTesting(false)
        }
    }
}
