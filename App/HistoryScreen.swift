import SwiftUI

/// Finished workouts grouped by the month they started in, newest first. A workout opens to its details. Deleting
/// one, from a swipe, a row's context menu or the details' overflow menu, always goes through one confirmation.
struct HistoryScreen: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var path: [UUID] = []
    @State private var pendingDelete: UUID?

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { proxy in
                HistoryList(
                    margin: PageLayout(size: proxy.size, dynamicTypeSize: dynamicTypeSize).margin,
                    open: { id in path.append(id) },
                    requestDelete: { id in pendingDelete = id }
                )
            }
            .background(Theme.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                HistoryDetailPage(sessionID: id, requestDelete: { target in pendingDelete = target })
            }
        }
        .confirmationDialog(Text(verbatim: L("Delete this workout?")), isPresented: deleteBinding,
                            titleVisibility: .visible, presenting: pendingDelete) { id in
            deleteActions(id)
        } message: { id in
            Text(verbatim: deleteMessage(id))
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding<Bool>(
            get: { pendingDelete != nil },
            set: { presented in if !presented { pendingDelete = nil } }
        )
    }

    @ViewBuilder
    private func deleteActions(_ id: UUID) -> some View {
        Button(role: .destructive) {
            confirmDelete(id)
        } label: {
            Text(verbatim: L("Delete workout"))
        }
        .accessibilityIdentifier("history.delete.confirm")
        Button(role: .cancel) {
            pendingDelete = nil
        } label: {
            Text(verbatim: L("Cancel"))
        }
    }

    // The only place a workout is deleted. An open workout that is deleted leaves the navigation path.
    private func confirmDelete(_ id: UUID) {
        pendingDelete = nil
        if store.deleteSession(id: id) {
            path.removeAll { $0 == id }
        }
    }

    // Names the workout and what goes with it, and warns when it was never exported.
    private func deleteMessage(_ id: UUID) -> String {
        var lines: [String] = []
        if let session = store.sessions.first(where: { $0.id == id }) {
            lines.append(muscleTitle(session) + " · " + displayDate(session.startedAt))
        }
        var warning: [String] = [L("This removes its sets, timing and notes from this iPhone. This cannot be undone.")]
        if !store.isExported(sessionID: id) {
            warning.append(L("This workout has not been exported."))
        }
        lines.append(joinSentences(warning))
        return lines.joined(separator: "\n")
    }
}

/// The finished workouts of one calendar month.
private struct MonthGroup: Identifiable {
    let id: Date
    let sessions: [WorkoutSession]

    var title: String {
        id.formatted(Date.FormatStyle().month(.wide).year().locale(AppLanguage.locale))
    }
}

/// The History page: its header, then a card per workout under its month, or the empty state.
/// A `List`, because swipe actions exist only on list rows; the rows keep the card look.
private struct HistoryList: View {
    @EnvironmentObject private var store: WorkoutStore
    let margin: CGFloat
    let open: (UUID) -> Void
    let requestDelete: (UUID) -> Void

