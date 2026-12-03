import SwiftUI
import UIKit

struct CopyWorkoutButton: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var copiedSession: (id: UUID, revision: Int)?
    @State private var copyFailed = false
    let session: WorkoutSession

    var body: some View {
        let copied = copiedSession?.id == session.id && copiedSession?.revision == session.revision
        Button(action: copy) {
            Label {
                Text(verbatim: L(copied ? "Workout copied" : "Copy this workout"))
            } icon: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.boSecondary)
        .accessibilityIdentifier("workout.copy")
        .alert(L("Could not copy workout"), isPresented: $copyFailed) {
            Button(L("OK"), role: .cancel) {}
        }
    }

    private func copy() {
        do {
            UIPasteboard.general.string = try store.workoutClipboardText(sessionID: session.id)
            copiedSession = (session.id, session.revision)
            UIAccessibility.post(notification: .announcement, argument: L("Workout copied"))
        } catch {
            copiedSession = nil
            copyFailed = true
        }
    }
}
