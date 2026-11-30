import SwiftUI

/// What a folding device (iPhone Duo) changes about the window: whether the
/// device folds at all, and the system column it keeps in most postures.
struct DevicePosture: Equatable {
    /// The device reported a hinge.
    var folds = false
    var systemColumn: SystemColumn?
}

/// The strip a folding device keeps outside the safe area for its clock:
/// ordinary screen the app may use, except where the system occludes it.
struct SystemColumn: Equatable {
    enum Side { case left, right }

    var side: Side
    var width: CGFloat
    /// The column's tallest unoccluded span, in window space.
    var free: ClosedRange<CGFloat>
    /// The unoccluded run up from the window's bottom edge — the room a
    /// bottom sheet has before it meets the clock.
    var bottomRoom: CGFloat
    /// How far the system's own icons sit off the column's centreline; the
    /// app's controls shift by the same to line up under them.
    var centerOffset: CGFloat
}

extension View {
    /// Sizes a control stack to `column` and lines it up under the clock.
    func centered(in column: SystemColumn) -> some View {
        frame(width: column.width).offset(x: column.centerOffset)
    }
}

extension EnvironmentValues {
    var devicePosture: DevicePosture {
        get { self[DevicePostureKey.self] }
        set { self[DevicePostureKey.self] = newValue }
    }
}

private struct DevicePostureKey: EnvironmentKey {
    static let defaultValue = DevicePosture()
}

extension View {
    /// Tracks the window's posture and publishes it to this view's subtree.
    public func tracksDevicePosture() -> some View { modifier(DevicePostureTracker()) }
}

private struct DevicePostureTracker: ViewModifier {
    @State private var posture = DevicePosture()

    func body(content: Content) -> some View {
        content
            .environment(\.devicePosture, posture)
            #if os(iOS)
        .background(DevicePostureReader(posture: $posture).ignoresSafeArea())
            #endif
    }
}

#if os(iOS)
import UIKit

extension SystemColumn {
    /// The column in `window`: a side safe-area inset the system occludes only
    /// in part. Several occlusions can share it (the clock, the camera).
    @available(iOS 27.1, *)
    @MainActor static func current(in window: UIWindow) -> SystemColumn? {
        let bounds = window.bounds
        let insets = window.safeAreaInsets
        let side: Side
        let band: ClosedRange<CGFloat>
        if insets.right > 0 {
            side = .right
            band = (bounds.maxX - insets.right)...bounds.maxX
        } else if insets.left > 0 {
            side = .left
            band = bounds.minX...(bounds.minX + insets.left)
        } else {
            return nil
        }
        let frames = window.reservedRegions(kind: .occlusion)
            .map(\.frame)
            .filter { $0.maxX > band.lowerBound && $0.minX < band.upperBound }
        // The narrowest occlusion is the camera, which the clock centres on.
        guard let camera = frames.min(by: { $0.width < $1.width }),
            let lowest = frames.map(\.maxY).max()
        else { return nil }
        return SystemColumn(
            side: side, width: band.upperBound - band.lowerBound,
            free: tallestGap(
                in: bounds.minY...bounds.maxY, around: frames.map { $0.minY...$0.maxY }),
            bottomRoom: max(0, bounds.maxY - lowest),
            centerOffset: camera.midX - (band.lowerBound + band.upperBound) / 2)
    }

    static func tallestGap(
        in span: ClosedRange<CGFloat>, around occluded: [ClosedRange<CGFloat>]
    ) -> ClosedRange<CGFloat> {
        var best = span.lowerBound...span.lowerBound
        var cursor = span.lowerBound
        let ends =
            occluded.sorted { $0.lowerBound < $1.lowerBound } + [span.upperBound...span.upperBound]
        for range in ends {
            let gapEnd = min(max(range.lowerBound, cursor), span.upperBound)
            if gapEnd - cursor > best.upperBound - best.lowerBound { best = cursor...gapEnd }
            cursor = min(max(cursor, range.upperBound), span.upperBound)
        }
        return best
    }
}

/// Reads the posture off the window, again whenever its geometry, safe area
/// or the SwiftUI tree above it changes (rotation, fold, a growing clock pill).
private struct DevicePostureReader: UIViewRepresentable {
    @Binding var posture: DevicePosture

    func makeUIView(context: Context) -> Probe {
        Probe { posture = $0 }
    }

    func updateUIView(_ probe: Probe, context: Context) { probe.report() }

    final class Probe: UIView {
        private let onChange: (DevicePosture) -> Void
        private var reported = DevicePosture()
        /// Sticky: a hinge doesn't go away, though its updates can.
        private var folds = false

        init(onChange: @escaping (DevicePosture) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            guard #available(iOS 27.1, *) else { return }
            addInteraction(
                UIHingeInteraction { [weak self] _, update in
                    guard let self, update.hinge != nil else { return }
                    folds = true
                    report()
                })
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        func report() {
            guard #available(iOS 27.1, *), folds, let window else { return }
            let posture = DevicePosture(folds: true, systemColumn: .current(in: window))
            guard posture != reported else { return }
            reported = posture
            // Deferred: a layout pass must not write SwiftUI state inline.
            DispatchQueue.main.async { [onChange] in onChange(posture) }
        }
    }
}
#endif
