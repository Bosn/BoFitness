import SwiftUI

/// The BoLearn 0.4 design tokens, adapted to UIKit traits and Dynamic Type. The app and the Live Activity share them.
enum Theme {
    static let canvas = adaptive(0xF5F3EE, 0x121413)
    static let surface = adaptive(0xFFFFFF, 0x1B1E1C)
    static let sunken = adaptive(0xECE9E1, 0x0C0E0D)
    static let hairline = adaptive(0x1B1D1B, 0xFFFFFF, alpha: 0.10)
    static let track = adaptive(0x1B1D1B, 0xFFFFFF, alpha: 0.11)
    static let ink = adaptive(0x1B1D1B, 0xECEEE9)
    static let inkSecondary = adaptive(0x5C625C, 0xA3A9A2)
    static let inkTertiary = adaptive(0x8A908A, 0x717771)
    static let jade = adaptive(0x147566, 0x5EC7AD)
    static let liftingProgressLight = adaptive(0x9BC5B8, 0x316457)
    static let liftingProgressDark = adaptive(0x559B88, 0x478F7C)
    static let onAccent = adaptive(0xFFFFFF, 0x0B1A16)
    /// The rest phase and rest time, and nothing else.
    static let rest = adaptive(0x6A5ACD, 0xA99DF2)
    /// A new personal best, and nothing else.
    static let ember = adaptive(0xAB4D1F, 0xF2A361)
    static let success = adaptive(0x2F9460, 0x5CCB8F)
    static let caution = adaptive(0xB5790F, 0xE5B454)
    static let danger = adaptive(0xC2432E, 0xF0806B)

    #if os(watchOS)
    enum Wrist {
        static let compactHeight: CGFloat = 230
        static let compactClock = Font.system(.title2, design: .rounded, weight: .bold)
        static let clock = Font.system(.largeTitle, design: .rounded, weight: .bold)
        static let heading = Font.headline
        static let label = Font.caption2.weight(.semibold)
        static let value = Font.body.weight(.semibold)
    }
    #endif

    enum Radius {
        static let card: CGFloat = 16, well: CGFloat = 12, control: CGFloat = 10, chip: CGFloat = 8
    }
    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16
        static let xl: CGFloat = 24, xxl: CGFloat = 32, xxxl: CGFloat = 48
    }
    /// Page geometry for an iPhone held in one hand, and for wider windows.
    enum Layout {
        static let pageMargin: CGFloat = 16
        static let widePageMargin: CGFloat = 32
        static let wideMarginWidth: CGFloat = 700
        static let pageWidth: CGFloat = 1080
        static let readingWidth: CGFloat = 760
        static let twoColumnWidth: CGFloat = 680
        static let shortHeight: CGFloat = 520
        static let touchTarget: CGFloat = 44
        static let actionHeight: CGFloat = 52
        static let actionWidth: CGFloat = 560
        static let setMeterHeight: CGFloat = 8
        static let weightUnitWidth: CGFloat = 112
        static let sparkWidth: CGFloat = 3
    }

    /// The tinted background behind a pill, a selected chip or a tinted card.
    static func soft(_ color: Color) -> Color { color.opacity(0.14) }

    /// A state change: short and functional, immediate with Reduce Motion.
    static func change(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.2)
    }

    /// Progress filling up: a gentle spring, immediate with Reduce Motion.
    static func progress(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)
    }

    static let liftingPulse = Animation.easeInOut(duration: 0.95)

    private static func adaptive(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        #if os(watchOS)
        return Color(.sRGB, red: Double((dark >> 16) & 255) / 255, green: Double((dark >> 8) & 255) / 255,
                     blue: Double(dark & 255) / 255, opacity: Double(alpha))
        #else
        return Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: alpha)
        })
        #endif
    }
}
