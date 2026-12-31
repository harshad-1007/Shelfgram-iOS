import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

/// "30 days, ₹199": one length of a plan. Without a price it is on request.
struct ShelfChoice {
    let days: Int
    let price: String

    static func list(_ json: Any?) -> [ShelfChoice] {
        let list = json as? [[String: Any]] ?? []
        return list.map { ShelfChoice(days: Int(flicksInteger($0["days"])), price: $0["price"] as? String ?? "") }
    }

    static func text(_ days: Int) -> String {
        if days > 0 && days % 365 == 0 {
            return days == 365 ? "1 year" : "\(days / 365) years"
        }
        return days == 1 ? "1 day" : "\(days) days"
    }
}

/// What can be asked for, what it costs, and what this person has.
final class ShelfPlans {
    struct Plan {
        /// Seconds since 1970, or 0.
        let until: Int64
        /// The number of a request nobody has answered yet, or 0.
        let waiting: Int64

        init(_ json: Any?) {
            let json = json as? [String: Any] ?? [:]
            self.until = flicksInteger(json["until"])
            self.waiting = flicksInteger(json["waiting"])
        }
    }

    let promo: [ShelfChoice]
    let sellerPrices: [ShelfChoice]
    let premiumPrices: [ShelfChoice]
    let how: String
    let products: Int
    let freeProducts: Int
    let seller: Plan
    let premium: Plan

    init(_ json: [String: Any]) {
        let prices = json["prices"] as? [String: Any] ?? [:]
        self.promo = ShelfChoice.list(prices["promo"])
        self.sellerPrices = ShelfChoice.list(prices["seller"])
        self.premiumPrices = ShelfChoice.list(prices["premium"])
        self.how = json["how"] as? String ?? ""
        self.products = Int(flicksInteger(json["products"]))
        self.freeProducts = Int(flicksInteger(json["free_products"]))
        self.seller = Plan(json["seller"])
        self.premium = Plan(json["premium"])
    }
}

/// Something a person asked the owner of Shelfgram for.
final class ShelfOrder {
    let id: Int64
    /// reel, product, seller or premium
    let kind: String
    /// waiting, active, ended, declined or stopped
    let status: String
    let price: String
    let title: String
    let cover: String
    let days: Int
    let until: Int64
    let shown: Int
    let tapped: Int
    let people: Int

    init(_ json: [String: Any]) {
        self.id = flicksInteger(json["id"])
        self.kind = json["kind"] as? String ?? ""
        self.status = json["status"] as? String ?? ""
        self.price = json["price"] as? String ?? ""
        self.title = json["title"] as? String ?? ""
        self.cover = json["cover"] as? String ?? ""
        self.days = Int(flicksInteger(json["days"]))
        self.until = flicksInteger(json["until"])
        self.shown = Int(flicksInteger(json["shown"]))
        self.tapped = Int(flicksInteger(json["tapped"]))
        self.people = Int(flicksInteger(json["people"]))
    }

    /// A Flick or a product shown to more people, not a plan.
    var isPromotion: Bool {
        return self.kind == "reel" || self.kind == "product"
    }

    var name: String {
        switch self.kind {
        case "reel":
            return "Promoted Flick"
        case "product":
            return "Promoted product"
        case "seller":
            return "Seller plan"
        default:
            return "Shelfgram Premium"
        }
    }

    /// The title in one line.
    var line: String {
        return self.title.replacingOccurrences(of: "\n", with: " ")
    }
}

/// How often the products of a shop were opened, and how often their seller was asked.
struct ShopStats {
    struct Row {
        let product: ShopProduct
        let views: Int
        let people: Int
        let asked: Int
    }

    let views: Int
    let people: Int
    let asked: Int
    let rows: [Row]

    init(_ json: [String: Any]) {
        self.views = Int(flicksInteger(json["views"]))
        self.people = Int(flicksInteger(json["people"]))
        self.asked = Int(flicksInteger(json["asked"]))
        let list = json["products"] as? [[String: Any]] ?? []
        self.rows = list.compactMap { row -> Row? in
            guard let product = row["product"] as? [String: Any] else {
                return nil
            }
            return Row(product: ShopProduct(product), views: Int(flicksInteger(row["views"])), people: Int(flicksInteger(row["people"])), asked: Int(flicksInteger(row["asked"])))
        }
    }
}

func shelfDate(_ seconds: Int64) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: Date(timeIntervalSince1970: Double(seconds)))
}

extension FlicksController {
    func loadPlans(_ completion: @escaping (ShelfPlans?, String) -> Void) {
        let userId = self.userId
        self.request("GET", "/v1/plans", completion: { json, error in
            let plans = json.flatMap { ShelfPlans($0) }
            if let plans {
                FlicksController.setPremium(userId, until: plans.premium.until)
            }
            completion(plans, error ?? "server")
        })
    }

