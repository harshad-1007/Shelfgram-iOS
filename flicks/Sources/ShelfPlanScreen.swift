import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

/// Shelfgram Premium, or the plan for sellers: what is in it, until when one has it, and how to ask for it.
final class ShelfPlanScreen: FlicksPageScreen {
    private static let icons: [(name: String, file: String?)] = [("Orange", nil), ("Ocean", "ShelfOcean"), ("Violet", "ShelfViolet"), ("Emerald", "ShelfEmerald"), ("Rose", "ShelfRose"), ("Mono", "ShelfMono")]

    private let seller: Bool
    private let flicksController: FlicksController
    private let content = ShelfColumnView()
    private var plans: ShelfPlans?
    private var error: String?
    private var busy = false

    init(context: AccountContext, seller: Bool) {
        self.seller = seller
        self.flicksController = FlicksController.get(context)
        super.init(context: context, title: seller ? "Seller plan" : "Shelfgram Premium")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setupPage() {
        self.page.addSubview(self.content)
        self.show()
    }

    override func layoutPage() {
        self.content.frame = self.page.bounds
        self.content.contentInset = self.pageInsets
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.load()
    }

    private func load() {
        self.flicksController.loadPlans { [weak self] plans, error in
            guard let self else {
                return
            }
            if let plans {
                self.plans = plans
                self.error = nil
            } else {
                self.error = error
            }
            self.show()
        }
    }

    private func show() {
        let text = self.colors.text
        let gray = self.colors.gray
        let content = self.content
        content.removeAll()

        let badge = UIView()
        badge.backgroundColor = shelfgramFillColor
        badge.layer.cornerRadius = 22.0
        flicksFixSize(badge, 72.0, 72.0)
        let icon = UIImageView(image: (self.seller ? FlicksIcon.bag : FlicksIcon.premium).image(size: 36.0))
        icon.tintColor = .white
        icon.frame = CGRect(x: 18.0, y: 18.0, width: 36.0, height: 36.0)
        badge.addSubview(icon)
        content.add(flicksStack(.vertical, spacing: 0.0, alignment: .center, [badge]))
        content.add(text: self.seller ? "Seller plan" : "Shelfgram Premium", size: 24.0, .semibold, color: text, centered: true, above: 14.0)
        content.add(text: self.seller ? "For those who sell more." : "What Shelfgram has that normal Telegram does not.", size: 15.0, color: gray, centered: true, above: 6.0)

        guard let plans = self.plans else {
            content.add(text: self.error.flatMap { FlicksController.errorText($0) } ?? "Loading…", size: 15.0, color: gray, centered: true, above: 28.0)
            if self.error != nil {
                let again = FlicksButton.text("Try Again", size: 15.0, color: flicksOrange)
                again.action = { [weak self] in
                    self?.error = nil
                    self?.show()
                    self?.load()
                }
                content.add(again, above: 12.0)
            }
            return
        }
        let plan = self.seller ? plans.seller : plans.premium
        if plan.until > 0 {
            content.add(text: "Active until " + shelfDate(plan.until), size: 15.0, .semibold, color: flicksOrange, centered: true, above: 12.0)
        }

        if self.seller {
            content.add(self.card([
                self.benefit(.bag, "Up to 300 products", "You have \(plans.products). Without the plan \(plans.freeProducts) are possible."),
                self.benefit(.stats, "Shop statistics", "See which products people open, and how many message you about them.")
            ]), above: 24.0)
            content.add(self.link("My requests", { [weak self] in
                if let self {
                    self.push(ShelfOrdersScreen(context: self.context))
                }
            }), above: 24.0)
            content.add(self.link("Shop statistics", { [weak self] in
                guard let self else {
                    return
                }
                if plan.until > 0 {
                    self.push(ShopStatsScreen(context: self.context))
                } else {
                    self.toast("This is part of the Seller plan.")
                }
            }), above: 8.0)
        } else {
            content.add(text: "With Premium", size: 17.0, .semibold, color: text, above: 26.0)
            content.add(self.card([
                self.benefit(.play, "No ads", "Nothing promoted between the Flicks."),
                self.benefit(.premium, "Your colour", "Blue, violet, green or pink in place of orange, in the whole app."),
                self.benefit(.save, "App icons", "Five more icons for your Home Screen.")
            ]), above: 10.0)
            content.add(text: "Free for everyone", size: 17.0, .semibold, color: text, above: 26.0)
            content.add(self.card([
                self.benefit(.accounts, "Up to 100 accounts", "Telegram stops at 3, or 4 with its own Premium."),
                self.benefit(.flicks, "Flicks", "Short videos, with followers and gifts."),
                self.benefit(.bag, "Shop", "Show your products on your profile."),
                self.benefit(.lock, "Locked folders", "Opened by Face ID, Touch ID or passcode."),
                self.benefit(.translate, "One-tap translation", "A button beside messages in another language."),
                self.benefit(.stats, "Creator statistics", "See how your Flicks are doing.")
            ]), above: 10.0)
            content.add(text: "App colour", size: 17.0, .semibold, color: text, above: 26.0)
            content.add(self.colorRow(), above: 12.0)
            if ShelfgramPremium.chosenColor != ShelfgramPremium.shownColor {
                content.add(text: "Close the app and open it again to see the new colour.", size: 14.0, color: text, above: 10.0)
            }
            content.add(text: "App icon", size: 17.0, .semibold, color: text, above: 26.0)
            content.add(self.iconRow(), above: 12.0)
        }

        if plan.waiting > 0 {
            content.add(text: "Your request was sent and waits for an answer.", size: 15.0, color: text, centered: true, above: 28.0)
            let cancel = FlicksButton.text("Cancel request", size: 15.0, color: .systemRed)
            cancel.action = { [weak self] in
                self?.cancel(plan.waiting)
            }
            content.add(cancel, above: 10.0)
            return
        }
        content.add(text: plan.until > 0 ? "Make it longer" : "Choose", size: 17.0, .semibold, color: text, above: 28.0)
        let choices = ShelfChoicesView(self.seller ? plans.sellerPrices : plans.premiumPrices, colors: self.colors)
        content.add(choices, above: 10.0)
        content.add(text: self.seller ? plans.how : plans.how + "\nTelegram's own Premium is something else. It is not part of this.", size: 13.0, color: gray, above: 12.0)
        let send = shelfButton("Send request")
        send.action = { [weak self, weak choices] in
            if let choices {
                self?.send(days: choices.days)
            }
        }
        content.add(send, above: 14.0)
    }

    private func send(days: Int) {
        if self.busy {
            return
        }
        self.busy = true
        self.flicksController.order(kind: self.seller ? "seller" : "premium", target: "", days: days, completion: { [weak self] order, error in
            self?.busy = false
            self?.toast(order != nil ? "Request sent. The answer comes under Activity." : FlicksController.errorText(error))
            self?.load()
        })
    }

    private func cancel(_ id: Int64) {
        if self.busy {
            return
        }
        self.busy = true
        self.flicksController.cancelOrder(id, completion: { [weak self] error in
            self?.busy = false
            if let error {
                self?.toast(FlicksController.errorText(error))
            }
            self?.load()
        })
    }

    /// Some benefits, one below the other in one box.
    private func card(_ rows: [UIView]) -> UIView {
        let box = UIView()
        box.backgroundColor = self.colors.field
        box.layer.cornerRadius = 16.0
        let stack = flicksStack(.vertical, spacing: 14.0, alignment: .fill, rows)
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 14.0),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14.0),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16.0),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16.0)
        ])
        return box
    }

    private func benefit(_ icon: FlicksIcon, _ title: String, _ line: String) -> UIView {
        let image = UIImageView(image: icon.image(size: 26.0))
        image.tintColor = flicksOrange
        flicksFixSize(image, 26.0, 26.0)
        let name = flicksLabel(16.0, .semibold, color: self.colors.text)
        name.text = title
        name.numberOfLines = 0
        let more = flicksLabel(14.0, color: self.colors.gray)
        more.text = line
        more.numberOfLines = 0
        return flicksStack(.horizontal, spacing: 16.0, alignment: .center, [image, flicksStack(.vertical, spacing: 2.0, alignment: .leading, [name, more])])
    }

    private func link(_ title: String, _ open: @escaping () -> Void) -> UIView {
        let button = FlicksButton.text(title + "  ›", size: 16.0, color: self.colors.text, background: self.colors.field)
        button.layer.cornerRadius = 16.0
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 50.0).isActive = true
        button.action = open
        return button
    }

    // MARK: colours and icons

    private func colorRow() -> UIView {
        let row = flicksStack(.horizontal, spacing: 4.0, alignment: .top, [])
        row.distribution = .fillEqually
        for (index, name) in ShelfgramPremium.colorNames.enumerated() {
            let dot = UIView()
            dot.backgroundColor = ShelfgramPremium.sample(index)
            dot.layer.cornerRadius = 22.0
            row.addArrangedSubview(self.pick(dot, name, isOn: index == ShelfgramPremium.chosenColor, side: 44.0, action: { [weak self] in
                self?.pickColor(index)
            }))
        }
        return row
    }

    private func iconRow() -> UIView {
        let current = UIApplication.shared.alternateIconName
        let row = flicksStack(.horizontal, spacing: 4.0, alignment: .top, [])
        row.distribution = .fillEqually
        for icon in ShelfPlanScreen.icons {
            let image = UIImageView(image: icon.file.flatMap { UIImage(named: $0) } ?? UIImage(named: "Telegram60x60"))
            image.backgroundColor = UIColor(white: 0.08, alpha: 1.0)
            image.layer.cornerRadius = 11.0
            image.layer.cornerCurve = .continuous
            image.clipsToBounds = true
            row.addArrangedSubview(self.pick(image, icon.name, isOn: icon.file == current, side: 48.0, action: { [weak self] in
                self?.pickIcon(icon.file)
            }))
        }
        return row
    }

    private func pick(_ view: UIView, _ name: String, isOn: Bool, side: CGFloat, action: @escaping () -> Void) -> UIView {
        view.isUserInteractionEnabled = false
        view.layer.borderColor = self.colors.text.cgColor
        view.layer.borderWidth = isOn ? 3.0 : 0.0
        let label = flicksLabel(12.0, isOn ? .semibold : .regular, color: isOn ? self.colors.text : self.colors.gray)
        label.text = name
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        let button = FlicksButton(frame: CGRect())
        button.accessibilityLabel = name
        button.accessibilityTraits = isOn ? [.button, .selected] : .button
        button.action = action
        button.addSubview(view)
        button.addSubview(label)
        flicksFixSize(view, side, side)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: button.topAnchor),
            view.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            label.topAnchor.constraint(equalTo: view.bottomAnchor, constant: 6.0),
            label.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            label.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])
        return button
    }

    private func pickColor(_ index: Int) {
        if index > 0 && !ShelfgramPremium.isActive {
            self.toast("This is part of Shelfgram Premium.")
            return
        }
        ShelfgramPremium.chosenColor = index
        self.show()
    }

    private func pickIcon(_ file: String?) {
        if file != nil && !ShelfgramPremium.isActive {
            self.toast("This is part of Shelfgram Premium.")
            return
        }
        if file == UIApplication.shared.alternateIconName {
            return
        }
        UIApplication.shared.setAlternateIconName(file, completionHandler: { [weak self] error in
            let failed = error != nil
            DispatchQueue.main.async {
                if failed {
                    self?.toast("The icon could not be changed.")
                }
                self?.show()
            }
        })
    }
}

