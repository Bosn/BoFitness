import SwiftUI

extension Theme {
    /// The serif display face for the interface language: New York, Songti SC or Hiragino Mincho ProN.
    /// Korean titles use the system face in the same weight.
    static func display(_ style: Font.TextStyle = .largeTitle, weight: Font.Weight = .bold) -> Font {
        let language = AppLanguage.resolvedCode
        let namedFace = language == "zh-Hans" ? "STSongti-SC-Bold" : language == "ja" ? "HiraMinProN-W6" : nil
        if let namedFace, UIFont(name: namedFace, size: 24) != nil {
            let size: CGFloat
            switch style {
            case .largeTitle: size = 34
            case .title: size = 26
            case .title2: size = 22
            default: size = 20
            }
            return .custom(namedFace, size: size, relativeTo: style).weight(weight)
        }
        return .system(style, design: language == "ko" ? .default : .serif, weight: weight)
    }

    /// The type scale of docs/DESIGN.md. Every style follows a Dynamic Type text style.
    enum Fonts {
        static var display: Font { Theme.display() }
        static var title1: Font { Theme.display(.title, weight: .semibold) }
        static let title2: Font = Font.title3.weight(.semibold)
        static let title3: Font = Font.headline
        static let body: Font = Font.body
        static let bodyStrong: Font = Font.body.weight(.semibold)
        static let callout: Font = Font.subheadline
        static let calloutStrong: Font = Font.subheadline.weight(.semibold)
        static let footnote: Font = Font.footnote
        static let caption: Font = Font.caption
        static let eyebrow: Font = Font.caption2.weight(.semibold)
    }
}

/// A clock, weight, count or total in the numeral face: New York with monospaced digits in every language.
/// It inherits the foreground style.
struct Numeral: View {
    /// The four sizes a number takes, each scaling with a Dynamic Type text style.
    enum Role {
        case clock, hero, stat, value

        var size: CGFloat {
            switch self {
            case .clock: return 56
            case .hero: return 40
            case .stat: return 28
            case .value: return 24
            }
        }

        var textStyle: Font.TextStyle {
            switch self {
            case .clock: return .largeTitle
            case .hero: return .largeTitle
            case .stat: return .title
            case .value: return .title2
            }
        }
    }

    private let text: String
    private let weight: Font.Weight
    @ScaledMetric private var size: CGFloat

    init(_ text: String, role: Role = .stat, weight: Font.Weight = .semibold) {
        self.text = text
        self.weight = weight
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.textStyle)
    }

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: weight, design: .serif))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}
