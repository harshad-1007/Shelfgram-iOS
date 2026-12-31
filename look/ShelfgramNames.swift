import Foundation

/// Texts that speak of this app itself. Telegram the service, its servers, accounts, Premium and terms keep their name.
private let shelfgramNamedPrefixes: [String] = [
    "AccessDenied.",
    "Contacts.AccessDenied",
    "EnterPasscode.",
    "InfoPlist.",
]

private let shelfgramNamedKeys: Set<String> = [
    "Application.Name",
    "Tour.Title1",
    "Tour.Text2",
    "Tour.Text3",
    "Tour.Text4",
    "Tour.Text5",
    "Tour.Text6",
    "AppUpgrade.Running",
    "Attachment.CameraAccessText",
    "Attachment.LimitedMediaAccessText",
    "Cache.Indexing",
    "Call.StatusIncoming",
    "Call.StatusOngoing",
    "Calls.RatingTitle",
    "Chat.Context.Phone.TelegramVideoCall",
    "Chat.Context.Phone.TelegramVoiceCall",
    "Chat.Dictation.ErrorSpeechDenied",
    "ChatImportActivity.OpenApp",
    "ClearCache.ClearCache",
    "ClearCache.StorageCache",
    "ClearCache.StorageServiceFiles",
    "Contacts.LimitedAccess.Text",
    "Contacts.PermissionsText",
    "Contacts.ShareTelegram",
    "Conversation.UnsupportedMedia",
    "Conversation.UnsupportedMedia.Text",
    "Conversation.UnsupportedMediaPlaceholder",
    "DialogList.PasscodeLockHelp",
    "Gift.Transfer.UpdateRequired.Text",
    "Intents.ErrorLockedText",
    "Login.ErrorAppOutdated",
    "Map.HomeAndWorkInfo",
    "Media.LimitedAccessText",
    "Passcode.AppLockedAlert",
    "PasscodeSettings.EncryptDataHelp",
    "PasscodeSettings.LockTelegram",
    "Passport.UpdateRequiredError",
    "Permissions.CellularDataText.v0",
    "PowerSavingScreen.OptionAutoplayEffectsText",
    "Privacy.Calls.IntegrationHelp",
    "Share.AuthDescription",
    "StorageManagement.DescriptionAppUsage",
    "StorageManagement.DescriptionChatUsage",
    "Story.Camera.AccessPlaceholderTitle",
    "Story.UnsupportedAction",
    "Story.UnsupportedText",
    "Update.AppVersion",
    "Update.Title",
    "Update.UpdateApp",
    "UserInfo.TelegramCall",
    "UserInfo.TelegramVideoCall",
    "WebBrowser.OpenLinksInfo",
    "WebBrowser.ClearCookies.Info",
]

/// Also for the languages that come from Telegram's servers.
func shelfgramNames(_ strings: [String: String]) -> [String: String] {
    var result = strings
    for (key, value) in strings where value.contains("Telegram") {
        if shelfgramNamedKeys.contains(key) || shelfgramNamedPrefixes.contains(where: { key.hasPrefix($0) }) {
            result[key] = value.replacingOccurrences(of: "Telegram", with: "Shelfgram")
        }
    }
    if let text = result["Tour.Text1"], text.contains("messaging app") {
        result["Tour.Text1"] = "Your **Telegram** chats, with\nFlicks, a shop and locked folders."
    }
    return result
}
