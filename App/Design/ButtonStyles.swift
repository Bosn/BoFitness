import SwiftUI

// Every style shows pressed and disabled states, follows Dynamic Type and keeps a touch target of at least 44 points.

/// Filled jade: the one primary action on a screen. The large form is the pinned action.
struct PrimaryButtonStyle: ButtonStyle {
    private let large: Bool
    private let tint: Color

    init(large: Bool = false, tint: Color = Theme.jade) {
        self.large = large
        self.tint = tint
    }

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, large: large, tint: tint)
    }
}

/// Bordered neutral, for every other action.
struct SecondaryButtonStyle: ButtonStyle {
    private let large: Bool

    init(large: Bool = false) {
        self.large = large
    }

    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration, large: large)
    }
}

/// Text only, for quiet actions inside a card or a row.
struct GhostButtonStyle: ButtonStyle {
    private let tint: Color

    init(tint: Color = Theme.jade) {
        self.tint = tint
    }

    func makeBody(configuration: Configuration) -> some View {
        GhostButtonBody(configuration: configuration, tint: tint)
    }
}

/// A selectable chip. The selected chip also shows a checkmark, so selection does not rely on color.
/// `onPress` runs on the press edge, before the touch is released.
struct ChoiceChipStyle: ButtonStyle {
    private let selected: Bool
    private let onPress: (() -> Void)?

    init(selected: Bool, onPress: (() -> Void)? = nil) {
        self.selected = selected
        self.onPress = onPress
    }

    func makeBody(configuration: Configuration) -> some View {
        ChoiceChipBody(configuration: configuration, selected: selected, onPress: onPress)
    }
}

/// The press behavior of an input well: it dims while pressed and reports the press edge.
struct WellButtonStyle: ButtonStyle {
    private let onPress: (() -> Void)?

    init(onPress: (() -> Void)? = nil) {
        self.onPress = onPress
    }

    // Report the press edge, before the release runs the action. No workout control uses it to change the phase.
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { onPress?() }
            }
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var boPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static var boPrimaryLarge: PrimaryButtonStyle { PrimaryButtonStyle(large: true) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var boSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static var boSecondaryLarge: SecondaryButtonStyle { SecondaryButtonStyle(large: true) }
}

extension ButtonStyle where Self == GhostButtonStyle {
    static var boGhost: GhostButtonStyle { GhostButtonStyle() }
    static func boGhost(tint: Color) -> GhostButtonStyle { GhostButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == ChoiceChipStyle {
    static func boChip(selected: Bool, onPress: (() -> Void)? = nil) -> ChoiceChipStyle {
        ChoiceChipStyle(selected: selected, onPress: onPress)
    }
}

extension ButtonStyle where Self == WellButtonStyle {
    static func boWell(onPress: (() -> Void)? = nil) -> WellButtonStyle {
        WellButtonStyle(onPress: onPress)
    }
}

// MARK: - Bodies

/// Sizes the bordered and filled styles share.
private enum ButtonMetrics {
    static func horizontal(_ large: Bool) -> CGFloat { large ? 22 : 14 }
    static func vertical(_ large: Bool) -> CGFloat { large ? Theme.Space.m : Theme.Space.s }
    static func minHeight(_ large: Bool) -> CGFloat { large ? Theme.Layout.actionHeight : Theme.Layout.touchTarget }
    static func font(_ large: Bool) -> Font { large ? Theme.Fonts.title3 : Theme.Fonts.calloutStrong }
    static func radius(_ large: Bool) -> CGFloat { large ? Theme.Radius.well : Theme.Radius.control }
    static let disabledOpacity: Double = 0.42
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let large: Bool
    let tint: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ButtonMetrics.radius(large), style: .continuous)
    }

