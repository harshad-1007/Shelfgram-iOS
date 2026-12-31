import Foundation
import UIKit
import Display
import AccountContext

/// All that is for those who make Flicks or sell, in one place.
final class FlicksToolsScreen: FlicksPageScreen {
    private let rows: UIStackView

    init(context: AccountContext) {
        self.rows = flicksStack(.vertical, spacing: 0.0, alignment: .fill, [])
        super.init(context: context, title: "Creator Tools")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setupPage() {
        let context = self.context
        self.add(.stats, "Creator stats", "Views, watch time, new followers", {
            return FlicksStatsScreen(context: context)
        })
        self.add(.seller, "Seller plan", "For those who sell more.", {
            return ShelfPlanScreen(context: context, seller: true)
        })
        self.add(.reviews, "Reviews", "What buyers say about you", {
            return ShopReviewsScreen(context: context, userId: FlicksController.get(context).userId)
        })
        self.page.addSubview(self.rows)
    }

    private func add(_ icon: FlicksRowIcon, _ title: String, _ text: String, _ screen: @escaping () -> FlicksPageScreen) {
        let button = FlicksButton(frame: CGRect())
        button.accessibilityLabel = title + ", " + text
        button.action = { [weak self] in
            self?.push(screen())
        }
        let image = UIImageView(image: icon.image())
        flicksFixSize(image, 30.0, 30.0)
        let name = flicksLabel(17.0, color: self.colors.text)
        name.text = title
        let more = flicksLabel(14.0, color: self.colors.gray)
        more.text = text
        let row = flicksStack(.horizontal, spacing: 16.0, alignment: .center, [image, flicksStack(.vertical, spacing: 2.0, alignment: .leading, [name, more])])
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(row)
        NSLayoutConstraint.activate([
            button.heightAnchor.constraint(equalToConstant: 64.0),
            row.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16.0),
            row.trailingAnchor.constraint(lessThanOrEqualTo: button.trailingAnchor, constant: -16.0),
            row.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
        self.rows.addArrangedSubview(button)
    }

    override func layoutPage() {
        self.rows.frame = CGRect(x: 0.0, y: 8.0, width: self.page.bounds.width, height: 64.0 * CGFloat(self.rows.arrangedSubviews.count))
    }
}
