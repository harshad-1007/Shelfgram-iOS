import Foundation
import UIKit
import AVFoundation
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramAudio
import TelegramPresentationData
import AccountContext

private final class FlicksFeed {
    var flicks: [Flick] = []
    var position = 0
    var more = true
    var loading = false
    var loaded = false
    var error: String?
}

private final class FlicksRootView: UIView {
    var layout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        self.layout?()
    }
}

/// The Flicks tab, and, with a given list, the player other pages open.
public final class FlicksScreen: ViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, FlicksCellDelegate {
    private let context: AccountContext
    private let flicksController: FlicksController
    private let isTab: Bool
    private let feeds = [FlicksFeed(), FlicksFeed()]
    private var feedIndex = 0
    private var players: [String: FlicksPlayer] = [:]

    private let root = FlicksRootView()
    private let list: UICollectionView
    private let refresh = UIRefreshControl()
    private let loading = UIActivityIndicatorView(style: .large)
    private let message = UIView()
    private let messageText = flicksLabel(16.0)
    private let messageButton = FlicksButton.text("", size: 15.0, background: flicksOrange)
    private let messageServer = FlicksButton.text("Server address", size: 14.0, color: UIColor(white: 1.0, alpha: 0.7))
    private let tabButtons = [FlicksButton.text("For You", size: 17.0), FlicksButton.text("Following", size: 17.0)]
    private let camera = FlicksButton.icon(.camera, size: 26.0, label: "New Flick")
    private let bell = FlicksButton.icon(.bell, size: 26.0, label: "Activity")
    private let bellCount = flicksLabel(11.0, .bold)
    private let back = FlicksButton.icon(.back, size: 26.0, label: "Back")
    private let uploadBar = UIView()
    private let uploadText = flicksLabel(14.0)
    private let uploadAction = FlicksButton.text("", size: 14.0, color: shelfgramOrange(0xff7a45))
    private let uploadProgress = UIView()

    private var topInset: CGFloat = 20.0
    private var bottomInset: CGFloat = 0.0
    private var laidOutSize = CGSize()
    private var appeared = false
    private var focused = true
    private var active = true
    private var covered = false
    private var openingGifts = false
    private var userPaused = false
    private var seeking = false
    private var hasSound = false
    private var soundIndex = 0
    private var watching: String?
    private var watchedSince: Double?
    private var watched: Double = 0.0
    private var shownUpload: FlicksUpload?
    private let audioDisposable = MetaDisposable()
    private var observers: [NSObjectProtocol] = []
    private weak var orientationOwner: ViewController?

    public convenience init(context: AccountContext) {
        self.init(context: context, flicks: nil, position: 0)
    }

