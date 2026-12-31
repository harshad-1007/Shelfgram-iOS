import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext

/// A page of its own with a plain title bar.
class FlicksPageScreen: ViewController {
    let context: AccountContext
    let colors: FlicksColors
    let page = UIView()
    private let pageTitle: UILabel
    private let backButton: FlicksButton
    var rightButton: FlicksButton? {
        didSet {
            oldValue?.removeFromSuperview()
            if let rightButton = self.rightButton, self.isNodeLoaded {
                self.displayNode.view.addSubview(rightButton)
            }
        }
    }
    private(set) var pageInsets = UIEdgeInsets()

    init(context: AccountContext, title: String) {
        self.context = context
        self.colors = FlicksColors(context)
        self.pageTitle = flicksLabel(17.0, .semibold, color: self.colors.text)
        self.backButton = FlicksButton.icon(.back, size: 26.0, label: "Back", color: self.colors.text)
        super.init(navigationBarPresentationData: nil)
        self.statusBar.statusBarStyle = context.sharedContext.currentPresentationData.with({ $0 }).theme.rootController.statusBarStyle.style
        self.title = title
        self.pageTitle.text = title
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setPageTitle(_ text: String) {
        self.title = text
        self.pageTitle.text = text
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = self.colors.background
        self.displayNode.view.addSubview(self.page)
        self.pageTitle.textAlignment = .center
        self.displayNode.view.addSubview(self.pageTitle)
        self.backButton.action = { [weak self] in
            self?.dismiss(completion: nil)
        }
        self.displayNode.view.addSubview(self.backButton)
        self.setupPage()
        self.displayNodeDidLoad()
    }

    /// Adds the content to `page`.
    func setupPage() {
    }

    /// Lays the content out in `page`.
    func layoutPage() {
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = max(layout.statusBarHeight ?? 0.0, layout.safeInsets.top)
        self.backButton.frame = CGRect(x: 4.0 + layout.safeInsets.left, y: top, width: 48.0, height: 48.0)
        self.pageTitle.frame = CGRect(x: 60.0 + layout.safeInsets.left, y: top, width: max(0.0, layout.size.width - 120.0 - layout.safeInsets.left - layout.safeInsets.right), height: 48.0)
        self.rightButton?.frame = CGRect(x: layout.size.width - 52.0 - layout.safeInsets.right, y: top, width: 48.0, height: 48.0)
        self.page.frame = CGRect(x: layout.safeInsets.left, y: top + 48.0, width: layout.size.width - layout.safeInsets.left - layout.safeInsets.right, height: max(0.0, layout.size.height - top - 48.0))
        self.pageInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: layout.intrinsicInsets.bottom, right: 0.0)
        self.layoutPage()
    }

    func toast(_ text: String) {
        if self.isNodeLoaded {
            flicksToast(text, in: self.displayNode.view, bottom: self.pageInsets.bottom)
        }
    }
}

/// The page the Flicks row in a Telegram profile opens.
public func flicksProfileScreen(context: AccountContext, userId: Int64, name: String?) -> ViewController {
    return FlicksGridScreen(context: context, kind: .author(id: userId, name: name))
}

/// The saved Flicks on a page of their own.
public func flicksSavedScreen(context: AccountContext) -> ViewController {
    return FlicksGridScreen(context: context, kind: .saved)
}

/// The people who follow somebody, or whom they follow.
public func flicksPeopleScreen(context: AccountContext, userId: Int64, followers: Bool) -> ViewController {
    return FlicksPeopleScreen(context: context, userId: userId, followers: followers)
}

/// What people say about a seller.
public func flicksReviewsScreen(context: AccountContext, userId: Int64) -> ViewController {
    return ShopReviewsScreen(context: context, userId: userId)
}

/// A creator's own numbers.
public func flicksStatsScreen(context: AccountContext) -> ViewController {
    return FlicksStatsScreen(context: context)
}

/// Shelfgram Premium, or the plan for sellers.
public func flicksPlanScreen(context: AccountContext, seller: Bool) -> ViewController {
    return ShelfPlanScreen(context: context, seller: seller)
}

/// What a person offers.
public func flicksShopScreen(context: AccountContext, userId: Int64, name: String?) -> ViewController {
    return ShopScreen(context: context, userId: userId, name: name)
}

/// Somebody's Flicks with their numbers, or the saved Flicks.
final class FlicksGridScreen: FlicksPageScreen {
    enum Kind {
        case author(id: Int64, name: String?)
        case saved
    }