    /// One account with Premium is enough: the look is the same for all of them.
    private static func setPremium(_ userId: Int64, until: Int64) {
        let key = "shelfgram_premium_accounts"
        var accounts = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        accounts["\(userId)"] = until > 0 ? Double(until) : nil
        UserDefaults.standard.set(accounts, forKey: key)
        ShelfgramPremium.until = Int64(accounts.values.max() ?? 0.0)
        if !ShelfgramPremium.isActive && UIApplication.shared.alternateIconName != nil {
            UIApplication.shared.setAlternateIconName(nil, completionHandler: nil)
        }
    }

    func order(kind: String, target: String, days: Int, completion: @escaping (ShelfOrder?, String) -> Void) {
        self.request("POST", "/v1/orders", ["kind": kind, "target": target, "days": days], completion: { json, error in
            completion(json.flatMap { ShelfOrder($0) }, error ?? "server")
        })
    }

    func cancelOrder(_ id: Int64, completion: @escaping (String?) -> Void) {
        self.request("DELETE", "/v1/orders/\(id)", completion: { json, error in
            completion(json == nil ? error ?? "server" : nil)
        })
    }

    func loadOrders(before: Int64?, completion: @escaping ([ShelfOrder]?, Bool, String) -> Void) {
        self.request("GET", "/v1/orders" + (before.flatMap { "?before=\($0)" } ?? ""), completion: { json, error in
            guard let json else {
                completion(nil, false, error ?? "server")
                return
            }
            let list = json["orders"] as? [[String: Any]] ?? []
            completion(list.map { ShelfOrder($0) }, flicksBoolean(json["more"]), "")
        })
    }

    func loadShopStats(days: Int, completion: @escaping (ShopStats?, String) -> Void) {
        self.request("GET", "/v1/stats/shop?days=\(days)", completion: { json, error in
            completion(json.flatMap { ShopStats($0) }, error ?? "server")
        })
    }

    /// Counts for the person who promoted this: seen once each time it is loaded, and every tap.
    func countAd(_ flick: Flick, tap: Bool) {
        if flick.ad == 0 || (!tap && flick.adSeen) {
            return
        }
        if !tap {
            flick.adSeen = true
        }
        self.request("POST", "/v1/orders/\(flick.ad)/" + (tap ? "tap" : "seen"), completion: { _, _ in })
    }

    /// For the numbers of a shop: a product was opened, or its seller asked.
    func countProduct(_ product: ShopProduct, asked: Bool) {
        if !product.user.me {
            self.request("POST", "/v1/products/\(product.id)/" + (asked ? "ask" : "open"), completion: { _, _ in })
        }
    }
}

/// The lengths and prices, one below the other; one of them is chosen.
final class ShelfChoicesView: UIStackView {
    private let choices: [ShelfChoice]
    private let colors: FlicksColors
    private var rows: [FlicksButton] = []
    private var picked = 0

    init(_ choices: [ShelfChoice], colors: FlicksColors) {
        self.choices = choices
        self.colors = colors
        super.init(frame: CGRect())
        self.axis = .vertical
        self.spacing = 8.0
        for (index, choice) in choices.enumerated() {
            let name = flicksLabel(16.0, .semibold, color: colors.text)
            name.text = ShelfChoice.text(choice.days)
            let price = flicksLabel(16.0, choice.price.isEmpty ? .regular : .semibold, color: choice.price.isEmpty ? colors.gray : colors.text)
            price.text = choice.price.isEmpty ? "Price on request" : choice.price
            let row = FlicksButton(frame: CGRect())
            row.backgroundColor = colors.field
            row.layer.cornerRadius = 16.0
            row.layer.borderColor = flicksOrange.cgColor
            row.accessibilityLabel = (name.text ?? "") + ", " + (price.text ?? "")
            for label in [name, price] {
                label.translatesAutoresizingMaskIntoConstraints = false
                row.addSubview(label)
            }
            NSLayoutConstraint.activate([
                row.heightAnchor.constraint(equalToConstant: 52.0),
                name.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16.0),
                name.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                price.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16.0),
                price.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
            row.action = { [weak self] in
                self?.picked = index
                self?.update()
            }
            self.rows.append(row)
            self.addArrangedSubview(row)
        }
        self.update()
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func update() {
        for (index, row) in self.rows.enumerated() {
            row.layer.borderWidth = index == self.picked ? 2.0 : 0.0
            row.accessibilityTraits = index == self.picked ? [.button, .selected] : .button
        }
    }

    var days: Int {
        return self.picked < self.choices.count ? self.choices[self.picked].days : 0
    }
}

/// A wide button in Shelfgram's colour.
func shelfButton(_ text: String) -> FlicksButton {
    let button = FlicksButton.text(text, size: 16.0, background: shelfgramFillColor)
    button.layer.cornerRadius = 25.0
    button.translatesAutoresizingMaskIntoConstraints = false
    button.heightAnchor.constraint(equalToConstant: 50.0).isActive = true
    return button
}

/// A column of views that scrolls when it is too long.
final class ShelfColumnView: UIScrollView {
    let column = flicksStack(.vertical, spacing: 0.0, alignment: .fill, [])