    init(context: AccountContext, flicks: [Flick]?, position: Int) {
        self.context = context
        self.flicksController = FlicksController.get(context)
        self.isTab = flicks == nil
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0.0
        layout.minimumInteritemSpacing = 0.0
        self.list = UICollectionView(frame: CGRect(), collectionViewLayout: layout)

        super.init(navigationBarPresentationData: nil)

        self.statusBar.statusBarStyle = .White
        self.title = "Flicks"
        self.tabBarItem.title = "Flicks"
        let icon = FlicksIcon.flicks.image(size: 28.0)
        self.tabBarItem.image = icon
        self.tabBarItem.selectedImage = icon

        if let flicks {
            self.feeds[0].flicks = flicks
            self.feeds[0].position = max(0, min(position, flicks.count - 1))
            self.feeds[0].more = false
            self.feeds[0].loaded = true
        }
        if self.isTab {
            // here and not when the page is shown: the number on the tab is there before
            self.observers.append(NotificationCenter.default.addObserver(forName: FlicksController.noticesChanged, object: self.flicksController, queue: .main, using: { [weak self] _ in
                self?.updateBell()
            }))
            self.flicksController.watchNotices()
            self.updateBell()
        }
        self.scrollToTop = { [weak self] in
            self?.goToTop()
        }
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.audioDisposable.dispose()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Asks the server for a list as it loads, so not before the tab is opened.
    override public var preloadsAsTabNeighbour: Bool {
        return false
    }

    private var feed: FlicksFeed {
        return self.feeds[self.feedIndex]
    }

    private var current: Flick? {
        let feed = self.feed
        return feed.position >= 0 && feed.position < feed.flicks.count ? feed.flicks[feed.position] : nil
    }

    // MARK: the page

    override public func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = .black
        self.root.backgroundColor = .black
        self.displayNode.view.addSubview(self.root)
        self.root.layout = { [weak self] in
            self?.layoutViews()
        }

        self.list.backgroundColor = .black
        self.list.isPagingEnabled = true
        self.list.showsVerticalScrollIndicator = false
        self.list.contentInsetAdjustmentBehavior = .never
        self.list.scrollsToTop = false
        self.list.dataSource = self
        self.list.delegate = self
        self.list.register(FlicksCell.self, forCellWithReuseIdentifier: "flick")
        self.root.addSubview(self.list)
        if self.isTab {
            self.refresh.tintColor = flicksOrange
            self.refresh.addTarget(self, action: #selector(self.refreshPulled), for: .valueChanged)
            self.list.refreshControl = self.refresh
        } else {
            self.list.bounces = false
        }

        self.loading.color = .white
        self.root.addSubview(self.loading)
        self.messageText.numberOfLines = 0
        self.messageText.textAlignment = .center
        self.message.addSubview(self.messageText)
        self.messageButton.layer.cornerRadius = 22.0
        self.message.addSubview(self.messageButton)
        self.messageServer.action = { [weak self] in
            self?.askServer()
        }
        self.message.addSubview(self.messageServer)
        self.root.addSubview(self.message)

        if self.isTab {
            for i in 0 ..< self.tabButtons.count {
                self.tabButtons[i].action = { [weak self] in
                    self?.selectFeed(i)
                }
                self.tabButtons[i].addShadow()
                self.root.addSubview(self.tabButtons[i])
            }
            self.camera.action = { [weak self] in
                self?.openComposer()
            }
            self.camera.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(self.cameraHeld(_:))))
            self.camera.addShadow()
            self.root.addSubview(self.camera)
            self.bell.action = { [weak self] in
                if let self {
                    self.push(FlicksNoticesScreen(context: self.context))
                }
            }
            self.bell.addShadow()
            self.root.addSubview(self.bell)
            self.bellCount.textAlignment = .center
            self.bellCount.backgroundColor = shelfgramOrange(0xd9380b)
            self.bellCount.layer.cornerRadius = 9.0
            self.bellCount.clipsToBounds = true
            self.bellCount.isUserInteractionEnabled = false
            self.root.addSubview(self.bellCount)
            self.updateBell()

            self.uploadBar.backgroundColor = UIColor(white: 0.11, alpha: 0.85)
            self.uploadBar.layer.cornerRadius = 16.0
            self.uploadBar.clipsToBounds = true
            self.uploadBar.isHidden = true
            self.uploadProgress.backgroundColor = flicksOrange
            self.uploadBar.addSubview(self.uploadText)
            self.uploadBar.addSubview(self.uploadAction)
            self.uploadBar.addSubview(self.uploadProgress)
            self.uploadBar.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(self.uploadHeld(_:))))
            self.root.addSubview(self.uploadBar)
        } else {
            self.back.action = { [weak self] in
                self?.dismiss(completion: nil)
            }
            self.back.addShadow()
            self.root.addSubview(self.back)
        }

        let center = NotificationCenter.default
        self.observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.active = false
            self?.updatePlayers()
        }))
        self.observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.active = true
            self?.updatePlayers()
            // back from the question about the network, or from Settings; the first request may fail only a moment later
            self?.retryIfFailed()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: {
                self?.retryIfFailed()
            })
        }))
        self.observers.append(center.addObserver(forName: FlicksController.flicksChanged, object: self.flicksController, queue: .main, using: { [weak self] notification in
            self?.changedElsewhere(notification.userInfo ?? [:])
        }))
        self.observers.append(center.addObserver(forName: FlicksController.uploadsChanged, object: self.flicksController, queue: .main, using: { [weak self] _ in
            self?.updateUpload()
        }))

        self.updateTabs()
        self.updateMessage()
        self.updateUpload()
        self.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        self.topInset = max(layout.statusBarHeight ?? 0.0, layout.safeInsets.top)
        self.bottomInset = layout.intrinsicInsets.bottom
        self.root.frame = CGRect(origin: CGPoint(), size: layout.size)
        self.layoutViews()
    }

    private func layoutViews() {
        let size = self.root.bounds.size
        guard size.width > 0.0, size.height > 0.0 else {
            return
        }
        self.loading.center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
        if self.laidOutSize != size {
            self.laidOutSize = size
            self.list.frame = CGRect(origin: CGPoint(), size: size)
            self.list.collectionViewLayout.invalidateLayout()
            self.list.layoutIfNeeded()
            self.list.contentOffset = CGPoint(x: 0.0, y: CGFloat(self.feed.position) * size.height)
            DispatchQueue.main.async { [weak self] in
                self?.updatePlayers()
            }
        }
        for cell in self.cells {
            if let flick = cell.flick {
                cell.bind(flick, context: self.context, bottomInset: self.bottomInset)
            }
        }

        let top = self.topInset + 2.0
        let widths = self.tabButtons.map { ceil($0.sizeThatFits(CGSize(width: 200.0, height: 48.0)).width) + 24.0 }
        var x = floor((size.width - widths[0] - widths[1]) / 2.0)
        for i in 0 ..< 2 {
            self.tabButtons[i].frame = CGRect(x: x, y: top, width: widths[i], height: 48.0)
            x += widths[i]
        }
        self.camera.frame = CGRect(x: size.width - 56.0, y: top, width: 52.0, height: 48.0)
        self.back.frame = CGRect(x: 4.0, y: top, width: 52.0, height: 48.0)
        self.bell.frame = CGRect(x: 4.0, y: top, width: 52.0, height: 48.0)
        self.bellCount.frame = CGRect(x: 32.0, y: top + 4.0, width: max(18.0, ceil(self.bellCount.sizeThatFits(CGSize(width: 60.0, height: 18.0)).width) + 9.0), height: 18.0)

        let messageWidth = min(420.0, size.width - 72.0)
        let textHeight = ceil(self.messageText.sizeThatFits(CGSize(width: messageWidth, height: 300.0)).height)
        let buttonWidth = ceil(self.messageButton.sizeThatFits(CGSize(width: 300.0, height: 44.0)).width) + 44.0
        let height = textHeight + 18.0 + 44.0 + 50.0
        self.message.frame = CGRect(x: (size.width - messageWidth) / 2.0, y: floor((size.height - height) / 2.0), width: messageWidth, height: height)
        self.messageText.frame = CGRect(x: 0.0, y: 0.0, width: messageWidth, height: textHeight)
        self.messageButton.frame = CGRect(x: floor((messageWidth - buttonWidth) / 2.0), y: textHeight + 18.0, width: buttonWidth, height: 44.0)
        self.messageServer.frame = CGRect(x: 0.0, y: textHeight + 68.0, width: messageWidth, height: 44.0)

        let barWidth = min(480.0, size.width - 24.0)
        self.uploadBar.frame = CGRect(x: (size.width - barWidth) / 2.0, y: self.topInset + 56.0, width: barWidth, height: 46.0)
        let actionWidth = self.uploadAction.isHidden ? 0.0 : ceil(self.uploadAction.sizeThatFits(CGSize(width: 200.0, height: 44.0)).width) + 28.0
        self.uploadAction.frame = CGRect(x: barWidth - actionWidth, y: 0.0, width: actionWidth, height: 44.0)
        self.uploadText.frame = CGRect(x: 14.0, y: 0.0, width: max(0.0, barWidth - 28.0 - actionWidth), height: 44.0)
        self.layoutUploadProgress()
    }

    private func updateBell() {
        let count = self.flicksController.unread
        let text = count > 99 ? "99+" : "\(count)"
        self.tabBarItem.badgeValue = count > 0 ? text : nil
        self.bellCount.text = text
        self.bellCount.isHidden = count == 0
        self.bell.accessibilityLabel = count > 0 ? "Activity, \(count) new" : "Activity"
        self.root.setNeedsLayout()
    }

    private func layoutUploadProgress() {
        var part: CGFloat = 1.0
        if let upload = self.flicksController.uploads.first {
            switch upload.state {
            case .preparing, .sending:
                part = max(0.02, CGFloat(upload.progress))
            default:
                break
            }
        }
        self.uploadProgress.frame = CGRect(x: 0.0, y: 44.0, width: self.uploadBar.bounds.width * part, height: 2.0)
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        FlicksGifts.closed(by: self)
        self.appeared = true
        self.shownOrSelected()
    }

    /// While the person swipes between tabs the neighbour is on the screen too, but not selected.
    private var isSelected: Bool {
        return !self.isTab || (self.parent as? TabBarController)?.currentController === self
    }

    private func shownOrSelected() {
        if self.isTab && self.appeared && self.isSelected {
            self.flicksController.watchNotices()
        }
        if self.isNodeLoaded && self.appeared && self.isSelected {
            self.setPortrait(true)
            if !self.feed.loaded {
                self.load(fromStart: true)
            } else {
                self.retryIfFailed()
            }
        }
        self.updatePlayers()
    }

    private func retryIfFailed() {
        guard self.isTab, self.isNodeLoaded, self.appeared, self.isSelected, self.active, self.feed.error != nil, self.feed.flicks.isEmpty else {
            return
        }
        self.load(fromStart: true)
    }

    /// The videos are upright; sideways there is no room for the buttons on a phone.
    private func setPortrait(_ on: Bool) {
        if on {
            self.orientationOwner = self.isTab ? (self.parent as? ViewController) : self
        }
        self.orientationOwner?.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: on ? .portrait : .allButUpsideDown)
    }

    /// Somebody was followed, or a Flick removed, on another page.
    private func changedElsewhere(_ info: [AnyHashable: Any]) {
        if (info["sender"] as? FlicksScreen) === self {
            return
        }
        if let userId = info["user"] as? Int64, let on = info["following"] as? Bool {
            self.setFollowing(userId, on)
            self.feeds[1].loaded = false
            if self.isTab && self.feedIndex == 1 && self.feed.flicks.isEmpty {
                self.shownOrSelected()
            }
        }
        let flickId = info["removedFlick"] as? String
        let userId = info["removedUser"] as? Int64
        if self.feeds.contains(where: { $0.flicks.contains(where: { $0.id == flickId || $0.user.id == userId }) }) {
            self.remove(flickId: flickId, userId: userId)
        }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        self.appeared = false
        self.setPortrait(false)
        self.userPaused = false
        self.releasePlayers()
    }

    override public func inFocusUpdated(isInFocus: Bool) {
        super.inFocusUpdated(isInFocus: isInFocus)
        self.focused = isInFocus
        if isInFocus {
            self.shownOrSelected()
        } else {
            self.updatePlayers()
        }
    }

    // MARK: the list

    private var cells: [FlicksCell] {
        return self.list.visibleCells.compactMap { $0 as? FlicksCell }
    }

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.feed.flicks.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "flick", for: indexPath)
        if let cell = cell as? FlicksCell {
            cell.delegate = self
            cell.bind(self.feed.flicks[indexPath.item], context: self.context, bottomInset: self.bottomInset)
        }
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        return CGSize(width: max(1.0, collectionView.bounds.width), height: max(1.0, collectionView.bounds.height))
    }

    public func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        DispatchQueue.main.async { [weak self] in
            self?.updatePlayers()
        }
    }

    public func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        (cell as? FlicksCell)?.setPlayer(nil)
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // the next one starts when it has more than half of the page
        let height = scrollView.bounds.height
        if height > 0.0 && self.laidOutSize.height == height && (scrollView.isDragging || scrollView.isDecelerating) {
            self.setPosition(Int((scrollView.contentOffset.y / height).rounded()))
        }
    }

    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        let height = scrollView.bounds.height
        if height > 0.0 {
            self.setPosition(Int((scrollView.contentOffset.y / height).rounded()))
        }
    }

    private func setPosition(_ position: Int) {
        let feed = self.feed
        guard position != feed.position, position >= 0, position < feed.flicks.count else {
            return
        }
        self.stopWatching()
        feed.position = position
        self.userPaused = false
        self.players[feed.flicks[position].id]?.rewind()
        self.updatePlayers()
        if feed.more && position >= feed.flicks.count - 4 {
            self.load(fromStart: false)
        }
    }

    private func goToTop() {
        guard self.isTab, self.isNodeLoaded else {
            return
        }
        if self.feed.position > 0 {
            if self.feed.position > 3 {
                self.list.contentOffset = CGPoint(x: 0.0, y: self.list.bounds.height * 3.0)
            }
            self.list.setContentOffset(CGPoint(), animated: true)
        } else {
            self.load(fromStart: true)
        }
    }

    private func selectFeed(_ index: Int) {
        if self.feedIndex == index {
            self.goToTop()
            return
        }
        self.stopWatching()
        self.feedIndex = index
        self.updateTabs()
        self.showFeed()
        if !self.feed.loaded || self.feed.error != nil {
            self.load(fromStart: true)
        }
    }

    private func updateTabs() {
        for i in 0 ..< self.tabButtons.count {
            self.tabButtons[i].alpha = i == self.feedIndex ? 1.0 : 0.55
        }
    }

    private func showFeed() {
        for cell in self.cells {
            cell.setPlayer(nil)
        }
        self.list.reloadData()
        self.list.layoutIfNeeded()
        self.list.contentOffset = CGPoint(x: 0.0, y: CGFloat(self.feed.position) * self.list.bounds.height)
        self.updateMessage()
        DispatchQueue.main.async { [weak self] in
            self?.updatePlayers()
        }
    }

    @objc private func refreshPulled() {
        self.load(fromStart: true)
    }

    private func load(fromStart: Bool) {
        let feed = self.feed
        guard self.isTab, !feed.loading else {
            self.refresh.endRefreshing()
            return
        }
        feed.loading = true
        feed.error = nil
        self.updateMessage()
        // on a refresh too: what was just seen comes back only when there is nothing newer
        self.flicksController.loadFeed(following: feed === self.feeds[1], exclude: feed.flicks.map { $0.id }, completion: { [weak self] flicks, more, error in
            guard let self else {
                return
            }
            feed.loading = false
            feed.loaded = true
            self.refresh.endRefreshing()
            guard let flicks else {
                feed.error = error
                if !feed.flicks.isEmpty && feed === self.feed {
                    self.toast(FlicksController.errorText(error))
                }
                self.updateMessage()
                return
            }
            feed.more = more
            if fromStart && !flicks.isEmpty {
                if feed === self.feed {
                    self.stopWatching()
                }
                // nothing more behind the new ones: what was there before follows them
                let ids = Set(flicks.map { $0.id })
                feed.flicks = more ? flicks : flicks + feed.flicks.filter { !ids.contains($0.id) }
                feed.position = 0
                if feed === self.feed {
                    self.showFeed()
                }
            } else {
                feed.flicks.append(contentsOf: flicks)
                if feed === self.feed {
                    if !flicks.isEmpty {
                        let first = feed.flicks.count - flicks.count
                        UIView.performWithoutAnimation {
                            self.list.insertItems(at: (first ..< feed.flicks.count).map { IndexPath(item: $0, section: 0) })
                        }
                    }
                    self.updateMessage()
                    DispatchQueue.main.async { [weak self] in
                        self?.updatePlayers()
                    }
                }
            }
        })
    }

    private func updateMessage() {
        let feed = self.feed
        let empty = feed.flicks.isEmpty
        if empty && feed.loading && !self.refresh.isRefreshing {
            self.loading.startAnimating()
        } else {
            self.loading.stopAnimating()
        }
        self.message.isHidden = !empty || feed.loading
        self.messageServer.isHidden = feed.error == nil
        if let error = feed.error {
            self.messageText.text = FlicksController.errorText(error)
            self.messageButton.setTitle("Try Again", for: .normal)
            self.messageButton.action = { [weak self] in
                self?.load(fromStart: true)
            }
        } else if self.feedIndex == 1 {
            self.messageText.text = "Flicks from people you follow show up here."
            self.messageButton.setTitle("For You", for: .normal)
            self.messageButton.action = { [weak self] in
                self?.selectFeed(0)
            }
        } else {
            self.messageText.text = "No Flicks yet.\nBe the first to post one."
            self.messageButton.setTitle("New Flick", for: .normal)
            self.messageButton.action = { [weak self] in
                self?.openComposer()
            }
        }
        self.root.setNeedsLayout()
    }

    private func askServer() {
        let alert = UIAlertController(title: "Server address", message: nil, preferredStyle: .alert)
        alert.addTextField(configurationHandler: { field in
            field.text = FlicksController.server
            field.keyboardType = .URL
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "Save", style: .default, handler: { [weak self, weak alert] _ in
            FlicksController.setServer(alert?.textFields?.first?.text ?? "")
            for feed in self?.feeds ?? [] {
                feed.flicks = []
                feed.position = 0
                feed.loaded = false
                feed.error = nil
            }
            self?.showFeed()
            self?.load(fromStart: true)
        }))
        self.show(alert)
    }

    // MARK: players

    private var canPlay: Bool {
        return self.appeared && self.focused && self.active && !self.covered && !self.userPaused && !self.seeking
    }

    private func updatePlayers() {
        guard self.isNodeLoaded, self.appeared, self.isSelected, !self.covered else {
            return
        }
        let feed = self.feed
        var wanted: [Flick] = []
        for shift in [0, 1, -1] {
            let index = feed.position + shift
            if index >= 0 && index < feed.flicks.count && !feed.flicks[index].isCard {
                wanted.append(feed.flicks[index])
            }
        }
        let current = self.current
        let cells = self.cells
        for cell in cells {
            guard let flick = cell.flick else {
                continue
            }
            if !wanted.contains(where: { $0.id == flick.id }) {
                cell.setPlayer(nil)
            } else if flick.id != current?.id {
                cell.setPlaying(false, byUser: false)
            }
        }
        for (id, player) in self.players where !wanted.contains(where: { $0.id == id }) {
            player.stop()
            self.players[id] = nil
        }
        for flick in wanted where self.players[flick.id] == nil {
            self.players[flick.id] = FlicksPlayer(url: FlicksController.url(flick.video))
        }
        let play = self.canPlay && current.map { !$0.isCard } ?? false
        self.updateSound(play || (self.hasSound && self.seeking))
        for cell in cells {
            guard let flick = cell.flick, let player = self.players[flick.id] else {
                continue
            }
            cell.setPlayer(player)
            let isCurrent = flick.id == current?.id
            cell.setPlaying(isCurrent && play && self.hasSound, byUser: isCurrent && self.userPaused)
        }
        self.updateWatching()
    }

    /// Other sound in the app stops for a Flick, and a Flick stops for a call.
    private func updateSound(_ on: Bool) {
        if on == self.hasSound {
            return
        }
        self.hasSound = on
        self.soundIndex += 1
        if on {
            let index = self.soundIndex
            self.audioDisposable.set(self.context.sharedContext.mediaManager.audioSession.push(audioSessionType: .play(mixWithOthers: false), activate: { _ in
            }, deactivate: { [weak self] _ in
                return Signal { subscriber in
                    DispatchQueue.main.async {
                        if let self, self.hasSound, self.soundIndex == index {
                            self.hasSound = false
                            self.userPaused = true
                            self.updatePlayers()
                        }
                        subscriber.putCompletion()
                    }
                    return EmptyDisposable
                }
            }))
        } else {
            self.audioDisposable.set(nil)
        }
    }

    private func releasePlayers() {
        self.stopWatching()
        if self.isNodeLoaded {
            for cell in self.cells {
                cell.setPlayer(nil)
            }
        }
        for (_, player) in self.players {
            player.stop()
        }
        self.players.removeAll()
        self.updateSound(false)
    }

    /// How long the current Flick really played: the server sorts the feed by it.
    private func updateWatching() {
        let now = CACurrentMediaTime()
        if let since = self.watchedSince {
            self.watched += now - since
        }
        self.watchedSince = nil
        if let current = self.current, self.canPlay {
            self.flicksController.countAd(current, tap: false)
        }
        if let current = self.current, self.canPlay, !current.isCard {
            if self.watching != current.id {
                self.watching = current.id
                self.watched = 0.0
            }
            self.watchedSince = now
        }
    }

    private func stopWatching() {
        guard let watching = self.watching else {
            return
        }
        if let since = self.watchedSince {
            self.watched += CACurrentMediaTime() - since
        }
        if self.watched > 0.3 {
            self.flicksController.watched(watching, milliseconds: Int(self.watched * 1000.0))
        }
        self.watching = nil
        self.watchedSince = nil
        self.watched = 0.0
    }

    // MARK: the buttons of a Flick

    private func toast(_ text: String) {
        if self.isNodeLoaded {
            flicksToast(text, in: self.root, bottom: self.bottomInset)
        }
    }

    private func show(_ controller: UIViewController) {
        self.view.window?.rootViewController?.present(controller, animated: true, completion: nil)
    }

    private func updateCells() {
        for cell in self.cells {
            cell.update()
        }
    }

    func flickLike(_ cell: FlicksCell, on: Bool) {
        guard let flick = cell.flick else {
            return
        }
        let before = flick.likes
        flick.liked = on
        flick.likes = max(0, before + (on ? 1 : -1))
        cell.update()
        self.flicksController.request(on ? "POST" : "DELETE", "/v1/reels/\(flick.id)/like", completion: { [weak self] json, error in
            guard let self, flick.liked == on else {
                return // tapped again meanwhile
            }
            if let json {
                if let likes = (json["likes"] as? NSNumber)?.intValue {
                    flick.likes = likes
                }
            } else {
                flick.liked = !on
                flick.likes = before
                self.toast(FlicksController.errorText(error ?? ""))
            }
            self.updateCells()
        })
    }

    func flickSave(_ cell: FlicksCell) {
        guard let flick = cell.flick else {
            return
        }
        let on = !flick.saved
        flick.saved = on
        cell.update()
        self.flicksController.request(on ? "POST" : "DELETE", "/v1/reels/\(flick.id)/save", completion: { [weak self] json, error in
            guard let self, flick.saved == on else {
                return
            }
            if json == nil {
                flick.saved = !on
                self.toast(FlicksController.errorText(error ?? ""))
                self.updateCells()
                return
            }
            self.flicksController.tell(["saved": on, "sender": self])
            if on {
                self.toast("Saved. Find it in Saved Messages.")
            }
        })
    }

    private func setFollowing(_ userId: Int64, _ on: Bool) {
        for feed in self.feeds {
            for flick in feed.flicks where flick.user.id == userId {
                flick.user.following = on
            }
        }
        self.updateCells()
    }

    func flickFollow(_ cell: FlicksCell) {
        guard let flick = cell.flick else {
            return
        }
        let user = flick.user
        let on = !user.following
        if on {
            self.flicksController.countAd(flick, tap: true)
        }
        self.setFollowing(user.id, on)
        self.flicksController.setFollowing(user.id, on, flick: flick.id, completion: { [weak self] error in
            guard let self else {
                return
            }
            if let error {
                self.setFollowing(user.id, !on)
                self.toast(FlicksController.errorText(error))
            } else if self.feedIndex != 1 {
                self.feeds[1].loaded = false // the other list is asked for anew
            }
        })
    }

    func flickAuthor(_ cell: FlicksCell) {
        if let flick = cell.flick {
            self.flicksController.countAd(flick, tap: true)
            self.openAuthor(flick.user.id, name: flick.user.name)
        }
    }

    private func openAuthor(_ id: Int64, name: String) {
        self.push(FlicksGridScreen(context: self.context, kind: .author(id: id, name: name)))
    }

    func flickCard(_ cell: FlicksCell, picture: UIView?) {
        guard let flick = cell.flick, flick.isCard else {
            return
        }
        self.flicksController.countAd(flick, tap: true)
        guard let product = flick.product else {
            self.context.sharedContext.applicationBindings.openUrl(flick.link)
            return
        }
        guard let root = self.view.window?.rootViewController else {
            return
        }
        let page = ShopProductController(context: self.context, product: product, source: picture.flatMap { $0.convert($0.bounds, to: nil) })
        page.message = { [weak self] in
            if let self {
                shopMessageSeller(product, context: self.context, from: self, toast: { [weak self] text in
                    self?.toast(text)
                })
            }
        }
        page.reviews = { [weak self] in
            if let self {
                self.push(ShopReviewsScreen(context: self.context, userId: product.user.id))
            }
        }
        page.removed = { [weak self] text in
            self?.remove(flickId: flick.id, userId: nil)
            self?.toast(text)
        }
        root.present(page, animated: false, completion: nil)
    }

    func flickRemoveAds() {
        self.push(ShelfPlanScreen(context: self.context, seller: false))
    }

    func flickComments(_ cell: FlicksCell) {
        guard let flick = cell.flick else {
            return
        }
        self.show(flicksCommentsController(context: self.context, flick: flick, changed: { [weak self] in
            self?.updateCells()
        }, openAuthor: { [weak self] author in
            self?.openAuthor(author.id, name: author.name)
        }))
    }

    func flickShare(_ cell: FlicksCell) {
        if let flick = cell.flick {
            flicksShare(context: self.context, flick: flick, done: { [weak self] text in
                self?.toast(text)
            })
        }
    }

    /// Telegram's own page of gifts for the person who made the Flick: they choose and pay there.
    func flickGift(_ cell: FlicksCell) {
        guard let user = cell.flick?.user else {
            return
        }
        let context = self.context
        guard !context.isFrozen, context.starsContext != nil else {
            self.toast("Gifts are not available for this account.")
            return
        }
        flicksFindPeer(user, context: context, found: { [weak self] peer in
            self?.openGifts(peer.id)
        }, toast: { [weak self] text in
            self?.toast(text)
        })
    }

    private func openGifts(_ peerId: EnginePeer.Id) {
        guard !self.openingGifts else {
            return
        }
        self.openingGifts = true
        let context = self.context
        // what this person accepts, asked for anew; without an answer the gifts open anyway
        let refused = context.engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId)
        |> take(1)
        |> timeout(4.0, queue: Queue.mainQueue(), alternate: .single(false))
        |> mapToSignal { _ -> Signal<TelegramDisallowedGifts?, NoError> in
            return context.engine.data.get(TelegramEngine.EngineData.Item.Peer.DisallowedGifts(id: peerId))
        }
        let options = context.engine.payments.premiumGiftCodeOptions(peerId: nil, onlyCached: true)
        |> filter { !$0.isEmpty }
        |> take(1)
        |> timeout(4.0, queue: Queue.mainQueue(), alternate: .single([]))
        let _ = (combineLatest(refused, options)
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] refused, options in
            guard let self else {
                return
            }
            self.openingGifts = false
            if refused == .All {
                self.toast("This person doesn't accept gifts.")
                return
            }
            FlicksGifts.open(for: peerId, from: self)
            let premiumOptions = options.filter { $0.users == 1 }.map { CachedPremiumGiftOption(months: $0.months, currency: $0.currency, amount: $0.amount, botUrl: "", storeProductId: $0.storeProductId) }
            self.push(context.sharedContext.makeGiftOptionsController(context: context, peerId: peerId, premiumOptions: premiumOptions, hasBirthday: false, completion: nil))
        })
    }

    func flickMore(_ cell: FlicksCell, source: UIView) {
        guard let flick = cell.flick else {
            return
        }
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Copy Link", style: .default, handler: { [weak self] _ in
            UIPasteboard.general.string = FlicksController.url(flick.link)?.absoluteString
            self?.toast("Link copied")
        }))
        if flick.user.me {
            sheet.addAction(UIAlertAction(title: "Statistics", style: .default, handler: { [weak self] _ in
                self?.openStats(flick)
            }))
            sheet.addAction(UIAlertAction(title: "Promote", style: .default, handler: { [weak self] _ in
                if let self {
                    ShelfPromoteController.show(context: self.context, product: false, target: flick.id, name: flick.caption, cover: flick.cover, from: self, toast: { [weak self] text in
                        self?.toast(text)
                    })
                }
            }))
            sheet.addAction(UIAlertAction(title: "Delete", style: .destructive, handler: { [weak self] _ in
                self?.show(flicksConfirm(title: "Delete Flick?", text: "It will be gone for everyone, with its likes and comments.", button: "Delete", action: {
                    self?.change("DELETE", "/v1/reels/\(flick.id)", removeFlick: flick.id, removeUser: nil, text: nil)
                }))
            }))
        } else {
            sheet.addAction(UIAlertAction(title: "Report", style: .default, handler: { [weak self] _ in
                self?.report(flick, source: source)
            }))
            sheet.addAction(UIAlertAction(title: "Block this person", style: .destructive, handler: { [weak self] _ in
                self?.show(flicksConfirm(title: "Block this person", text: "You won't see each other's Flicks and comments. This does not block them in chats.", button: "Block", action: {
                    self?.change("POST", "/v1/users/\(flick.user.id)/block", removeFlick: nil, removeUser: flick.user.id, text: nil)
                }))
            }))
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = source
        self.show(sheet)
    }

    private func openStats(_ flick: Flick) {
        self.flicksController.loadStats(flick: flick.id, completion: { [weak self] stats, error in
            guard let self else {
                return
            }
            if let stats {
                self.push(FlickStatsScreen(context: self.context, flick: flick, stats: stats))
            } else {
                self.toast(FlicksController.errorText(error))
            }
        })
    }

    private func report(_ flick: Flick, source: UIView) {
        let sheet = UIAlertController(title: "Report", message: nil, preferredStyle: .actionSheet)
        let reasons = [("Spam", "spam"), ("Violence", "violence"), ("Adult content", "adult"), ("Child abuse", "child"), ("Copyright", "copyright"), ("Something else", "other")]
        for (name, reason) in reasons {
            sheet.addAction(UIAlertAction(title: name, style: .default, handler: { [weak self] _ in
                self?.change("POST", "/v1/reels/\(flick.id)/report", body: ["reason": reason], removeFlick: flick.id, removeUser: nil, text: "Thank you. We will look at it.")
            }))
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = source
        self.show(sheet)
    }

    private func change(_ method: String, _ path: String, body: [String: Any]? = nil, removeFlick: String?, removeUser: Int64?, text: String?) {
        self.flicksController.request(method, path, body, completion: { [weak self] json, error in
            guard let self else {
                return
            }
            if json == nil {
                self.toast(FlicksController.errorText(error ?? ""))
                return
            }
            if let text {
                self.toast(text)
            }
            var info: [AnyHashable: Any] = ["sender": self]
            info["removedFlick"] = removeFlick
            info["removedUser"] = removeUser
            self.flicksController.tell(info)
            self.flicksController.refreshMe()
            self.remove(flickId: removeFlick, userId: removeUser)
        })
    }

    private func remove(flickId: String?, userId: Int64?) {
        self.stopWatching()
        for feed in self.feeds {
            for i in (0 ..< feed.flicks.count).reversed() {
                let flick = feed.flicks[i]
                if flick.id == flickId || flick.user.id == userId {
                    feed.flicks.remove(at: i)
                    if i < feed.position {
                        feed.position -= 1
                    }
                }
            }
            feed.position = max(0, min(feed.position, feed.flicks.count - 1))
        }
        if !self.isTab && self.feed.flicks.isEmpty {
            self.dismiss(completion: nil)
            return
        }
        self.showFeed()
        if self.feed.flicks.isEmpty {
            self.load(fromStart: true)
        }
    }

    func flickUserPaused(_ paused: Bool) {
        self.userPaused = paused
        self.updatePlayers()
    }

    func flickSeeking(_ seeking: Bool) {
        self.seeking = seeking
        self.list.isScrollEnabled = !seeking
        self.updatePlayers()
    }

    // MARK: a new Flick

    /// Holding the button records a new video, a tap opens the gallery.
    @objc private func cameraHeld(_ recognizer: UILongPressGestureRecognizer) {
        if case .began = recognizer.state {
            self.openComposer(camera: true)
        }
    }

    private func openComposer(camera: Bool = false) {
        flicksCompose(context: self.context, from: self, camera: camera, covered: { [weak self] covered, _ in
            guard let self else {
                return
            }
            if covered {
                self.releasePlayers()
                self.covered = true
            } else {
                self.covered = false
                self.updatePlayers()
            }
        })
    }

    @objc private func uploadHeld(_ recognizer: UILongPressGestureRecognizer) {
        guard case .began = recognizer.state, let upload = self.flicksController.uploads.first, case .failed = upload.state else {
            return
        }
        self.show(flicksConfirm(title: "Discard this Flick?", text: "It has not been posted.", button: "Delete", action: { [weak self] in
            self?.flicksController.dismiss(upload)
        }))
    }

    private func updateUpload() {
        guard self.isTab, self.isNodeLoaded else {
            return
        }
        guard let upload = self.flicksController.uploads.first else {
            self.uploadBar.isHidden = true
            self.shownUpload = nil
            return
        }
        self.uploadBar.isHidden = false
        self.uploadAction.isHidden = true
        switch upload.state {
        case .preparing:
            self.uploadText.text = "Preparing your Flick…"
        case .sending:
            self.uploadText.text = "Uploading \(Int((upload.progress * 100.0).rounded()))%"
        case .processing:
            self.uploadText.text = "Almost ready…"
        case .done:
            self.uploadText.text = "Your Flick is posted"
            self.uploadAction.isHidden = false
            self.uploadAction.setTitle("Watch", for: .normal)
            self.uploadAction.action = { [weak self] in
                guard let self, let flick = upload.flick else {
                    return
                }
                self.flicksController.dismiss(upload)
                self.push(FlicksScreen(context: self.context, flicks: [flick], position: 0))
            }
            if self.shownUpload !== upload {
                self.shownUpload = upload
                let flicksController = self.flicksController
                DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: {
                    if flicksController.uploads.contains(where: { $0 === upload }) {
                        flicksController.dismiss(upload)
                    }
                })
            }
        case .failed:
            self.uploadText.text = FlicksController.errorText(upload.error)
            self.uploadAction.isHidden = false
            self.uploadAction.setTitle("Options", for: .normal)
            self.uploadAction.action = { [weak self] in
                let alert = UIAlertController(title: "Not posted", message: FlicksController.errorText(upload.error), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Try Again", style: .default, handler: { _ in
                    self?.flicksController.retry(upload)
                }))
                alert.addAction(UIAlertAction(title: "Delete", style: .destructive, handler: { _ in
                    self?.flicksController.dismiss(upload)
                }))
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
                self?.show(alert)
            }
        }
        self.root.setNeedsLayout()
    }
}
