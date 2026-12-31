import Foundation
import UIKit
import Display
import TelegramCore
import TelegramUIPreferences

// Shelfgram: black, white and orange. The light half is Day with its colours replaced, the dark half is made here from Night.
public let shelfgramAccentColor = shelfgramOrange(0xff7a3d) // text and icons on black
public let shelfgramFillColor = shelfgramOrange(0xe8501c) // under white text
let shelfgramBubbleColors: [UInt32] = [ShelfgramPremium.shifted(0xc2410f), ShelfgramPremium.shifted(0xa9360b)]
let shelfgramBubbleFill: [UIColor] = [shelfgramOrange(0xc2410f), shelfgramOrange(0xa9360b)]

/// One of our oranges, or the colour somebody with Shelfgram Premium chose in its place.
public func shelfgramOrange(_ rgb: UInt32) -> UIColor {
    return UIColor(rgb: ShelfgramPremium.shifted(rgb))
}

/// What belongs to Shelfgram Premium on this phone: another colour, and other app icons.
public enum ShelfgramPremium {
    public static let colorNames = ["Orange", "Ocean", "Violet", "Emerald", "Rose"]
    private static let hues: [Double?] = [nil, 212.0, 262.0, 155.0, 342.0]
    private static let untilKey = "shelfgram_premium_until"
    private static let colorKey = "shelfgram_color"

    /// Seconds since 1970, or 0.
    public static var until: Int64 {
        get {
            return Int64(UserDefaults.standard.double(forKey: self.untilKey))
        }
        set {
            UserDefaults.standard.set(Double(newValue), forKey: self.untilKey)
        }
    }

    public static var isActive: Bool {
        return Double(self.until) > Date().timeIntervalSince1970
    }

    /// The colour that was chosen; the app wears it from its next start.
    public static var chosenColor: Int {
        get {
            return self.isActive ? max(0, min(self.hues.count - 1, UserDefaults.standard.integer(forKey: self.colorKey))) : 0
        }
        set {
            UserDefaults.standard.set(newValue, forKey: self.colorKey)
        }
    }

    /// The colour the app wears now. Read once, because the themes are made once.
    public static let shownColor: Int = ShelfgramPremium.chosenColor

    public static func sample(_ index: Int) -> UIColor {
        return UIColor(rgb: self.shift(0xff5a1f, self.hues[index]))
    }

    static func shifted(_ rgb: UInt32) -> UInt32 {
        return self.shift(rgb, self.hues[self.shownColor])
    }

    private static func brightness(_ parts: [Double]) -> Double {
        let linear = parts.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
    }

    private static func parts(hue: Double, saturation: Double, value: Double) -> [Double] {
        return [5.0, 3.0, 1.0].map { offset -> Double in
            let k = (offset + hue / 60.0).truncatingRemainder(dividingBy: 6.0)
            return value - value * saturation * max(0.0, min(k, 4.0 - k, 1.0))
        }
    }

    /// Another hue, but just as bright: what is written on it, or in it, stays as readable as before.
    private static func shift(_ rgb: UInt32, _ hue: Double?) -> UInt32 {
        guard let hue else {
            return rgb
        }
        let old: [Double] = [Double((rgb >> 16) & 0xff) / 255.0, Double((rgb >> 8) & 0xff) / 255.0, Double(rgb & 0xff) / 255.0]
        let most = max(old[0], old[1], old[2])
        let least = min(old[0], old[1], old[2])
        if most <= 0.0 || (most - least) / most < 0.12 {
            return rgb // nearly gray
        }
        let strong = (most - least) / most
        let wanted = self.brightness(old)
        var low = 0.0
        var high = 2.0
        var result = old
        for _ in 0 ..< 14 {
            let middle = (low + high) / 2.0
            result = self.parts(hue: hue, saturation: middle > 1.0 ? strong * (2.0 - middle) : strong, value: min(1.0, middle))
            if self.brightness(result) < wanted {
                low = middle
            } else {
                high = middle
            }
        }
        let bytes = result.map { UInt32(($0 * 255.0).rounded()) }
        return (bytes[0] << 16) | (bytes[1] << 8) | bytes[2]
    }
}

func shelfgramWallpaper(dark: Bool) -> TelegramWallpaper {
    let colors: [UInt32] = dark ? [0x060609, 0x1d0c06, 0x0a0a0e, 0x260f07] : [0xf6f1ee, 0xfcdfd0, 0xf1f1f4, 0xf9d2bd]
    return .gradient(TelegramWallpaper.Gradient(id: nil, colors: colors.map { ShelfgramPremium.shifted($0) }, settings: WallpaperSettings()))
}

func makeShelfgramNightTheme(extendingThemeReference: PresentationThemeReference?, preview: Bool) -> PresentationTheme {
    let night = makeDefaultDarkPresentationTheme(extendingThemeReference: extendingThemeReference, preview: preview)
    let theme = customizeDefaultDarkPresentationTheme(theme: night, editing: true, title: nil, accentColor: shelfgramAccentColor, backgroundColors: [], bubbleColors: shelfgramBubbleColors, animateBubbleColors: false, wallpaper: shelfgramWallpaper(dark: true))
    
    let white = UIColor(rgb: 0xffffff)
    let rootController = theme.rootController.withUpdated(
        tabBar: theme.rootController.tabBar.withUpdated(badgeBackgroundColor: shelfgramFillColor, badgeStrokeColor: shelfgramFillColor, badgeTextColor: white),
        navigationBar: theme.rootController.navigationBar.withUpdated(badgeBackgroundColor: shelfgramFillColor, badgeTextColor: white)
    )
    let list = theme.list.withUpdated(itemCheckColors: theme.list.itemCheckColors.withUpdated(fillColor: shelfgramFillColor, foregroundColor: white))
    let chatList = theme.chatList.withUpdated(unreadBadgeActiveBackgroundColor: shelfgramFillColor, unreadBadgeActiveTextColor: white)
    let chat = theme.chat.withUpdated(
        inputPanel: theme.chat.inputPanel.withUpdated(actionControlFillColor: shelfgramFillColor, actionControlForegroundColor: white),
        historyNavigation: theme.chat.historyNavigation.withUpdated(badgeBackgroundColor: shelfgramFillColor, badgeStrokeColor: shelfgramFillColor, badgeTextColor: white)
    )
    return PresentationTheme(name: theme.name, index: theme.index, referenceTheme: theme.referenceTheme, overallDarkAppearance: theme.overallDarkAppearance, intro: theme.intro, passcode: theme.passcode, rootController: rootController, list: list, chatList: chatList, chat: chat, actionSheet: theme.actionSheet, contextMenu: theme.contextMenu, inAppNotification: theme.inAppNotification, chart: theme.chart, preview: theme.preview)
}