    private let kind: Kind
    private let flicksController: FlicksController
    private let grid: FlicksGridView
    private let header = UIView()
    private let avatar: FlicksAvatarView
    private let name: UILabel
    private let username: UILabel
    private var numbers: [FlicksButton] = []
    private let button: FlicksButton
    private let shopButton: FlicksButton
    private let segments = UISegmentedControl(items: ["Flicks", "Saved"])
    private var author: FlickAuthor?

    init(context: AccountContext, kind: Kind) {
        self.kind = kind
        self.flicksController = FlicksController.get(context)
        let colors = FlicksColors(context)
        self.avatar = FlicksAvatarView(context: context, side: 88.0)
        self.name = flicksLabel(20.0, .semibold, color: colors.text)
        self.username = flicksLabel(14.0, color: colors.gray)
        self.button = FlicksButton.text("", size: 15.0, background: flicksOrange)
        self.shopButton = FlicksButton.text("Shop", size: 15.0, color: colors.text, background: colors.field)
        let title: String
        switch kind {
        case let .author(id, name):
            self.grid = FlicksGridView(context: context, source: .author(id))
            title = name ?? "Flicks"
        case .saved:
            self.grid = FlicksGridView(context: context, source: .saved)
            title = "Saved Flicks"
        }
        super.init(context: context, title: title)
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var userId: Int64? {
        if case let .author(id, _) = self.kind {
            return id
        }
        return nil
    }

    private var isMe: Bool {
        return self.userId == self.flicksController.userId
    }

    override func setupPage() {
        self.grid.open = { [weak self] flicks, index in
            guard let self else {
                return
            }
            self.push(FlicksScreen(context: self.context, flicks: flicks, position: index))
        }
        self.page.addSubview(self.grid)
        guard let userId = self.userId else {
            return
        }
        self.name.textAlignment = .center
        self.username.textAlignment = .center
        self.header.addSubview(self.avatar)
        self.header.addSubview(self.name)
        self.header.addSubview(self.username)
        for i in 0 ..< 3 {
            let number = FlicksButton.text("", size: 14.0, color: self.colors.text)
            number.titleLabel?.numberOfLines = 2
            number.titleLabel?.textAlignment = .center
            number.isUserInteractionEnabled = i < 2
            number.action = { [weak self] in
                guard let self, self.author != nil else {
                    return
                }
                self.push(FlicksPeopleScreen(context: self.context, userId: userId, followers: i == 0))
            }
            self.numbers.append(number)
            self.header.addSubview(number)
        }
        self.button.layer.cornerRadius = 22.0
        self.button.isHidden = true
        self.button.action = { [weak self] in
            self?.buttonPressed()
        }
        self.header.addSubview(self.button)
        self.shopButton.layer.cornerRadius = 22.0
        self.shopButton.isHidden = true
        self.shopButton.action = { [weak self] in
            guard let self else {
                return
            }
            self.push(ShopScreen(context: self.context, userId: userId, name: self.author?.name))
        }
        self.header.addSubview(self.shopButton)
        if self.isMe {
            let stats = FlicksButton.icon(.stats, size: 24.0, label: "Creator stats", color: self.colors.text)
            stats.action = { [weak self] in
                if let self {
                    self.push(FlicksStatsScreen(context: self.context))
                }
            }
            self.rightButton = stats
        }
        self.segments.selectedSegmentIndex = 0
        self.segments.isHidden = !self.isMe
        self.segments.overrideUserInterfaceStyle = self.colors.style
        self.segments.addTarget(self, action: #selector(self.segmentChanged), for: .valueChanged)
        self.header.addSubview(self.segments)
        self.grid.header = self.header
        self.updateHeader()
    }

    override func layoutPage() {
        let width = self.page.bounds.width
        if self.userId != nil {
            self.avatar.frame = CGRect(x: floor((width - 88.0) / 2.0), y: 8.0, width: 88.0, height: 88.0)
            self.name.frame = CGRect(x: 16.0, y: 106.0, width: width - 32.0, height: 26.0)
            self.username.frame = CGRect(x: 16.0, y: 133.0, width: width - 32.0, height: 18.0)
            let part = floor((width - 48.0) / 3.0)
            for i in 0 ..< self.numbers.count {
                self.numbers[i].frame = CGRect(x: 24.0 + part * CGFloat(i), y: 162.0, width: part, height: 42.0)
            }
            let half = floor((width - 48.0 - 10.0) / 2.0)
            self.button.frame = CGRect(x: 24.0, y: 218.0, width: self.shopButton.isHidden ? width - 48.0 : half, height: 44.0)
            self.shopButton.frame = CGRect(x: 24.0 + half + 10.0, y: 218.0, width: half, height: 44.0)
            self.segments.frame = CGRect(x: 24.0, y: 276.0, width: width - 48.0, height: 34.0)
            self.grid.headerHeight = self.isMe ? 322.0 : 276.0
        }
        self.grid.insets = self.pageInsets
        self.grid.frame = self.page.bounds
        self.grid.setNeedsLayout()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // on the way back from a Flick too: it may be deleted, or have new likes
        self.grid.load(fromStart: true)
        if let userId = self.userId {
            self.flicksController.loadUser(userId, completion: { [weak self] author, error in
                guard let self else {
                    return
                }
                if let author {
                    self.author = author
                    self.updateHeader()
                } else if self.author == nil {
                    self.toast(FlicksController.errorText(error))
                }
            })
        }
    }

    private func updateHeader() {
        guard let author = self.author else {
            if case let .author(_, name) = self.kind {
                self.name.text = name
            }
            return
        }
        self.setPageTitle(author.name)
        self.avatar.set(author)
        flicksSetName(self.name, author)
        self.username.text = author.username.isEmpty ? "" : "@" + author.username
        let texts = [flicksNumber(author.followers) + "\nFollowers", flicksNumber(author.followings) + "\nFollowing", flicksNumber(author.likes) + "\nLikes"]
        for i in 0 ..< min(texts.count, self.numbers.count) {
            self.numbers[i].setTitle(texts[i], for: .normal)
        }
        let quiet = author.following && !author.blocked && !author.me
        let title: String
        if author.me {
            title = "New Flick"
        } else if author.blocked {
            title = "Unblock"
        } else {
            title = author.following ? "Following" : "Follow"
        }
        self.button.isHidden = false
        self.shopButton.isHidden = !author.me && author.products == 0
        if self.page.bounds.width > 0.0 {
            self.layoutPage()
        }
        self.button.setTitle(title, for: .normal)
        self.button.setTitleColor(quiet ? self.colors.text : .white, for: .normal)
        self.button.backgroundColor = quiet ? self.colors.field : flicksOrange
    }

    @objc private func segmentChanged() {
        if self.segments.selectedSegmentIndex == 1 {
            self.grid.show(.saved)
        } else if let userId = self.userId {
            self.grid.show(.author(userId))
        }
    }

    private func buttonPressed() {
        guard let author = self.author else {
            return
        }
        if author.me {
            flicksCompose(context: self.context, from: self, source: self.button, covered: { [weak self] covered, posted in
                if !covered && posted {
                    self?.toast("Preparing your Flick…")
                }
            })
            return
        }
        if author.blocked {
            self.flicksController.request("DELETE", "/v1/users/\(author.id)/block", completion: { [weak self] json, error in
                if json != nil {
                    author.blocked = false
                    self?.updateHeader()
                    self?.grid.load(fromStart: true)
                } else {
                    self?.toast(FlicksController.errorText(error ?? ""))
                }
            })
            return
        }
        let on = !author.following
        self.setFollowing(author, on)
        self.flicksController.setFollowing(author.id, on, completion: { [weak self] error in
            if let error {
                self?.setFollowing(author, !on)
                self?.toast(FlicksController.errorText(error))
            }
        })
    }

    private func setFollowing(_ author: FlickAuthor, _ on: Bool) {
        author.following = on
        author.followers = max(0, author.followers + (on ? 1 : -1))
        self.updateHeader()
    }
}

/// Who follows somebody, or whom they follow.
final class FlicksPeopleScreen: FlicksPageScreen, UITableViewDataSource, UITableViewDelegate {
    private let userId: Int64
    private let followers: Bool
    private let flicksController: FlicksController
    private let table = UITableView(frame: CGRect(), style: .plain)
    private let empty: UILabel
    private var people: [FlickAuthor] = []
    private var more = false
    private var loading = false

    init(context: AccountContext, userId: Int64, followers: Bool) {
        self.userId = userId
        self.followers = followers
        self.flicksController = FlicksController.get(context)
        self.empty = flicksLabel(15.0, color: FlicksColors(context).gray)
        super.init(context: context, title: followers ? "Followers" : "Following")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setupPage() {
        self.table.backgroundColor = .clear
        self.table.separatorStyle = .none
        self.table.rowHeight = 60.0
        self.table.contentInsetAdjustmentBehavior = .never
        self.table.dataSource = self
        self.table.delegate = self
        self.table.register(FlicksPersonCell.self, forCellReuseIdentifier: "person")
        self.page.addSubview(self.table)
        self.empty.textAlignment = .center
        self.empty.numberOfLines = 0
        self.empty.text = "Loading…"
        self.empty.isUserInteractionEnabled = true
        self.empty.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.retryPressed)))
        self.page.addSubview(self.empty)
        self.load()
    }