    var body: some View {
        List {
            HistoryHeader(count: store.sessions.count)
                .historyRow(margin: margin)
            if store.sessions.isEmpty {
                emptyState
            } else {
                ForEach(monthGroups) { group in
                    month(group)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
    }

    private var emptyState: some View {
        EmptyState(systemImage: "clock.arrow.circlepath", title: L("No workouts yet"),
                   message: L("Completed strength workouts appear here."))
            .historyRow(margin: margin)
    }

    private var monthGroups: [MonthGroup] {
        let calendar = Calendar.current
        let sorted = store.sessions.sorted { $0.startedAt > $1.startedAt }
        let byMonth = Dictionary(grouping: sorted) { (session: WorkoutSession) -> Date in
            calendar.dateInterval(of: .month, for: session.startedAt)?.start ?? calendar.startOfDay(for: session.startedAt)
        }
        return byMonth.keys.sorted(by: >).map { key in
            MonthGroup(id: key, sessions: byMonth[key] ?? [])
        }
    }

    private func month(_ group: MonthGroup) -> some View {
        Section {
            Eyebrow(group.title)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Theme.Space.m)
                .historyRow(margin: margin, vertical: Theme.Space.xs)
            ForEach(group.sessions) { session in
                row(session)
            }
        }
        .listSectionSeparator(.hidden)
    }

    private func row(_ session: WorkoutSession) -> some View {
        Button {
            open(session.id)
        } label: {
            HistoryRowLabel(session: session)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("history.session.\(session.id)")
        .contextMenu {
            Button(role: .destructive) {
                requestDelete(session.id)
            } label: {
                Label { Text(verbatim: L("Delete workout")) } icon: { Image(systemName: "trash") }
            }
        }
        .historyRow(margin: margin)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            swipeDelete(session.id)
        }
    }

    // No destructive role here: a destructive swipe action removes the row at once, before the confirmation
    // has been answered. The danger tint and the trash symbol mark it instead.
    private func swipeDelete(_ id: UUID) -> some View {
        Button {
            requestDelete(id)
        } label: {
            Label { Text(verbatim: L("Delete")) } icon: { Image(systemName: "trash") }
        }
        .tint(Theme.danger)
        .accessibilityIdentifier("history.swipeDelete")
    }
}

private extension View {
    /// A History list row: no separator or system background, the page margin, and the reading width.
    func historyRow(margin: CGFloat, vertical: CGFloat = Theme.Space.m / 2) -> some View {
        self
            .frame(maxWidth: Theme.Layout.readingWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .listRowInsets(EdgeInsets(top: vertical, leading: margin, bottom: vertical, trailing: margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// The page title of History and the number of workouts recorded.
private struct HistoryHeader: View {
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: L("History"))
                .font(Theme.Fonts.display)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("page.title")
            if count > 0 {
                Text(verbatim: String(format: L("Workouts recorded: %lld"), Int64(count)))
                    .font(Theme.Fonts.callout)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.s)
    }
}

/// One workout in History, drawn as a card: the day, the muscles, the sets and the duration.
private struct HistoryRowLabel: View {
    let session: WorkoutSession

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            dateBlock
            summary
            Spacer(minLength: Theme.Space.s)
            Image(systemName: "chevron.forward")
                .font(Theme.Fonts.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkTertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .contentShape(Rectangle())
    }

    private var dateBlock: some View {
        VStack(spacing: 0) {
            Numeral(String(Calendar.current.component(.day, from: session.startedAt)), role: .value)
                .foregroundStyle(Theme.ink)
            Text(verbatim: weekday)
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(minWidth: Theme.Layout.touchTarget - 2 * Theme.Space.s)
        .inputWell(padding: Theme.Space.s)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: muscleTitle(session))
                .font(Theme.Fonts.title3)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: detailLine)
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if session.post.recovery {
                Pill(L("Recovery workout"), tint: Theme.jade)
            }
        }
    }

    private var weekday: String {
        session.startedAt.formatted(Date.FormatStyle().weekday(.abbreviated).locale(AppLanguage.locale))
    }

    private var detailLine: String {
        let time = session.startedAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.locale))
        let sets = setCountText(session.completedSets.count)
        let elapsed = TrainingClock.text(session.timing(at: .now).elapsed)
        return [time, sets, elapsed].joined(separator: " · ")
    }
}

/// An open workout: its details at the reading width, with Delete workout in the overflow menu.
private struct HistoryDetailPage: View {
    @EnvironmentObject private var store: WorkoutStore
    let sessionID: UUID
    let requestDelete: (UUID) -> Void

    var body: some View {
        content
            .background(Theme.canvas)
            .toolbar(.visible, for: .navigationBar)
            .navigationTitle(Text(verbatim: L("Workout details")))
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var content: some View {
        if let session = store.sessions.first(where: { $0.id == sessionID }) {
            ScrollView {
                WorkoutDetails(session: session)
                    .frame(maxWidth: Theme.Layout.readingWidth)
                    .padding(.horizontal, Theme.Layout.pageMargin)
                    .padding(.vertical, Theme.Space.l)
                    .frame(maxWidth: .infinity)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { moreMenu }
            }
        } else {
            Color.clear
        }
    }

    private var moreMenu: some View {
        Menu {
            Button(role: .destructive) {
                requestDelete(sessionID)
            } label: {
                Label { Text(verbatim: L("Delete workout")) } icon: { Image(systemName: "trash") }
            }
            .accessibilityIdentifier("history.delete")
        } label: {
            Image(systemName: "ellipsis")
                .frame(minWidth: Theme.Layout.touchTarget, minHeight: Theme.Layout.touchTarget)
        }
        .accessibilityLabel(Text(verbatim: L("More")))
        .accessibilityIdentifier("history.more")
    }
}