    var body: some View {
        configuration.label
            .font(ButtonMetrics.font(large))
            .foregroundStyle(Theme.onAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, ButtonMetrics.horizontal(large))
            .padding(.vertical, ButtonMetrics.vertical(large))
            .frame(minHeight: ButtonMetrics.minHeight(large))
            .background { fill }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : ButtonMetrics.disabledOpacity)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(Theme.change(reduceMotion), value: configuration.isPressed)
    }

    private var fill: some View {
        shape.fill(tint)
            .overlay { shape.fill(pressedWash) }
            .overlay { shape.strokeBorder(Theme.ink.opacity(0.08), lineWidth: 1) }
            .shadow(color: tint.opacity(shadowOpacity), radius: 6, x: 0, y: 2)
    }

    private var shadowOpacity: Double {
        colorScheme == .light && isEnabled ? 0.28 : 0
    }

    private var pressedWash: Color {
        configuration.isPressed ? Theme.ink.opacity(0.16) : Color.clear
    }
}

private struct SecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let large: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ButtonMetrics.radius(large), style: .continuous)
    }

    var body: some View {
        configuration.label
            .font(ButtonMetrics.font(large))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, ButtonMetrics.horizontal(large))
            .padding(.vertical, ButtonMetrics.vertical(large))
            .frame(minHeight: ButtonMetrics.minHeight(large))
            .background { fill }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : ButtonMetrics.disabledOpacity)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(Theme.change(reduceMotion), value: configuration.isPressed)
    }

    private var fill: some View {
        shape.fill(configuration.isPressed ? Theme.sunken : Theme.surface)
            .overlay { shape.strokeBorder(Theme.ink.opacity(0.14), lineWidth: 1) }
            .shadow(color: Theme.ink.opacity(colorScheme == .light ? 0.06 : 0), radius: 1, x: 0, y: 1)
    }
}

private struct GhostButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
    }

    var body: some View {
        configuration.label
            .font(Theme.Fonts.calloutStrong)
            .foregroundStyle(isEnabled ? tint : Theme.inkTertiary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Space.s + 2)
            .padding(.vertical, Theme.Space.xs + 1)
            .background { shape.fill(tint.opacity(washOpacity)) }
            .frame(minHeight: Theme.Layout.touchTarget)
            .contentShape(Rectangle())
            .animation(Theme.change(reduceMotion), value: configuration.isPressed)
    }

    private var washOpacity: Double {
        isEnabled && configuration.isPressed ? 0.2 : 0
    }
}

private struct ChoiceChipBody: View {
    let configuration: ButtonStyleConfiguration
    let selected: Bool
    let onPress: (() -> Void)?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
    }

    var body: some View {
        HStack(spacing: Theme.Space.xs + 2) {
            if selected {
                Image(systemName: "checkmark")
                    .font(Theme.Fonts.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            configuration.label
        }
        .font(selected ? Theme.Fonts.calloutStrong : Theme.Fonts.callout)
        .foregroundStyle(selected ? Theme.jade : Theme.ink)
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.xs + 2)
        .frame(minHeight: Theme.Layout.touchTarget)
        .background { shape.fill(fillColor) }
        .overlay { border }
        .contentShape(shape)
        .opacity(isEnabled ? 1 : ButtonMetrics.disabledOpacity)
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
        .animation(Theme.change(reduceMotion), value: selected)
        .animation(Theme.change(reduceMotion), value: configuration.isPressed)
        .accessibilityAddTraits(traits)
        .onChange(of: configuration.isPressed) { _, pressed in
            if pressed { onPress?() }
        }
    }

    private var border: some View {
        shape.strokeBorder(borderColor, lineWidth: selected ? 1.5 : 1)
            .allowsHitTesting(false)
    }

    private var traits: AccessibilityTraits {
        selected ? .isSelected : []
    }

    private var fillColor: Color {
        if selected { return Theme.soft(Theme.jade) }
        if configuration.isPressed { return Theme.sunken }
        return Theme.surface
    }

    private var borderColor: Color {
        if selected { return Theme.jade.opacity(0.7) }
        return Theme.ink.opacity(0.14)
    }
}
