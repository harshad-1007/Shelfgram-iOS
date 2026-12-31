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

/// Shelfgram has no contacts, so its English texts speak of people. Other languages come from Telegram's servers.
private let shelfgramPeopleTexts: [String: String] = [
    "AccessDenied.LocationDenied": "Shelfgram needs access to your location so that you can share it in your chats.\n\nPlease go to Settings > Privacy > Location Services and set Shelfgram to ON.",
    "AccessDenied.LocationDisabled": "Shelfgram needs access to your location so that you can share it in your chats.\n\nPlease go to Settings > Privacy > Location Services and set it to ON.",
    "AdsInfo.Feed.Private.Text": "Your messages and the people you know are never used for ads. More in our [Privacy Policy]().",
    "ArchiveInfo.StoriesText": "Archive Stories from people you know separately from chats with them.",
    "Attachment.Contact": "Phone Number",
    "AutoDownloadSettings.Contacts": "People I Know",
    "AutoDownloadSettings.OnForContacts": "On for people I know",
    "AutoDownloadSettings.StoriesArchivedContacts": "Archived People",
    "AutoDownloadSettings.TypeContacts": "People I Know",
    "BusinessMessageSetup.Recipients.CategoryContacts": "People I Know",
    "Call.StatusRequesting": "Connecting...",
    "Channel.AddUserLeftError": "Sorry, a person who is no longer part of a channel can only come back through the channel's invite link, as long as they are not in the Removed Users list.",
    "Channel.Members.Contacts": "PEOPLE I KNOW IN THIS CHANNEL",
    "Chat.ContactChannel": "MESSAGE CHANNEL",
    "Chat.NonContactUser.Subtitle": "New chat",
    "Chat.ToastMessagingRestrictedToPremium.Text": "**%@** only accepts messages from people they know and **Premium** users.",
    "ChatImport.UserErrorNotMutual": "You can only import messages into private chats with people who have your phone number, and whose number you have.",
    "ChatList.AutoarchiveSuggestion.Text": "You are receiving lots of new chats from people you don't know. Do you want to have such chats **automatically muted** and **archived**?",
    "ChatList.BirthdayMultipleTitle_1": "%@ person you know has a **birthday** today! 🎂",
    "ChatList.BirthdayMultipleTitle_any": "%@ people you know have **birthdays** today! 🎂",
    "ChatList.EmptyListContactsHeader": "PEOPLE ON TELEGRAM",
    "ChatList.PeerTypeContact": "user",
    "ChatList.PeerTypeNonContact": "user",
    "ChatList.PeerTypeNonContactUser": "user",
    "ChatListFolder.CategoryContacts": "People I Know",
    "ChatListFolder.NameContacts": "People I Know",
    "Compose.ChannelTokenListPlaceholder": "Search for people or usernames",
    "Compose.GroupTokenListPlaceholder": "Search for people or usernames",
    "ContactInfo.Title": "Info",
    "Contacts.InviteSearchLabel": "Search for people",
    "Contacts.SearchLabel": "Search for people or usernames",
    "Contacts.TabTitle": "People",
    "Contacts.Title": "People",
    "Conversation.Contact": "Phone Number",
    "Conversation.ContactAddContact": "DETAILS",
    "Conversation.ContactAddContactLong": "VIEW DETAILS",
    "Conversation.SendMessageErrorFlood": "Sorry, you can only write to people who have your phone number, and whose number you have, at the moment.",
    "Conversation.ShareMyContactInfo": "Share My Phone Number",
    "Conversation.ViewContactDetails": "VIEW DETAILS",
    "DeleteAccount.Options.ChangePhoneNumberText": "Move your chats and media to a new number.",
    "DeleteAccount.Options.ContactSupportTitle": "Write to Support",
    "DialogList.NoMessagesText": "Start messaging by pressing the pencil button in the top right corner.",
    "DialogList.SearchSectionDialogs": "Chats",
    "ForwardedContacts_0": "%@ forwarded phone numbers",
    "ForwardedContacts_1": "Forwarded phone number",
    "ForwardedContacts_2": "2 forwarded phone numbers",
    "ForwardedContacts_3_10": "%@ forwarded phone numbers",
    "ForwardedContacts_any": "%@ forwarded phone numbers",
    "ForwardedContacts_many": "%@ forwarded phone numbers",
    "Group.ErrorNotMutualContact": "Sorry, you can only add people who have your phone number, and whose number you have, to groups at the moment.",
    "Group.Members.Contacts": "PEOPLE I KNOW IN THIS GROUP",
    "GroupInfo.AddUserLeftError": "Sorry, if a person left a group, only somebody who has their phone number, and whose number they have, can bring them back.",
    "InviteText.ContactsCountText_2": "Hey, I'm using Telegram to chat – and so are 2 other people we know. Join us! Download it here: {url}",
    "InviteText.ContactsCountText_3_10": "Hey, I'm using Telegram to chat – and so are %@ other people we know. Join us! Download it here: {url}",
    "InviteText.ContactsCountText_any": "Hey, I'm using Telegram to chat – and so are %@ other people we know. Join us! Download it here: {url}",
    "InviteText.ContactsCountText_many": "Hey, I'm using Telegram to chat – and so are %@ other people we know. Join us! Download it here: {url}",
    "LogoutOptions.ChangePhoneNumberText": "Move your groups, messages and media to a new number.",
    "LogoutOptions.ContactSupportTitle": "Write to Support",
    "Map.HomeAndWorkInfo": "Shelfgram uses the Home and Work addresses from your own card in the iPhone's address book.\n\nKeep it up to date for quick access to sending Home and Work addresses.",
    "Message.Contact": "Phone Number",
    "Message.PinnedContactMessage": "pinned phone number",
    "NewCall.SearchPlaceholder": "Search for people or usernames",
    "Notification.PinnedContactMessage": "%@ pinned a phone number",
    "NotificationSettings.Stories.ShowImportantFooter": "Always on for the 5 people you chat with most.",
    "Notifications.ResetAllNotificationsHelp": "Undo all custom notification settings for all your chats and groups.",
    "Passport.FieldEmailHelp": "Provide your email address",
    "Passport.FieldPhoneHelp": "Provide your phone number",
    "PeopleNearby.DiscoverDescription": "Exchange phone numbers with people nearby\nand find new friends.",
    "PhoneNumberHelp.Alert": "People who have your old number will get your new one, unless you have blocked them in Telegram.",
    "Premium.Gift.ContactSelection.FrequentContacts": "FREQUENT CHATS",
    "Premium.PaidMessagesInfo": "Charge a fee for messages from people you don't know or new senders.",
    "Privacy.Calls.P2PContacts": "People I Know",
    "Privacy.Messages.ChargeForMessagesInfo": "Charge a fee for messages from people you don't know or haven't messaged first.",
    "Privacy.TopPeers": "Suggest Frequent Chats",
    "PrivacyPhoneNumberSettings.CustomDisabledHelp": "Users who save your number will see it on Telegram only if you know them too.",
    "PrivacyPhoneNumberSettings.CustomHelp": "Users who already have your number saved will also see it on Telegram.",
    "PrivacyPhoneNumberSettings.CustomPublicLink": "Users who have your number saved will also see it on Telegram.\n\nThis public link opens a chat with you:\n[https://t.me/%@]()",
    "PrivacySettings.DeleteAccountHelp": "If you do not log in at least once within this period, your account will be deleted along with all groups and messages.",
    "PrivacySettings.ValuePremiumAndContacts": "Premium & People I Know",
    "Profile.ShareContactButton": "Share",
    "Settings.Privacy.Messages.ValueContactsAndPremium": "People I Know and Premium",
    "Story.Camera.TooltipTakePhotos": "Take photos or videos to share with all\npeople you know or close friends at once.",
    "Story.ContextPrivacy.LabelContacts": "People I Know",
    "Story.ContextPrivacy.LabelContactsExcept": "People I Know (-%@)",
    "Story.Privacy.CategoryContacts": "People I Know",
    "Story.Privacy.CategorySelectedContacts": "Selected People",
    "Story.Privacy.ContactsHeader": "PEOPLE",
    "Story.Privacy.SearchContacts": "Search People",
    "Story.PrivacyTooltipContacts": "This story is shown to all people you know.",
    "Story.PrivacyTooltipSelectedContacts": "This story is shown to selected people.",
    "Story.PrivacyTooltipSelectedContacts.Contacts_1": "1 person",
    "Story.PrivacyTooltipSelectedContacts.Contacts_any": "%@ people",
    "Story.TooltipPrivacyContacts": "Only people **%@** knows can view this story.",
    "Story.TooltipPrivacySelectedContacts": "Only some people **%@** selected can view this story.",
    "Story.ViewList.TabTitleContacts": "People I Know",
    "UserInfo.ContactForwardTooltip.Chat.One": "Phone number forwarded to **%@**",
    "UserInfo.ContactForwardTooltip.ManyChats.One": "Phone number forwarded to **%@** and %@ others",
    "UserInfo.ContactForwardTooltip.SavedMessages.One": "Phone number forwarded to **Saved Messages**",
    "UserInfo.ContactForwardTooltip.TwoChats.One": "Phone number forwarded to **%@** and **%@**",
    "UserInfo.ShareContact": "Share",
    "UserInfo.ShareMyContactInfo": "Share My Phone Number",
    "VoiceOver.Chat.Contact": "Shared phone number",
    "VoiceOver.Chat.ContactFrom": "Shared phone number, from: %@",
    "VoiceOver.Chat.YourContact": "Your shared phone number",
    "Watch.Compose.AddContact": "Choose a Person",
    "Watch.Contacts.NoResults": "No matching\npeople found",
]

