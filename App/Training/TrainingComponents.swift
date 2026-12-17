import SwiftUI

/// Localized names for the values of a workout.
enum TrainingLabels {
    /// A muscle combination, such as "Chest + Triceps".
    static func muscles(_ values: [Muscle]) -> String {
        values.map { muscle($0) }.joined(separator: " + ")
    }

    static func muscle(_ value: Muscle) -> String {
        switch value {
        case .chest: L("Chest")
        case .triceps: L("Triceps")
        case .back: L("Back")
        case .biceps: L("Biceps")
        case .legs: L("Legs")
        case .shoulders: L("Shoulders")
        case .core: L("Core")
        case .glutes: L("Glutes")
        case .calves: L("Calves")
        case .forearms: L("Forearms")
        }
    }

    static func difficulty(_ value: Difficulty) -> String {
        switch value {
        case .normal: L("Normal")
        case .easy: L("Easy")
        case .hard: L("Hard")
        case .veryEasy: L("Very easy")
        case .veryHard: L("Very hard")
        }
    }

    static func convention(_ value: WeightConvention) -> String {
        switch value {
        case .perDumbbell: L("Per dumbbell")
        case .includingBar: L("Bar included")
        case .machineDisplay: L("Machine display weight")
        case .bodyweight: L("Bodyweight · load optional")
        case .externalLoad: L("External load")
        }
    }

    static func preFeeling(_ value: PreFeeling) -> String {
        switch value {
        case .tired: L("Tired")
        case .littleTired: L("A little tired")
        case .normal: L("Feeling normal")
        case .great: L("Feeling great")
        }
    }

    static func postFeeling(_ value: PostFeeling) -> String {
        switch value {
        case .feltStrong: L("Felt strong")
        case .steady: L("Steady performance")
        case .offDay: L("Off day")
        case .exhausted: L("Exhausted")
        case .tooEasy: L("Too easy")
        }
    }
}

/// Elapsed time as m:ss, or h:mm:ss from one hour.
enum TrainingClock {
    static func text(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let mins = (total / 60) % 60
        let secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, mins, secs)
            : String(format: "%d:%02d", mins, secs)
    }
}

extension EnvironmentValues {
    @Entry var weightUnit: WeightUnit = .kg
}

extension WeightUnit {
    var title: String { self == .kg ? L("Kilograms (kg)") : L("Pounds (lb)") }
    var axis: String { self == .kg ? L("Weight (kg)") : L("Weight (lb)") }
    var comparison: String {
        self == .kg ? L("%1$@, %2$@ to %3$@ kilograms") : L("%1$@, %2$@ to %3$@ pounds")
    }

    func number(_ kg: Double) -> String { number(kg, locale: AppLanguage.locale) }
    func load(_ kg: Double) -> String { number(kg) + " " + rawValue }

    func result(_ set: WorkoutSet) -> String {
        guard let kg = set.weightKg else { return repCountText(set.reps) }
        return "\(load(kg)) × \(set.reps)"
    }
}

/// A multiline note on an input well.
struct TrainingNote: View {
    var title: String
    var id: String
    @Binding var text: String

    var body: some View {
        TrainingNoteField(title: title, identifier: id, text: $text)
            .inputWell()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityIdentifier(id)
    }
}

// UIKit owns marked text while the IME is composing. Updating the view from a published
// workout draft mid-composition can otherwise commit the Roman letters and dismiss its candidates.
private struct TrainingNoteField: UIViewRepresentable {
    var title: String
    var identifier: String
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> NoteView {
        let view = NoteView()
        view.backgroundColor = .clear
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = .zero
        view.delegate = context.coordinator

        let toolbar = UIToolbar()
        toolbar.items = [
            UIBarButtonItem(systemItem: .flexibleSpace),
            UIBarButtonItem(title: L("Done"), style: .done, target: view, action: #selector(UIResponder.resignFirstResponder))
        ]
        toolbar.sizeToFit()
        view.inputAccessoryView = toolbar
        return view
    }

    func updateUIView(_ view: NoteView, context: Context) {
        context.coordinator.text = $text
        view.accessibilityIdentifier = identifier
        view.accessibilityLabel = title
        view.placeholder.text = title
        view.placeholder.textColor = UIColor(Theme.inkSecondary)
        view.textColor = UIColor(Theme.ink)
        if !view.isFirstResponder && view.text != text { view.text = text }
        view.placeholder.isHidden = !view.text.isEmpty
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NoteView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0, let font = uiView.font else { return nil }
        let natural = uiView.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
        return CGSize(width: width, height: min(max(ceil(font.lineHeight * 2), natural), ceil(font.lineHeight * 5)))
    }

    final class NoteView: UITextView {
        let placeholder = UILabel()

        init() {
            super.init(frame: .zero, textContainer: nil)
            placeholder.font = .preferredFont(forTextStyle: .body)
            placeholder.adjustsFontForContentSizeCategory = true
            placeholder.numberOfLines = 0
            placeholder.isAccessibilityElement = false
            placeholder.isUserInteractionEnabled = false
            addSubview(placeholder)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

        override func layoutSubviews() {
            super.layoutSubviews()
            let size = placeholder.sizeThatFits(CGSize(width: bounds.width, height: CGFloat.greatestFiniteMagnitude))
            placeholder.frame = CGRect(origin: .zero, size: size)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func textViewDidChange(_ view: UITextView) {
            (view as? NoteView)?.placeholder.isHidden = !view.text.isEmpty
            if view.markedTextRange == nil && text.wrappedValue != view.text { text.wrappedValue = view.text }
        }

        func textViewDidEndEditing(_ view: UITextView) { textViewDidChange(view) }
    }
}

/// A Done button above the keyboard.
struct TrainingKeyboardToolbar: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: { Text(verbatim: L("Done")) }
            }
        }
    }
}