/// What this person asked for: promoted Flicks and products with their numbers, and the plans.
final class ShelfOrdersScreen: FlicksTableScreen {
    private var orders: [ShelfOrder] = []

    init(context: AccountContext) {
        super.init(context: context, title: "My requests")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var count: Int {
        return self.orders.count
    }

    override var emptyText: String {
        return "Nothing here yet.\nTap Promote on one of your Flicks or products to show it to more people."
    }

    override func setupPage() {
        self.table.register(ShelfOrderCell.self, forCellReuseIdentifier: "order")
        super.setupPage()
    }

    override func fetch(fromStart: Bool, completion: @escaping (Bool, Bool, String) -> Void) {
        self.flicksController.loadOrders(before: fromStart ? nil : self.orders.last?.id, completion: { [weak self] orders, more, error in
            if let self, let orders {
                self.orders = fromStart ? orders : self.orders + orders
            }
            completion(orders != nil, more, error)
        })
    }

    override func cell(_ index: Int) -> UITableViewCell {
        let cell = self.table.dequeueReusableCell(withIdentifier: "order", for: IndexPath(row: index, section: 0))
        (cell as? ShelfOrderCell)?.bind(self.orders[index], colors: self.colors)
        return cell
    }

    override func open(row index: Int) {
        let order = self.orders[index]
        guard order.status == "waiting", let root = self.view.window?.rootViewController else {
            return
        }
        let alert = UIAlertController(title: "Cancel request", message: "Nobody has answered it yet. You can send a new one at any time.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Back", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "Cancel request", style: .destructive, handler: { [weak self] _ in
            self?.flicksController.cancelOrder(order.id, completion: { [weak self] error in
                if let error {
                    self?.toast(FlicksController.errorText(error))
                }
                self?.load(fromStart: true)
            })
        }))
        root.present(alert, animated: true, completion: nil)
    }
}

