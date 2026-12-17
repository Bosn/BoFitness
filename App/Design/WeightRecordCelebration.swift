import SwiftUI

/// The clock belongs to the completion, independent of SwiftUI view reuse.
struct WeightRecordCelebration: View {
    struct Event: Identifiable {
        let id: UUID
        let load: String
        let startedAt = Date()
        var title: String { L("New weight record") + " · " + load }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let event: Event

    var body: some View {
        ZStack(alignment: .top) {
            if !reduceMotion {
                RecordFireworks(startedAt: event.startedAt)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            }
            Pill(event.title, systemImage: "trophy.fill", tint: Theme.ember)
                .padding(Theme.Space.m)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.well))
                .padding(.top, Theme.Space.m)
                .accessibilityIdentifier("training.weightRecord")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
