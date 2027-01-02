"""Shelfgram's own features: copies their modules into Telegram's source and hooks them into its screens."""
import shutil

UI = 'submodules/TelegramUI/'
ACCOUNT = '        "//submodules/AccountContext",\n'

def apply(src, here, edit):
    # Telegram checks before a build who uses its database directly. The folder lock needs the real contact list, so it is on the list.
    for name in ('AllowedImporters', 'AllowedPostboxAccess'):
        path = src / f'submodules/Postbox/{name}.txt'
        lines = path.read_text(encoding='utf-8').splitlines()
        entries = {line for line in lines if line and not line.startswith('#')} | {'submodules/ShelfgramFolderLock/Sources/FolderLock.swift'}
        path.write_text('\n'.join([line for line in lines if line.startswith('#')] + sorted(entries)) + '\n', encoding='utf-8', newline='\n')
    group = '        "//submodules/ShareItems",\n'
    edit('submodules/Postbox/BUILD', (group, group + '        "//submodules/ShelfgramFolderLock",\n'))
    for folder, module in (('flicks', 'ShelfgramFlicks'), ('lock', 'ShelfgramFolderLock')):
        shutil.copytree(here / folder, src / 'submodules' / module, dirs_exist_ok=True)
    # this one is a part of Telegram's profile page
    item = 'PeerInfoScreenFlicksItem.swift'
    shutil.move(src / 'submodules/ShelfgramFlicks' / item, src / UI / 'Components/PeerInfo/PeerInfoScreen/Sources/ListItems' / item)
    flicks(edit)
    lock(edit)
    no_calls_tab(edit)
    shutil.copy(here / 'translate/MessageTranslations.swift', src / 'submodules/TranslateUI/Sources')
    accounts(edit)
    translate(edit)

