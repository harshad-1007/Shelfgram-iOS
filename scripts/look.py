"""Shelfgram's look for iPhone: black, white and orange instead of Telegram's blue. Called by prepare.py."""
import shutil

DATA = 'submodules/TelegramPresentationData/Sources/'
ARCHIVE = ('PresentationThemeGradientColors(topColor: UIColor(rgb: 0x72d5fd), bottomColor: UIColor(rgb: 0x2a9ef1))',
           'PresentationThemeGradientColors(topColor: UIColor(rgb: 0xff9a63), bottomColor: UIColor(rgb: 0xe8501c))')


def apply(src, here, edit):
    shutil.copy(here / 'look/ShelfgramLook.swift', src / DATA / 'ShelfgramLook.swift')
    # Light: Telegram takes almost every blue from one constant
    bubble = '                    fill: [UIColor(rgb: 0x57b2e0), defaultDayAccentColor],\n                    highlightedFill: UIColor(rgb: 0x57b2e0).withMultipliedBrightnessBy(0.7),\n'
    new_bubble = '                    fill: shelfgramBubbleFill,\n                    highlightedFill: UIColor(rgb: 0x96300a),\n'
    edit(DATA + 'DefaultDayPresentationTheme.swift',
         ('public let defaultDayAccentColor = UIColor(rgb: 0x0088ff)', 'public let defaultDayAccentColor = UIColor(rgb: 0xd9450f)'),
         (f'withWallpaper: PresentationThemeBubbleColorComponents(\n{bubble}', f'withWallpaper: PresentationThemeBubbleColorComponents(\n{new_bubble}'),
         (f'withoutWallpaper: PresentationThemeBubbleColorComponents(\n{bubble}', f'withoutWallpaper: PresentationThemeBubbleColorComponents(\n{new_bubble}'),
         ('mediaPlaceholderColor: UIColor(rgb: 0x0077d9)', 'mediaPlaceholderColor: UIColor(rgb: 0x96300a)'),
         ('defaultWallpaper: day ? .color(0xffffff) : defaultPatternWallpaper', 'defaultWallpaper: day ? shelfgramWallpaper(dark: false) : defaultPatternWallpaper'),
         ('startButtonColor: UIColor(rgb: 0x2ca5e0)', 'startButtonColor: shelfgramFillColor'),
         ('topColor: UIColor(rgb: 0x46739e), bottomColor: UIColor(rgb: 0x2a5982)', 'topColor: UIColor(rgb: 0xa9360b), bottomColor: UIColor(rgb: 0x1d0c06)'),
         ('itemSelectedBackgroundColor: UIColor(rgb: 0xe9f0fa)', 'itemSelectedBackgroundColor: UIColor(rgb: 0xffe9de)'),
         ARCHIVE)
    # Dark
    edit(DATA + 'DefaultDarkPresentationTheme.swift',
         ('title: nil, accentColor: UIColor(rgb: 0x3e88f7), backgroundColors: [], bubbleColors: []', 'title: nil, accentColor: shelfgramAccentColor, backgroundColors: [], bubbleColors: shelfgramBubbleColors'),
         ARCHIVE)
    edit(DATA + 'MakePresentationTheme.swift',
         ('        case .night:\n            theme = makeDefaultDarkPresentationTheme(extendingThemeReference: extendingThemeReference, preview: preview)\n',
          '        case .night:\n            theme = makeShelfgramNightTheme(extendingThemeReference: extendingThemeReference, preview: preview)\n'),
         ('private let neutralNightAccentColor = UIColor(rgb: 0x3e88f7)', 'private let neutralNightAccentColor = shelfgramAccentColor'),
         # Telegram gives Night its blue when it comes on by itself; ours has its colours already
         ("    // As with bubbles, Night at night without colours of its own takes Telegram's blue.\n    if autoNightModeTriggered && reference == .builtin(.night) && colors == nil {\n        colors = PresentationThemeAccentColor(baseColor: .blue)\n    }\n", ''))
    edit(DATA + 'PresentationData.swift',
         ('                            if automaticTheme == .builtin(.night) && effectiveColors == nil {\n                                effectiveColors = PresentationThemeAccentColor(baseColor: .blue)\n                            }\n', ''))
    # Day (white with orange bubbles) is the light theme of a new install, not Classic (green bubbles)
    edit('submodules/TelegramUIPreferences/Sources/PresentationThemeSettings.swift',
         ('return PresentationThemeSettings(theme: .builtin(.dayClassic), themePreferredBaseTheme: [:]', 'return PresentationThemeSettings(theme: .builtin(.day), themePreferredBaseTheme: [:]'))
    # The floating glass bar takes its colours from the theme; only the counter is fixed
    edit('submodules/TelegramUI/Components/TabBarComponent/Sources/TabBarComponent.swift',
         ("        // UIKit's systemRed, resolved for light and dark.\n        self.backgroundColor = isDark ? UIColor(red: 1.0, green: 66.0 / 255.0, blue: 69.0 / 255.0, alpha: 1.0) : UIColor(red: 1.0, green: 56.0 / 255.0, blue: 60.0 / 255.0, alpha: 1.0)\n",
          '        self.backgroundColor = UIColor(red: 232.0 / 255.0, green: 80.0 / 255.0, blue: 28.0 / 255.0, alpha: 1.0)\n'))
