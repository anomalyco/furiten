import SwiftUI
import UIKit

// Small pieces the screens share. The app uses the system's own look: semantic colours (or the Furiten theme's
// palette, see Theme.swift), text styles and Liquid Glass for controls. Content (cards, sides) sits on opaque grouped surfaces with a lit edge; glass is only for controls and
// navigation.

/// A card's surface, with the lit edge the web app's cards have (its `--edge-raised`): a hairline ring, brighter
/// along the top as if lit from above, and a soft shadow.
struct CardSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.palette) private var palette
    var radius: CGFloat = 16
    var raised = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        content
            .background(palette.card, in: shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        stops: dark
                            ? [.init(color: .white.opacity(0.26), location: 0), .init(color: .white.opacity(0.09), location: 0.35),
                               .init(color: .white.opacity(0.06), location: 1)]
                            : [.init(color: .black.opacity(0.05), location: 0), .init(color: .black.opacity(0.09), location: 1)],
                        startPoint: .top, endPoint: .bottom),
                    lineWidth: dark ? 0.75 : 0.5
                )
            }
            .shadow(color: .black.opacity(dark ? 0.3 : raised ? 0.08 : 0.04), radius: raised ? 16 : 2, y: raised ? 8 : 1)
    }
}

extension View {
    func cardSurface(radius: CGFloat = 16, raised: Bool = false) -> some View {
        modifier(CardSurface(radius: radius, raised: raised))
    }
}

/// The dashed rule between a card's sides (the web's `.review-card .side-rule`), the same in review, a card's detail and
/// the editor. It runs the card's full width, so give it the card's horizontal padding back.
struct SideRule: View {
    var body: some View {
        SideLine().padding(.vertical, 20)
    }
}

/// The side rule's line alone, for a tile's footer, where it marks the sides the front hides.
struct SideLine: View {
    var body: some View {
        Line()
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .foregroundStyle(.secondary)
            .opacity(0.55)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// "New", "Due" (tinted), or how long until it's due, in the surrounding style otherwise.
struct DueLabel: View {
    let card: CardView
    @Environment(\.palette) private var palette

    var body: some View {
        if card.schedule.state == .new {
            Text("New")
        } else if card.schedule.due <= nowMs() {
            Text("Due").foregroundStyle(palette.accent).fontWeight(.semibold)
        } else {
            Text(untilShort(card.schedule.due))
        }
    }
}

/// A card's tags as small tinted capsules.
struct TagChip: View {
    let tag: String
    @Environment(\.palette) private var palette

    var body: some View {
        Text("#\(tag)")
            .font(.footnote)
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(palette.accent.quaternary, in: .capsule)
    }
}

/// Review in a card list's bottom toolbar: crams the cards the list is showing, so it's off while there are none.
struct CramButton: View {
    let cards: [CardView]
    /// Around the title, to make the button as big as a bar whose own items are.
    var padding = EdgeInsets()
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // In a bottom bar the system sets the title in a darker tint, hard to read on the button's fill.
            Text("Review").fontWeight(.semibold).foregroundStyle(.white)
                .padding(padding)
        }
        .buttonStyle(.glassProminent)
            .disabled(cards.isEmpty)
    }
}

/// The key window's size, for a footer placed against the screen rather than a keyboard-adjusted page.
@MainActor var screenSize: CGSize {
    for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        if let window = scene.windows.first(where: { $0.isKeyWindow }) { return window.bounds.size }
    }
    return UIScreen.main.bounds.size
}

/// Review and New card at the foot of a page, pinned to the screen: they stay where they are when the keyboard
/// comes, behind it.
struct PageButtons: View {
    let cards: [CardView]
    let onReview: () -> Void
    var onNew: (() -> Void)?
    /// Out while the keyboard is up, so the buttons don't show through it.
    @State private var keyboardUp = false

    var body: some View {
        GeometryReader { _ in
            ZStack(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    // The system's bottom bar items: 48 points tall, inset 28 from the screen's edges.
                    Color.clear.frame(width: 48, height: 48)
                    Spacer(minLength: 8)
                    CramButton(
                        cards: cards, padding: EdgeInsets(top: 7, leading: 3.5, bottom: 7, trailing: 3.5),
                        action: onReview)
                    Spacer(minLength: 8)
                    if let onNew {
                        Button(action: onNew) {
                            Image.icon("plus", size: Image.barIconSize).foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel("New card")
                    } else {
                        Color.clear.frame(width: 48, height: 48)
                    }
                }
                .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(.bottom, 28)
        }
        .opacity(keyboardUp ? 0 : 1)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow)
            else { return }
            let up = (end?.minY ?? window.bounds.maxY) < window.bounds.maxY
            withAnimation(.easeOut(duration: min(duration, 0.14))) { keyboardUp = up }
        }
    }
}