    override func layoutPage() {
        self.table.frame = self.page.bounds
        self.table.contentInset = self.pageInsets
        self.empty.frame = CGRect(x: 24.0, y: 40.0, width: max(0.0, self.page.bounds.width - 48.0), height: 60.0)
    }

    @objc private func retryPressed() {
        if self.people.isEmpty && !self.loading {
            self.empty.text = "Loading…"
            self.load()
        }
    }

    private func load() {
        if self.loading {
            return
        }
        self.loading = true
        self.flicksController.loadPeople(self.userId, followers: self.followers, after: self.people.last?.id, completion: { [weak self] people, more, error in
            guard let self else {
                return
            }
            self.loading = false
            if let people {
                // not after a failure: the rows would ask again at once, without end
                self.more = more
                self.people.append(contentsOf: people)
                self.table.reloadData()
            }
            // it lies over the first rows and would take their taps
            self.empty.isHidden = !self.people.isEmpty
            if !self.people.isEmpty {
                self.empty.text = ""
            } else if people == nil {
                self.empty.text = FlicksController.errorText(error) + "\nTap to try again"
            } else {
                self.empty.text = self.followers ? "No followers yet" : "Not following anyone yet"
            }
        })
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.people.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "person", for: indexPath)
        let person = self.people[indexPath.row]
        (cell as? FlicksPersonCell)?.bind(person, context: self.context, colors: self.colors, follow: { [weak self] in
            self?.toggle(person)
        })
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if self.more && indexPath.row > self.people.count - 8 {
            self.load()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let person = self.people[indexPath.row]
        self.push(FlicksGridScreen(context: self.context, kind: .author(id: person.id, name: person.name)))
    }

