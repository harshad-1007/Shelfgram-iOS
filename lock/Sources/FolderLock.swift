import Foundation
import UIKit
import LocalAuthentication
import SwiftSignalKit
import TelegramCore

/// Chat folders behind Face ID, Touch ID or the iPhone's passcode, one object per account.
///
/// While they are closed, their chats are in no list, search or banner, and opening one asks first. One unlock opens
/// all of them, until the iPhone is locked or a minute after the app is left. The lists ask from any thread.
public final class FolderLock {
    private struct Rule {
        let id: Int32
        let included: Set<EnginePeer.Id>
        let excluded: Set<EnginePeer.Id>
        let categories: ChatListFilterPeerCategories
    }

    private struct State {
        var locked: Set<Int32>
        var isOpen = false
        var rules: [Rule]? // nil until Telegram has read the folders
        var contacts: Set<EnginePeer.Id>?
    }

    private static let openAfterLeaving: Double = 60.0

    private static let all = Atomic<[Int64: FolderLock]>(value: [:])

    public static func get(_ account: Account) -> FolderLock {
        let id = account.peerId.id._internalGetInt64Value()
        let result = Atomic<FolderLock?>(value: nil)
        let _ = self.all.modify { current in
            if let value = current[id], value.account === account {
                let _ = result.swap(value)
                return current
            }
            var current = current
            let value = FolderLock(account: account, id: id)
            current[id] = value
            let _ = result.swap(value)
            return current
        }
        let value = result.with { $0 }!
        value.startIfNeeded()
        return value
    }

    private weak var account: Account?
    private let accountPeerId: EnginePeer.Id
    private let key: String
    private let state: Atomic<State>
    private let version = Atomic<Int>(value: 0)
    private let versionPromise = ValuePromise<Int>(0)
    private let isStarted = Atomic<Bool>(value: false)

    // main thread only
    private var rulesDisposable: Disposable?
    private var observers: [NSObjectProtocol] = []
    private var isAsking = false
    private var leftAt: Double?
    private var cover: UIView?

    /// Called on the main thread when the folders have closed: chats of theirs may be open.
    public var closed: (() -> Void)?

    private init(account: Account, id: Int64) {
        self.account = account
        self.accountPeerId = account.peerId
        self.key = "shelfgram_locked_folders_\(id)"
        let saved = UserDefaults.standard.array(forKey: self.key) as? [Int] ?? []
        self.state = Atomic(value: State(locked: Set(saved.map { Int32(clamping: $0) }), rules: nil, contacts: nil))
    }

