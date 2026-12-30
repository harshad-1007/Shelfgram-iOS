import Foundation
import UIKit
import TelegramCore
import TelegramUIPreferences

// Shelfgram: black, white and orange. The light half is Day with its colours replaced, the dark half is made here from Night.
public let shelfgramAccentColor = UIColor(rgb: 0xff7a3d) // text and icons on black
public let shelfgramFillColor = UIColor(rgb: 0xe8501c) // under white text
let shelfgramBubbleColors: [UInt32] = [0xc2410f, 0xa9360b]
let shelfgramBubbleFill: [UIColor] = [UIColor(rgb: 0xc2410f), UIColor(rgb: 0xa9360b)]

func shelfgramWallpaper(dark: Bool) -> TelegramWallpaper {
    let colors: [UInt32] = dark ? [0x060609, 0x1d0c06, 0x0a0a0e, 0x260f07] : [0xf6f1ee, 0xfcdfd0, 0xf1f1f4, 0xf9d2bd]
    return .gradient(TelegramWallpaper.Gradient(id: nil, colors: colors, settings: WallpaperSettings()))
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
