import Combine
import SwiftUI

// MARK: - Surfaces

extension View {
    /// The standard surface: a `surface` fill with a hairline border and, in the light appearance, a soft two-layer
    /// shadow. A tint adds a wash of that color and a tinted border. The card does not stretch; put
    /// `.frame(maxWidth: .infinity, alignment: .leading)` before it for a full-width card, or use `Card`.
    func card(padding: CGFloat = Theme.Space.l, tint: Color? = nil) -> some View {
        modifier(CardModifier(padding: padding, tint: tint))
    }

    /// The sunken, bordered surface behind a value that can be edited.
    func inputWell(padding: CGFloat = Theme.Space.m) -> some View {
        modifier(InputWellModifier(padding: padding))
    }
}

/// Draws the card surface behind padded content.
private struct CardModifier: ViewModifier {
    let padding: CGFloat
    let tint: Color?
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background { background }
            .overlay { border }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
    }

    private var isLight: Bool { colorScheme == .light }

    private var background: some View {
        shape.fill(Theme.surface)
            .overlay { shape.fill(washColor) }
            .shadow(color: Theme.ink.opacity(isLight ? 0.05 : 0), radius: 1, x: 0, y: 1)
            .shadow(color: Theme.ink.opacity(isLight ? 0.06 : 0), radius: 14, x: 0, y: 6)
    }

    private var washColor: Color {
        guard let tint else { return Color.clear }
        return Theme.soft(tint)
    }

    private var border: some View {
        shape.strokeBorder(borderColor, lineWidth: 1)
            .allowsHitTesting(false)
    }

    private var borderColor: Color {
        guard let tint else { return Theme.hairline }
        return tint.opacity(0.28)
    }
}

/// Draws the input well behind padded content.
private struct InputWellModifier: ViewModifier {
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Theme.sunken, in: RoundedRectangle(cornerRadius: Theme.Radius.well, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.well, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// A full-width column of content on the card surface.
struct Card<Content: View>: View {
    private let tint: Color?
    private let padding: CGFloat
    private let spacing: CGFloat
    private let content: Content

    init(tint: Color? = nil, padding: CGFloat = Theme.Space.l, spacing: CGFloat = Theme.Space.m,
         @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.padding = padding
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .card(padding: padding, tint: tint)
    }
}

// MARK: - Page

/// The geometry a page is laid out in: its size, whether it takes two columns and whether it is too short for the
/// pinned action bar.
struct PageLayout {
    let size: CGSize
    let twoColumns: Bool
    let short: Bool
}

extension PageLayout {
    init(size: CGSize, dynamicTypeSize: DynamicTypeSize) {
        let wide = size.width >= Theme.Layout.twoColumnWidth && !dynamicTypeSize.isAccessibilitySize
        self.init(size: size, twoColumns: wide, short: wide && size.height < Theme.Layout.shortHeight)
    }

    /// The horizontal page margin for this width.
    var margin: CGFloat {
        size.width >= Theme.Layout.wideMarginWidth ? Theme.Layout.widePageMargin : Theme.Layout.pageMargin
    }
}

/// A page: the display title, an optional subtitle and trailing actions over scrolling content at the page width,
/// with the screen's one primary action pinned to the bottom edge. In a short window the bar is not shown and the
/// screen places its action inline.
struct PageScaffold<Trailing: View, Content: View, Action: View>: View {
    private let title: String?
    private let subtitle: String?
    private let width: CGFloat
    private let pinsAction: Bool
    private let trailing: () -> Trailing
    private let content: (PageLayout) -> Content
    private let action: (PageLayout) -> Action
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var keyboardVisible = false

    init(title: String?, subtitle: String? = nil, width: CGFloat = Theme.Layout.pageWidth,
         @ViewBuilder trailing: @escaping () -> Trailing,
         @ViewBuilder content: @escaping (PageLayout) -> Content,
         @ViewBuilder action: @escaping (PageLayout) -> Action) {
        self.init(pinsAction: true, title: title, subtitle: subtitle, width: width,
                  trailing: trailing, content: content, action: action)
    }

    private init(pinsAction: Bool, title: String?, subtitle: String?, width: CGFloat,
                 trailing: @escaping () -> Trailing,
                 content: @escaping (PageLayout) -> Content,
                 action: @escaping (PageLayout) -> Action) {
        self.pinsAction = pinsAction
        self.title = title
        self.subtitle = subtitle
        self.width = width
        self.trailing = trailing
        self.content = content
        self.action = action
    }

    var body: some View {
        GeometryReader { proxy in
            page(PageLayout(size: proxy.size, dynamicTypeSize: dynamicTypeSize))
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
    }

    private func page(_ layout: PageLayout) -> some View {
        // Keep the dock out of the scroll viewport, including its accessibility hit area.
        VStack(spacing: 0) {
            ScrollView {
                column(layout)
            }
            .scrollDismissesKeyboard(.interactively)
            bar(layout)
        }
        .background(Theme.canvas)
    }

    private func column(_ layout: PageLayout) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            if let title {
                header(title)
            }
            content(layout)
        }
        .frame(maxWidth: width, alignment: .leading)
        .padding(.horizontal, layout.margin)
        .padding(.top, Theme.Space.l)
        .padding(.bottom, Theme.Space.xl)
        .frame(maxWidth: .infinity)
    }

    private func header(_ title: String) -> some View {
        HStack(alignment: .bottom, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: title)
                    .font(Theme.Fonts.display)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page.title")
                if let subtitle {
                    Text(verbatim: subtitle)
                        .font(Theme.Fonts.callout)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Theme.Space.s)
            HStack(spacing: Theme.Space.s) { trailing() }
        }
    }

