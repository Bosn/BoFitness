import SwiftUI

/// The Train tab after a workout: its elapsed time and totals, any new personal bests and the post-workout
/// reflection, with Done as the one primary action.
struct TrainingCompletionView: View {
    @EnvironmentObject private var store: WorkoutStore
    var session: WorkoutSession
    var done: () -> Void

    private var subtitle: String {
        muscleTitle(session) + " · " + displayDate(session.startedAt)
    }

    private var post: Binding<PostWorkout> {
        Binding<PostWorkout>(get: { session.post }, set: { (value: PostWorkout) in
            _ = store.setPost(sessionID: session.id, value)
        })
    }

    var body: some View {
        PageScaffold(title: L("Workout complete"), subtitle: subtitle,
                     content: { (layout: PageLayout) in page(layout) },
                     action: { (_: PageLayout) in doneAction })
            .navigationTitle(Text(verbatim: L("Workout complete")))
            .toolbar(.hidden, for: .navigationBar)
    }

    private func page(_ layout: PageLayout) -> some View {
        Columns(wide: layout.twoColumns, spacing: Theme.Space.xl) {
            resultColumn
            reflectionColumn
        }
    }

    private var resultColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TrainingTotalsCard(session: session)
            CopyWorkoutButton(session: session)
            PersonalBestsCard(session: session)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reflectionColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TrainingPostForm(post: post)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var doneAction: some View {
        PrimaryAction(title: L("Done"), icon: "checkmark") {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            done()
        }
            .accessibilityIdentifier("training.done")
    }
}

/// The elapsed time of a finished workout in the Hero role, its totals and its time by phase.
private struct TrainingTotalsCard: View {
    let session: WorkoutSession

    private var time: WorkoutTiming {
        session.timing(at: session.endedAt ?? Date())
    }

    private var stats: [StatGroup.Item] {
        [
            StatGroup.Item(id: "sets", label: L("Completed sets"), value: String(session.completedSets.count)),
            StatGroup.Item(id: "exercises", label: L("Exercises"), value: String(session.exercises.count))
        ]
    }

    var body: some View {
        Card(tint: Theme.jade, padding: Theme.Space.l + Theme.Space.xs) {
            Eyebrow(L("Workout totals"), tint: Theme.jade)
            elapsed
            StatGroup(stats)
            Hairline()
            TimeSplit(timing: time)
        }
    }

    private var elapsed: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Numeral(TrainingClock.text(time.elapsed), role: .hero)
            Text(verbatim: L("Elapsed"))
                .font(Theme.Fonts.callout)
                .foregroundStyle(Theme.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