def flicks(edit):
    settings_row = """        items[.myProfile]!.append(PeerInfoScreenDisclosureItem(id: 0, text: presentationData.strings.Settings_MyProfile, icon: PresentationResourcesSettings.myProfile, action: {
            interaction.openSettings(.profile)
        }))
"""
    dep = '        "//submodules/ShelfgramFlicks",\n'
    calls = '        "//submodules/CallListUI:CallListUI",\n'
    edit(UI + 'BUILD', (calls, calls + dep + '        "//submodules/ShelfgramFolderLock",\n'))

    # what the phone asks before the app may talk to a server at home; insert_key.py fills in the two values
    camera = '    <key>NSCameraUsageDescription</key>\n'
    edit('Telegram/BUILD', (camera, '''    <key>NSLocalNetworkUsageDescription</key>
    <string>Shelfgram plays and posts Flicks through your own server.</string>
    <key>ShelfgramServer</key>
    <string></string>
    <key>ShelfgramDevKey</key>
    <string></string>
''' + camera))

    # the tab, in the place of Contacts (still under the pencil of the chat list)
    edit(UI + 'Sources/TelegramRootController.swift',
        ('import CallListUI\n', 'import CallListUI\nimport ShelfgramFlicks\nimport ShelfgramFolderLock\n'),
        ('    public var contactsController: ContactsController?\n', '    public var contactsController: ContactsController?\n    public var flicksController: FlicksScreen?\n'),
        ('''        if !showNewsTab {
            controllers.append(contactsController)
        }
''', '''        let flicksController = FlicksScreen(context: self.context)
        controllers.append(flicksController)
'''),
        ('        self.contactsController = contactsController\n', '        self.contactsController = contactsController\n        self.flicksController = flicksController\n'),
        ('''        if !showNewsTab {
            controllers.append(self.contactsController!)
        }
''', '''        if let flicksController = self.flicksController {
            controllers.append(flicksController)
        }
'''))

    # a Flick in a chat, and a link to one, open in Flicks
    edit(UI + 'Sources/SharedAccountContext.swift',
        ('import PeerInfoCommon\nimport ProfileScreen\n', 'import PeerInfoCommon\nimport ProfileScreen\nimport ShelfgramFlicks\n'),
        ('''    public func openChatMessage(_ params: OpenChatMessageParams) -> Bool {
        return openChatMessageImpl(params)
''', '''    public func openChatMessage(_ params: OpenChatMessageParams) -> Bool {
        if flicksOpenMessage(params, fallback: {
            let _ = openChatMessageImpl(params)
        }) {
            return true
        }
        return openChatMessageImpl(params)
'''))
    signature = 'func openExternalUrlImpl(context: AccountContext, urlContext: OpenURLContext, url: String, forceExternal: Bool, presentationData: PresentationData, navigationController: NavigationController?, dismissInput: @escaping () -> Void) {\n'
    edit(UI + 'Sources/OpenUrl.swift',
        ('import OpenUserGeneratedUrl\n', 'import OpenUserGeneratedUrl\nimport ShelfgramFlicks\n'),
        (signature, signature + '''    if flicksOpenLink(url, context: context, navigationController: navigationController, dismissInput: dismissInput, fallback: {
        openExternalUrlImpl(context: context, urlContext: urlContext, url: url, forceExternal: forceExternal, presentationData: presentationData, navigationController: navigationController, dismissInput: dismissInput)
    }) {
        return
    }
'''))
    # inside the app Telegram's share sheet does not close by itself after such a send
    edit(UI + 'Components/ShareScreen/Sources/ShareScreen.swift',
        ('''    private func updateExternalStatus(_ status: ShareControllerExternalStatus) {
''', '''    private func updateExternalStatus(_ status: ShareControllerExternalStatus) {
        if self.externalConfiguration == nil, case .done = status {
            self.close()
            return
        }
'''))

    media = UI + 'Components/Chat/ChatMessageInteractiveMediaNode/'
    edit(media + 'BUILD', (ACCOUNT, ACCOUNT + dep))
    edit(media + 'Sources/ChatMessageInteractiveMediaNode.swift',
        ('import AccountContext\n', 'import AccountContext\nimport ShelfgramFlicks\n'),
        ('    private var media: EngineMedia?\n', '    private var media: EngineMedia?\n    private var flicksMark: FlicksMarkView?\n'),
        ('                            strongSelf.currentImageArguments = arguments\n', '''                            strongSelf.currentImageArguments = arguments
                            strongSelf.flicksMark = FlicksMarkView.update(strongSelf.flicksMark, file: engineMedia._asMedia() as? TelegramMediaFile, in: strongSelf.pinchContainerNode.contentNode.view, size: imageFrame.size)
'''))

    profile = UI + 'Components/PeerInfo/PeerInfoScreen/'
    edit(profile + 'BUILD', (ACCOUNT, ACCOUNT + dep))
    edit(profile + 'Sources/PeerInfoProfileItems.swift',
        ('import PeerInfoData\n\nprivate let enabledPublicBioEntities', 'import PeerInfoData\nimport ShelfgramFlicks\n\nprivate let enabledPublicBioEntities'),
        ('''    case peerInfo
    case agentProviders
''', '''    case peerInfo
    case peerActions
    case products
    case agentProviders
'''),
        ('''        if !isMyProfile {
            if !data.isContact, user.botInfo == nil {
''', '''        if !isMyProfile {
            if user.botInfo == nil, FlicksController.get(context).hasShownProducts(userId: flicksUserId) {
                currentPeerInfoSection = .peerActions
            }
            if !data.isContact, user.botInfo == nil {
'''),
        ('''        if let phone = user.phone {
            let formattedPhone = formatPhoneNumber(context: context, number: phone)
''', '''        let flicksUserId = user.id.id._internalGetInt64Value()
        if user.botInfo == nil, FlicksController.get(context).profile(userId: flicksUserId, updated: {
            interaction.requestLayout(false)
        }) != nil {
            // the numbers are in the header; one's own shop and tools are in Settings
            if user.id != context.account.peerId, FlicksController.get(context).hasShownProducts(userId: flicksUserId) {
                items[.products]!.append(PeerInfoScreenProductsItem(id: 11002, userId: flicksUserId, interaction: interaction, openAll: {
                    interaction.getController()?.push(flicksShopScreen(context: context, userId: flicksUserId, name: EnginePeer.user(user).compactDisplayTitle))
                }))
            }
        }
        
        if let phone = user.phone {
            let formattedPhone = formatPhoneNumber(context: context, number: phone)
'''))
    # Flicks, Followers, Following and Gifts: a card in the header, over the buttons
    edit(profile + 'Sources/PeerInfoHeaderNode.swift',
        ('import PeerInfoData\n', 'import PeerInfoData\nimport ShelfgramFlicks\n'),
        ('        return (self.isSettings || self.isMyProfile) ? 60.0 : 98.0\n    }\n', '''        return ((self.isSettings || self.isMyProfile) ? 60.0 : 98.0) + self.flicksStripHeight
    }
    /// 0: Flicks, 1: followers, 2: following, 3: gifts
    var openFlicksNumber: ((Int) -> Void)?
    private var flicksStripHeight: CGFloat = 0.0
    private var flicksStrip: FlicksProfileStripView?
    private var flicksBackgroundNode: NavigationBackgroundNode?
'''),
        ('        let backgroundCoverSubject: PeerInfoCoverComponent.Subject?\n', '''        var flicksUserId: Int64?
        if !self.isSettings, !isMediaOnly, case let .user(user) = peer, user.botInfo == nil, self.isMyProfile || user.id != self.context.account.peerId {
            let userId = user.id.id._internalGetInt64Value()
            if FlicksController.get(self.context).profile(userId: userId, updated: { [weak self] in
                self?.requestUpdateLayout?(false)
            }) != nil {
                flicksUserId = userId
            }
        }
        self.flicksStripHeight = flicksUserId == nil ? 0.0 : FlicksProfileStripView.height + (self.isMyProfile ? 16.0 : 8.0)
        
        let backgroundCoverSubject: PeerInfoCoverComponent.Subject?
'''),
        ('        let bottomShadowFrame = CGRect(', '        bottomShadowHeight += self.flicksStripHeight\n        let bottomShadowFrame = CGRect('),
        ('''                minTitleFrame.origin.y -= 83.0
            }
''', '''                minTitleFrame.origin.y -= 83.0
            }
            minTitleFrame.origin.y -= self.flicksStripHeight
'''),
        ('((self.isSettings || self.isMyProfile) ? 0.0 : 83.0)\n', '((self.isSettings || self.isMyProfile) ? 0.0 : 83.0) + self.flicksStripHeight\n'),
        ('''        let rawHeight: CGFloat
        let height: CGFloat
''', '''        panelWithAvatarHeight += self.flicksStripHeight
        
        let rawHeight: CGFloat
        let height: CGFloat
'''),
        ('        self.buttonsBackgroundNode.updateColor(color: contentButtonBackgroundColor, enableBlur: true, transition: transition)\n', '''        self.buttonsBackgroundNode.updateColor(color: contentButtonBackgroundColor, enableBlur: true, transition: transition)
        
        if let flicksUserId {
            var flicksTransition = transition
            let flicksStrip: FlicksProfileStripView
            let flicksBackgroundNode: NavigationBackgroundNode
            if let currentStrip = self.flicksStrip, let currentBackground = self.flicksBackgroundNode, currentStrip.userId == flicksUserId {
                flicksStrip = currentStrip
                flicksBackgroundNode = currentBackground
            } else {
                flicksTransition = .immediate
                self.flicksStrip?.removeFromSuperview()
                self.flicksBackgroundNode?.removeFromSupernode()
                flicksBackgroundNode = NavigationBackgroundNode(color: .clear, enableBlur: true, enableSaturation: false)
                flicksBackgroundNode.isUserInteractionEnabled = false
                flicksStrip = FlicksProfileStripView(context: self.context, userId: flicksUserId)
                flicksStrip.open = { [weak self] index in
                    self?.openFlicksNumber?(index)
                }
                self.flicksBackgroundNode = flicksBackgroundNode
                self.flicksStrip = flicksStrip
                self.buttonsContainerNode.addSubnode(flicksBackgroundNode)
                self.buttonsContainerNode.view.addSubview(flicksStrip)
            }
            let flicksY = self.isMyProfile ? backgroundHeight - bottomInset - 16.0 - FlicksProfileStripView.height : buttonRightOrigin.y - self.flicksStripHeight
            let flicksFrame = CGRect(origin: CGPoint(x: stripLeft + buttonSideInset, y: flicksY), size: CGSize(width: max(1.0, width - stripLeft - stripRight - buttonSideInset * 2.0), height: FlicksProfileStripView.height))
            if additive {
                flicksTransition.updateFrameAdditive(node: flicksBackgroundNode, frame: flicksFrame)
                flicksTransition.updateFrameAdditive(view: flicksStrip, frame: flicksFrame)
            } else {
                flicksTransition.updateFrame(node: flicksBackgroundNode, frame: flicksFrame)
                flicksTransition.updateFrame(view: flicksStrip, frame: flicksFrame)
            }
            flicksBackgroundNode.update(size: flicksFrame.size, cornerRadius: 16.0, transition: flicksTransition)
            flicksBackgroundNode.updateColor(color: contentButtonBackgroundColor, enableBlur: true, transition: flicksTransition)
            flicksStrip.update(width: flicksFrame.width, gifts: (cachedData as? CachedUserData)?.starGiftsCount.flatMap { Int($0) }, color: contentButtonForegroundColor)
            // gone when it comes under the navigation bar
            let flicksAlpha = max(0.0, min(1.0, (flicksY - (navigationHeight - 30.0)) / 30.0))
            flicksTransition.updateAlpha(node: flicksBackgroundNode, alpha: flicksAlpha * (isReduceTransparencyEnabled() ? 0.1 : 1.0))
            flicksTransition.updateAlpha(layer: flicksStrip.layer, alpha: flicksAlpha)
        } else if let flicksStrip = self.flicksStrip {
            self.flicksStrip = nil
            flicksStrip.removeFromSuperview()
            self.flicksBackgroundNode?.removeFromSupernode()
            self.flicksBackgroundNode = nil
        }
'''),
        ('bottomHeight: !buttonKeys.isEmpty ? 81.0 : 30.0,', 'bottomHeight: (!buttonKeys.isEmpty ? 81.0 : 30.0) + self.flicksStripHeight,'))
    edit(profile + 'Sources/PeerInfoScreen.swift',
        ('import PeerInfoData\n', 'import PeerInfoData\nimport ShelfgramFlicks\n'),
        ('        self.headerNode.openUniqueGift = { [weak self] _, slug in\n', '''        self.headerNode.openFlicksNumber = { [weak self] index in
            guard let self, case let .user(user) = self.data?.peer else {
                return
            }
            let userId = user.id.id._internalGetInt64Value()
            if index == 0 {
                self.controller?.push(flicksProfileScreen(context: self.context, userId: userId, name: EnginePeer.user(user).compactDisplayTitle))
            } else if index < 3 {
                self.controller?.push(flicksPeopleScreen(context: self.context, userId: userId, followers: index == 1))
            } else if let count = (self.data?.cachedData as? CachedUserData)?.starGiftsCount, count > 0 {
                if self.headerNode.isAvatarExpanded {
                    self.headerNode.updateIsAvatarExpanded(false, transition: .immediate)
                }
                self.paneContainerNode.pendingSwitchToPaneKey = .gifts
                self.requestLayout(animated: false)
                if let (_, navigationHeight) = self.validLayout {
                    self.scrollNode.view.setContentOffset(CGPoint(x: 0.0, y: max(0.0, self.paneContainerNode.frame.minY - navigationHeight)), animated: true)
                }
            } else {
                self.controller?.present(UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: "No gifts yet", timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), in: .current)
            }
        }
        
        self.headerNode.openUniqueGift = { [weak self] _, slug in
'''))

    # Gifts opened from a Flick: no Premium, and back to the Flick with a celebration when one was sent
    gifts = UI + 'Components/Gifts/'
    sent = '''Queue.mainQueue().after(0.5) {
%(i)s    shown?.present(UndoOverlayController(
%(i)s        presentationData: presentationData,
%(i)s        content: .sticker(context: context, file: %(file)s, loop: true, title: "Gift has been sent", text: %(text)s, undoText: nil, customAction: nil),
%(i)s        position: .top,
%(i)s        action: { _ in return true }
%(i)s    ), in: .current)
%(i)s}
'''
    for name in ['GiftOptionsScreen', 'GiftSetupScreen', 'GiftViewScreen']:
        edit(gifts + name + '/BUILD', (ACCOUNT, ACCOUNT + dep))
    edit(gifts + 'GiftOptionsScreen/Sources/GiftOptionsScreen.swift',
        ('import AccountContext\n', 'import AccountContext\nimport ShelfgramFlicks\n'),
        ('state.disallowedGifts?.contains(.premium) == true\n            let isSelfGift', 'state.disallowedGifts?.contains(.premium) == true || FlicksGifts.isOpen(for: component.peerId)\n            let isSelfGift'))
    edit(gifts + 'GiftSetupScreen/Sources/GiftSetupScreen.swift',
        ('import AccountContext\n', 'import AccountContext\nimport ShelfgramFlicks\n'),
        ('                    if peerId.namespace == Namespaces.Peer.CloudChannel, case let .starGift(starGift, _) = component.subject {\n                        var controllers', '''                    if FlicksGifts.isOpen(for: peerId), case let .starGift(starGift, _) = component.subject {
                        let name = self.peerMap[peerId]?.compactDisplayTitle ?? "This person"
                        let shown = FlicksGifts.close(navigationController)
                        navigationController.view.addSubview(ConfettiView(frame: navigationController.view.bounds))
                        ''' + sent % {'i': ' ' * 24, 'file': 'starGift.file', 'text': '"\\(name) will see it in their chat and profile."'} + '''                    } else if peerId.namespace == Namespaces.Peer.CloudChannel, case let .starGift(starGift, _) = component.subject {
                        var controllers'''))
    edit(gifts + 'GiftViewScreen/Sources/GiftViewScreen.swift',
        ('import AccountContext\n', 'import AccountContext\nimport ShelfgramFlicks\n'),
        ('''                        } else {
                            let navigateToChat = {
                                var controllers = Array(navigationController.viewControllers.prefix(1))
''', '''                        } else if FlicksGifts.isOpen(for: recipientPeerId), let animationFile {
                            let shown = FlicksGifts.close(navigationController)
                            navigationController.view.addSubview(ConfettiView(frame: navigationController.view.bounds))
                            ''' + sent % {'i': ' ' * 28, 'file': 'animationFile', 'text': '"They will see it in their chat and profile."'} + '''                        } else {
                            let navigateToChat = {
                                var controllers = Array(navigationController.viewControllers.prefix(1))
'''))
    edit(profile + 'Sources/PeerInfoSettingsItems.swift',
        ('import PeerInfoData\n', 'import PeerInfoData\nimport ShelfgramFlicks\n'),
        (settings_row, settings_row + '''        items[.myProfile]!.append(PeerInfoScreenDisclosureItem(id: 11001, text: "My Shop", icon: FlicksRowIcon.shop.image(), action: {
            interaction.getController()?.push(flicksShopScreen(context: context, userId: context.account.peerId.id._internalGetInt64Value(), name: nil))
        }))
        items[.myProfile]!.append(PeerInfoScreenDisclosureItem(id: 11003, text: "Creator Tools", icon: FlicksRowIcon.stats.image(), action: {
            interaction.getController()?.push(flicksToolsScreen(context: context))
        }))
        items[.myProfile]!.append(PeerInfoScreenDisclosureItem(id: 11004, text: "Shelfgram Premium", icon: FlicksRowIcon.premium.image(), action: {
            interaction.getController()?.push(flicksPlanScreen(context: context, seller: false))
        }))
'''))

    # Saved Messages: a switch between messages and saved Flicks
    container = '    private var floatingTopicsPanelContainer: ChatControllerTitlePanelNodeContainer\n'
    panels = '        let hideTopPanels = self.controller?.hideTopPanels ?? false\n'
    footer = '        if let footerPanelsComponentView = self.footerPanelsView?.view, let footerPanelsSize {\n'
    edit(UI + 'Sources/ChatControllerNode.swift',
        ('import MessageFeeHeaderPanelComponent\n', 'import MessageFeeHeaderPanelComponent\nimport ShelfgramFlicks\n'),
        (container, container + '    private var savedFlicksSelected = false\n    private var savedFlicksView: FlicksSavedView?\n'),
        (panels, panels + '''        
        var showsSavedFlicks = false
        var isMainChat = false
        if case .standard(.default) = self.chatPresentationInterfaceState.mode {
            switch self.chatPresentationInterfaceState.subject {
            case .none, .message:
                isMainChat = true
            default:
                break
            }
        }
        if isMainChat, !hideTopPanels, self.chatPresentationInterfaceState.search == nil, case let .peer(peerId) = self.chatLocation, peerId == self.context.account.peerId {
            showsSavedFlicks = self.savedFlicksSelected
            headerPanels.append(HeaderPanelContainerComponent.Panel(
                key: "savedFlicks",
                orderIndex: 0,
                component: AnyComponent(FlicksSavedSwitchComponent(
                    text: self.chatPresentationInterfaceState.theme.chat.inputPanel.panelControlColor,
                    showsFlicks: self.savedFlicksSelected,
                    selected: { [weak self] value in
                        guard let self, self.savedFlicksSelected != value else {
                            return
                        }
                        self.savedFlicksSelected = value
                        self.view.endEditing(true)
                        self.requestLayout(.animated(duration: 0.3, curve: .easeInOut))
                    }
                ))
            ))
        }
'''),
        (footer, '''        if showsSavedFlicks {
            let savedFlicksView: FlicksSavedView
            if let current = self.savedFlicksView {
                savedFlicksView = current
            } else {
                savedFlicksView = FlicksSavedView(context: self.context, push: { [weak self] controller in
                    self?.controller?.push(controller)
                })
                self.savedFlicksView = savedFlicksView
                self.floatingTopicsPanelContainer.view.insertSubview(savedFlicksView, at: 0)
                savedFlicksView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
            }
            savedFlicksView.update(size: layout.size, insets: UIEdgeInsets(top: sidePanelTopInset, left: layout.safeInsets.left, bottom: layout.intrinsicInsets.bottom, right: layout.safeInsets.right))
            self.inputPanelContainerNode.isHidden = true
            self.navigateButtons.isHidden = true
        } else if let savedFlicksView = self.savedFlicksView {
            self.savedFlicksView = nil
            savedFlicksView.removeFromSuperview()
            self.inputPanelContainerNode.isHidden = false
            self.navigateButtons.isHidden = false
        }
        
''' + footer))