    @ViewBuilder
    private func bar(_ layout: PageLayout) -> some View {
        if pinsAction && !layout.short && !keyboardVisible {
            action(layout)
                .frame(maxWidth: Theme.Layout.actionWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, layout.margin)
                .padding(.vertical, Theme.Space.m)
                .background(Theme.canvas)
                .overlay(alignment: .top) { fade }
        }
    }

    // Content scrolling under the bar fades out instead of meeting a hard edge.
    private var fade: some View {
        LinearGradient(colors: [Theme.canvas.opacity(0), Theme.canvas], startPoint: .top, endPoint: .bottom)
            .frame(height: Theme.Space.l)
            .offset(y: -Theme.Space.l)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension PageScaffold where Trailing == EmptyView {
    init(title: String?, subtitle: String? = nil, width: CGFloat = Theme.Layout.pageWidth,
         @ViewBuilder content: @escaping (PageLayout) -> Content,
         @ViewBuilder action: @escaping (PageLayout) -> Action) {
        self.init(pinsAction: true, title: title, subtitle: subtitle, width: width,
                  trailing: { EmptyView() }, content: content, action: action)
    }
}

extension PageScaffold where Action == EmptyView {
    init(title: String?, subtitle: String? = nil, width: CGFloat = Theme.Layout.pageWidth,
         @ViewBuilder trailing: @escaping () -> Trailing,
         @ViewBuilder content: @escaping (PageLayout) -> Content) {
        self.init(pinsAction: false, title: title, subtitle: subtitle, width: width,
                  trailing: trailing, content: content, action: { _ in EmptyView() })
    }
}

extension PageScaffold where Trailing == EmptyView, Action == EmptyView {
    init(title: String?, subtitle: String? = nil, width: CGFloat = Theme.Layout.pageWidth,
         @ViewBuilder content: @escaping (PageLayout) -> Content) {
        self.init(pinsAction: false, title: title, subtitle: subtitle, width: width,
                  trailing: { EmptyView() }, content: content, action: { _ in EmptyView() })
    }
}

// MARK: - Headings

/// A section heading inside a page, with an optional supporting line.
struct SectionTitle: View {
    private let title: String
    private let subtitle: String?

    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: title)
                .font(Theme.Fonts.title2)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(Theme.Fonts.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The title of a card, with an optional symbol on a tinted badge.
struct CardTitle: View {
    private let title: String
    private let systemImage: String?

    init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if let systemImage {
                IconBadge(systemImage: systemImage, size: 28)
            }
            Text(verbatim: title)
                .font(Theme.Fonts.title3)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A small tracked label above a title or a value. Latin text is set in capitals; CJK text is left as written.
struct Eyebrow: View {
    private let text: String
    private let tint: Color

    init(_ text: String, tint: Color = Theme.inkSecondary) {
        self.text = text
        self.tint = tint
    }

    // CJK scripts have no capitals and need less tracking than Latin capitals.
    private var tracking: CGFloat {
        AppLanguage.resolvedCode == "en" ? 1.1 : 0.4
    }

    var body: some View {
        Text(verbatim: text)
            .font(Theme.Fonts.eyebrow)
            .tracking(tracking)
            .textCase(.uppercase)
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

// MARK: - Small indicators

/// A short status or attribute. Soft by default; `filled` for the one state that must stand out.
struct Pill: View {
    private let text: String
    private let systemImage: String?
    private let tint: Color
    private let filled: Bool

    init(_ text: String, systemImage: String? = nil, tint: Color = Theme.jade, filled: Bool = false) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
        self.filled = filled
    }

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            Text(verbatim: text)
        }
        .font(Theme.Fonts.caption.weight(.semibold))
        .foregroundStyle(filled ? Theme.onAccent : tint)
        .lineLimit(1)
        .padding(.horizontal, Theme.Space.s + 2)
        .padding(.vertical, Theme.Space.xs)
        .background(Capsule(style: .continuous).fill(filled ? tint : Theme.soft(tint)))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A symbol on a tinted rounded square. Decorative, so hidden from VoiceOver.
struct IconBadge: View {
    private let systemImage: String
    private let tint: Color
    private let size: CGFloat

    init(systemImage: String, tint: Color = Theme.jade, size: CGFloat = 36) {
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(Theme.soft(tint))
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(tint.opacity(0.18), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .accessibilityHidden(true)
    }
}

/// A one-point divider between rows.
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

// MARK: - Empty state

/// What a place is for and the one action that fills it.
struct EmptyState: View {
    private let systemImage: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    init(systemImage: String, title: String, message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            IconBadge(systemImage: systemImage, tint: Theme.jade, size: 60)
            texts
            if let actionTitle, let action {
                Button(action: action) { Text(verbatim: actionTitle) }
                    .buttonStyle(.boPrimary)
                    .padding(.top, Theme.Space.xs)
            }
        }
        .padding(.vertical, Theme.Space.xxl)
        .padding(.horizontal, Theme.Space.xl)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Theme.inkTertiary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
    }

    private var texts: some View {
        VStack(spacing: Theme.Space.s) {
            Text(verbatim: title)
                .font(Theme.display(.title2, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: message)
                .font(Theme.Fonts.callout)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
    }
}

// MARK: - Choices

/// A short row of exclusive choices in a sunken track.
struct SegmentedChoice<Value: Hashable>: View {
    private let options: [Value]
    @Binding private var selection: Value
    private let identifier: (Value) -> String
    private let label: (Value) -> String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ options: [Value], selection: Binding<Value>, identifier: @escaping (Value) -> String,
         label: @escaping (Value) -> String) {
        self.options = options
        self._selection = selection
        self.identifier = identifier
        self.label = label
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(3)
        .background(Theme.sunken, in: RoundedRectangle(cornerRadius: Theme.Radius.well, style: .continuous))
    }

    private func segment(_ option: Value) -> some View {
        let selected: Bool = option == selection
        return Button {
            withAnimation(Theme.change(reduceMotion)) { selection = option }
        } label: {
            Text(verbatim: label(option))
                .font(selected ? Theme.Fonts.calloutStrong : Theme.Fonts.callout)
                .foregroundStyle(selected ? Theme.ink : Theme.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.Space.xs)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.touchTarget)
                .background { segmentFill(selected) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier(option))
    }

    @ViewBuilder
    private func segmentFill(_ selected: Bool) -> some View {
        if selected {
            RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Theme.ink.opacity(0.08), radius: 2, x: 0, y: 1)
        }
    }
}

/// A selectable chip. `onPress` runs on the press edge, before the touch is released.
struct Chip: View {
    let title: String
    var selected = false
    var symbol: String?
    var onPress: (() -> Void)? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.xs) {
                if !selected, let symbol {
                    Image(systemName: symbol).font(Theme.Fonts.caption).accessibilityHidden(true)
                }
                Text(verbatim: title).multilineTextAlignment(.leading).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.boChip(selected: selected, onPress: onPress))
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The screen's one primary action: a full-width filled button, normally pinned by `PageScaffold`.
struct PrimaryAction: View {
    var title: String
    var icon: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label { Text(verbatim: title) } icon: { Image(systemName: icon) }
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.boPrimaryLarge)
    }
}

// MARK: - Layout

/// Chips that wrap onto as many rows as they need.
struct FlowLayout: Layout {
    var spacing: CGFloat = Theme.Space.s

    private struct Placement {
        let point: CGPoint
        let proposal: ProposedViewSize
    }

    private func arrangement(in width: CGFloat, subviews: Subviews) -> (placements: [Placement], size: CGSize) {
        var placements: [Placement] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            // Round up the intrinsic width so CJK glyph advances do not truncate at a pixel boundary.
            let ideal = view.sizeThatFits(.unspecified)
            let allocatedWidth = min(max(0, width), ceil(ideal.width) + 1)
            let proposal = ProposedViewSize(width: allocatedWidth, height: nil)
            let size = view.sizeThatFits(proposal)
            if x > 0 && x + allocatedWidth > width {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            placements.append(Placement(point: CGPoint(x: x, y: y), proposal: proposal))
            widest = max(widest, x + allocatedWidth)
            rowHeight = max(rowHeight, size.height)
            x += allocatedWidth + spacing
        }
        return (placements, CGSize(width: width.isFinite ? max(0, width) : widest, height: y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(in: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, placement) in zip(subviews, arrangement(in: bounds.width, subviews: subviews).placements) {
            view.place(at: CGPoint(x: bounds.minX + placement.point.x, y: bounds.minY + placement.point.y),
                       proposal: placement.proposal)
        }
    }
}

/// One or two columns: side by side, top-aligned, when `wide`; otherwise stacked.
struct Columns<Content: View>: View {
    private let wide: Bool
    private let spacing: CGFloat
    private let content: Content

    init(wide: Bool, spacing: CGFloat = Theme.Space.l, @ViewBuilder content: () -> Content) {
        self.wide = wide
        self.spacing = spacing
        self.content = content()
    }

    private var layout: AnyLayout {
        wide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
    }

    var body: some View {
        layout { content }
    }
}