/// A page's search: a button on the left that opens into a field across the footer, wider than the buttons' row. It
/// lives in the page's bottom bar, so its own keyboard carries it up, pinned to it, while the buttons stay put.
struct PageSearchBar: View {
    @Binding var draft: String
    @Binding var searching: Bool
    let placeholder: String
    @FocusState private var focused: Bool
    /// How far the keyboard is up, for the field's gap above it.
    @State private var keyboardLift: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                pageSearch(width: searching ? geo.size.width - 32 : 48)
                    .offset(x: searching ? 16 : 28)
            }
        }
        .frame(height: 48)
        // A constant gap keeps the page's own inset fixed; the bar sits 28 above the screen's bottom at rest and
        // 10 above the keyboard, without resizing anything under it.
        .padding(.bottom, 10)
        .offset(y: keyboardLift > 0 ? 0 : 16)
        .onChange(of: searching) { _, open in
            if focused != open { focused = open }
        }
        .onChange(of: focused) { _, on in
            // Dismissed with nothing typed: there's nothing to keep open for.
            if !on && searching && draft.isEmpty { close() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            // Every keyboard in the window sends this, cards' editors included: the bar only rides its own, so a
            // sheet's field leaves it where it is. A lift already under way still settles when search closes.
            guard searching || keyboardLift > 0 else { return }
            let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow)
            else { return }
            let overlap = max(0, window.bounds.maxY - (end?.minY ?? window.bounds.maxY))
            withAnimation(.easeInOut(duration: duration)) {
                keyboardLift = max(0, overlap - window.safeAreaInsets.bottom)
            }
        }
    }

    /// The search bar itself, a capsule as wide as the footer when open and the button's 48 points when closed. Its
    /// contents lay out to the width it has, so the right end grows out of the button rather than appearing.
    private func pageSearch(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if searching {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, height: 48)
                    .onTapGesture { focused = true }
                    .accessibilityHidden(true)
                TextField(placeholder, text: $draft)
                    .focused($focused)
                    .font(.body)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { focused = false }
                    .accessibilityLabel(placeholder)
                if !draft.isEmpty {
                    Button {
                        draft = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(.tertiary)
                            .frame(width: 32, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 17)).foregroundStyle(.secondary)
                        .frame(width: 48, height: 48).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close search")
            } else {
                Button(action: open) {
                    Image(systemName: "magnifyingglass").font(.system(size: 21))
                        .frame(width: 48, height: 48).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search cards")
            }
        }
        .frame(width: width, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .capsule)
        // Behind the glass, so the field covers the page rather than showing it through.
        .background(palette.card, in: .capsule)
    }

    @Environment(\.palette) private var palette

    private func open() {
        withAnimation(.easeInOut(duration: 0.25)) { searching = true }
    }

    private func close() {
        draft = ""
        withAnimation(.easeInOut(duration: 0.25)) { searching = false }
        focused = false
    }
}

/// A pressed tile shrinks a little.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Tags laid out in rows, wrapping like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(proposal.width ?? .infinity, subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                let width = min(size.width, bounds.width)
                subviews[i].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(width: width, height: size.height))
                x += width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(_ maxWidth: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let width = min(size.width, maxWidth)
            if !current.items.isEmpty && current.width + spacing + width > maxWidth {
                rows.append(current)
                current = ([], 0, 0)
            }
            current.width += (current.items.isEmpty ? 0 : spacing) + width
            current.height = max(current.height, size.height)
            current.items.append(i)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

extension Image {
    /// The size the bottom bars draw the shared icons at: the drawings leave a margin inside their 20-point box, so
    /// at 28 their ink is 21.8 points, matching the system's symbols (21 to 23) in the bar's glass buttons.
    static let barIconSize: CGFloat = 28

    /// A shared line icon from `assets/icons` (the one set the web app and desktop draw too), template-rendered so it
    /// takes the current foreground style like an SF Symbol, at `size` points (20, the web app's design size, by
    /// default). Use this where the icon sits beside small text; beside system-sized text a plain `Image("deck")`
    /// lines up already.
    static func icon(_ name: String, size: CGFloat = 20) -> some View {
        Image(name)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}
