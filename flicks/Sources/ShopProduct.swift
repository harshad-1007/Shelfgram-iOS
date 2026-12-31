import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

/// A product in full: the card grows out of its place in the shop.
final class ShopProductController: UIViewController, UIScrollViewDelegate {
    var message: (() -> Void)?
    var edit: (() -> Void)?
    var promote: (() -> Void)?
    /// What people say about the seller.
    var reviews: (() -> Void)?
    /// The product was hidden, shown again, sold out or not.
    var changed: (() -> Void)?
    var removed: ((String) -> Void)?

    private let context: AccountContext
    private let product: ShopProduct
    private let source: CGRect?
    private let flicksController: FlicksController

    private let shade = UIView()
    private let card = UIView()
    private let scroll = UIScrollView()
    private let pager = UIScrollView()
    private var photos: [FlicksImageView] = []
    private let place = flicksLabel(13.0, .semibold)
    private let soldLabel = flicksLabel(13.0, .semibold)
    private let rating = flicksLabel(13.0, color: ShopStyle.gray)
    private let sellerButton = UIButton(type: .custom)
    private let sold: FlicksButton
    private let promoteButton = FlicksButton.text("Promote", size: 15.0, background: shelfgramFillColor)
    private let close = FlicksButton.icon(.close, size: 22.0, label: "Close")
    private let name = flicksLabel(26.0, .semibold)
    private let price = flicksLabel(34.0, .semibold)
    private let avatar: FlicksAvatarView
    private let seller = flicksLabel(15.0, .medium)
    private let details = UITextView()
    private let main: FlicksButton
    private let other: FlicksButton
    private let hide: FlicksButton
    private var appeared = false
    private var closing = false