private final class ShelfOrderCell: UITableViewCell {
    private let cover = FlicksImageView()
    private let name = flicksLabel(15.0, .semibold)
    private let state = flicksLabel(14.0)
    private let numbers = flicksLabel(13.0)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.cover.layer.cornerRadius = 10.0
        self.cover.translatesAutoresizingMaskIntoConstraints = false
        // gives way when the stack hides it
        let coverWidth = self.cover.widthAnchor.constraint(equalToConstant: 48.0)
        coverWidth.priority = UILayoutPriority(999.0)
        NSLayoutConstraint.activate([coverWidth, self.cover.heightAnchor.constraint(equalToConstant: 60.0)])
        self.numbers.numberOfLines = 2
        let texts = flicksStack(.vertical, spacing: 3.0, alignment: .leading, [self.name, self.state, self.numbers])
        flicksFill(self, flicksStack(.horizontal, spacing: 14.0, alignment: .center, [self.cover, texts]), insets: UIEdgeInsets(top: 10.0, left: 16.0, bottom: 10.0, right: 16.0))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ order: ShelfOrder, colors: FlicksColors) {
        self.cover.isHidden = !order.isPromotion
        self.cover.set(order.cover.isEmpty ? nil : FlicksController.url(order.cover))
        self.name.text = order.isPromotion && !order.title.isEmpty ? order.line : order.name
        self.name.textColor = colors.text
        self.state.textColor = order.status == "active" ? flicksOrange : colors.text
        switch order.status {
        case "waiting":
            self.state.text = "Waiting for an answer"
        case "active":
            self.state.text = "Active until " + shelfDate(order.until)
        case "ended":
            self.state.text = "Ended " + shelfDate(order.until)
        case "declined":
            self.state.text = "Declined"
        default:
            self.state.text = "Stopped"
        }
        self.numbers.textColor = colors.gray
        if order.isPromotion && order.until > 0 {
            self.numbers.text = "Shown \(flicksNumber(order.shown)) times to \(flicksNumber(order.people)) people  ·  \(flicksNumber(order.tapped)) taps"
        } else {
            self.numbers.text = ShelfChoice.text(order.days) + (order.price.isEmpty ? "" : "  ·  " + order.price)
        }
    }
}