    init() {
        super.init(frame: CGRect())
        self.alwaysBounceVertical = true
        self.contentInsetAdjustmentBehavior = .never
        self.column.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.column)
        NSLayoutConstraint.activate([
            self.column.topAnchor.constraint(equalTo: self.contentLayoutGuide.topAnchor, constant: 20.0),
            self.column.bottomAnchor.constraint(equalTo: self.contentLayoutGuide.bottomAnchor, constant: -24.0),
            self.column.leadingAnchor.constraint(equalTo: self.contentLayoutGuide.leadingAnchor, constant: 20.0),
            self.column.trailingAnchor.constraint(equalTo: self.contentLayoutGuide.trailingAnchor, constant: -20.0),
            self.column.widthAnchor.constraint(equalTo: self.frameLayoutGuide.widthAnchor, constant: -40.0)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func removeAll() {
        for view in self.column.arrangedSubviews {
            view.removeFromSuperview()
        }
    }

    func add(_ view: UIView, above: CGFloat = 0.0) {
        if above > 0.0, let last = self.column.arrangedSubviews.last {
            self.column.setCustomSpacing(above, after: last)
        }
        self.column.addArrangedSubview(view)
    }

    @discardableResult
    func add(text: String, size: CGFloat, _ weight: UIFont.Weight = .regular, color: UIColor, centered: Bool = false, above: CGFloat = 0.0) -> UILabel {
        let label = flicksLabel(size, weight, color: color)
        label.text = text
        label.numberOfLines = 0
        label.textAlignment = centered ? .center : .natural
        self.add(label, above: above)
        return label
    }
}

/// Asks for one's own Flick or product to be shown to more people. Nothing is paid here: the owner of Shelfgram answers.
final class ShelfPromoteController: UIViewController {
    private let context: AccountContext
    private let plans: ShelfPlans
    private let product: Bool
    private let target: String
    private let name: String
    private let cover: String
    private let colors: FlicksColors
    private let done: () -> Void
    private let page = ShelfColumnView()

    init(context: AccountContext, plans: ShelfPlans, product: Bool, target: String, name: String, cover: String, done: @escaping () -> Void) {
        self.context = context
        self.plans = plans
        self.product = product
        self.target = target
        self.name = name
        self.cover = cover
        self.colors = FlicksColors(context)
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Asks for the prices, then shows the page over `from`.
    static func show(context: AccountContext, product: Bool, target: String, name: String, cover: String, from controller: ViewController, toast: @escaping (String) -> Void) {
        FlicksController.get(context).loadPlans { [weak controller] plans, error in
            guard let plans else {
                toast(FlicksController.errorText(error))
                return
            }
            guard let root = controller?.view.window?.rootViewController else {
                return
            }
            let page = ShelfPromoteController(context: context, plans: plans, product: product, target: target, name: name, cover: cover, done: {
                toast("Request sent. The answer comes under Activity.")
            })
            let navigation = UINavigationController(rootViewController: page)
            navigation.overrideUserInterfaceStyle = page.colors.style
            navigation.view.tintColor = flicksOrange
            root.present(navigation, animated: true, completion: nil)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Promote"
        self.view.backgroundColor = self.colors.background
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancelPressed))
        self.page.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.page)
        NSLayoutConstraint.activate([
            self.page.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            self.page.bottomAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.bottomAnchor),
            self.page.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor),
            self.page.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor)
        ])

        let image = FlicksImageView()
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 12.0
        image.backgroundColor = self.colors.field
        image.set(FlicksController.url(self.cover))
        flicksFixSize(image, self.product ? 64.0 : 48.0, 64.0)
        let title = flicksLabel(18.0, .semibold, color: self.colors.text)
        title.text = self.product ? "Promote this product" : "Promote this Flick"
        let what = flicksLabel(14.0, color: self.colors.gray)
        what.text = self.name.replacingOccurrences(of: "\n", with: " ")
        what.isHidden = self.name.isEmpty
        let words = flicksStack(.vertical, spacing: 2.0, alignment: .leading, [title, what])
        self.page.add(flicksStack(.horizontal, spacing: 14.0, alignment: .center, [image, words]))
        self.page.add(text: "It is shown to more people between other Flicks, marked as “Promoted”.", size: 15.0, color: self.colors.text, above: 16.0)
        let choices = ShelfChoicesView(self.plans.promo, colors: self.colors)
        self.page.add(choices, above: 16.0)
        let how = self.page.add(text: self.plans.how, size: 13.0, color: self.colors.gray, above: 12.0)
        let send = shelfButton("Send request")
        send.action = { [weak self, weak send, weak how, weak choices] in
            guard let self, let days = choices?.days else {
                return
            }
            send?.isEnabled = false
            FlicksController.get(self.context).order(kind: self.product ? "product" : "reel", target: self.target, days: days, completion: { [weak self] order, error in
                send?.isEnabled = true
                if order == nil {
                    how?.text = FlicksController.errorText(error)
                    how?.textColor = .systemRed
                    return
                }
                self?.dismiss(animated: true, completion: self?.done)
            })
        }
        self.page.add(send, above: 16.0)
    }

    @objc private func cancelPressed() {
        self.dismiss(animated: true, completion: nil)
    }
}
