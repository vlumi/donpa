import SwiftUI

/// The one sheet chrome, both platforms: iOS wraps content in a
/// NavigationStack with an inline title and a Done confirmation item; macOS
/// renders the title, the content, and a bottom bar with an optional leading
/// accessory and the default-action Done. Esc dismisses on both. Sheets keep
/// only their content and sizing knobs.
struct SheetScaffold<Content: View, MacFooter: View, MacBackground: View, IOSBottomBar: View>:
    View
{
    /// The sheet's one dismissing control: Done for read-and-close sheets,
    /// Cancel where dismissing means abandoning (scanning, confirm flows).
    enum DismissStyle {
        case done, cancel

        var label: LocalizedStringKey { self == .done ? "Done" : "Cancel" }
    }

    let title: LocalizedStringKey
    var dismissStyle: DismissStyle = .done
    var macMinWidth: CGFloat = 300
    var macIdealWidth: CGFloat?
    var macMinHeight: CGFloat?
    var macIdealHeight: CGFloat?
    /// iOS: size the sheet's detent to the content's natural height.
    var fitContentDetent = false
    /// iOS: wrap the content in a ScrollView (the detent still measures the
    /// UNSCROLLED content, so nothing changes when everything fits).
    var iosScrolls = false
    /// macOS: hug the natural height when the content fits, scroll when not
    /// (short windows, large text). Title and Done stay pinned outside.
    var macScrollFallback = false
    @ViewBuilder var content: Content
    /// macOS bottom bar, leading side (e.g. the Record's sync control).
    @ViewBuilder var macFooter: MacFooter
    /// macOS chrome background — the seat for a sheet's KeyCatcher.
    @ViewBuilder var macBackground: MacBackground
    /// iOS bottom bar pinned under the content (a Divider + `.bar` backing).
    @ViewBuilder var iosBottomBar: IOSBottomBar
    /// macOS: drive the width firmly (two-column sheets) instead of minimums.
    var macFixedWidth: CGFloat?
    /// macOS: cap growth; the sheet still sizes to content below the cap.
    var macMaxHeight: CGFloat?

    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @Environment(\.devicePosture) private var devicePosture
    @State private var contentHeight: CGFloat = 0
    @State private var sheetHeight: CGFloat = 0
    @State private var sheetSideInset: CGFloat = 0
    #endif

    var body: some View {
        chrome
            .escDismisses { dismiss() }
    }

    private var dismissButton: some View {
        Button {
            dismiss()
        } label: {
            Text(dismissStyle.label, bundle: .module)
        }
        .accessibilityIdentifier("sheet.done")
    }

    #if os(iOS)
    private var chrome: some View {
        NavigationStack {
            scrollingContent
                .safeAreaInset(edge: .bottom) { bottomBarIfAny }
                .navigationTitle(Text(title, bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if coveredColumn == nil {
                        ToolbarItem(
                            placement: dismissStyle == .done
                                ? .confirmationAction : .cancellationAction
                        ) { dismissButton }
                    }
                }
        }
        .overlay(alignment: .topLeading) { columnCloseButton }
        .background(sheetHeightReader.ignoresSafeArea())
        .modifier(FitContentDetent(enabled: fitContentDetent, height: contentHeight))
    }

    /// The sheet covers the system column too, so the dismiss control lives
    /// there — at the sheet's top, or just under the clock on a tall sheet.
    @ViewBuilder private var columnCloseButton: some View {
        if let column = coveredColumn, sheetHeight > 0 {
            GeometryReader { geo in
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 40)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(dismissStyle.label, bundle: .module))
                .accessibilityIdentifier("sheet.done")
                .centered(in: column)
                .padding(.top, max(0, sheetHeight - column.bottomRoom) + 16)
                // Shifted out of the safe area into the column.
                .offset(x: column.side == .right ? geo.size.width : -column.width)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    /// The system column, when this sheet lies over it. A sheet that floats
    /// as a card in the middle of a wide screen leaves the column alone and
    /// keeps its own Done.
    private var coveredColumn: SystemColumn? {
        guard let column = devicePosture.systemColumn, sheetSideInset >= column.width else {
            return nil
        }
        return column
    }

    private var sheetHeightReader: some View {
        GeometryReader { geo in
            let inset = max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing)
            Color.clear
                .onAppear {
                    sheetHeight = geo.size.height
                    sheetSideInset = inset
                }
                .onChangeCompat(of: geo.size.height) { sheetHeight = $0 }
                .onChangeCompat(of: inset) { sheetSideInset = $0 }
        }
    }

    @ViewBuilder private var scrollingContent: some View {
        let measured = content.background(heightReader)
        if iosScrolls {
            ScrollView { measured }
        } else {
            measured
        }
    }

    @ViewBuilder private var bottomBarIfAny: some View {
        if !(iosBottomBar is EmptyView) {
            VStack(spacing: 0) {
                Divider()
                iosBottomBar
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .background(.bar)
        }
    }

    @ViewBuilder private var heightReader: some View {
        if fitContentDetent {
            GeometryReader { geo in
                Color.clear.onAppear { contentHeight = geo.size.height }
                    .onChangeCompat(of: geo.size.height) { contentHeight = $0 }
            }
        }
    }
    #else
    private var chrome: some View {
        VStack(spacing: 16) {
            Text(title, bundle: .module).font(.title2.bold())
            fittingContent
            HStack(spacing: 12) {
                macFooter
                Spacer()
                dismissButton.keyboardShortcut(
                    dismissStyle == .done ? .defaultAction : .cancelAction)
            }
        }
        .padding(20)
        .frame(width: macFixedWidth)
        .frame(
            minWidth: macFixedWidth == nil ? macMinWidth : nil, idealWidth: macIdealWidth,
            minHeight: macMinHeight, idealHeight: macIdealHeight
        )
        .frame(maxHeight: macMaxHeight)
        .background(macBackground)
    }

    @ViewBuilder private var fittingContent: some View {
        if macScrollFallback {
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
        } else {
            content
        }
    }
    #endif
}

extension SheetScaffold
where MacFooter == EmptyView, MacBackground == EmptyView, IOSBottomBar == EmptyView {
    init(
        _ title: LocalizedStringKey, dismissStyle: DismissStyle = .done,
        macMinWidth: CGFloat = 300, macIdealWidth: CGFloat? = nil,
        macMinHeight: CGFloat? = nil, macIdealHeight: CGFloat? = nil,
        fitContentDetent: Bool = false, iosScrolls: Bool = false,
        macScrollFallback: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, dismissStyle: dismissStyle,
            macMinWidth: macMinWidth, macIdealWidth: macIdealWidth,
            macMinHeight: macMinHeight, macIdealHeight: macIdealHeight,
            fitContentDetent: fitContentDetent, iosScrolls: iosScrolls,
            macScrollFallback: macScrollFallback, content: content,
            macFooter: { EmptyView() }, macBackground: { EmptyView() },
            iosBottomBar: { EmptyView() })
    }
}

extension SheetScaffold where IOSBottomBar == EmptyView {
    init(
        title: LocalizedStringKey, dismissStyle: DismissStyle = .done,
        macMinWidth: CGFloat = 300, macIdealWidth: CGFloat? = nil,
        macMinHeight: CGFloat? = nil, macIdealHeight: CGFloat? = nil,
        fitContentDetent: Bool = false, iosScrolls: Bool = false,
        macScrollFallback: Bool = false,
        @ViewBuilder content: () -> Content,
        @ViewBuilder macFooter: () -> MacFooter,
        @ViewBuilder macBackground: () -> MacBackground
    ) {
        self.init(
            title: title, dismissStyle: dismissStyle,
            macMinWidth: macMinWidth, macIdealWidth: macIdealWidth,
            macMinHeight: macMinHeight, macIdealHeight: macIdealHeight,
            fitContentDetent: fitContentDetent, iosScrolls: iosScrolls,
            macScrollFallback: macScrollFallback, content: content,
            macFooter: macFooter, macBackground: macBackground,
            iosBottomBar: { EmptyView() })
    }
}

#if os(iOS)
/// `.height(_)` detent from the measured content, `.medium` until measured.
private struct FitContentDetent: ViewModifier {
    let enabled: Bool
    let height: CGFloat

    func body(content: Content) -> some View {
        if enabled {
            content.presentationDetents(height > 0 ? [.height(height + 64)] : [.medium])
        } else {
            content
        }
    }
}
#endif