    private func toggle(_ person: FlickAuthor) {
        let on = !person.following
        person.following = on
        self.table.reloadData()
        self.flicksController.setFollowing(person.id, on, completion: { [weak self] error in
            if let error {
                person.following = !on
                self?.table.reloadData()
                self?.toast(FlicksController.errorText(error))
            }
        })
    }
}

private final class FlicksPersonCell: UITableViewCell {
    private var avatar: FlicksAvatarView?
    private let name = flicksLabel(16.0, .semibold)
    private let username = flicksLabel(13.0)
    private let follow = FlicksButton.text("", size: 14.0)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.contentView.addSubview(self.name)
        self.contentView.addSubview(self.username)
        self.follow.layer.cornerRadius = 16.0
        self.contentView.addSubview(self.follow)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ person: FlickAuthor, context: AccountContext, colors: FlicksColors, follow: @escaping () -> Void) {
        if self.avatar == nil {
            let avatar = FlicksAvatarView(context: context, side: 44.0)
            avatar.isUserInteractionEnabled = false
            self.contentView.addSubview(avatar)
            self.avatar = avatar
        }
        self.avatar?.set(person)
        self.name.textColor = colors.text
        flicksSetName(self.name, person)
        self.username.text = person.username.isEmpty ? "" : "@" + person.username
        self.username.textColor = colors.gray
        self.follow.isHidden = person.me
        self.follow.setTitle(person.following ? "Following" : "Follow", for: .normal)
        self.follow.setTitleColor(person.following ? colors.text : .white, for: .normal)
        self.follow.backgroundColor = person.following ? colors.field : flicksOrange
        self.follow.action = follow
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = self.contentView.bounds.width
        let follow = self.follow.isHidden ? 0.0 : ceil(self.follow.sizeThatFits(CGSize(width: 200.0, height: 32.0)).width) + 28.0
        self.avatar?.frame = CGRect(x: 14.0, y: 8.0, width: 44.0, height: 44.0)
        self.follow.frame = CGRect(x: width - 14.0 - follow, y: 14.0, width: follow, height: 32.0)
        let textWidth = max(0.0, width - 70.0 - 24.0 - follow)
        let single = (self.username.text ?? "").isEmpty
        self.name.frame = CGRect(x: 70.0, y: single ? 19.0 : 9.0, width: textWidth, height: 22.0)
        self.username.frame = CGRect(x: 70.0, y: 32.0, width: textWidth, height: 18.0)
    }
}