/// Which products people look at and ask about. A part of the plan for sellers.
final class ShopStatsScreen: FlicksTableScreen {
    private var rows: [ShopStats.Row] = []
    private let head: ShopStatsHeader

    init(context: AccountContext) {
        self.head = ShopStatsHeader(colors: FlicksColors(context))
        super.init(context: context, title: "Shop statistics")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var count: Int {
        return self.rows.count
    }

    override var emptyText: String {
        return "Your shop is empty."
    }

    override var header: UIView? {
        return self.head
    }

    override func headerHeight(_ width: CGFloat) -> CGFloat {
        return self.head.height(width)
    }

    override func setupPage() {
        self.table.register(ShopStatsCell.self, forCellReuseIdentifier: "product")
        self.head.changed = { [weak self] in
            self?.load(fromStart: true)
        }
        super.setupPage()
    }

    override func fetch(fromStart: Bool, completion: @escaping (Bool, Bool, String) -> Void) {
        let days = self.head.days
        self.flicksController.loadShopStats(days: days, completion: { [weak self] stats, error in
            if let self, self.head.days != days {
                // another period was tapped meanwhile
                self.fetch(fromStart: fromStart, completion: completion)
                return
            }
            if let self, let stats {
                self.rows = stats.rows
                self.head.set(stats)
            }
            completion(stats != nil, false, error)
        })
    }

    override func cell(_ index: Int) -> UITableViewCell {
        let cell = self.table.dequeueReusableCell(withIdentifier: "product", for: IndexPath(row: index, section: 0))
        (cell as? ShopStatsCell)?.bind(self.rows[index], colors: self.colors)
        return cell
    }
}

private final class ShopStatsHeader: UIView {
    private static let periods = [7, 28, 90]

    var changed: (() -> Void)?
    private(set) var days = 28

