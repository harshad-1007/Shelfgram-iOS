"""No contacts: nobody is asked for, uploaded, added or listed as one. Lists of people show who one chats with.
What Telegram's servers already hold is left as it is. Called by prepare.py."""

UI = 'submodules/TelegramUI/'
PROFILE = UI + 'Components/PeerInfo/'


def apply(src, here, edit):
    def cut(name, start, end, new=''):
        """Replaces everything from start up to end, which stays."""
        path = src / name
        text = path.read_bytes().decode('utf-8')
        assert text.count(start) == 1, f'{name}: {text.count(start)} times {start[:70]!r}'
        first = text.index(start)
        last = text.index(end, first + len(start))
        path.write_bytes((text[:first] + new + text[last:]).encode('utf-8'))

    # people one chats with, in place of the list of contacts
    edit('submodules/Postbox/Sources/ContactPeersView.swift',
        ('''    init(postbox: PostboxImpl, accountPeerId: PeerId?, includePresences: Bool) {
''', '''    private static func isIncluded(postbox: PostboxImpl, peerId: PeerId) -> Bool {
        return peerId.namespace == PeerId.Namespace._internalFromInt32Value(0) && postbox.chatListTable.getPeerChatListIndex(peerId: peerId) != nil
    }

    init(postbox: PostboxImpl, accountPeerId: PeerId?, includePresences: Bool) {
'''),
        ('        for peerId in postbox.contactsTable.get() {\n', '''        for peerId in postbox.chatListTable.getAllPeerIds() {
            if !MutableContactPeersView.isIncluded(postbox: postbox, peerId: peerId) {
                continue
            }
'''),
        ('''        if let replacePeerIds = transaction.replaceContactPeerIds {
''', '''        var replacePeerIds = self.peerIds
        for peerId in Set(transaction.currentOperationsByPeerId.keys).union(transaction.currentUpdatedChatListInclusions.keys) {
            if MutableContactPeersView.isIncluded(postbox: postbox, peerId: peerId) {
                replacePeerIds.insert(peerId)
            } else {
                replacePeerIds.remove(peerId)
            }
        }
        if replacePeerIds != self.peerIds {
'''))
    edit('submodules/Postbox/Sources/Postbox.swift',
        ('''            let (_, contactPeerIds) = self.peerNameIndexTable.matchingPeerIds(''', '''            let (chatPeerIds, _) = self.peerNameIndexTable.matchingPeerIds('''),
        ('categories: [.contacts], chatListIndexTable: self.chatListIndexTable, contactTable: self.contactsTable)\n',
         '''categories: [.chats], chatListIndexTable: self.chatListIndexTable, contactTable: self.contactsTable)
            let contactPeerIds = chatPeerIds.filter { $0.namespace == PeerId.Namespace._internalFromInt32Value(0) }
'''))
    core = 'submodules/TelegramCore/Sources/TelegramEngine/'
    edit(core + 'Data/ContactsData.swift',
        ('public final class EngineContactList {\n', '''/// A person to choose from a list: no bot, no deleted account, not Telegram itself.
func isPersonToList(_ peer: EnginePeer) -> Bool {
    guard case let .user(user) = peer else {
        return false
    }
    return user.botInfo == nil && !user.isDeleted && !user.flags.contains(.isSupport) && !user.id.isTelegramNotifications && !user.id.isReplies && !user.id.isVerificationCodes
}

public final class EngineContactList {
'''),
        ('peers: view.peers.map(EnginePeer.init), presences:', 'peers: view.peers.map(EnginePeer.init).filter(isPersonToList), presences:'))
    edit(core + 'Contacts/TelegramEngineContacts.swift',
        ('''            return self.account.postbox.searchContacts(query: query)
            |> map { peers, presences in
                return (peers.map(EnginePeer.init), ''', '''            return self.account.postbox.searchContacts(query: query)
            |> map { peers, presences in
                return (peers.map(EnginePeer.init).filter(isPersonToList), '''))

    # ... without those of closed folders
    lists = 'submodules/ContactListUI/'
    edit(lists + 'BUILD', ('    deps = [\n        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",\n        "//submodules/AsyncDisplayKit:AsyncDisplayKit",\n        "//submodules/Display:Display",\n        "//submodules/TelegramCore:TelegramCore",\n',
        '    deps = [\n        "//submodules/ShelfgramFolderLock",\n        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",\n        "//submodules/AsyncDisplayKit:AsyncDisplayKit",\n        "//submodules/Display:Display",\n        "//submodules/TelegramCore:TelegramCore",\n'))
    (src / lists / 'Sources/ShelfgramPeople.swift').write_text('''import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import ShelfgramFolderLock

/// The people one chats with, without those of closed folders.
func peopleList(context: AccountContext, includePresences: Bool) -> Signal<EngineContactList, NoError> {
    let lock = FolderLock.get(context.account)
    return combineLatest(
        context.engine.data.subscribe(TelegramEngine.EngineData.Item.Contacts.List(includePresences: includePresences)),
        lock.changes
    )
    |> map { list, _ -> EngineContactList in
        return EngineContactList(peers: list.peers.filter { !lock.isHidden($0) }, presences: list.presences)
    }
}

func searchPeople(context: AccountContext, query: String) -> Signal<([EnginePeer], [EnginePeer.Id: EnginePeer.Presence]), NoError> {
    let lock = FolderLock.get(context.account)
    return context.engine.contacts.searchContacts(query: query)
    |> map { peers, presences -> ([EnginePeer], [EnginePeer.Id: EnginePeer.Presence]) in
        return (peers.filter { !lock.isHidden($0) }, presences)
    }
}

func searchChats(context: AccountContext, query: String) -> Signal<[EngineRenderedPeer], NoError> {
    let lock = FolderLock.get(context.account)
    return context.engine.contacts.searchLocalPeers(query: query)
    |> map { peers -> [EngineRenderedPeer] in
        return peers.filter { !lock.isHidden($0) }
    }
}
''', encoding='utf-8', newline='\n')
    search = 'foundLocalContacts = context.engine.contacts.searchContacts(query: query.lowercased())'
    edit(lists + 'Sources/ContactListNode.swift',
        ('''                    contactsWithPremiumRequired = self.context.engine.data.subscribe(
                        TelegramEngine.EngineData.Item.Contacts.List(includePresences: false)
                    )
''', '                    contactsWithPremiumRequired = peopleList(context: context, includePresences: false)\n'),
        ('''Signal<[EnginePeer.Id: EngineChatList.StoryStats], NoError> = self.context.engine.data.subscribe(
                    TelegramEngine.EngineData.Item.Contacts.List(includePresences: false)
                )
''', '''Signal<[EnginePeer.Id: EngineChatList.StoryStats], NoError> = peopleList(context: context, includePresences: false)
'''),
        ('''                        self.context.engine.data.subscribe(
                            TelegramEngine.EngineData.Item.Contacts.List(includePresences: true),
                            TelegramEngine.EngineData.Item.Peer.Peer(id: self.context.engine.account.peerId)
                        ),
''', '''                        combineLatest(
                            peopleList(context: context, includePresences: true),
                            context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
                        ),
'''),
        ('''combineLatest(self.context.engine.data.subscribe(
                        TelegramEngine.EngineData.Item.Contacts.List(includePresences: true),
                        TelegramEngine.EngineData.Item.Peer.Peer(id: self.context.engine.account.peerId)
                    ),
''', '''combineLatest(combineLatest(
                        peopleList(context: context, includePresences: true),
                        context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
                    ),
'''),
        ('context.engine.contacts.searchLocalPeers(query: query.lowercased())', 'searchChats(context: context, query: query.lowercased())'),
        (search, 'foundLocalContacts = searchPeople(context: context, query: query.lowercased())'),
        ('''        contactsAuthorization.set(.single(.allowed)
        |> then(DeviceAccess.authorizationStatus(subject: .contacts)))
''', '        contactsAuthorization.set(.single(.allowed))\n'))
    edit(lists + 'Sources/ContactsSearchContainerNode.swift',
        (search, 'foundLocalContacts = searchPeople(context: context, query: query.lowercased())'),
        ('''                    if let _ = addContact, isViablePhoneNumber(query) {
                        entries.append(.addContact(theme: themeAndStrings.0, strings: themeAndStrings.1, phoneNumber: query))
                    }
                    
''', ''))
    # nobody's name goes to the iPhone's own search
    edit(UI + 'Sources/SpotlightContacts.swift', ('                peers.append(contentsOf: view.peers)\n', ''),
        ('            |> map { view, recentApps ->', '            |> map { _, recentApps ->'))

    # the address book is never asked for or read
    access = 'submodules/DeviceAccess/Sources/DeviceAccess.swift'
    cut(access, '''            case .contacts:
                let status = Signal<AccessType, NoError> { subscriber in
''', '            case .cellularData:\n', '            case .contacts:\n                return .single(.denied)\n')
    cut(access, '''                case .contacts:
                    let _ = (self.contactsPromise.get()
''', '                case .notifications:\n', '                case .contacts:\n                    completion(false)\n')

    # adding somebody
    path = 'submodules/TelegramUI/Sources/OpenAddContact.swift'
    text = (src / path).read_bytes().decode('utf-8')
    start = '    let _ = (DeviceAccess.authorizationStatus(subject: .contacts)\n'
    assert text.count(start) == 1 and text.rstrip().endswith('    })\n}') and text.count('\nfunc ') == 1
    (src / path).write_bytes((text[:text.index(start)] + '    // there are no contacts in this app\n}\n').encode('utf-8'))
    links = UI + 'Sources/OpenResolvedUrl.swift'
    cut(links, '        case let .contacts(section):\n', '        case let .chats(section):\n', '        case .contacts:\n            break\n')
    cut(links, '            case .contact:\n                context.sharedContext.openAddContact(\n', '            case .group:\n', '            case .contact:\n                break\n')
    edit(UI + 'Sources/ComposeControllerNode.swift',
        ('        var openCreateContactImpl: (() -> Void)?\n', ''),
        ('''            ContactListAdditionalOption(title: self.presentationData.strings.NewContact_Title, icon: .generic(UIImage(bundleImageName: "Contact List/AddMemberIcon")!), action: {
                openCreateContactImpl?()
            }),
''', ''),
        ('''        openCreateContactImpl = { [weak self] in
            self?.contactListNode.listNode.clearHighlightAnimated(true)
            self?.openCreateContact?()
        }
''', ''))
    edit(UI + 'Sources/ChatControllerOpenAttachmentMenu.swift', ('                    availableButtons.append(.contact)\n', ''))
    cut('submodules/ChatListUI/Sources/ChatContextMenus.swift',
        '                        if !isSavedMessages, case let .user(peer) = peer, !peer.flags.contains(.isSupport), peer.botInfo == nil && !peer.isDeleted {\n                            if !isContact {\n',
        '                        let isMuted = chatContextMenuPeerIsMuted(')
    phone = UI + 'Sources/Chat/ChatControllerOpenPhoneContextMenu.swift'
    edit(phone, ('''            var firstName = ""
            var lastName = ""
            let phoneNumber: String
''', '            let phoneNumber: String\n'),
        ('''            if case let .user(user) = peer {
                firstName = user.firstName ?? ""
                lastName = user.lastName ?? ""
            }
            
''', ''))
    cut(phone, '''            items.append(
                .action(ContextMenuActionItem(text: self.presentationData.strings.Chat_Context_Phone_AddToContacts,''', '            if let peer {\n                if peer.id == self.context.account.peerId {\n')
    link = UI + 'Sources/Chat/ChatControllerOpenLinkContextMenu.swift'
    cut(link, '''                    if let phoneNumber = phoneNumber {
                        items.append(.action(ContextMenuActionItem(text: self.presentationData.strings.Conversation_AddContact,''',
        '                    items.append(.action(ContextMenuActionItem(text: canAddToReadingList ?')
    cut(link, '''                if let phoneNumber = phoneNumber {
                    items.append(ActionSheetButtonItem(title: self.presentationData.strings.Conversation_AddContact,''',
        '                items.append(ActionSheetButtonItem(title: canAddToReadingList ?')
    path = src / (UI + 'Sources/ChatControllerContentData.swift')
    text = path.read_bytes().decode('utf-8')
    assert text.count('ChatContactStatus(canAddContact: !peerView.peerIsContact,') == 2
    path.write_bytes(text.replace('ChatContactStatus(canAddContact: !peerView.peerIsContact,', 'ChatContactStatus(canAddContact: false,').encode('utf-8'))
    edit('submodules/ChatListUI/Sources/ChatListSearchListPaneNode.swift', ('''                if case .chats = key, !peersFilter.contains(.excludeRecent), isViablePhoneNumber(finalQuery) {
                    entries.append(.addContact(finalQuery, presentationData.theme, presentationData.strings))
                }

''', ''))
    edit('submodules/PeerInfoUI/Sources/DeviceContactInfoController.swift', ('''        if !isContact {
            entries.append(.createContact(entries.count, presentationData.theme, presentationData.strings.UserInfo_CreateNewContact))
            entries.append(.addToExisting(entries.count, presentationData.theme, presentationData.strings.UserInfo_AddToExisting))
        }
''', ''))

    # somebody's profile: no name to edit, nothing to add, share or delete; Block is a row for everybody
    edit(PROFILE + 'PeerInfoData/Sources/PeerInfoData.swift',
        ('''        if let isContact = isContact, !isContact {
            return false
        }
        return true
    } else if case let .channel(peer) = peer {
''', '''        return false
    } else if case let .channel(peer) = peer {
'''))
    menu = PROFILE + 'PeerInfoScreen/Sources/PeerInfoScreenPerformButtonAction.swift'
    cut(menu, '                    if user.botInfo == nil && data.isContact, case let .user(peer) = strongSelf.data?.peer, let phone = peer.phone {\n',
        '                    if strongSelf.peerId.namespace == Namespaces.Peer.CloudUser, !user.isDeleted && user.botInfo == nil && !user.flags.contains(.isSupport) {\n')
    cut(menu, '''                    if strongSelf.peerId.namespace == Namespaces.Peer.CloudUser && user.botInfo == nil && !user.flags.contains(.isSupport) {
                        if data.isContact {
''', '                    let finalItemsCount = items.count\n')
    edit(PROFILE + 'PeerInfoScreen/Sources/PeerInfoProfileItems.swift',
        ('''            if !data.isContact, user.botInfo == nil {
                items[currentPeerInfoSection]!.append(PeerInfoScreenActionItem(id: ItemAddToContacts, text: presentationData.strings.PeerInfo_AddToContacts, action: {
                    interaction.openAddContact()
                }))
            }

''', ''),
        ('        let ItemAddToContacts = 6000\n', ''),
        ('            let ItemDelete = 7\n', ''),
        ('                    if user.flags.contains(.isSupport) || data.isContact {\n', '                    if user.flags.contains(.isSupport) {\n'),
        ('''            if data.isContact {
                items[.peerSettings]!.append(PeerInfoScreenActionItem(id: ItemDelete, text: presentationData.strings.UserInfo_DeleteContact, color: .destructive, action: {
                    interaction.requestDeleteContact()
                }))
            }
''', ''))
    cut(PROFILE + 'PeerInfoScreen/Sources/PeerInfoSettingsItems.swift',
        "    // Premium from the settings data's own account peer, which rebuilds these rows:", '    let devicesLabel: String\n')

    # settings
    private = 'submodules/SettingsUI/Sources/Privacy and Security/DataPrivacySettingsController.swift'
    cut(private, '    entries.append(.contactsHeader(', '    entries.append(.frequentContacts(')
    cut('submodules/SettingsUI/Sources/Notifications/NotificationsAndSoundsController.swift', '    entries.append(.joinedNotifications(', '    entries.append(.reset(')
    find = 'submodules/SettingsUI/Sources/Search/SettingsSearchableItems.swift'
    item = '    items.append(\n        SettingsSearchableItem(\n            id: "%s",\n'
    cut(find, '        SettingsSearchableItem(\n            id: "notifications/new-contacts",\n', '        SettingsSearchableItem(\n            id: "notifications/reset",\n')
    cut(find, item % 'privacy/data-settings/delete-synced', item % 'privacy/data-settings/suggest-contacts')
    edit('submodules/SettingsUI/Sources/DeleteAccountOptionsController.swift', ('    entries.append(.clearSyncedContacts(presentationData.theme, presentationData.strings.DeleteAccount_Options_ClearSyncedContactsTitle, presentationData.strings.DeleteAccount_Options_ClearSyncedContactsText))\n', ''))

    # signing in, and the empty list of chats
    edit('submodules/AuthorizationUI/Sources/AuthorizationSequencePhoneEntryControllerNode.swift',
        ('''            if self.hasOtherAccounts {
                return self.contactSyncNode.switchNode.isOn
            } else {
                return true
            }
''', '            return false\n'),
        ('''        let contactSyncSize = self.contactSyncNode.updateLayout(width: maximumWidth)
        if self.hasOtherAccounts {
            self.contactSyncNode.isHidden = false
            items.append(AuthorizationLayoutItem(node: self.contactSyncNode, size: contactSyncSize, spacingBefore: AuthorizationLayoutItemSpacing(weight: 14.0, maxValue: 14.0), spacingAfter: AuthorizationLayoutItemSpacing(weight: 0.0, maxValue: 0.0)))
        } else {
            self.contactSyncNode.isHidden = true
        }
''', '        self.contactSyncNode.isHidden = true\n'),
        ('allProductionUserIds, syncContacts: true)', 'allProductionUserIds, syncContacts: false)'))
    edit('submodules/ChatListUI/Sources/Node/ChatListNode.swift', ('''                |> map { chatList -> Bool in
                    if chatList.items.count >= 5 {
                        return true
                    } else {
                        return false
                    }
                }
''', '''                |> map { _ -> Bool in
                    return true
                }
'''))
    edit(UI + 'Components/ChatList/ChatListV2Screen/Sources/ChatListV2PageData.swift', ('''                |> map { chatList -> Bool in
                    return chatList.items.count >= 5
''', '''                |> map { _ -> Bool in
                    return true
'''))
