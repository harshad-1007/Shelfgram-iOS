import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext

private final class ShopCell: UICollectionViewCell {
    let card = ShopCardView(frame: CGRect())

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.addSubview(self.card)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.card.bounds = CGRect(origin: CGPoint(), size: self.contentView.bounds.size)
        self.card.center = CGPoint(x: self.contentView.bounds.midX, y: self.contentView.bounds.midY)
    }

    override var isHighlighted: Bool {
        didSet {
            let pressed = self.isHighlighted
            UIView.animate(withDuration: 0.18, delay: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                self.card.transform = pressed ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
            }, completion: nil)
        }
    }
}

/// What somebody offers, two cards in a row.
final class ShopScreen: FlicksPageScreen, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let userId: Int64
    private let flicksController: FlicksController
    private let list: UICollectionView
    private let refresh = UIRefreshControl()
    private let empty: UILabel
    private let emptyButton = FlicksButton.text("Add product", size: 15.0, background: flicksOrange)
    private var products: [ShopProduct] = []
    private var more = false
    private var loading = false
    private var loaded = false
    private var request = 0
    private let peerDisposable = MetaDisposable()

    init(context: AccountContext, userId: Int64, name: String?) {
        self.userId = userId
        self.flicksController = FlicksController.get(context)
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 14.0
        layout.minimumInteritemSpacing = 12.0
        layout.sectionInset = UIEdgeInsets(top: 8.0, left: 14.0, bottom: 16.0, right: 14.0)
        self.list = UICollectionView(frame: CGRect(), collectionViewLayout: layout)
        self.empty = flicksLabel(15.0, color: FlicksColors(context).gray)
        let isMe = userId == self.flicksController.userId
        super.init(context: context, title: isMe ? "My Shop" : (name.flatMap { $0 + " – Shop" } ?? "Shop"))
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.peerDisposable.dispose()
    }

    private var isMe: Bool {
        return self.userId == self.flicksController.userId
    }

    override func setupPage() {
        self.list.backgroundColor = .clear
        self.list.contentInsetAdjustmentBehavior = .never
        self.list.alwaysBounceVertical = true
        self.list.dataSource = self
        self.list.delegate = self
        self.list.register(ShopCell.self, forCellWithReuseIdentifier: "product")
        self.refresh.tintColor = flicksOrange
        self.refresh.addTarget(self, action: #selector(self.refreshPulled), for: .valueChanged)
        self.list.refreshControl = self.refresh
        self.page.addSubview(self.list)
        self.empty.numberOfLines = 0
        self.empty.textAlignment = .center
        self.list.addSubview(self.empty)
        self.emptyButton.layer.cornerRadius = 22.0
        self.emptyButton.isHidden = true
        self.emptyButton.action = { [weak self] in
            self?.edit(nil)
        }
        self.list.addSubview(self.emptyButton)
        if self.isMe {
            let add = FlicksButton.icon(.plus, size: 26.0, label: "Add product", color: flicksOrange)
            add.action = { [weak self] in
                self?.edit(nil)
            }
            self.rightButton = add
        }
    }

    override func layoutPage() {
        if self.list.frame != self.page.bounds {
            self.list.frame = self.page.bounds
            self.list.collectionViewLayout.invalidateLayout()
        }
        self.list.contentInset = self.pageInsets
        let width = self.page.bounds.width
        self.empty.frame = CGRect(x: 32.0, y: 60.0, width: max(0.0, width - 64.0), height: 70.0)
        self.emptyButton.frame = CGRect(x: floor((width - 180.0) / 2.0), y: 146.0, width: 180.0, height: 44.0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !self.loaded {
            self.load(fromStart: true)
        }
    }

    @objc private func refreshPulled() {
        self.load(fromStart: true)
    }

    private func load(fromStart: Bool) {
        if self.loading && !fromStart {
            return
        }
        self.loading = true
        self.request += 1
        let request = self.request
        if self.products.isEmpty {
            self.empty.text = "Loading…"
            self.emptyButton.isHidden = true
        }
        self.flicksController.loadProducts(self.userId, before: fromStart ? nil : self.products.last?.number, completion: { [weak self] products, more, error in
            guard let self, self.request == request else {
                return
            }
            self.loading = false
            self.refresh.endRefreshing()
            if let products {
                self.loaded = true
                self.more = more
                self.products = fromStart ? products : self.products + products
                self.list.reloadData()
                self.updateEmpty()
            } else {
                if self.products.isEmpty {
                    self.empty.text = FlicksController.errorText(error)
                } else {
                    self.toast(FlicksController.errorText(error))
                }
            }
        })
    }

    private func updateEmpty() {
        if self.products.isEmpty {
            self.empty.text = self.isMe ? "Your shop is empty.\nAdd a product with a photo, a name and a price." : "Nothing here yet"
        } else {
            self.empty.text = ""
        }
        self.emptyButton.isHidden = !self.products.isEmpty || !self.isMe
    }

    // MARK: the cards

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.products.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "product", for: indexPath)
        if let cell = cell as? ShopCell {
            let product = self.products[indexPath.item]
            cell.card.bind(product)
            cell.card.heart.action = { [weak self] in
                self?.like(product)
            }
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let columns = max(2.0, floor(collectionView.bounds.width / 240.0))
        let width = max(1.0, floor((collectionView.bounds.width - 28.0 - 12.0 * (columns - 1.0)) / columns))
        return CGSize(width: width, height: floor(width * ShopCardView.ratio))
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if self.more && !self.loading && indexPath.item > self.products.count - 7 {
            self.load(fromStart: false)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let root = self.view.window?.rootViewController else {
            return
        }
        let product = self.products[indexPath.item]
        var source: CGRect?
        if let cell = collectionView.cellForItem(at: indexPath) {
            source = cell.convert(cell.bounds, to: nil)
        }
        let controller = ShopProductController(context: self.context, product: product, source: source)
        controller.liked = { [weak self] in
            self?.like(product)
        }
        controller.message = { [weak self] in
            self?.message(product)
        }
        controller.edit = { [weak self] in
            self?.edit(product)
        }
        controller.removed = { [weak self] text in
            guard let self else {
                return
            }
            self.products.removeAll(where: { $0.id == product.id })
            self.list.reloadData()
            self.updateEmpty()
            self.toast(text)
        }
        root.present(controller, animated: false, completion: nil)
    }

    private func updateCard(_ product: ShopProduct) {
        if let index = self.products.firstIndex(where: { $0.id == product.id }), let cell = self.list.cellForItem(at: IndexPath(item: index, section: 0)) as? ShopCell {
            cell.card.bind(product)
        }
    }

    private func like(_ product: ShopProduct) {
        let on = !product.liked
        product.liked = on
        product.likes = max(0, product.likes + (on ? 1 : -1))
        self.updateCard(product)
        self.flicksController.request(on ? "POST" : "DELETE", "/v1/products/\(product.id)/like", completion: { [weak self] json, error in
            if json == nil && product.liked == on {
                product.liked = !on
                product.likes = max(0, product.likes + (on ? -1 : 1))
                self?.updateCard(product)
                self?.toast(FlicksController.errorText(error ?? ""))
            }
        })
    }

    private func edit(_ product: ShopProduct?) {
        guard let root = self.view.window?.rootViewController else {
            return
        }
        let editor = ShopEditorController(context: self.context, product: product, saved: { [weak self] saved in
            guard let self else {
                return
            }
            if let index = self.products.firstIndex(where: { $0.id == saved.id }) {
                self.products[index] = saved
            } else {
                self.products.insert(saved, at: 0)
            }
            self.list.reloadData()
            self.updateEmpty()
            self.toast(product == nil ? "Your product is in the shop" : "Saved")
        })
        let navigation = UINavigationController(rootViewController: editor)
        navigation.overrideUserInterfaceStyle = self.colors.style
        navigation.view.tintColor = flicksOrange
        root.present(navigation, animated: true, completion: nil)
    }

    // MARK: the chat with the seller

    private func message(_ product: ShopProduct) {
        let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(product.user.id))
        self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self else {
                return
            }
            if let peer {
                self.openChat(peer, product)
            } else if !product.user.username.isEmpty {
                self.findSeller(product)
            } else {
                self.toast("This person can't be reached.")
            }
        }))
    }

    private func findSeller(_ product: ShopProduct) {
        self.peerDisposable.set((self.context.engine.peers.resolvePeerByName(name: product.user.username, referrer: nil)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self, case let .result(peer) = result else {
                return
            }
            // a username can move to somebody else
            if let peer, peer.id.id._internalGetInt64Value() == product.user.id {
                self.openChat(peer, product)
            } else {
                self.toast("This person can't be reached.")
            }
        }))
    }

    private func openChat(_ peer: EnginePeer, _ product: ShopProduct) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        let text = NSAttributedString(string: "Hi! Is “\(product.name)” (\(product.price)) still available?")
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), updateTextInputState: ChatTextInputState(inputText: text)))
    }
}
