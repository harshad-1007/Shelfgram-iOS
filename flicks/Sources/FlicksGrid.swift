import Foundation
import UIKit
import AccountContext

private final class FlicksGridCell: UICollectionViewCell {
    let cover = FlicksImageView()
    private let shade = CAGradientLayer()
    private let icon = UIImageView(image: FlicksIcon.play.image(size: 14.0))
    private let count = flicksLabel(12.0, .semibold, shadow: true)

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.backgroundColor = UIColor(white: 0.5, alpha: 0.25)
        self.contentView.clipsToBounds = true
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.contentView.addSubview(self.cover)
        self.shade.colors = [UIColor(white: 0.0, alpha: 0.0).cgColor, UIColor(white: 0.0, alpha: 0.5).cgColor]
        self.contentView.layer.addSublayer(self.shade)
        self.icon.tintColor = .white
        self.contentView.addSubview(self.icon)
        self.contentView.addSubview(self.count)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ flick: Flick) {
        self.cover.set(FlicksController.url(flick.cover))
        let ready = flick.status == "ready"
        self.icon.isHidden = !ready
        self.count.text = ready ? flicksNumber(flick.views) : "Processing…"
        self.isAccessibilityElement = true
        self.accessibilityLabel = flick.caption.isEmpty ? "Flick" : flick.caption
        self.accessibilityTraits = .button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = self.contentView.bounds.size
        self.cover.frame = self.contentView.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.shade.frame = CGRect(x: 0.0, y: size.height - 50.0, width: size.width, height: 50.0)
        CATransaction.commit()
        self.icon.frame = CGRect(x: 6.0, y: size.height - 21.0, width: 14.0, height: 14.0)
        self.count.frame = CGRect(x: 22.0, y: size.height - 23.0, width: max(0.0, size.width - 26.0), height: 18.0)
    }
}

/// Covers in three columns: somebody's Flicks, or the saved ones.
final class FlicksGridView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    enum Source {
        case author(Int64)
        case saved
    }

    var open: (([Flick], Int) -> Void)?
    var header: UIView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let header = self.header {
                self.list.addSubview(header)
            }
        }
    }
    var headerHeight: CGFloat = 0.0
    var insets = UIEdgeInsets()

    private(set) var source: Source
    private let flicksController: FlicksController
    private let list: UICollectionView
    private let empty: UILabel
    private var flicks: [Flick] = []
    private var more = false
    private var loading = false
    private var request = 0

    init(context: AccountContext, source: Source) {
        self.source = source
        self.flicksController = FlicksController.get(context)
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 2.0
        layout.minimumInteritemSpacing = 2.0
        self.list = UICollectionView(frame: CGRect(), collectionViewLayout: layout)
        self.empty = flicksLabel(15.0, color: FlicksColors(context).gray)
        super.init(frame: CGRect())
        self.list.backgroundColor = .clear
        self.list.contentInsetAdjustmentBehavior = .never
        self.list.alwaysBounceVertical = true
        self.list.dataSource = self
        self.list.delegate = self
        self.list.register(FlicksGridCell.self, forCellWithReuseIdentifier: "cover")
        self.addSubview(self.list)
        self.empty.numberOfLines = 0
        self.empty.textAlignment = .center
        self.list.addSubview(self.empty)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ source: Source) {
        self.source = source
        self.flicks = []
        self.loading = false
        self.list.reloadData()
        self.load(fromStart: true)
    }

    func load(fromStart: Bool) {
        if self.loading && !fromStart {
            return
        }
        self.loading = true
        self.request += 1
        let request = self.request
        if self.flicks.isEmpty {
            self.empty.text = "Loading…"
        }
        let done: ([Flick]?, Bool, String) -> Void = { [weak self] flicks, more, error in
            guard let self, self.request == request else {
                return
            }
            self.loading = false
            if let flicks {
                self.flicks = fromStart ? flicks : self.flicks + flicks
                self.more = more
                self.list.reloadData()
                if case .saved = self.source {
                    self.empty.text = self.flicks.isEmpty ? "Flicks you save show up here." : ""
                } else {
                    self.empty.text = self.flicks.isEmpty ? "No Flicks here yet" : ""
                }
            } else {
                self.empty.text = self.flicks.isEmpty ? FlicksController.errorText(error) : ""
            }
            self.setNeedsLayout()
        }
        switch self.source {
        case let .author(id):
            self.flicksController.loadUserFlicks(id, before: fromStart ? nil : self.flicks.last?.created, completion: done)
        case .saved:
            self.flicksController.loadSaved(offset: fromStart ? 0 : self.flicks.count, completion: done)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if self.list.frame != self.bounds {
            self.list.frame = self.bounds
            self.list.collectionViewLayout.invalidateLayout()
        }
        let top = self.insets.top + self.headerHeight
        if self.list.contentInset.top != top || self.list.contentInset.bottom != self.insets.bottom {
            let atTop = self.list.contentOffset.y <= -self.list.contentInset.top
            self.list.contentInset = UIEdgeInsets(top: top, left: 0.0, bottom: self.insets.bottom, right: 0.0)
            if atTop {
                self.list.contentOffset = CGPoint(x: 0.0, y: -top)
            }
        }
        self.header?.frame = CGRect(x: 0.0, y: -self.headerHeight, width: self.bounds.width, height: self.headerHeight)
        self.empty.frame = CGRect(x: 24.0, y: 24.0, width: max(0.0, self.bounds.width - 48.0), height: 80.0)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.flicks.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cover", for: indexPath)
        (cell as? FlicksGridCell)?.bind(self.flicks[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let columns = max(3.0, floor(collectionView.bounds.width / 200.0))
        let width = max(1.0, floor((collectionView.bounds.width - 2.0 * (columns - 1.0)) / columns))
        return CGSize(width: width, height: floor(width * 1.5))
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let flick = self.flicks[indexPath.item]
        let ready = self.flicks.filter { $0.status == "ready" }
        if let index = ready.firstIndex(where: { $0 === flick }) {
            self.open?(ready, index)
        }
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if self.more && !self.loading && indexPath.item > self.flicks.count - 9 {
            self.load(fromStart: false)
        }
    }
}
