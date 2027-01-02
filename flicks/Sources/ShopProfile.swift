import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext

/// The products in somebody's profile: a title, up to six cards and a way to the rest.
public final class FlicksProductsView: UIView {
    private static let edge: CGFloat = 14.0
    private static let gap: CGFloat = 12.0
    private static let limit = 6

    /// Opens the whole shop.
    public var openAll: (() -> Void)?
    /// A product left the page.
    public var changed: (() -> Void)?

    private let context: AccountContext
    private let userId: Int64
    private let flicksController: FlicksController
    private weak var controller: ViewController?
    private let title = flicksLabel(20.0, .semibold)
    private let rating = flicksLabel(15.0)
    private let ratingButton = FlicksButton(frame: CGRect())
    private let all = FlicksButton.text("All products", size: 16.0, color: flicksOrange)
    private var cards: [ShopProfileCard] = []

    public init(context: AccountContext, userId: Int64) {
        self.context = context
        self.userId = userId
        self.flicksController = FlicksController.get(context)
        super.init(frame: CGRect())
        self.title.text = "Products"
        self.title.accessibilityTraits = .header
        self.title.textAlignment = .center
        self.addSubview(self.title)
        self.rating.textAlignment = .right
        self.ratingButton.addSubview(self.rating)
        self.ratingButton.action = { [weak self] in
            if let self {
                self.controller?.push(ShopReviewsScreen(context: self.context, userId: self.userId))
            }
        }
        self.addSubview(self.ratingButton)
        self.all.action = { [weak self] in
            self?.openAll?()
        }
        self.addSubview(self.all)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Returns the height it needs.
    public func update(width: CGFloat, text: UIColor, gray: UIColor, controller: ViewController?) -> CGFloat {
        self.controller = controller
        let products = self.flicksController.shownProducts(self.userId)
        let count = min(products.count, FlicksProductsView.limit)
        let edge = FlicksProductsView.edge
        let gap = FlicksProductsView.gap
        self.title.textColor = text
        self.title.frame = CGRect(x: 0.0, y: 12.0, width: width, height: 26.0)
        let ratingWidth = max(0.0, floor(width / 2.0) - 68.0)
        self.rating.textColor = gray
        if let author = products.first?.user {
            flicksSetName(self.rating, author, name: author.reviews == 0 ? "No reviews yet" : "★ \(author.rating)")
            self.rating.textAlignment = .right // the badge's text brings its own
        }
        self.ratingButton.accessibilityLabel = "Reviews, " + (self.rating.accessibilityLabel ?? self.rating.text ?? "")
        self.ratingButton.bounds = CGRect(x: 0.0, y: 0.0, width: ratingWidth, height: 44.0)
        self.ratingButton.center = CGPoint(x: width - 16.0 - ratingWidth / 2.0, y: 25.0)
        self.rating.frame = CGRect(x: 0.0, y: 9.0, width: ratingWidth, height: 26.0)
        while self.cards.count > count {
            self.cards.removeLast().removeFromSuperview()
        }
        while self.cards.count < count {
            let card = ShopProfileCard(frame: CGRect())
            self.cards.append(card)
            self.addSubview(card)
        }
        let columns = max(2.0, floor(width / 240.0))
        let cardWidth = max(1.0, floor((width - edge * 2.0 - gap * (columns - 1.0)) / columns))
        let cardHeight = floor(cardWidth * ShopCardView.ratio)
        var bottom: CGFloat = 46.0
        for index in 0 ..< count {
            let product = products[index]
            let card = self.cards[index]
            let column = CGFloat(index % Int(columns))
            let row = CGFloat(index / Int(columns))
            card.bounds = CGRect(x: 0.0, y: 0.0, width: cardWidth, height: cardHeight)
            card.center = CGPoint(x: edge + (cardWidth + gap) * column + cardWidth / 2.0, y: 46.0 + (cardHeight + gap) * row + cardHeight / 2.0)
            card.set(product)
            card.action = { [weak self, weak card] in
                if let self, let card {
                    self.open(product, card)
                }
            }
            bottom = 46.0 + (cardHeight + gap) * (row + 1.0) - gap
        }
        self.all.isHidden = products.count <= count
        if self.all.isHidden {
            return bottom + edge
        }
        self.all.frame = CGRect(x: 0.0, y: bottom + 4.0, width: width, height: 48.0)
        return bottom + 52.0
    }

    private func open(_ product: ShopProduct, _ card: UIView) {
        guard let root = self.window?.rootViewController else {
            return
        }
        let toast: (String) -> Void = { [weak self] text in
            if let controller = self?.controller, controller.isNodeLoaded {
                flicksToast(text, in: controller.displayNode.view, bottom: controller.view.safeAreaInsets.bottom)
            }
        }
        let page = ShopProductController(context: self.context, product: product, source: card.convert(card.bounds, to: nil))
        page.message = { [weak self] in
            if let self, let controller = self.controller {
                shopMessageSeller(product, context: self.context, from: controller, toast: toast)
            }
        }
        page.reviews = { [weak self] in
            if let self {
                self.controller?.push(ShopReviewsScreen(context: self.context, userId: self.userId))
            }
        }
        page.removed = { [weak self] text in
            if let self {
                self.flicksController.removeShown(product, userId: self.userId)
                self.changed?()
            }
            toast(text)
        }
        root.present(page, animated: false, completion: nil)
    }
}

private final class ShopProfileCard: UIControl {
    var action: (() -> Void)?
    private let card = ShopCardView(frame: CGRect())

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.card.isUserInteractionEnabled = false
        self.addSubview(self.card)
        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ product: ShopProduct) {
        self.card.bind(product)
        self.accessibilityLabel = product.name + ", " + product.price + (product.sold ? ", sold out" : "")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.card.bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
        self.card.center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
    }

    override var isHighlighted: Bool {
        didSet {
            let pressed = self.isHighlighted
            UIView.animate(withDuration: 0.18, delay: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                self.card.transform = pressed ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
            }, completion: nil)
        }
    }

    @objc private func pressed() {
        self.action?()
    }
}

/// Opens the chat with the seller, with a question about the product written down but not sent.
func shopMessageSeller(_ product: ShopProduct, context: AccountContext, from controller: ViewController, toast: @escaping (String) -> Void) {
    let open: (EnginePeer) -> Void = { [weak controller] peer in
        guard let navigationController = controller?.navigationController as? NavigationController else {
            return
        }
        let text = NSAttributedString(string: "Hi! Is “\(product.name)” (\(product.price)) still available?")
        FlicksController.get(context).countProduct(product, asked: true)
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), updateTextInputState: ChatTextInputState(inputText: text)))
    }
    flicksFindPeer(product.user, context: context, found: open, toast: toast)
}

/// Finds this person in Telegram; otherwise says that they can't be reached.
func flicksFindPeer(_ user: FlickAuthor, context: AccountContext, found: @escaping (EnginePeer) -> Void, toast: @escaping (String) -> Void) {
    let find: () -> Void = {
        let _ = (context.engine.peers.resolvePeerByName(name: user.username, referrer: nil)
        |> deliverOnMainQueue).start(next: { result in
            guard case let .result(peer) = result else {
                return
            }
            // a username can move to somebody else
            if let peer, peer.id.id._internalGetInt64Value() == user.id {
                found(peer)
            } else {
                toast("This person can't be reached.")
            }
        })
    }
    let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(user.id))
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> deliverOnMainQueue).start(next: { peer in
        if let peer {
            found(peer)
        } else if !user.username.isEmpty {
            find()
        } else {
            toast("This person can't be reached.")
        }
    })
}