/// For the texts without their own line above, in this order.
private let shelfgramPeopleWords: [(String, String)] = [
    ("please contact", "please write to"),
    ("one of your contacts becomes", "somebody you know becomes"),
    ("None of your contacts", "None of the people you know"),
    ("Let your contacts know", "Let your friends know"),
    ("all of your contacts", "all the people you know"),
    ("people outide your contacts", "people you don't know"),
    ("messages, media, contacts, etc.", "messages, media, etc."),
    ("all your Telegram contacts will get your **new number** added to their address book, provided they had your old number and", "everybody who has your old number will get your **new number**, provided"),
    ("delete synced contacts", "delete drafts"),
    ("and contact you", "and write to you"),
    ("My Contacts", "People I Know"),
    ("Non-Contacts", "People I Don't Know"),
    ("non-contacts", "people you don't know"),
    ("your contacts list", "the people you know"),
    ("your contact list", "the people you know"),
    ("from your contacts", "from the people you know"),
    ("your contacts", "people you know"),
    ("their contacts", "the people they know"),
    ("from contacts", "from people they know"),
    ("only contacts", "only people you know"),
    ("CONTACTS", "PEOPLE"),
    ("CONTACT", "PERSON"),
    ("Contacting", "Connecting"),
    ("Contacts", "People"),
    ("Contact", "Person"),
    ("contacts", "people"),
    ("contact", "person"),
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
    if strings["Common.Cancel"] == "Cancel" {
        for (key, value) in result where value.contains("ontact") || value.contains("CONTACT") {
            if key.hasPrefix("InfoPlist.") {
                continue
            }
            var text = value
            if let own = shelfgramPeopleTexts[key] {
                text = own
            } else {
                for (from, to) in shelfgramPeopleWords {
                    text = text.replacingOccurrences(of: from, with: to)
                }
            }
            result[key] = text
        }
        for key in ["ChatList.PeerTypeNonContact", "ChatList.PeerTypeNonContactUser"] where result[key] != nil {
            result[key] = "user"
        }
    }
    return result
}