    init(context: AccountContext, product: ShopProduct, source: CGRect?) {
        self.context = context
        self.product = product
        self.source = source
        self.flicksController = FlicksController.get(context)
        self.avatar = FlicksAvatarView(context: context, side: 32.0)
        self.main = FlicksButton.text(product.user.me ? "Edit" : "Message seller", size: 16.0, color: ShopStyle.card, background: ShopStyle.button)
        self.other = FlicksButton.text(product.user.me ? "Delete" : "Report", size: 15.0, color: .white, background: UIColor(white: 1.0, alpha: 0.12))
        self.sold = FlicksButton.text(product.sold ? "Back in stock" : "Mark as sold out", size: 15.0, color: .white, background: UIColor(white: 1.0, alpha: 0.12))
        self.hide = FlicksButton.text(product.hidden ? "Show" : "Hide", size: 15.0, color: .white, background: UIColor(white: 1.0, alpha: 0.12))
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .overFullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.overrideUserInterfaceStyle = .dark
        self.flicksController.countProduct(self.product, asked: false)
        self.view.backgroundColor = .clear
        self.shade.backgroundColor = UIColor(white: 0.0, alpha: 0.6)
        self.shade.alpha = 0.0
        self.shade.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.shadeTapped)))
        self.view.addSubview(self.shade)

        self.card.backgroundColor = ShopStyle.card
        self.card.layer.cornerRadius = 34.0
        self.card.layer.cornerCurve = .continuous
        self.card.clipsToBounds = true
        self.card.alpha = 0.0
        self.card.accessibilityViewIsModal = true
        self.view.addSubview(self.card)

        self.scroll.contentInsetAdjustmentBehavior = .never
        self.scroll.alwaysBounceVertical = true
        self.scroll.showsVerticalScrollIndicator = false
        self.scroll.delegate = self
        self.card.addSubview(self.scroll)

        self.pager.isPagingEnabled = true
        self.pager.showsHorizontalScrollIndicator = false
        self.pager.contentInsetAdjustmentBehavior = .never
        self.pager.bounces = self.product.photos.count > 1
        self.pager.layer.cornerRadius = 26.0
        self.pager.layer.cornerCurve = .continuous
        self.pager.clipsToBounds = true
        self.pager.delegate = self
        for path in self.product.photos {
            let photo = FlicksImageView()
            photo.backgroundColor = ShopStyle.photo
            photo.contentMode = .scaleAspectFill
            photo.clipsToBounds = true
            photo.set(FlicksController.url(path))
            self.pager.addSubview(photo)
            self.photos.append(photo)
        }
        for (label, color) in [(self.place, UIColor(white: 0.0, alpha: 0.6)), (self.soldLabel, shelfgramOrange(0xc93a08))] {
            label.textAlignment = .center
            label.backgroundColor = color
            label.layer.cornerRadius = 14.0
            label.clipsToBounds = true
        }
        self.place.text = "1 / \(self.product.photos.count)"
        self.place.isHidden = self.product.photos.count < 2
        self.soldLabel.text = "Sold out"
        self.soldLabel.isHidden = !self.product.sold
        self.name.numberOfLines = 0
        self.name.text = self.product.name
        self.price.numberOfLines = 0
        self.price.text = self.product.price
        flicksSetName(self.seller, self.product.user)
        self.rating.text = self.product.user.ratingText + "  ›"
        self.sellerButton.accessibilityLabel = self.product.user.name + ", " + self.product.user.ratingText
        self.sellerButton.addTarget(self, action: #selector(self.sellerPressed), for: .touchUpInside)
        self.avatar.set(self.product.user)
        self.details.backgroundColor = .clear
        self.details.textColor = UIColor(white: 1.0, alpha: 0.88)
        self.details.tintColor = flicksOrange
        self.details.font = UIFont.systemFont(ofSize: 16.0)
        self.details.isEditable = false
        self.details.isScrollEnabled = false
        self.details.textContainerInset = .zero
        self.details.textContainer.lineFragmentPadding = 0.0
        self.details.text = self.product.details
        for view in [self.pager, self.place, self.name, self.price, self.soldLabel, self.avatar, self.seller, self.rating, self.sellerButton, self.details, self.promoteButton, self.sold] as [UIView] {
            self.scroll.addSubview(view)
        }

        self.promoteButton.layer.cornerRadius = 23.0
        self.promoteButton.isHidden = !self.product.user.me
        self.promoteButton.action = { [weak self] in
            self?.closeCard(self?.promote)
        }
        self.sold.layer.cornerRadius = 23.0
        self.sold.isHidden = !self.product.user.me
        self.sold.action = { [weak self] in
            self?.soldPressed()
        }

        self.close.backgroundColor = ShopStyle.card
        self.close.layer.cornerRadius = 20.0
        self.close.action = { [weak self] in
            self?.closeCard(nil)
        }
        self.card.addSubview(self.close)

        self.main.layer.cornerRadius = 25.0
        self.main.action = { [weak self] in
            guard let self else {
                return
            }
            self.closeCard(self.product.user.me ? self.edit : self.message)
        }
        self.card.addSubview(self.main)
        self.other.layer.cornerRadius = 25.0
        self.other.action = { [weak self] in
            self?.otherPressed()
        }
        self.card.addSubview(self.other)
        self.hide.layer.cornerRadius = 25.0
        self.hide.isHidden = !self.product.user.me
        self.hide.action = { [weak self] in
            self?.hidePressed()
        }
        self.card.addSubview(self.hide)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = self.view.bounds.size
        let safe = self.view.safeAreaInsets
        self.shade.frame = self.view.bounds
        let width = min(460.0, size.width - safe.left - safe.right - 24.0)
        let available = size.height - safe.top - safe.bottom - 24.0
        if width <= 0.0 || available <= 0.0 {
            return
        }

        let edge: CGFloat = 8.0
        let left: CGFloat = 20.0
        let textWidth = width - left * 2.0
        let photoHeight = min(width - edge * 2.0, floor(available * 0.5))
        let photoWidth = width - edge * 2.0
        if self.pager.frame.width != photoWidth || self.pager.frame.height != photoHeight {
            self.pager.frame = CGRect(x: edge, y: edge, width: photoWidth, height: photoHeight)
            for (index, photo) in self.photos.enumerated() {
                photo.frame = CGRect(x: photoWidth * CGFloat(index), y: 0.0, width: photoWidth, height: photoHeight)
            }
            self.pager.contentSize = CGSize(width: photoWidth * CGFloat(self.photos.count), height: photoHeight)
        }
        self.place.frame = CGRect(x: floor((width - 60.0) / 2.0), y: edge + photoHeight - 40.0, width: 60.0, height: 28.0)
        self.close.bounds = CGRect(x: 0.0, y: 0.0, width: 40.0, height: 40.0)
        self.close.center = CGPoint(x: width - edge - 28.0, y: edge + 28.0)

        var y = self.pager.frame.maxY + 16.0
        let nameHeight = ceil(self.name.sizeThatFits(CGSize(width: textWidth, height: 10000.0)).height)
        self.name.frame = CGRect(x: left, y: y, width: textWidth, height: nameHeight)
        y += nameHeight + 6.0
        let priceWidth = textWidth - (self.product.sold ? 92.0 : 0.0)
        let priceHeight = ceil(self.price.sizeThatFits(CGSize(width: priceWidth, height: 10000.0)).height)
        self.price.frame = CGRect(x: left, y: y, width: priceWidth, height: priceHeight)
        self.soldLabel.frame = CGRect(x: left + textWidth - 82.0, y: y + floor((priceHeight - 28.0) / 2.0), width: 82.0, height: 28.0)
        y += priceHeight + 12.0
        self.avatar.frame = CGRect(x: left, y: y, width: 32.0, height: 32.0)
        self.seller.frame = CGRect(x: left + 42.0, y: y - 3.0, width: max(0.0, textWidth - 42.0), height: 20.0)
        self.rating.frame = CGRect(x: left + 42.0, y: y + 17.0, width: max(0.0, textWidth - 42.0), height: 18.0)
        self.sellerButton.frame = CGRect(x: left, y: y - 7.0, width: textWidth, height: 46.0)
        y += 32.0 + 16.0
        if !self.product.details.isEmpty {
            let detailsHeight = ceil(self.details.sizeThatFits(CGSize(width: textWidth, height: 100000.0)).height)
            self.details.frame = CGRect(x: left, y: y, width: textWidth, height: detailsHeight)
            y += detailsHeight + 16.0
        } else {
            self.details.frame = CGRect()
        }
        if self.product.user.me {
            let half = floor(textWidth / 2.0)
            self.sold.bounds = CGRect(x: 0.0, y: 0.0, width: half, height: 46.0)
            self.sold.center = CGPoint(x: left - 4.0 + half / 2.0, y: y + 23.0)
            self.promoteButton.bounds = self.sold.bounds
            self.promoteButton.center = CGPoint(x: width - left + 4.0 - half / 2.0, y: y + 23.0)
            y += 46.0 + 16.0
        }

        let footer: CGFloat = 50.0 + 16.0 + 14.0
        let height = min(available, y + footer)
        self.card.bounds = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        self.card.center = CGPoint(x: safe.left + (size.width - safe.left - safe.right) / 2.0, y: safe.top + (size.height - safe.top - safe.bottom) / 2.0)
        self.scroll.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height - footer)
        self.scroll.contentSize = CGSize(width: width, height: y)
        let isMe = self.product.user.me
        let otherWidth: CGFloat = isMe ? 82.0 : 96.0
        let hideWidth: CGFloat = isMe ? otherWidth + 8.0 : 0.0
        let buttonY = height - 16.0 - 50.0
        self.main.bounds = CGRect(x: 0.0, y: 0.0, width: textWidth + 8.0 - otherWidth - hideWidth - 8.0, height: 50.0)
        self.main.center = CGPoint(x: left - 4.0 + self.main.bounds.width / 2.0, y: buttonY + 25.0)
        self.other.bounds = CGRect(x: 0.0, y: 0.0, width: otherWidth, height: 50.0)
        self.other.center = CGPoint(x: width - left + 4.0 - otherWidth / 2.0, y: buttonY + 25.0)
        self.hide.bounds = self.other.bounds
        self.hide.center = CGPoint(x: self.other.center.x - hideWidth, y: buttonY + 25.0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if self.appeared {
            return
        }
        self.appeared = true
        self.view.layoutIfNeeded()
        self.card.transform = self.smallTransform
        UIView.animate(withDuration: 0.15, animations: {
            self.card.alpha = 1.0
        })
        UIView.animate(withDuration: 0.42, delay: 0.0, usingSpringWithDamping: 0.84, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
            self.card.transform = .identity
            self.shade.alpha = 1.0
        }, completion: { _ in
            UIAccessibility.post(notification: .screenChanged, argument: self.name)
        })
    }

    /// Puts the big card over the small one it came from.
    private var smallTransform: CGAffineTransform {
        guard let source = self.source, self.card.bounds.width > 0.0 else {
            return CGAffineTransform(scaleX: 0.9, y: 0.9)
        }
        let place = self.view.convert(source, from: nil)
        let scale = place.width / self.card.bounds.width
        let top = place.minY + self.card.bounds.height * scale / 2.0
        return CGAffineTransform(translationX: place.midX - self.card.center.x, y: top - self.card.center.y).scaledBy(x: scale, y: scale)
    }

    private func closeCard(_ next: (() -> Void)?) {
        if self.closing {
            return
        }
        self.closing = true
        UIView.animate(withDuration: 0.26, delay: 0.0, options: [.curveEaseInOut], animations: {
            self.card.transform = self.smallTransform
            self.shade.alpha = 0.0
        }, completion: { _ in
            self.dismiss(animated: false, completion: {
                next?()
            })
        })
        UIView.animate(withDuration: 0.12, delay: 0.14, options: [], animations: {
            self.card.alpha = 0.0
        }, completion: nil)
    }

    @objc private func shadeTapped() {
        self.closeCard(nil)
    }

    override func accessibilityPerformEscape() -> Bool {
        self.closeCard(nil)
        return true
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === self.scroll && scrollView.contentOffset.y < -60.0 {
            self.closeCard(nil)
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView === self.pager && scrollView.bounds.width > 0.0 {
            let index = Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())
            self.place.text = "\(max(0, min(self.photos.count - 1, index)) + 1) / \(self.photos.count)"
        }
    }

    @objc private func sellerPressed() {
        self.closeCard(self.reviews)
    }

    private func soldPressed() {
        let sold = !self.product.sold
        self.sold.isEnabled = false
        self.flicksController.setProductSold(self.product.id, sold, completion: { [weak self, product = self.product, changed = self.changed] error in
            if error == nil {
                product.sold = sold
                changed?()
            }
            guard let self, !self.closing else {
                return
            }
            self.sold.isEnabled = true
            let text: String
            if let error {
                text = FlicksController.errorText(error)
            } else {
                self.sold.setTitle(sold ? "Back in stock" : "Mark as sold out", for: .normal)
                self.soldLabel.isHidden = !sold
                self.view.setNeedsLayout()
                text = sold ? "Marked as sold out" : "Back in stock"
            }
            flicksToast(text, in: self.view, bottom: self.view.safeAreaInsets.bottom)
        })
    }

    private func otherPressed() {
        if self.product.user.me {
            self.present(flicksConfirm(title: "Delete product?", text: "It will be gone from your shop.", button: "Delete", action: { [weak self] in
                self?.delete()
            }), animated: true, completion: nil)
            return
        }
        let sheet = UIAlertController(title: "Report product", message: nil, preferredStyle: .actionSheet)
        for reason in ["Spam or fraud", "Forbidden goods", "Nudity", "Something else"] {
            sheet.addAction(UIAlertAction(title: reason, style: .default, handler: { [weak self] _ in
                self?.report(reason)
            }))
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = self.other
        self.present(sheet, animated: true, completion: nil)
    }

    private func hidePressed() {
        let hidden = !self.product.hidden
        self.hide.isEnabled = false
        self.flicksController.setProductHidden(self.product.id, hidden, completion: { [weak self, product = self.product, changed = self.changed] error in
            if error == nil {
                product.hidden = hidden
                changed?()
            }
            guard let self, !self.closing else {
                return
            }
            self.hide.isEnabled = true
            let text: String
            if let error {
                text = FlicksController.errorText(error)
            } else {
                self.hide.setTitle(hidden ? "Show" : "Hide", for: .normal)
                text = hidden ? "Hidden. Only you can see it now." : "Everyone can see it on your profile again."
            }
            flicksToast(text, in: self.view, bottom: self.view.safeAreaInsets.bottom)
        })
    }

    private func delete() {
        self.other.isEnabled = false
        self.flicksController.deleteProduct(self.product.id, completion: { [weak self, removed = self.removed] error in
            if let self, !self.closing {
                self.finished(error, text: "Deleted")
            } else if error == nil {
                removed?("Deleted")
            }
        })
    }

    private func report(_ reason: String) {
        self.other.isEnabled = false
        self.flicksController.request("POST", "/v1/products/\(self.product.id)/report", ["reason": reason], completion: { [weak self, removed = self.removed] json, error in
            let text = "Thank you. We will look at it."
            if let self, !self.closing {
                self.finished(json == nil ? error ?? "server" : nil, text: text)
            } else if json != nil {
                removed?(text)
            }
        })
    }

    private func finished(_ error: String?, text: String) {
        self.other.isEnabled = true
        if let error {
            flicksToast(FlicksController.errorText(error), in: self.view, bottom: self.view.safeAreaInsets.bottom)
            return
        }
        let removed = self.removed
        self.closeCard({
            removed?(text)
        })
    }
}
