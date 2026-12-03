import SwiftUI

/// The palette chosen in Settings → Theme. Furiten is the web app's own look, light or dark as Mode says; System is the
/// phone's own, which follows Mode too.
enum Theme: String, CaseIterable, Identifiable {
    case furiten
    case system

    /// Where the choice is kept, in `UserDefaults`.
    static let key = "theme"

    var id: Self { self }

    var name: String {
        switch self {
        case .furiten: "Furiten"
        case .system: "System"
        }
    }

    var palette: Palette {
        switch self {
        case .furiten: .furiten
        case .system: .system
        }
    }
}

/// Light, dark, or the phone's own setting, chosen in Settings → Theme: what the system look and the Furiten palette
/// both follow.
enum Mode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    /// Where the choice is kept, in `UserDefaults`.
    static let key = "mode"

    var id: Self { self }

    var name: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The scheme to ask for; nil follows the phone.
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The colours the screens paint with. Lists and forms keep the system's own backgrounds where these are nil.
struct Palette {
    /// Behind a screen's content.
    let page: Color
    /// Cards, and the sides being edited.
    let card: Color
    /// Code blocks on a card.
    let inset: Color
    /// A quote's bar.
    let rule: Color
    /// What catches the eye: due counts, "Due", tags, links. Glass buttons keep the system accent.
    let accent: Color
    /// Drawn on the accent, as the pairing tile's icon is.
    let onAccent: Color
    /// The icons beside the sidebar's decks and tags.
    let icon: Color
    let forgot: Color
    let remembered: Color
    /// Behind a list, a form or an empty screen, where the system's isn't wanted.
    let list: Color?
    /// Behind the sidebar's list, a shade below the page (the web app's drawer).
    let sidebar: Color?
    /// Behind a list or form's rows.
    let row: Color?

    /// The page and cards keep their base level in a sheet, where the system's grouped colours would otherwise lift a
    /// shade in dark mode, so a card in the editor looks as it does everywhere else.
    static let system = Palette(
        page: Color(base(.systemGroupedBackground)), card: Color(base(.secondarySystemGroupedBackground)),
        inset: Color(.tertiarySystemFill),
        rule: Color(.separator), accent: .accentColor, onAccent: .white, icon: .accentColor, forgot: .red, remembered: .green, list: nil,
        sidebar: nil, row: nil)

    /// The web app's colours (apps/web/src/styles.css, from OpenCode's theme): the page is `--page`, cards and rows
    /// `--layer-1`, code `--layer-2`, the sidebar `--surface`, the accent `--accent` (the desktop's too) and the
    /// sidebar's icons `--icon-muted`, with the light theme's mapping (a white page, the blue text accent) as its
    /// light values. Light and dark resolve with the interface, so Mode applies without this knowing it.
    static let furiten = Palette(
        page: adaptive(light: 0xFFFFFF, dark: 0x161616), card: adaptive(light: 0xFAFAFA, dark: 0x242424),
        inset: adaptive(light: 0xF2F2F2, dark: 0x2E2E2E),
        rule: adaptive(light: UIColor.black.withAlphaComponent(0.1), dark: UIColor.white.withAlphaComponent(0.1)),
        accent: adaptive(light: 0x3B5CF6, dark: 0xA2BCFF), onAccent: adaptive(light: 0xFFFFFF, dark: 0x161616),
        icon: adaptive(light: 0x808080, dark: 0x808080), forgot: adaptive(light: 0xB82D35, dark: 0xF17471),
        remembered: adaptive(light: 0x198B43, dark: 0x6BD586), list: adaptive(light: 0xFFFFFF, dark: 0x161616),
        sidebar: adaptive(light: 0xFAFAFA, dark: 0x080808), row: adaptive(light: 0xFAFAFA, dark: 0x242424))

    /// The colour as it is at the base interface level, still following light and dark.
    private static func base(_ color: UIColor) -> UIColor {
        UIColor { traits in color.resolvedColor(with: traits.modifyingTraits { $0.userInterfaceLevel = .base }) }
    }

    /// A colour that follows the interface, like the system's own: the light value in light mode, the dark one in dark.
    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        adaptive(light: UIColor(hex: light), dark: UIColor(hex: dark))
    }

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
}

extension EnvironmentValues {
    @Entry var palette = Palette.system
}

extension View {
    /// The theme's background behind a list, a form or an empty screen, in place of the system's; nil keeps the system's.
    func listBackground(_ color: Color?) -> some View {
        modifier(ListBackground(color: color))
    }
}

private struct ListBackground: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color {
            content.scrollContentBackground(.hidden).background(color)
        } else {
            content
        }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}