    private let colors: FlicksColors
    private var buttons: [FlicksButton] = []
    private var tiles: [UIView] = []
    private var values: [UILabel] = []
    private var titles: [UILabel] = []
    private let hint: UILabel

    init(colors: FlicksColors) {
        self.colors = colors
        self.hint = flicksLabel(13.0, color: colors.gray)
        super.init(frame: CGRect())
        for period in ShopStatsHeader.periods {
            let button = FlicksButton.text("\(period) days", size: 14.0)
            button.layer.cornerRadius = 17.0
            button.action = { [weak self] in
                guard let self, self.days != period else {
                    return
                }
                self.days = period
                self.update()
                self.changed?()
            }
            self.buttons.append(button)
            self.addSubview(button)
        }
        for name in ["Views", "People", "Asked"] {
            let tile = UIView()
            tile.backgroundColor = colors.field
            tile.layer.cornerRadius = 16.0
            let value = flicksLabel(22.0, .semibold, color: colors.text)
            value.text = "–"
            let title = flicksLabel(13.0, color: colors.gray)
            title.text = name
            tile.addSubview(value)
            tile.addSubview(title)
            self.addSubview(tile)
            self.tiles.append(tile)
            self.values.append(value)
            self.titles.append(title)
        }
        self.hint.numberOfLines = 0
        self.hint.text = "A person counts once a day for each product. Your own visits are not counted."
        self.addSubview(self.hint)
        self.update()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ stats: ShopStats) {
        for (index, value) in [stats.views, stats.people, stats.asked].enumerated() {
            self.values[index].text = flicksNumber(value)
        }
    }

    private func update() {
        for (index, button) in self.buttons.enumerated() {
            let on = ShopStatsHeader.periods[index] == self.days
            button.backgroundColor = on ? shelfgramFillColor : self.colors.field
            button.setTitleColor(on ? .white : self.colors.text, for: .normal)
        }
    }

    func height(_ width: CGFloat) -> CGFloat {
        let hintHeight = ceil(self.hint.sizeThatFits(CGSize(width: max(0.0, width - 32.0), height: 200.0)).height)
        return 136.0 + hintHeight + 12.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = self.bounds.width
        for (index, button) in self.buttons.enumerated() {
            button.bounds = CGRect(x: 0.0, y: 0.0, width: 80.0, height: 34.0)
            button.center = CGPoint(x: 16.0 + 40.0 + 88.0 * CGFloat(index), y: 12.0 + 17.0)
        }
        let tileWidth = floor((width - 32.0 - 20.0) / 3.0)
        for (index, tile) in self.tiles.enumerated() {
            tile.frame = CGRect(x: 16.0 + (tileWidth + 10.0) * CGFloat(index), y: 58.0, width: tileWidth, height: 66.0)
            self.values[index].frame = CGRect(x: 14.0, y: 10.0, width: max(0.0, tileWidth - 20.0), height: 27.0)
            self.titles[index].frame = CGRect(x: 14.0, y: 38.0, width: max(0.0, tileWidth - 20.0), height: 18.0)
        }
        self.hint.frame = CGRect(x: 16.0, y: 136.0, width: max(0.0, width - 32.0), height: max(0.0, self.bounds.height - 148.0))
    }
}

private final class ShopStatsCell: UITableViewCell {
    private let photo = FlicksImageView()
    private let name = flicksLabel(15.0, .semibold)
    private let numbers = flicksLabel(14.0)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.selectionStyle = .none
        self.photo.contentMode = .scaleAspectFill
        self.photo.clipsToBounds = true
        self.photo.layer.cornerRadius = 12.0
        flicksFixSize(self.photo, 52.0, 52.0)
        let texts = flicksStack(.vertical, spacing: 3.0, alignment: .leading, [self.name, self.numbers])
        flicksFill(self, flicksStack(.horizontal, spacing: 14.0, alignment: .center, [self.photo, texts]), insets: UIEdgeInsets(top: 8.0, left: 16.0, bottom: 8.0, right: 16.0))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ row: ShopStats.Row, colors: FlicksColors) {
        self.photo.set(FlicksController.url(row.product.photo))
        self.name.text = row.product.name
        self.name.textColor = colors.text
        self.numbers.text = "Views \(flicksNumber(row.views))  ·  People \(flicksNumber(row.people))  ·  Asked \(flicksNumber(row.asked))"
        self.numbers.textColor = colors.gray
    }
}
