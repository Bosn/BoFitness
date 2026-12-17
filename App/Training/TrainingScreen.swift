import SwiftUI

/// The Train tab: the workout in progress, the summary of the workout just finished, or the ready state.
struct TrainingScreen: View {
    @EnvironmentObject private var store: WorkoutStore
    let onFinished: () -> Void
    let onRecord: (WorkoutSet) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if let workout = store.active {
                    ActiveTrainingView(session: workout, onRecord: onRecord)
                } else if let id = store.pendingReflectionID,
                          let workout = store.sessions.first(where: { $0.id == id }) {
                    TrainingCompletionView(session: workout) {
                        if store.dismissReflection() { onFinished() }
                    }
                } else {
                    TrainingSetupView()
                }
            }
            .modifier(TrainingKeyboardToolbar())
        }
    }
}

/// The pre-workout reflection: how the lifter feels and an optional note.
struct TrainingPreForm: View {
    @Binding var pre: PreWorkout
    private let choices: [PreFeeling] = [.tired, .littleTired, .normal, .great]

    var body: some View {
        Card {
            CardTitle(L("Before training"), systemImage: "waveform.path.ecg")
            Text(verbatim: L("How do you feel?"))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
            FlowLayout {
                ForEach(choices, id: \.self) { choice in
                    chip(choice)
                }
            }
            TrainingNote(title: L("Pre-workout note (optional)"), id: "training.pre.note", text: $pre.note)
        }
    }

    private func chip(_ choice: PreFeeling) -> some View {
        Chip(title: TrainingLabels.preFeeling(choice), selected: pre.feeling == choice) {
            select(choice)
        }
        .accessibilityIdentifier("training.pre." + choice.rawValue)
    }

    private func select(_ choice: PreFeeling) {
        pre.feeling = pre.feeling == choice ? nil : choice
    }
}

/// The post-workout reflection: how the workout went, whether it was a recovery workout, and an optional note.
struct TrainingPostForm: View {
    @Binding var post: PostWorkout
    private let choices: [PostFeeling] = [.feltStrong, .steady, .offDay, .exhausted, .tooEasy]

    var body: some View {
        Card {
            CardTitle(L("After training"), systemImage: "text.bubble")
            Text(verbatim: L("How did your workout go?"))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
            FlowLayout {
                ForEach(choices, id: \.self) { choice in
                    chip(choice)
                }
            }
            Hairline()
            recoveryToggle
            TrainingNote(title: L("Workout summary (optional)"), id: "training.post.note", text: $post.note)
        }
    }

    private var recoveryToggle: some View {
        Toggle(isOn: $post.recovery) {
            Text(verbatim: L("Recovery workout"))
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.ink)
        }
        .tint(Theme.jade)
        .frame(minHeight: Theme.Layout.touchTarget)
        .accessibilityIdentifier("training.post.recovery")
    }

    private func chip(_ choice: PostFeeling) -> some View {
        Chip(title: TrainingLabels.postFeeling(choice), selected: post.feelings.contains(choice)) {
            toggle(choice)
        }
        .accessibilityIdentifier("training.post." + choice.rawValue)
    }

    private func toggle(_ choice: PostFeeling) {
        if post.feelings.contains(choice) {
            post.feelings.remove(choice)
        } else {
            post.feelings.insert(choice)
        }
    }
}

/// The sheet that edits both reflections of a finished workout.
struct WorkoutReflectionEditor: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    var sessionID: UUID

    private var session: WorkoutSession? { store.sessions.first(where: { $0.id == sessionID }) }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                scroll(PageLayout(size: proxy.size, dynamicTypeSize: typeSize))
            }
            .background(Theme.canvas)
            .navigationTitle(Text(verbatim: L("Edit workout notes")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: L("Done")) }
                }
            }
            .modifier(TrainingKeyboardToolbar())
        }
    }

    private func scroll(_ layout: PageLayout) -> some View {
        ScrollView {
            if let session {
                forms(session, layout: layout)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.canvas)
    }

    private func forms(_ session: WorkoutSession, layout: PageLayout) -> some View {
        Columns(wide: layout.twoColumns, spacing: Theme.Space.l) {
            TrainingPreForm(pre: preBinding(session))
            TrainingPostForm(post: postBinding(session))
        }
        .frame(maxWidth: Theme.Layout.pageWidth, alignment: .leading)
        .padding(.horizontal, layout.margin)
        .padding(.vertical, Theme.Space.l)
        .frame(maxWidth: .infinity)
    }

    private func preBinding(_ session: WorkoutSession) -> Binding<PreWorkout> {
        Binding<PreWorkout>(get: { session.pre }, set: { (value: PreWorkout) in
            guard let latest = self.session else { return }
            _ = store.updateReflections(sessionID: latest.id, pre: value, post: latest.post)
        })
    }

    private func postBinding(_ session: WorkoutSession) -> Binding<PostWorkout> {
        Binding<PostWorkout>(get: { session.post }, set: { (value: PostWorkout) in
            _ = store.setPost(sessionID: session.id, value)
        })
    }
}