def no_calls_tab(edit):
    """The bar has no Calls; recent calls stay a row in the settings, without the switch that brought the tab back."""
    edit(UI + 'Sources/TelegramRootController.swift',
        ('        if showCallsTab {\n            controllers.append(callListController)\n        }\n', ''),
        ('        if showCallsTab {\n            controllers.append(self.callListController!)\n        }\n', ''))
    edit('submodules/CallListUI/Sources/CallListNodeEntries.swift', ("""        
        if showSettings {
            result.append(.displayTabInfo(state.presentationData.theme, state.presentationData.strings.CallSettings_TabIconDescription))
            result.append(.displayTab(state.presentationData.theme, state.presentationData.strings.CallSettings_TabIcon, showCallsTab))
        }
""", ''))
    row = """            alternate: synonyms(strings.SettingsSearch_Synonyms_Calls_CallTab),
            icon: icon,
            breadcrumbs: [strings.CallSettings_RecentCalls],
"""
    edit('submodules/SettingsUI/Sources/Search/SettingsSearchableItems.swift', (row, row + '            isVisible: false,\n'))

def lock(edit):
    dep = '        "//submodules/ShelfgramFolderLock",\n'
    use = 'import ShelfgramFolderLock\n'
    context = '        "//submodules/AccountContext:AccountContext",\n'
    menu_icon = '''                    for item in FolderLock.get(context.account).menu(folderId: id) {
                        items.append(.action(ContextMenuActionItem(text: item.title, icon: { theme in
                            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Lock"), color: theme.contextMenu.primaryColor)
                        }, action: { c, _ in
                            c?.dismiss(completion: {
                                item.action()
                            })
                        })))
                    }
'''
    remove = '                    items.append(.action(ContextMenuActionItem(text: self.presentationData.strings.ChatList_RemoveFolder, '
    # the menu of a closed folder tells what is in it, and could delete it
    closed_menu = '''        if let id, FolderLock.get(self.context.account).isClosed, FolderLock.get(self.context.account).isLocked(folderId: id) {
            gesture?.cancel()
            FolderLock.get(self.context.account).folderSelected(id)
            return
        }
'''

    # every list of chats comes from here
    edit('submodules/ChatListUI/BUILD', ('        "//submodules/Postbox:Postbox",\n        "//submodules/TelegramCore:TelegramCore",\n', '        "//submodules/Postbox:Postbox",\n        "//submodules/TelegramCore:TelegramCore",\n' + dep))
    signature = 'public func chatListViewForLocation(chatListLocation: ChatListControllerLocation, location: ChatListNodeLocation, account: Account, shouldLoadCanMessagePeer: Bool, unreadOnly: Bool = false, navigationCount: Int = 80) -> Signal<ChatListNodeViewUpdate, NoError> {\n'
    edit('submodules/ChatListUI/Sources/Node/ChatListNodeLocation.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        (signature, '''private func listWithoutLockedFolders(_ list: EngineChatList, lock: FolderLock) -> EngineChatList {
    if !lock.isClosed {
        return list
    }
    return EngineChatList(
        items: list.items.filter { !lock.isHidden($0.renderedPeer) },
        groupItems: list.groupItems.compactMap { group -> EngineChatList.GroupItem? in
            let items = group.items.filter { !lock.isHidden($0.peer) }
            if items.isEmpty && !group.items.isEmpty {
                return nil
            }
            var topMessage = group.topMessage
            if items.count != group.items.count {
                topMessage = nil
            }
            return EngineChatList.GroupItem(id: group.id, topMessage: topMessage, items: items, unreadCount: group.unreadCount)
        },
        additionalItems: list.additionalItems,
        hasEarlier: list.hasEarlier,
        hasLater: list.hasLater,
        isLoading: list.isLoading || !lock.isReady
    )
}

/// The chats of a list, without those of closed locked folders.
public func chatListViewForLocation(chatListLocation: ChatListControllerLocation, location: ChatListNodeLocation, account: Account, shouldLoadCanMessagePeer: Bool, unreadOnly: Bool = false, navigationCount: Int = 80) -> Signal<ChatListNodeViewUpdate, NoError> {
    guard case .chatList = chatListLocation else {
        return fullChatListViewForLocation(chatListLocation: chatListLocation, location: location, account: account, shouldLoadCanMessagePeer: shouldLoadCanMessagePeer, unreadOnly: unreadOnly, navigationCount: navigationCount)
    }
    let lock = FolderLock.get(account)
    return lock.changes
    |> map { _ -> Bool in
        return lock.hasLockedFolders
    }
    |> distinctUntilChanged
    |> mapToSignal { hasLockedFolders -> Signal<ChatListNodeViewUpdate, NoError> in
        var filteredLocation = location
        var filteredNavigationCount = navigationCount
        if hasLockedFolders {
            // hidden chats must not leave a page empty
            if case let .initial(count, filter) = location {
                filteredLocation = .initial(count: count + 100, filter: filter)
            }
            filteredNavigationCount += 100
        }
        let previousVersion = Atomic<Int?>(value: nil)
        return combineLatest(
            fullChatListViewForLocation(chatListLocation: chatListLocation, location: filteredLocation, account: account, shouldLoadCanMessagePeer: shouldLoadCanMessagePeer, unreadOnly: unreadOnly, navigationCount: filteredNavigationCount),
            lock.changes
        )
        |> map { update, version -> ChatListNodeViewUpdate in
            let list = listWithoutLockedFolders(update.list, lock: lock)
            if let previous = previousVersion.swap(version), previous != version {
                return ChatListNodeViewUpdate(list: list, type: .Generic, scrollPosition: nil)
            }
            return ChatListNodeViewUpdate(list: list, type: update.type, scrollPosition: update.scrollPosition)
        }
    }
}

''' + signature.replace('public func chat', 'private func fullChat').replace(' = false', '').replace(' = 80', '')))

    edit('submodules/ChatListUI/Sources/ChatListController.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''                strongSelf.lastCurrentItemFilter = filter
''', '''                strongSelf.lastCurrentItemFilter = filter
                if previousCurrentItemFilter != filter, case let .filter(folderId) = filter {
                    FolderLock.get(strongSelf.context.account).folderSelected(folderId)
                }
'''),
        ('''            if strongSelf.chatListDisplayNode.mainContainerNode.currentItemNode.chatListFilter?.id == updatedFilter?.id {
                strongSelf.scrollToTop?()
''', '''            if strongSelf.chatListDisplayNode.mainContainerNode.currentItemNode.chatListFilter?.id == updatedFilter?.id {
                FolderLock.get(strongSelf.context.account).folderSelected(updatedFilter?.id)
                strongSelf.scrollToTop?()
'''),
        ('''    func tabContextGesture(id: Int32?, sourceNode: ContextExtractedContentContainingNode?, sourceView: ContextExtractedContentContainingView?, gesture: ContextGesture?, keepInPlace: Bool, isDisabled: Bool) {
''', '''    func tabContextGesture(id: Int32?, sourceNode: ContextExtractedContentContainingNode?, sourceView: ContextExtractedContentContainingView?, gesture: ContextGesture?, keepInPlace: Bool, isDisabled: Bool) {
''' + closed_menu),
        ('''                strongSelf.push(chatListFilterPresetController(context: strongSelf.context, currentPreset: filter, updated: { _ in }))
''', '''                let context = strongSelf.context
                let _ = FolderLock.get(context.account).access(folderId: filter.id).startStandalone(next: { _ in
                    self?.push(chatListFilterPresetController(context: context, currentPreset: filter, updated: { _ in }))
                })
'''),
        (remove, menu_icon + remove))
    edit('submodules/ChatListUI/Sources/Node/ChatListNode.swift',
        ('let item = items[9 - index - 1]', 'let item = items[items.count - 1 - index]')) # fewer chats may be left
    edit('submodules/ChatListUI/Sources/ChatListFilterPresetListController.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''        pushControllerImpl?(chatListFilterPresetController(context: context, currentPreset: preset, updated: { _ in }))
''', '''        let _ = FolderLock.get(context.account).access(folderId: preset.id).startStandalone(next: { _ in
            pushControllerImpl?(chatListFilterPresetController(context: context, currentPreset: preset, updated: { _ in }))
        })
'''),
        ('''    }, removePreset: { id in
        let _ = (context.engine.peers.currentChatListFilters()
''', '''    }, removePreset: { id in
        let _ = (FolderLock.get(context.account).access(folderId: id)
        |> mapToSignal { _ -> Signal<[ChatListFilter], NoError> in
            return context.engine.peers.currentChatListFilters()
        }
'''))

    search = '''                                existingMessageIds.insert(message.id)

'''
    edit('submodules/ChatListUI/Sources/ChatListSearchListPaneNode.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''                    if excludedPeerIds.contains(peer.id) {
                        return false
                    }
''', '''                    if excludedPeerIds.contains(peer.id) || folderLock.isHidden(peer) {
                        return false
                    }
'''),
        ('''                let filteredPeer: (EnginePeer, EnginePeer) -> Bool = { peer, accountPeer in
''', '''                let folderLock = FolderLock.get(context.account)
                let filteredPeer: (EnginePeer, EnginePeer) -> Bool = { peer, accountPeer in
'''),
        ('''                if hasRecentPeers {
                    entries.append(.topPeers(''', '''                if hasRecentPeers && !FolderLock.get(context.account).isClosed {
                    entries.append(.topPeers('''),
        ('''                if let message = resolvedMessage {
''', '''                if let message = resolvedMessage, !folderLock.isHidden(EngineRenderedPeer(message: message)) {
'''),
        ('''                            existingPostIds.insert(message.id)

''', '''                            existingPostIds.insert(message.id)

                            if folderLock.isHidden(EngineRenderedPeer(message: message)) {
                                continue
                            }
'''),
        (search, search + '''                                if let chatPeer = message.peers[message.id.peerId], folderLock.isHidden(EnginePeer(chatPeer)) {
                                    continue
                                }
'''),
        ('''                    if !doesPeerMatchFilter(peer: EnginePeer(peer), filter: peersFilter) {
                        continue
                    }
                    peerIds.insert(peer.id)
''', '''                    if !doesPeerMatchFilter(peer: EnginePeer(peer), filter: peersFilter) || FolderLock.get(context.account).isHidden(EnginePeer(peer)) {
                        continue
                    }
                    peerIds.insert(peer.id)
'''))

    v2 = UI + 'Components/ChatList/ChatListV2Screen/'
    edit(v2 + 'BUILD', (context, context + dep))
    edit(v2 + 'Sources/ChatListV2ScreenFolders.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        # the tabs are drawn anew when a folder is locked or unlocked
        ('''        return (combineLatest(queue: .mainQueue(),
            filterItems,
''', '''        filterItems = combineLatest(filterItems, FolderLock.get(self.context.account).changes)
        |> map { items, _ -> (Int, [(ChatListFilter, Int, Bool)]) in
            return items
        }
        return (combineLatest(queue: .mainQueue(),
            filterItems,
'''),
        # a locked folder shows it, and asks before it opens
        ('title = HorizontalTabsComponent.Tab.Title(text: text.text, entities', 'title = HorizontalTabsComponent.Tab.Title(text: text.text + (FolderLock.get(self.context.account).isLocked(folderId: idValue) ? " \U0001F512" : ""), entities'),
        ('''                        } else {
                            self.selectTab(id: entry.id)
                        }
''', '''                        } else if let filterId = folderId.filterId, FolderLock.get(self.context.account).isClosed, FolderLock.get(self.context.account).isLocked(folderId: filterId) {
                            FolderLock.get(self.context.account).unlock({ [weak self] success in
                                if success {
                                    self?.selectTab(id: entry.id)
                                }
                            })
                        } else {
                            self.selectTab(id: entry.id)
                        }
'''),
        ('''    func folderBecameCurrent(_ id: ChatListV2FolderId) {
''', '''    func folderBecameCurrent(_ id: ChatListV2FolderId) {
        FolderLock.get(self.context.account).folderSelected(id.filterId)
'''),
        ('''            folderId = .all
        }
        self.shared.switchToFolder?(folderId, nil)
''', '''            folderId = .all
        }
        if folderId == self.shared.selectedFolder {
            FolderLock.get(self.context.account).folderSelected(folderId.filterId)
        }
        self.shared.switchToFolder?(folderId, nil)
'''))
    edit(v2 + 'Sources/ChatListV2ScreenEmptyActions.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''            self.push(chatListFilterPresetController(context: self.context, currentPreset: filter, updated: { _ in }))
''', '''            let context = self.context
            let _ = FolderLock.get(context.account).access(folderId: filter.id).startStandalone(next: { [weak self] _ in
                self?.push(chatListFilterPresetController(context: context, currentPreset: filter, updated: { _ in }))
            })
'''))
    edit(v2 + 'Sources/ChatListV2ScreenFolderMenus.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''    func tabContextGesture(id: Int32?, sourceView: ContextExtractedContentContainingView?, gesture: ContextGesture?, keepInPlace: Bool, isDisabled: Bool) {
''', '''    func tabContextGesture(id: Int32?, sourceView: ContextExtractedContentContainingView?, gesture: ContextGesture?, keepInPlace: Bool, isDisabled: Bool) {
''' + closed_menu),
        (remove, menu_icon + remove))

    share = UI + 'Components/ShareScreen/'
    edit(share + 'BUILD', ('        "//submodules/ContextUI",\n        "//submodules/TelegramUI/Components/AuthConfirmationScreen",\n', dep + '        "//submodules/ContextUI",\n        "//submodules/TelegramUI/Components/AuthConfirmationScreen",\n'))
    edit(share + 'Sources/ShareScreenState.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''        var seen = Set<EnginePeer.Id>()
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = peers.filter { peer in
''', '''        var seen = Set<EnginePeer.Id>()
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let folderLock = FolderLock.get(self.context.account)
        var result = peers.filter { peer in
            if folderLock.isHidden(peer) {
                return false
            }
'''))

    # and so does the profile of a person in a closed folder
    profile = '''    public func pushPeerInfoController(context: AccountContext, updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)?, peer: EnginePeer, mode: PeerInfoControllerMode, avatarInitiallyExpanded: Bool, fromChat: Bool, requestsContext: PeerInvitationImportersContext?, source: ViewController?, push: @escaping (ViewController) -> Void) {
'''
    edit(UI + 'Sources/SharedAccountContext.swift',
        ('import ShelfgramFlicks\n', 'import ShelfgramFlicks\nimport ShelfgramFolderLock\n'),
        (profile, profile + '''        let folderLock = FolderLock.get(context.account)
        if folderLock.isHidden(peer) {
            folderLock.unlock({ [weak self] success in
                if success {
                    self?.pushPeerInfoController(context: context, updatedPresentationData: updatedPresentationData, peer: peer, mode: mode, avatarInitiallyExpanded: avatarInitiallyExpanded, fromChat: fromChat, requestsContext: requestsContext, source: source, push: push)
                }
            })
            return
        }
'''))
    # opening a hidden chat, from wherever, asks first
    edit(UI + 'Sources/NavigateToChatController.swift',
        ('import AccountContext\n', 'import AccountContext\n' + use),
        ('''public func navigateToChatControllerImpl(_ params: NavigateToChatControllerParams) {
''', '''public func navigateToChatControllerImpl(_ params: NavigateToChatControllerParams) {
    let folderLock = FolderLock.get(params.context.account)
    if !folderLock.isReady {
        // right after the start: which chats are in a locked folder is known in a moment
        let _ = (folderLock.changes
        |> filter { _ in
            return folderLock.isReady
        }
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { _ in
            navigateToChatControllerImpl(params)
        })
        return
    }
    if !folderLock.isClosed {
        openChatWithoutLock(params)
        return
    }
    let open: (EnginePeer?) -> Void = { peer in
        if let peer, folderLock.isHidden(peer) {
            folderLock.unlock({ success in
                if success {
                    openChatWithoutLock(params)
                }
            })
        } else {
            openChatWithoutLock(params)
        }
    }
    switch params.chatLocation {
    case let .peer(peer):
        open(peer)
    case let .replyThread(message):
        let _ = (params.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: message.peerId))
        |> deliverOnMainQueue).startStandalone(next: { peer in
            open(peer)
        })
    }
}

private func openChatWithoutLock(_ params: NavigateToChatControllerParams) {
'''))
    preview = '''                            if inAppNotificationSettings.displayPreviews {
                                let presentationData = strongSelf.context.sharedContext.currentPresentationData.with { $0 }
'''
    edit(UI + 'Sources/ApplicationContext.swift',
        ('import NewsFeedSupport\n', 'import NewsFeedSupport\n' + use),
        (preview, '''                            if let chatPeer = firstMessage.peers[firstMessage.id.peerId], FolderLock.get(strongSelf.context.account).isHidden(EnginePeer(chatPeer)) {
                                return
                            }
                            
''' + preview))
    created = '        self.contactsController = contactsController\n        self.flicksController = flicksController\n'
    edit(UI + 'Sources/TelegramRootController.swift', (created, created + '''        FolderLock.get(self.context.account).closed = { [weak self] in
            guard let self else {
                return
            }
            let context = self.context
            let peerIds = self.viewControllers.compactMap { ($0 as? ChatControllerImpl)?.chatLocation.peerId }
            if peerIds.isEmpty {
                return
            }
            let _ = (context.engine.data.get(EngineDataMap(peerIds.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
            |> deliverOnMainQueue).startStandalone(next: { [weak self] peers in
                let folderLock = FolderLock.get(context.account)
                if peers.values.contains(where: { peer in peer.flatMap { folderLock.isHidden($0) } ?? false }) {
                    self?.popToRoot(animated: false)
                }
            })
        }
'''))

def accounts(edit):
    """Many accounts for everybody. Telegram's app stops at 3, or 4 with its Premium."""
    edit('submodules/AccountUtils/Sources/AccountUtils.swift',
        ('maximumNumberOfAccounts = 3\n', 'maximumNumberOfAccounts = 100\n'),
        ('maximumPremiumNumberOfAccounts = 4\n', 'maximumPremiumNumberOfAccounts = 100\n'))
    for name, space in (('submodules/SettingsUI/Sources/DeleteAccountOptionsController.swift', 12),
                        ('submodules/SettingsUI/Sources/LogoutOptionsController.swift', 12),
                        (UI + 'Components/PeerInfo/PeerInfoScreen/Sources/PeerInfoScreenSettingsActions.swift', 16)):
        test = 'context.account.testingEnvironment {\n'
        edit(name,
            ('var maximumAvailableAccounts: Int = 3\n', 'var maximumAvailableAccounts: Int = 100\n'),
            (test + ' ' * (space + 4) + 'maximumAvailableAccounts = 4\n', test + ' ' * (space + 4) + 'maximumAvailableAccounts = 100\n'),
            ('if peer.isPremium {\n' + ' ' * (space + 12) + 'maximumAvailableAccounts = 4\n', 'if peer.isPremium {\n' + ' ' * (space + 12) + 'maximumAvailableAccounts = 100\n'))
    edit(UI + 'Components/Settings/SettingsModel/Sources/SettingsRows.swift',
        ('    var limit = 3\n', '    var limit = 100\n'),
        ('!current.isTest {\n        limit = 4\n', '!current.isTest {\n        limit = 100\n'),
        ('if other.isPremium {\n            limit = 4\n', 'if other.isPremium {\n            limit = 100\n'))
    # no longer something Telegram Premium adds
    edit('submodules/PremiumUI/Sources/LimitsPageComponent.swift',
        ('= Limit.allCases.enumerated().map', '= Limit.allCases.filter({ $0 != .account }).enumerated().map'))


def translate(edit):
    """A button beside messages in another language: one tap translates, the next shows the original."""
    edit('submodules/TelegramUIPreferences/Sources/TranslationSettings.swift',
        ('TranslationSettings(showTranslate: false, translateChats: true', 'TranslationSettings(showTranslate: true, translateChats: true'))
    edit('submodules/SettingsUI/Sources/Language Selection/LocalizationListControllerNode.swift',
        ('            var showTranslate = false\n', '            var showTranslate = TranslationSettings.defaultSettings.showTranslate\n'))

    chat = UI + 'Components/Chat/'
    common = '        "//submodules/TelegramUI/Components/Chat/ChatMessageItemCommon",\n'
    dep = '        "//submodules/TranslateUI",\n'
    button = chat + 'ChatMessageShareButton/'
    edit(button + 'BUILD', (common, common + '        "//submodules/AppBundle",\n'))
    edit(button + 'Sources/ChatMessageShareButton.swift',
        ('import AccountContext\n', 'import AccountContext\nimport AppBundle\n'),
        ('disableComments: Bool = false, isSummarize: Bool = false) -> CGSize {', 'disableComments: Bool = false, isSummarize: Bool = false, isTranslate: Bool = false, isTranslated: Bool = false) -> CGSize {'),
        ("""            isExpand = true
        }
        
        if self.theme""", """            isExpand = true
        }
        if isTranslate {
            isReplies = false
            replyCount = 0
            isExpand = isTranslated
        }
        
        if self.theme"""),
        ("""            if isSummarize {
                if isExpand {
""", """            if isTranslate {
                // in the accent color while the translation is shown
                let color = isTranslated ? presentationData.theme.theme.list.itemAccentColor : bubbleVariableColor(variableColor: presentationData.theme.theme.chat.message.shareButtonForegroundColor, wallpaper: presentationData.theme.wallpaper)
                updatedIconImage = generateScaledImage(image: generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Translate"), color: color), size: CGSize(width: 20.0, height: 20.0), opaque: false)
            } else if isSummarize {
                if isExpand {
"""),
        ('            if isSummarize || message.adAttribute != nil {\n', """            if isTranslate {
                topLabel = isTranslated ? presentationData.strings.Conversation_Translation_ShowOriginal : presentationData.strings.Conversation_ContextMenuTranslate
            } else if isSummarize || message.adAttribute != nil {
"""))

    text = chat + 'ChatMessageTextBubbleContentNode/'
    edit(text + 'BUILD', (common, common + dep))
    edit(text + 'Sources/ChatMessageTextBubbleContentNode.swift',
        ('import ChatMessageItemCommon\n', 'import ChatMessageItemCommon\nimport TranslateUI\n'),
        ("""                        if translateToLanguage != nil || isSummarized {
                            isTranslating = true
                        }
""", """                        if translateToLanguage != nil || isSummarized {
                            isTranslating = true
                        } else if let translation = MessageTranslations.shared.state(context: item.context, message: item.message) {
                            switch translation {
                            case .loading:
                                isTranslating = true
                            case let .translated(text, entities):
                                rawText = text
                                messageEntities = entities
                            }
                        }
"""),
        ('                if item.associatedData.translateToLanguage != nil {\n                    enableQuote', '                if item.associatedData.translateToLanguage != nil || MessageTranslations.shared.state(context: item.context, message: item.message) != nil {\n                    enableQuote'))

    bubble = chat + 'ChatMessageBubbleItemNode/'
    edit(bubble + 'BUILD', (common, common + dep))
    hit = """if let shareButtonNode = %s.shareButtonNode, shareButtonNode.frame.contains(point) {"""
    edit(bubble + 'Sources/ChatMessageBubbleItemNode.swift',
        ('import ChatMessageItemCommon\n', 'import ChatMessageItemCommon\nimport TranslateUI\n'),
        ('    private var shareButtonNode: ChatMessageShareButton?\n', '    private var shareButtonNode: ChatMessageShareButton?\n    private var translateButtonNode: ChatMessageShareButton?\n'),
        ("""        var tmpWidth: CGFloat
        if allowFullWidth {
""", """        let needsTranslateButton = incoming && !isPreview && !isAd && !isFailed && !isEphemeralMessage && !isUnsupportedContent && !chatMessagesToTranslate(item).isEmpty
        let needsSideButton = needsShareButton || needsTranslateButton

        var tmpWidth: CGFloat
        if allowFullWidth {
"""),
        ('            if (needsShareButton && !isSidePanelOpen) || isAd {\n', '            if (needsSideButton && !isSidePanelOpen) || isAd {\n'),
        ('            if ((needsShareButton && !isSidePanelOpen) || isAd) && tmpWidth', '            if ((needsSideButton && !isSidePanelOpen) || isAd) && tmpWidth'),
        ('        if (needsShareButton && !isSidePanelOpen) {\n', '        if (needsSideButton && !isSidePanelOpen) {\n'),
        ('chatMessageBubblelessHasSideButtons(needsShareButton: needsShareButton,', 'chatMessageBubblelessHasSideButtons(needsShareButton: needsSideButton,'),
        ('                needsSummarizeButton: needsSummarizeButton,\n', '                needsTranslateButton: needsTranslateButton,\n                needsSummarizeButton: needsSummarizeButton,\n'),
        ('        needsSummarizeButton: Bool,\n', '        needsTranslateButton: Bool,\n        needsSummarizeButton: Bool,\n'),
        ("""        if needsSummarizeButton {
            if strongSelf.summarizeButtonNode == nil {
""", """        // Beside a low bubble there is room for one button: Translate takes the place of Share, which the message's menu
        // has too. The button that opens the comments stays.
        var needsShareButton = needsShareButton
        var needsTranslateButton = needsTranslateButton
        if needsShareButton && needsTranslateButton && backgroundFrame.height < (needsSummarizeButton ? 108.0 : 70.0) {
            if item.message.attributes.contains(where: { $0 is ReplyThreadMessageAttribute }) {
                needsTranslateButton = false
            } else {
                needsShareButton = false
            }
        }
        if needsTranslateButton {
            if strongSelf.translateButtonNode == nil {
                let translateButtonNode = ChatMessageShareButton()
                strongSelf.translateButtonNode = translateButtonNode
                strongSelf.insertSubnode(translateButtonNode, belowSubnode: strongSelf.messageAccessibilityArea)
                translateButtonNode.pressed = { [weak strongSelf] in
                    strongSelf?.toggleTranslation()
                }
            }
        } else if let translateButtonNode = strongSelf.translateButtonNode {
            strongSelf.translateButtonNode = nil
            translateButtonNode.removeFromSupernode()
        }
        
        if needsSummarizeButton {
            if strongSelf.summarizeButtonNode == nil {
"""),
        ("""        // Outside both branches on purpose: the animated one only touches the background when the
""", """        if let translateButtonNode = strongSelf.translateButtonNode {
            let isTranslated = chatMessagesToTranslate(item).contains(where: { MessageTranslations.shared.state(context: item.context, message: $0) != nil })
            let buttonSize = translateButtonNode.update(presentationData: item.presentationData, controllerInteraction: item.controllerInteraction, chatLocation: item.chatLocation, subject: item.associatedData.subject, message: EngineMessage(item.message), accountPeerId: item.context.account.peerId, disableComments: true, isTranslate: true, isTranslated: isTranslated)
            var buttonFrame = CGRect(origin: CGPoint(x: bubblelessSideButtonsX ?? backgroundFrame.maxX + 8.0, y: backgroundFrame.maxY - buttonSize.height - 1.0), size: buttonSize)
            if let shareButtonNode = strongSelf.shareButtonNode {
                // laid out above: this one stands over it
                buttonFrame.origin.x = shareButtonNode.layer.position.x - buttonSize.width * 0.5
                buttonFrame.origin.y = shareButtonNode.layer.position.y - shareButtonNode.layer.bounds.height * 0.5 - buttonSize.height - 8.0
            } else if let shareButtonOffset = shareButtonOffset {
                buttonFrame.origin.x = shareButtonOffset.x
                buttonFrame.origin.y += shareButtonOffset.y
            }
            let isHidden = isCurrentlyPlayingMedia || isSidePanelOpen
            animation.animator.updatePosition(layer: translateButtonNode.layer, position: buttonFrame.center, completion: nil)
            animation.animator.updateBounds(layer: translateButtonNode.layer, bounds: CGRect(origin: CGPoint(), size: buttonFrame.size), completion: nil)
            animation.animator.updateAlpha(layer: translateButtonNode.layer, alpha: isHidden ? 0.0 : 1.0, completion: nil)
            animation.animator.updateScale(layer: translateButtonNode.layer, scale: isHidden ? 0.001 : 1.0, completion: nil)
            if let (rect, size) = strongSelf.absoluteRect {
                translateButtonNode.updateAbsoluteRect(buttonFrame.offsetBy(dx: rect.minX, dy: rect.minY), within: size)
            }
        }

        // Outside both branches on purpose: the animated one only touches the background when the
"""),
        ('                ' + hit % 'strongSelf', """                if let translateButtonNode = strongSelf.translateButtonNode, translateButtonNode.frame.contains(point) {
                    return .fail
                }
                
                """ + hit % 'strongSelf'),
        ('        ' + hit % 'self', """        if let translateButtonNode = self.translateButtonNode, translateButtonNode.frame.contains(point) {
            return translateButtonNode.view.hitTest(self.view.convert(point, to: translateButtonNode.view), with: event)
        }
        
        """ + hit % 'self'),
        ("""        if let summarizeButtonNode = self.summarizeButtonNode {
            var summarizeButtonNodeFrame""", """        if let translateButtonNode = self.translateButtonNode {
            translateButtonNode.updateAbsoluteRect(translateButtonNode.frame.offsetBy(dx: rect.minX, dy: rect.minY), within: containerSize)
        }
        
        if let summarizeButtonNode = self.summarizeButtonNode {
            var summarizeButtonNodeFrame"""),
        ('    private func toggleSummarization() {\n', """    private func toggleTranslation() {
        guard let item = self.item else {
            return
        }
        let controllerInteraction = item.controllerInteraction
        MessageTranslations.shared.toggle(context: item.context, messages: chatMessagesToTranslate(item), update: { [weak controllerInteraction] id in
            controllerInteraction?.requestMessageUpdate(id, false, nil)
        }, failed: { [weak controllerInteraction] content in
            controllerInteraction?.displayUndo(content)
        })
    }
    
    private func toggleSummarization() {
"""),
        ('private func contentNodeMessagesAndClassesForItem(', """/// The messages in this bubble whose text or caption the button beside it translates.
private func chatMessagesToTranslate(_ item: ChatMessageItem) -> [EngineRawMessage] {
    if item.associatedData.translateToLanguage != nil || item.associatedData.hidesShareButton || item.controllerInteraction.summarizedMessageIds.contains(item.message.id) {
        return []
    }
    switch item.associatedData.subject {
    case .messageOptions, .customChatContents:
        return []
    default:
        break
    }
    var messages: [EngineRawMessage] = []
    for (message, _) in item.content {
        if message.richText == nil, MessageTranslations.shared.offers(context: item.context, message: message) {
            messages.append(message)
        }
    }
    return messages
}

private func contentNodeMessagesAndClassesForItem("""))
