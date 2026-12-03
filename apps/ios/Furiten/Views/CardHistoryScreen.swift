import SwiftUI

/// A card's page (apps/web/src/CardHistory.tsx): the card itself under its deck, when it's next due and how it's
/// going, and every review newest first with the interval it scheduled (docs/contract.md, "HTTP API": `CardHistory`).
/// It opens as a sheet over whatever the card was opened from, and refetches whenever the library changes, including
/// changes a sync brings in; the schedule, retention and answers are all the core's, this only lays them out.
struct CardHistoryScreen: View {
    @Environment(Library.self) private var library
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    /// The card as the caller had it, shown while the core's answer loads.
    let card: CardView
    @State private var history: CardHistory?
    /// Why the core couldn't say, before there's anything to show.
    @State private var failure: String?

    private var shown: CardView { history?.card ?? card }

    var body: some View {
        NavigationStack {
            Group {
                if let failure {
                    ContentUnavailableView {
                        Label("Couldn’t load this card", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(failure)
                    }
                } else {
                    page
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.page)
            .navigationTitle("Card history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        // The core's answer for this card: at first, and again after any write, here or arriving through sync.
        .task(id: library.refreshed) { await load() }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                sides
                next
                historySection
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await load() }
    }

    // MARK: The card

    /// The card's front and sides, compact, under the deck it's in.
    private var sides: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(deckPath(library.decks, shown.deckId)) } icon: { Image.icon("deck", size: 15) }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .labelIconToTitleSpacing(6)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.sides.enumerated()), id: \.offset) { i, side in
                    if i > 0 {
                        // Runs the card's full width, as the review's and the editor's rules do.
                        SideRule().padding(.horizontal, -20)
                    }
                    MarkdownView(text: side, selectable: true)
                        .font(.callout)
                        .lineSpacing(3)
                        .padding(.top, i == 0 ? 18 : 0)
                }
                if !shown.tags.isEmpty {
                    FlowLayout { ForEach(shown.tags, id: \.self) { TagChip(tag: $0) } }
                        .padding(.top, 16)
                }
                Color.clear.frame(height: 18)
            }
            // The sides' inset lives on the card, so a rule between sides spans the whole card and no more.
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .cardSurface(radius: 18)
        }
    }

    // MARK: Next review

    /// When it's next due and how it's going: its state, interval, reviews, lapses and retention.
    private var next: some View {
        let schedule = shown.schedule
        return section("Next review") {
            VStack(spacing: 0) {
                due(schedule)
                divider
                row("State", schedule.state.label)
                divider
                row("Interval", intervalOf(schedule.lastReview, due: schedule.due))
                divider
                row("Reps", "\(schedule.reps)")
                divider
                row("Lapses", "\(schedule.lapses)")
                divider
                row("Retention", retention(schedule.reps, schedule.lapses))
            }
        }
    }

    /// "Due now", or how long until it's due, over the date itself; a card never reviewed says so instead.
    private func due(_ schedule: Schedule) -> some View {
        let fresh = schedule.state == .new
        let overdue = !fresh && schedule.due <= nowMs()
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Due").foregroundStyle(.secondary)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if fresh || overdue {
                    Text(fresh ? "New, due now" : "Due now")
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                } else {
                    Text("Due \(until(schedule.due))")
                }
                Text(fresh ? "Never reviewed" : dateTime(schedule.due))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: History

    @ViewBuilder
    private var historySection: some View {
        let reviews = history?.reviews ?? []
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                header("History")
                Spacer(minLength: 0)
                if reviews.count > 1 {
                    Text("\(reviews.count) reviews")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if history == nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
            } else if reviews.isEmpty {
                ContentUnavailableView {
                    Label("No reviews yet", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Answers to this card show up here, newest first.")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .cardSurface(radius: 16)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(reviews.enumerated()), id: \.element.id) { i, review in
                        if i > 0 { divider }
                        reviewRow(review)
                    }
                }
                .frame(maxWidth: .infinity)
                .cardSurface(radius: 16)
            }
        }
    }

    /// Date and answer on the left, the interval it scheduled and how long the answer took on the right.
    private func reviewRow(_ review: ReviewEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(review.remembered ? "Remembered" : "Forgot")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(review.remembered ? palette.remembered : palette.forgot)
                Text(dateTime(review.reviewedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(nextIn(review.intervalDays)).font(.subheadline)
                if let ms = review.durationMs {
                    Label(duration(ms), systemImage: "clock")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .labelStyle(.titleAndIcon)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    /// A section's title, small and spaced as the card's own captions are.
    private func header(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }

    /// A section's title over its rows, on the page.
    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(title).padding(.leading, 4)
            rows().cardSurface(radius: 16)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Divider().padding(.leading, 16)
    }

    private func load() async {
        guard let core = library.core else { return }
        do {
            history = try await core.history(card.id)
        } catch {
            // Once there's something on screen the toast says it; before that, the page itself does.
            if history == nil {
                failure = error.localizedDescription
            } else {
                library.fail(error)
            }
        }
    }
}

/// A card's history to open, from a card's menu, its swipe actions or the review's.
struct CardHistoryTarget: Identifiable {
    let card: CardView
    var id: String { card.id }
}

extension View {
    /// Presents a card's page as a sheet over whatever opened it.
    func cardHistorySheet(_ target: Binding<CardHistoryTarget?>) -> some View {
        sheet(item: target) { target in
            CardHistoryScreen(card: target.card)
                .presentationSizing(.page)
        }
    }
}
