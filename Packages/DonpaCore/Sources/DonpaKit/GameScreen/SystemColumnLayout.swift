import SwiftUI

/// On a device with a system column (iPhone Duo), parks the control strip in
/// the column, clear of the clock, so the board keeps the whole safe area.
/// Everywhere else — or when the column is too short — shows `fallback`.
struct SystemColumnLayout<Board: View, Strip: View, Fallback: View>: View {
    /// The board area's geometry; its global frame places the strip.
    let area: GeometryProxy
    let board: Board
    let strip: Strip
    @ViewBuilder var fallback: Fallback

    @Environment(\.devicePosture) private var devicePosture
    @Environment(\.layoutDirection) private var layoutDirection

    /// Four actions and the stacked toggle, with their spacing.
    private static var stripMinHeight: CGFloat { 360 }

    var body: some View {
        if let column = devicePosture.systemColumn, let insets = stripInsets(in: column) {
            let trailing = (column.side == .right) == (layoutDirection == .leftToRight)
            let parked =
                strip
                .padding(.top, insets.top)
                .padding(.bottom, insets.bottom)
                .centered(in: column)
            HStack(spacing: 0) {
                if !trailing { parked }
                board
                if trailing { parked }
            }
            .ignoresSafeArea(.container, edges: trailing ? .trailing : .leading)
        } else {
            fallback
        }
    }

    /// The strip's clearance from the area's top and bottom; nil when what's
    /// left can't hold it.
    private func stripInsets(in column: SystemColumn) -> (top: CGFloat, bottom: CGFloat)? {
        let frame = area.frame(in: .global)
        let top = max(0, column.free.lowerBound - frame.minY)
        let bottom = max(0, frame.maxY - column.free.upperBound)
        guard frame.height - top - bottom >= Self.stripMinHeight else { return nil }
        return (top, bottom)
    }
}
