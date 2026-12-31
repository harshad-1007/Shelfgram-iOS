import Foundation
import UIKit

/// Something somebody offers in the shop of their profile.
final class ShopProduct {
    let id: String
    let number: Int64
    let name: String
    let price: String
    let details: String
    let photo: String
    var likes: Int
    var liked: Bool
    let user: FlickAuthor

    init(_ json: [String: Any]) {
        self.id = json["id"] as? String ?? ""
        self.number = (json["n"] as? NSNumber)?.int64Value ?? 0
        self.name = json["name"] as? String ?? ""
        self.price = json["price"] as? String ?? ""
        self.details = json["description"] as? String ?? ""
        self.photo = json["photo"] as? String ?? ""
        self.likes = (json["likes"] as? NSNumber)?.intValue ?? 0
        self.liked = (json["liked"] as? NSNumber)?.boolValue ?? false
        self.user = FlickAuthor(json["user"] as? [String: Any] ?? [:])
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

/// The heart on a photo.
final class ShopHeartButton: UIButton {
    var action: (() -> Void)?
    private let circle = UIView()
    private let icon = UIImageView()
    private var side: CGFloat = 0.0
    private var liked: Bool?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.circle.backgroundColor = ShopStyle.card
        self.circle.isUserInteractionEnabled = false
        self.icon.isUserInteractionEnabled = false
        self.icon.contentMode = .center
        self.addSubview(self.circle)
        self.addSubview(self.icon)
        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `side` is the circle's; the button itself may be larger, to be easy to hit.
    func set(liked: Bool, side: CGFloat) {
        if self.liked != liked || self.side != side {
            self.liked = liked
            self.side = side
            self.icon.image = (liked ? FlicksIcon.heartFilled : FlicksIcon.heart).image(size: floor(side * 0.62))
            self.icon.tintColor = liked ? flicksOrange : .white
        }
        self.accessibilityLabel = liked ? "Unlike" : "Like"
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.circle.bounds = CGRect(x: 0.0, y: 0.0, width: self.side, height: self.side)
        self.circle.center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        self.circle.layer.cornerRadius = self.side / 2.0
        self.icon.frame = self.bounds
    }

    @objc private func pressed() {
        UIView.animate(withDuration: 0.12, animations: {
            self.icon.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        }, completion: { _ in
            UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
                self.icon.transform = .identity
            }, completion: nil)
        })
        self.action?()
    }
}

/// The small card of a product: photo with a heart, name, a line of text, price and a bag.
final class ShopCardView: UIView {
    /// height / width
    static let ratio: CGFloat = 427.0 / 298.0

    let photo = FlicksImageView()
    let heart = ShopHeartButton(frame: CGRect())
    private let name = flicksLabel(15.0, .medium)
    private let subtitle = flicksLabel(11.0, color: ShopStyle.gray)
    private let price = flicksLabel(22.0, .semibold)
    private let bag = UIView()
    private let bagIcon = UIImageView()
    private var liked = false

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
        for view in [self.photo, self.name, self.subtitle, self.price, self.bag, self.heart] as [UIView] {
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
        self.liked = product.liked
        self.heart.set(liked: product.liked, side: self.heartSide)
        self.setNeedsLayout()
    }

    private var scale: CGFloat {
        return self.bounds.width / 298.0
    }

    private var heartSide: CGFloat {
        return max(28.0, floor(41.0 * self.scale))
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

        let heartSide = self.heartSide
        self.heart.set(liked: self.liked, side: heartSide)
        let touch: CGFloat = 44.0
        let heartCenter = CGPoint(x: self.photo.frame.maxX - 6.0 * scale - heartSide / 2.0, y: self.photo.frame.minY + 6.0 * scale + heartSide / 2.0)
        self.heart.bounds = CGRect(x: 0.0, y: 0.0, width: touch, height: touch)
        self.heart.center = heartCenter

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
