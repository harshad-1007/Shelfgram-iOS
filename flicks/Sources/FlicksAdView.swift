import Foundation
import UIKit
import TelegramPresentationData

/// A promoted product, or an ad by the owner of Shelfgram, in place of a video.
final class FlicksAdView: UIView {
    var open: (() -> Void)?
    var removeAds: (() -> Void)?

    let picture = FlicksImageView()
    private let label = flicksLabel(12.0, .semibold)
    private let title = flicksLabel(24.0, .semibold)
    private let price = flicksLabel(22.0, .semibold)
    private let line = flicksLabel(15.0, color: UIColor(white: 1.0, alpha: 0.8))
    private let button = FlicksButton.text("", size: 16.0, background: shelfgramFillColor)
    private let remove = FlicksButton.text("Remove ads", size: 14.0, color: UIColor(white: 1.0, alpha: 0.7))
    private var bottomInset: CGFloat = 0.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = .black
        self.label.text = "Promoted"
        self.label.textAlignment = .center
        self.label.backgroundColor = UIColor(white: 1.0, alpha: 0.2)
        self.label.layer.cornerRadius = 12.0
        self.label.clipsToBounds = true
        self.picture.backgroundColor = UIColor(white: 0.11, alpha: 1.0)
        self.picture.contentMode = .scaleAspectFill
        self.picture.clipsToBounds = true
        self.picture.layer.cornerRadius = 26.0
        self.picture.layer.cornerCurve = .continuous
        self.title.numberOfLines = 2
        self.line.numberOfLines = 3
        self.button.layer.cornerRadius = 25.0
        self.button.titleLabel?.lineBreakMode = .byTruncatingTail
        self.button.action = { [weak self] in
            self?.open?()
        }
        self.remove.action = { [weak self] in
            self?.removeAds?()
        }
        for view in [self.picture, self.title] as [UIView] {
            view.isUserInteractionEnabled = true
            view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
        }
        for view in [self.label, self.picture, self.title, self.price, self.line, self.button, self.remove] as [UIView] {
            self.addSubview(view)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.open?()
    }

    func bind(_ flick: Flick, bottomInset: CGFloat) {
        self.bottomInset = bottomInset
        if let product = flick.product {
            self.picture.set(FlicksController.url(product.photo))
            self.title.text = product.name
            self.price.text = product.price
            self.line.text = product.user.name + "\n" + product.user.ratingText
            self.button.setTitle("View product", for: .normal)
        } else {
            self.picture.set(FlicksController.url(flick.cover))
            self.title.text = flick.title
            self.price.text = nil
            self.line.text = flick.text
            self.button.setTitle(flick.button, for: .normal)
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = self.bounds.size
        let left: CGFloat = 20.0
        let width = size.width - left * 2.0
        guard width > 0.0, size.height > 0.0 else {
            return
        }
        // from the bottom up, the picture takes what is left
        var y = size.height - self.bottomInset - 8.0 - 44.0
        self.remove.frame = CGRect(x: left, y: y, width: width, height: 44.0)
        y -= 50.0 + 2.0
        self.button.bounds = CGRect(x: 0.0, y: 0.0, width: width, height: 50.0)
        self.button.center = CGPoint(x: size.width / 2.0, y: y + 25.0)
        y -= 16.0
        for (label, gap) in [(self.line, CGFloat(6.0)), (self.price, CGFloat(4.0)), (self.title, CGFloat(16.0))] {
            let height = (label.text ?? "").isEmpty ? 0.0 : ceil(label.sizeThatFits(CGSize(width: width, height: 1000.0)).height)
            y -= height
            label.frame = CGRect(x: left, y: y, width: width, height: height)
            y -= height > 0.0 ? gap : 0.0
        }
        // under the buttons at the top of the page
        let top = self.safeTop + 58.0
        self.label.frame = CGRect(x: left, y: top, width: 82.0, height: 24.0)
        self.picture.frame = CGRect(x: left, y: top + 36.0, width: width, height: max(0.0, y - top - 36.0))
    }

    private var safeTop: CGFloat {
        return max(20.0, self.window?.safeAreaInsets.top ?? 0.0)
    }
}
