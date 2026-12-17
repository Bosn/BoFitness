import Foundation

/// A presentation preference. Workout values and comparisons always use kilograms.
public enum WeightUnit: String, Codable, CaseIterable, Sendable {
    case kg, lb

    public static let preferenceKey = "weightUnit"
    private static let kilogramsPerPound = 0.45359237

    public func kilograms(_ value: Double) -> Double {
        self == .kg ? value : value * Self.kilogramsPerPound
    }

    public func value(forKg kg: Double) -> Double {
        self == .kg ? kg : kg / Self.kilogramsPerPound
    }

    public func number(_ kg: Double, locale: Locale) -> String {
        let value = value(forKg: kg)
        let precision: FloatingPointFormatStyle<Double>.Configuration.Precision =
            abs(value) < 0.01 ? .significantDigits(1...3) : .fractionLength(0...2)
        return value.formatted(.number.locale(locale).precision(precision).grouping(.never))
    }
}
