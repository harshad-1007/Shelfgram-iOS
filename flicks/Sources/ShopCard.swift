import Foundation
import UIKit

/// Something somebody offers in the shop of their profile.
final class ShopProduct {
    let id: String
    let number: Int64
    let name: String
    let price: String
    let details: String
    /// All of them, the first one is on the card.
    let photos: [String]
    var sold: Bool
    /// Only its owner still sees it.
    var hidden: Bool
    let user: FlickAuthor

    init(_ json: [String: Any]) {
        self.id = json["id"] as? String ?? ""
        self.number = (json["n"] as? NSNumber)?.int64Value ?? 0
        self.name = json["name"] as? String ?? ""
        self.price = json["price"] as? String ?? ""
        self.details = json["description"] as? String ?? ""
        let first = json["photo"] as? String ?? ""
        let photos = json["photos"] as? [String] ?? []
        self.photos = photos.isEmpty ? [first] : photos
        self.sold = (json["sold"] as? NSNumber)?.boolValue ?? false
        self.hidden = (json["hidden"] as? NSNumber)?.boolValue ?? false
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? [:])
    }

    /// The first photo.
    var photo: String {
        return self.photos.first ?? ""
    }

    /// The small line under the name.
    var subtitle: String {
        let first = self.details.components(separatedBy: "\n").first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        return first ?? self.user.name
    }
}

/// The colours of a product card, the same in light and dark.
enum ShopStyle {
    static let card = UIColor(red: 0.165, green: 0.165, blue: 0.165, alpha: 1.0)
    static let photo = UIColor(red: 0.933, green: 0.933, blue: 0.933, alpha: 1.0)
    static let button = UIColor(red: 0.961, green: 0.961, blue: 0.961, alpha: 1.0)
    static let gray = UIColor(white: 1.0, alpha: 0.72)
}

/// The small card of a product: photo, name, a line of text, price and a bag.
final class ShopCardView: UIView {
    /// height / width
    static let ratio: CGFloat = 427.0 / 298.0

    let photo = FlicksImageView()
    private let badge = flicksLabel(12.0, .semibold)
    private let name = flicksLabel(15.0, .medium)
    private let subtitle = flicksLabel(11.0, color: ShopStyle.gray)
    private let price = flicksLabel(22.0, .semibold)
    private let bag = UIView()
    private let bagIcon = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = ShopStyle.card
        self.layer.cornerCurve = .continuous
        self.layer.shadowColor = UIColor.black.cgColor
        self.layer.shadowOpacity = 0.22
        self.layer.shadowRadius = 10.0
        self.layer.shadowOffset = CGSize(width: 0.0, height: 5.0)
        self.photo.backgroundColor = ShopStyle.photo
        self.photo.contentMode = .scaleAspectFill
        self.photo.clipsToBounds = true
        self.photo.layer.cornerCurve = .continuous
        self.price.adjustsFontSizeToFitWidth = true
        self.price.minimumScaleFactor = 0.5
        self.bag.backgroundColor = ShopStyle.button
        self.bag.layer.cornerCurve = .continuous
        self.bag.isUserInteractionEnabled = false
        self.bagIcon.contentMode = .center
        self.bagIcon.tintColor = ShopStyle.card
        self.bag.addSubview(self.bagIcon)
        self.badge.textAlignment = .center
        self.badge.backgroundColor = ShopStyle.card
        self.badge.layer.cornerRadius = 12.0
        self.badge.clipsToBounds = true
        self.badge.isHidden = true
        for view in [self.photo, self.name, self.subtitle, self.price, self.bag, self.badge] as [UIView] {
            self.addSubview(view)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ product: ShopProduct) {
        self.photo.set(FlicksController.url(product.photo))
        self.name.text = product.name
        self.subtitle.text = product.subtitle
        self.price.text = product.price
        self.badge.text = product.hidden ? "Hidden" : "Sold out"
        self.badge.isHidden = !product.hidden && !product.sold
        for view in [self.photo, self.name, self.subtitle, self.price, self.bag] as [UIView] {
            view.alpha = product.hidden ? 0.45 : 1.0
        }
        if product.sold && !product.hidden {
            self.photo.alpha = 0.5
        }
        self.setNeedsLayout()
    }

    private var scale: CGFloat {
        return self.bounds.width / 298.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = self.scale
        if scale <= 0.0 {
            return
        }
        let size = self.bounds.size
        let edge = max(5.0, 8.0 * scale)
        self.layer.cornerRadius = 34.0 * scale
        self.layer.shadowPath = UIBezierPath(roundedRect: self.bounds, cornerRadius: 34.0 * scale).cgPath
        self.photo.frame = CGRect(x: edge, y: edge, width: size.width - edge * 2.0, height: floor(256.0 * scale))
        self.photo.layer.cornerRadius = 34.0 * scale - edge

        self.badge.frame = CGRect(x: self.photo.frame.minX + 8.0, y: self.photo.frame.minY + 8.0, width: 70.0, height: 24.0)

        let left = 17.0 * scale
        self.name.font = UIFont.systemFont(ofSize: max(14.0, 25.0 * scale), weight: .medium)
        self.subtitle.font = UIFont.systemFont(ofSize: max(11.0, 17.0 * scale))
        self.price.font = UIFont.systemFont(ofSize: max(20.0, 41.0 * scale), weight: .semibold)
        let nameHeight = ceil(self.name.font.lineHeight)
        self.name.frame = CGRect(x: left, y: self.photo.frame.maxY + 7.0 * scale, width: size.width - left * 2.0, height: nameHeight)
        self.subtitle.frame = CGRect(x: left, y: self.name.frame.maxY, width: size.width - left * 2.0, height: ceil(self.subtitle.font.lineHeight))

        let bagSide = floor(68.0 * scale)
        let bagEdge = max(6.0, 9.0 * scale)
        self.bag.frame = CGRect(x: size.width - bagEdge - bagSide, y: size.height - bagEdge - bagSide - 2.0 * scale, width: bagSide, height: bagSide)
        self.bag.layer.cornerRadius = 23.0 * scale
        self.bagIcon.frame = self.bag.bounds
        let iconSize = floor(bagSide * 0.56)
        if self.bagIcon.image?.size.width != iconSize {
            self.bagIcon.image = FlicksIcon.bag.image(size: iconSize)
        }
        let priceHeight = ceil(self.price.font.lineHeight)
        self.price.frame = CGRect(x: left, y: self.bag.frame.midY - floor(priceHeight / 2.0), width: max(0.0, self.bag.frame.minX - left - 6.0), height: priceHeight)
    }
}