    deinit {
        self.rulesDisposable?.dispose()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: what the lists ask

    /// Changes whenever a list may look different.
    public var changes: Signal<Int, NoError> {
        return self.versionPromise.get()
    }

    /// True while there is something to hide.
    public var isClosed: Bool {
        return self.state.with { !$0.locked.isEmpty && !$0.isOpen }
    }

    public var hasLockedFolders: Bool {
        return self.state.with { !$0.locked.isEmpty }
    }

    /// False while it isn't known yet which chats are hidden: all of them are, for a moment.
    public var isReady: Bool {
        return self.state.with { $0.locked.isEmpty || $0.isOpen || $0.rules != nil }
    }

    public func isLocked(folderId: Int32) -> Bool {
        return self.state.with { $0.locked.contains(folderId) }
    }

    public func isHidden(_ peer: EnginePeer) -> Bool {
        let accountPeerId = self.accountPeerId
        return self.state.with { FolderLock.isHidden(peer, state: $0, accountPeerId: accountPeerId) }
    }

    public func isHidden(_ peer: EngineRenderedPeer) -> Bool {
        guard self.isClosed else {
            return false
        }
        guard let value = peer.peer else {
            return peer.peerId != self.accountPeerId
        }
        return self.isHidden(value)
    }

    private static func isHidden(_ peer: EnginePeer, state: State, accountPeerId: EnginePeer.Id) -> Bool {
        if state.locked.isEmpty || state.isOpen || peer.id == accountPeerId {
            return false
        }
        guard let rules = state.rules else {
            return true
        }
        // a secret chat belongs to its person
        var id = peer.id
        if case let .secretChat(secretChat) = peer {
            id = secretChat.regularPeerId
        }
        for rule in rules where state.locked.contains(rule.id) {
            if rule.included.contains(id) || rule.included.contains(peer.id) {
                return true
            }
            if rule.excluded.contains(id) || rule.excluded.contains(peer.id) {
                continue
            }
            let isContact = state.contacts?.contains(id)
            switch peer {
            case let .user(user):
                if user.botInfo != nil || user.flags.contains(.isSupport) {
                    if rule.categories.contains(.bots) {
                        return true
                    }
                } else if isContact != false && rule.categories.contains(.contacts) {
                    return true
                } else if isContact != true && rule.categories.contains(.nonContacts) {
                    return true
                }
            case .secretChat:
                if isContact != false && rule.categories.contains(.contacts) {
                    return true
                } else if isContact != true && rule.categories.contains(.nonContacts) {
                    return true
                }
            case let .channel(channel):
                if case .broadcast = channel.info {
                    if rule.categories.contains(.channels) {
                        return true
                    }
                } else if rule.categories.contains(.groups) {
                    return true
                }
            default:
                if rule.categories.contains(.groups) {
                    return true
                }
            }
        }
        return false
    }

    // MARK: changes

    private func update(_ f: (inout State) -> Void) {
        let _ = self.state.modify { state in
            var state = state
            f(&state)
            return state
        }
        self.versionPromise.set(self.version.modify { $0 + 1 })
    }

    private func save() {
        UserDefaults.standard.set(self.state.with { $0.locked.map { Int($0) } }, forKey: self.key)
    }

    /// The folders are watched from the first lock on.
    private func startIfNeeded() {
        if self.state.with({ $0.locked.isEmpty }) || self.isStarted.swap(true) {
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    private func start() {
        guard let account = self.account else {
            return
        }
        let engine = TelegramEngine(account: account)
        self.rulesDisposable = combineLatest(queue: Queue.mainQueue(),
            engine.peers.updatedChatListFiltersInfo(),
            engine.data.subscribe(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
        ).start(next: { [weak self] folders, contacts in
            self?.foldersUpdated(folders.filters, synchronized: folders.synchronized, contacts: Set(contacts.peers.map { $0.id }))
        })

        let center = NotificationCenter.default
        self.observers.append(center.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.close()
        }))
        self.observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.leftAt = Date().timeIntervalSince1970
        }))
        self.observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: { [weak self] _ in
            guard let self, let leftAt = self.leftAt else {
                return
            }
            self.leftAt = nil
            let away = Date().timeIntervalSince1970 - leftAt
            if away > FolderLock.openAfterLeaving || away < 0.0 {
                self.close()
            }
        }))
        self.observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.showCover()
        }))
        self.observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            // an open chat that has just closed needs a moment to go away
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: {
                self?.hideCover()
            })
        }))
    }

    private func foldersUpdated(_ filters: [ChatListFilter], synchronized: Bool, contacts: Set<EnginePeer.Id>) {
        var rules: [Rule] = []
        var ids = Set<Int32>()
        for filter in filters {
            if case let .filter(id, _, _, data) = filter {
                ids.insert(id)
                // muted, read and archived chats of the folder are its chats too
                rules.append(Rule(id: id, included: Set(data.includePeers.peers).union(data.includePeers.pinnedPeers), excluded: Set(data.excludePeers), categories: data.categories))
            }
        }
        let before = self.state.with { $0.locked }
        if !synchronized && !before.isSubset(of: ids) {
            return // not all of them are here yet
        }
        self.update { state in
            state.rules = rules
            state.contacts = contacts
            state.locked = state.locked.intersection(ids) // a deleted folder has nothing to lock
        }
        if self.state.with({ $0.locked }) != before {
            self.save()
        }
    }

    // MARK: opening and closing

    private func close() {
        let wasOpen = self.state.with { !$0.locked.isEmpty && $0.isOpen }
        if !wasOpen {
            return
        }
        self.update { $0.isOpen = false }
        self.closed?()
    }

    /// Asks for Face ID, Touch ID or the passcode, unless the folders are open already.
    public func unlock(_ completion: @escaping (Bool) -> Void = { _ in }) {
        if !self.isClosed {
            completion(true)
            return
        }
        self.ask("Open your locked folders", completion: { [weak self] success in
            if success {
                self?.update { $0.isOpen = true }
            }
            completion(success)
        })
    }

    /// Sends one value as soon as this folder may be looked into or changed. Use it on the main thread.
    public func access(folderId: Int32) -> Signal<Bool, NoError> {
        if !self.isLocked(folderId: folderId) {
            return .single(true)
        }
        return Signal { subscriber in
            self.unlock { success in
                if success {
                    subscriber.putNext(true)
                }
                subscriber.putCompletion()
            }
            return EmptyDisposable
        }
    }

    private func ask(_ reason: String, completion: @escaping (Bool) -> Void) {
        if self.isAsking {
            completion(false)
            return
        }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            if let error, error.code == LAError.Code.passcodeNotSet.rawValue {
                self.alert("Set a screen lock first", "Locked folders open with the iPhone's Face ID, Touch ID or passcode. Turn one on in Settings.")
            }
            completion(false)
            return
        }
        self.isAsking = true
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason, reply: { [weak self] success, _ in
            DispatchQueue.main.async {
                self?.isAsking = false
                completion(success)
            }
        })
    }

    /// The person went to this folder: a closed one asks.
    public func folderSelected(_ folderId: Int32?) {
        guard let folderId, self.isClosed, self.isLocked(folderId: folderId) else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: { [weak self] in
            self?.unlock()
        })
    }

    /// The lock's lines in the menu of a folder.
    public func menu(folderId: Int32) -> [(title: String, action: () -> Void)] {
        if !self.isLocked(folderId: folderId) {
            return [("Lock Folder", { [weak self] in
                self?.lock(folderId)
            })]
        }
        return [
            ("Lock Now", { [weak self] in
                self?.close()
            }),
            ("Remove Lock", { [weak self] in
                self?.unlock { success in
                    if success, let self {
                        self.update { state in
                            state.locked.remove(folderId)
                            if state.locked.isEmpty {
                                state.isOpen = false
                            }
                        }
                        self.save()
                    }
                }
            })
        ]
    }

    private func lock(_ folderId: Int32) {
        // asked right away: whoever locks a folder can open it
        self.ask("Lock this folder", completion: { [weak self] success in
            guard let self, success else {
                return
            }
            self.update { state in
                state.locked.insert(folderId)
                state.isOpen = false
            }
            self.save()
            self.startIfNeeded()
            self.closed?()
            self.alert("Folder locked", "Its chats stay hidden until you unlock it. Tap the folder to open it.")
        })
    }

    // MARK: screens

    private var window: UIWindow? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }

    private func alert(_ title: String, _ text: String) {
        let alert = UIAlertController(title: title, message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
        self.window?.rootViewController?.present(alert, animated: true, completion: nil)
    }

    /// Open folders must not be readable among the recent apps.
    private func showCover() {
        guard self.cover == nil, !self.isAsking, self.state.with({ !$0.locked.isEmpty && $0.isOpen }), let window = self.window else {
            return
        }
        let cover = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterialDark))
        cover.frame = window.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(cover)
        self.cover = cover
    }

    private func hideCover() {
        self.cover?.removeFromSuperview()
        self.cover = nil
    }
}
