import Foundation
import UIKit
import Display
import AccountContext
import UIKitRuntimeUtils

/// How one Flick, or all of a person's, did.
final class FlickStats {
    struct Day {
        let time: Int64
        /// Views, likes and new followers.
        let values: [Int]
    }

    let views: Int
    let watched: Int64
    let average: Int64
    let finished: Int
    let likes: Int
    let comments: Int
    let saves: Int
    let followers: Int
    let days: [Day]

    init(_ json: [String: Any]) {
        self.views = Int(flicksInteger(json["views"]))
        self.watched = flicksInteger(json["watched_ms"])
        self.average = flicksInteger(json["average_ms"])
        self.finished = Int(flicksInteger(json["finished"]))
        self.likes = Int(flicksInteger(json["likes"]))
        self.comments = Int(flicksInteger(json["comments"]))
        self.saves = Int(flicksInteger(json["saves"]))
        self.followers = Int(flicksInteger(json["followers"]))
        let line = json["line"] as? [[String: Any]] ?? []
        self.days = line.map { day in
            return Day(time: flicksInteger(day["time"]), values: [Int(flicksInteger(day["views"])), Int(flicksInteger(day["likes"])), Int(flicksInteger(day["followers"]))])
        }
    }

    /// 42 s, 12 min, 3.4 h
    static func time(_ milliseconds: Int64) -> String {
        let seconds = Double(milliseconds) / 1000.0
        if seconds < 60.0 {
            return seconds > 0.0 && seconds < 10.0 ? String(format: "%.1f s", seconds) : "\(Int(seconds.rounded())) s"
        }
        if seconds < 3600.0 {
            return "\(Int((seconds / 60.0).rounded())) min"
        }
        return seconds < 36000.0 ? String(format: "%.1f h", seconds / 3600.0) : flicksNumber(Int((seconds / 3600.0).rounded())) + " h"
    }

    fileprivate static func day(_ time: Int64) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: Date(timeIntervalSince1970: Double(time)))
    }
}

/// What a Flick says, or when it was posted.
private func flicksTitle(_ flick: Flick) -> String {
    return flick.caption.isEmpty ? "Flick, " + flicksAge(flick.created) : flick.caption.replacingOccurrences(of: "\n", with: " ")
}

/// A creator's own numbers: all together for some days, then each Flick.
final class FlicksStatsScreen: FlicksTableScreen {
    private var flicks: [Flick] = []
    private let head: FlicksStatsHeader

    init(context: AccountContext) {
        self.head = FlicksStatsHeader(colors: FlicksColors(context))
        super.init(context: context, title: "Creator stats")
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var count: Int {
        return self.flicks.count
    }

    override var emptyText: String {
        return "No Flicks here yet"
    }

    override var header: UIView? {
        return self.head
    }

    override func headerHeight(_ width: CGFloat) -> CGFloat {
        return self.head.height(width)
    }

    override func setupPage() {
        self.table.register(FlicksStatsCell.self, forCellReuseIdentifier: "flick")
        self.head.changed = { [weak self] in
            self?.loadHead()
        }
        super.setupPage()
    }

    private func loadHead() {
        let days = self.head.days
        self.flicksController.loadStats(days: days, completion: { [weak self] stats, error in
            guard let self, self.head.days == days else {
                return // another period was tapped meanwhile
            }
            if let stats {
                self.head.set(stats)
            } else if self.count > 0 {
                self.toast(FlicksController.errorText(error))
            }
        })
    }

    override func fetch(fromStart: Bool, completion: @escaping (Bool, Bool, String) -> Void) {
        if fromStart {
            self.loadHead()
        }
        self.flicksController.loadFlicksWithStats(before: fromStart ? nil : self.flicks.last?.created, completion: { [weak self] flicks, more, error in
            if let self, let flicks {
                self.flicks = fromStart ? flicks : self.flicks + flicks
            }
            completion(flicks != nil, more, error)
        })
    }

    override func cell(_ index: Int) -> UITableViewCell {
        let cell = self.table.dequeueReusableCell(withIdentifier: "flick", for: IndexPath(row: index, section: 0))
        (cell as? FlicksStatsCell)?.bind(self.flicks[index], colors: self.colors)
        return cell
    }

    override func open(row index: Int) {
        let flick = self.flicks[index]
        if let stats = flick.stats {
            self.push(FlickStatsScreen(context: self.context, flick: flick, stats: stats))
        }
    }
}

private final class FlicksStatsCell: UITableViewCell {
    private let cover = FlicksImageView()
    private let title = flicksLabel(15.0, .semibold)
    private let numbers = flicksLabel(14.0)
    private let more = flicksLabel(13.0)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.cover.layer.cornerRadius = 10.0
        self.cover.backgroundColor = UIColor(white: 0.13, alpha: 1.0)
        flicksFixSize(self.cover, 44.0, 66.0)
        let texts = flicksStack(.vertical, spacing: 3.0, alignment: .leading, [self.title, self.numbers, self.more])
        flicksFill(self, flicksStack(.horizontal, spacing: 14.0, alignment: .center, [self.cover, texts]), insets: UIEdgeInsets(top: 8.0, left: 16.0, bottom: 8.0, right: 16.0))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(_ flick: Flick, colors: FlicksColors) {
        self.cover.set(FlicksController.url(flick.cover))
        self.title.text = flicksTitle(flick)
        self.title.textColor = colors.text
        self.numbers.textColor = colors.text
        self.more.textColor = colors.gray
        if let stats = flick.stats {
            self.numbers.text = "Views \(flicksNumber(stats.views))  ·  Watch time \(FlickStats.time(stats.watched))"
            self.more.text = "New followers \(flicksNumber(stats.followers))  ·  Likes \(flicksNumber(stats.likes))"
        }
    }
}

/// The period, four numbers and the chart.
private final class FlicksStatsHeader: UIView {
    private static let periods = [7, 28, 90]
    private static let names = ["Views", "Likes", "New followers", "Watch time"]

    var changed: (() -> Void)?
    private(set) var days = 28

    private let colors: FlicksColors
    private var periodButtons: [FlicksButton] = []
    private var tiles: [FlicksButton] = []
    private var values: [UILabel] = []
    private var titles: [UILabel] = []
    private let picked: UILabel
    private let chart: FlicksChartView
    private let each: UILabel
    private let hint: UILabel
    private var stats: FlickStats?
    private var metric = 0

    init(colors: FlicksColors) {
        self.colors = colors
        self.picked = flicksLabel(14.0, .semibold, color: colors.text)
        self.chart = FlicksChartView(colors: colors)
        self.each = flicksLabel(17.0, .semibold, color: colors.text)
        self.hint = flicksLabel(13.0, color: colors.gray)
        super.init(frame: CGRect())
        for period in FlicksStatsHeader.periods {
            let button = FlicksButton.text("\(period) days", size: 14.0)
            button.layer.cornerRadius = 17.0
            button.action = { [weak self] in
                self?.days = period
                self?.update()
                self?.changed?()
            }
            self.periodButtons.append(button)
            self.addSubview(button)
        }
        for (index, name) in FlicksStatsHeader.names.enumerated() {
            let tile = FlicksButton(frame: CGRect())
            tile.backgroundColor = colors.field
            tile.layer.cornerRadius = 16.0
            tile.layer.borderColor = flicksOrange.cgColor
            tile.accessibilityLabel = name
            // there is no watch time for each day
            tile.isUserInteractionEnabled = index < 3
            tile.action = { [weak self] in
                self?.metric = index
                self?.update()
            }
            let value = flicksLabel(22.0, .semibold, color: colors.text)
            let title = flicksLabel(13.0, color: colors.gray)
            title.text = name
            tile.addSubview(value)
            tile.addSubview(title)
            self.addSubview(tile)
            self.tiles.append(tile)
            self.values.append(value)
            self.titles.append(title)
        }
        self.chart.picked = { [weak self] index in
            self?.show(index)
        }
        self.each.text = "Your Flicks"
        self.hint.numberOfLines = 0
        self.hint.text = "Views by yourself are not counted. New followers of one Flick are those who tapped Follow on it."
        for view in [self.picked, self.chart, self.each, self.hint] as [UIView] {
            self.addSubview(view)
        }
        self.update()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ stats: FlickStats) {
        self.stats = stats
        self.update()
    }

    private func update() {
        for (index, button) in self.periodButtons.enumerated() {
            let on = FlicksStatsHeader.periods[index] == self.days
            button.backgroundColor = on ? flicksOrange : self.colors.field
            button.setTitleColor(on ? .white : self.colors.text, for: .normal)
        }
        var texts = ["–", "–", "–", "–"]
        if let stats = self.stats {
            texts = [flicksNumber(stats.views), flicksNumber(stats.likes), flicksNumber(stats.followers), FlickStats.time(stats.watched)]
        }
        for (index, tile) in self.tiles.enumerated() {
            self.values[index].text = texts[index]
            tile.accessibilityValue = texts[index]
            tile.layer.borderWidth = index == self.metric ? 1.5 : 0.0
        }
        self.chart.set(self.stats?.days ?? [], metric: self.metric, name: FlicksStatsHeader.names[self.metric])
        self.show(nil)
    }

    private func show(_ index: Int?) {
        let name = FlicksStatsHeader.names[self.metric]
        if let index, let days = self.stats?.days, index < days.count {
            self.picked.text = FlickStats.day(days[index].time) + "  ·  " + name + ": \(days[index].values[self.metric])"
        } else {
            self.picked.text = name
        }
    }

    func height(_ width: CGFloat) -> CGFloat {
        return 444.0 + ceil(self.hint.sizeThatFits(CGSize(width: max(1.0, width - 32.0), height: 200.0)).height) + 8.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = self.bounds.width - 32.0
        if width <= 0.0 {
            return
        }
        for (index, button) in self.periodButtons.enumerated() {
            button.bounds = CGRect(x: 0.0, y: 0.0, width: 84.0, height: 34.0)
            button.center = CGPoint(x: 16.0 + 92.0 * CGFloat(index) + 42.0, y: 25.0)
        }
        let half = floor((width - 10.0) / 2.0)
        for (index, tile) in self.tiles.enumerated() {
            tile.bounds = CGRect(x: 0.0, y: 0.0, width: half, height: 68.0)
            tile.center = CGPoint(x: 16.0 + (half + 10.0) * CGFloat(index % 2) + half / 2.0, y: 56.0 + 78.0 * CGFloat(index / 2) + 34.0)
            self.values[index].frame = CGRect(x: 14.0, y: 10.0, width: half - 28.0, height: 28.0)
            self.titles[index].frame = CGRect(x: 14.0, y: 39.0, width: half - 28.0, height: 18.0)
        }
        self.picked.frame = CGRect(x: 16.0, y: 216.0, width: width, height: 20.0)
        self.chart.frame = CGRect(x: 16.0, y: 240.0, width: width, height: 160.0)
        self.each.frame = CGRect(x: 16.0, y: 416.0, width: width, height: 24.0)
        self.hint.frame = CGRect(x: 16.0, y: 444.0, width: width, height: self.bounds.height - 444.0 - 8.0)
    }
}

/// One bar for each day; a finger on it tells the number.
private final class FlicksChartView: UIView {
    var picked: ((Int) -> Void)?
    private let colors: FlicksColors
    private var days: [FlickStats.Day] = []
    private var metric = 0
    private var top = 2
    private var touched: Int?

    init(colors: FlicksColors) {
        self.colors = colors
        super.init(frame: CGRect())
        self.backgroundColor = .clear
        self.contentMode = .redraw
        // a finger moving right here reads the bars and does not go back
        self.disablesInteractiveTransitionGestureRecognizer = true
        self.isAccessibilityElement = true
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped(_:))))
        // sideways only: up and down moves the page
        let pan = FlicksSidewaysRecognizer(target: self, action: #selector(self.tapped(_:)))
        self.addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ days: [FlickStats.Day], metric: Int, name: String) {
        self.days = days
        self.metric = metric
        self.touched = nil
        let values = days.map { $0.values[metric] }
        let highest = values.max() ?? 0
        // a round number above the highest bar that halves without a rest
        self.top = 2
        var ten = 1
        while self.top < highest {
            for step in [2, 4, 6, 10] where self.top < highest {
                self.top = step * ten
            }
            ten *= 10
        }
        self.accessibilityLabel = name + " for each day, \(values.reduce(0, +)) in all"
        self.setNeedsDisplay()
    }

    private var attributes: [NSAttributedString.Key: Any] {
        return [.font: UIFont.systemFont(ofSize: 11.0), .foregroundColor: self.colors.gray]
    }

    private var left: CGFloat {
        return ceil((flicksNumber(self.top) as NSString).size(withAttributes: self.attributes).width) + 8.0
    }

    override func draw(_ rect: CGRect) {
        let size = self.bounds.size
        let left = self.left
        let above: CGFloat = 8.0
        let base = size.height - 20.0
        let height = base - above
        for step in 0 ..< 3 {
            let y = base - height * CGFloat(step) / 2.0
            self.colors.field.setFill()
            UIRectFill(CGRect(x: left, y: y, width: size.width - left, height: 1.0))
            (flicksNumber(self.top * step / 2) as NSString).draw(at: CGPoint(x: 0.0, y: y - 7.0), withAttributes: self.attributes)
        }
        guard let first = self.days.first, let last = self.days.last else {
            return
        }
        let step = (size.width - left) / CGFloat(self.days.count)
        let width = min(24.0, max(1.0, step - 2.0))
        for (index, day) in self.days.enumerated() where day.values[self.metric] > 0 {
            let bar = max(2.0, height * CGFloat(day.values[self.metric]) / CGFloat(self.top))
            let radius = min(4.0, width / 2.0)
            let faint = self.touched != nil && self.touched != index
            flicksOrange.withAlphaComponent(faint ? 0.35 : 1.0).setFill()
            UIBezierPath(roundedRect: CGRect(x: left + step * CGFloat(index) + (step - width) / 2.0, y: base - bar, width: width, height: bar), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: radius, height: radius)).fill()
        }
        (FlickStats.day(first.time) as NSString).draw(at: CGPoint(x: left, y: size.height - 14.0), withAttributes: self.attributes)
        let end = FlickStats.day(last.time) as NSString
        end.draw(at: CGPoint(x: size.width - end.size(withAttributes: self.attributes).width, y: size.height - 14.0), withAttributes: self.attributes)
    }

    @objc private func tapped(_ recognizer: UIGestureRecognizer) {
        let left = self.left
        let width = self.bounds.width - left
        if self.days.isEmpty || width <= 0.0 {
            return
        }
        let index = max(0, min(self.days.count - 1, Int((recognizer.location(in: self).x - left) / width * CGFloat(self.days.count))))
        if self.touched != index {
            self.touched = index
            self.picked?(index)
            self.setNeedsDisplay()
        }
    }
}

private final class FlicksSidewaysRecognizer: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        self.delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let velocity = self.velocity(in: self.view)
        return abs(velocity.x) > abs(velocity.y)
    }
}

/// All numbers of one Flick.
final class FlickStatsScreen: FlicksPageScreen {
    private let flick: Flick
    private let scroll = UIScrollView()
    private let cover = FlicksImageView()
    private let name: UILabel
    private var rows: [(UILabel, UILabel)] = []

    init(context: AccountContext, flick: Flick, stats: FlickStats) {
        self.flick = flick
        let colors = FlicksColors(context)
        self.name = flicksLabel(17.0, .semibold, color: colors.text)
        super.init(context: context, title: "Statistics")
        let numbers = [
            ("Views", "\(stats.views)"), ("Watch time", FlickStats.time(stats.watched)), ("Average watch time", FlickStats.time(stats.average)), ("Watched to the end", "\(stats.finished)%"),
            ("Likes", "\(stats.likes)"), ("Comments", "\(stats.comments)"), ("Saves", "\(stats.saves)"), ("New followers", "\(stats.followers)")
        ]
        for (title, value) in numbers {
            let left = flicksLabel(16.0, color: colors.gray)
            left.text = title
            let right = flicksLabel(16.0, .semibold, color: colors.text)
            right.text = value
            right.textAlignment = .right
            self.rows.append((left, right))
        }
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setupPage() {
        self.scroll.alwaysBounceVertical = true
        self.scroll.contentInsetAdjustmentBehavior = .never
        self.page.addSubview(self.scroll)
        self.cover.contentMode = .scaleAspectFill
        self.cover.clipsToBounds = true
        self.cover.layer.cornerRadius = 12.0
        self.cover.set(FlicksController.url(self.flick.cover))
        self.scroll.addSubview(self.cover)
        self.name.numberOfLines = 3
        self.name.text = flicksTitle(self.flick)
        self.scroll.addSubview(self.name)
        for (left, right) in self.rows {
            self.scroll.addSubview(left)
            self.scroll.addSubview(right)
        }
    }

    override func layoutPage() {
        let width = self.page.bounds.width
        self.scroll.frame = self.page.bounds
        self.scroll.contentInset = self.pageInsets
        self.cover.frame = CGRect(x: 20.0, y: 8.0, width: 60.0, height: 92.0)
        self.name.frame = CGRect(x: 94.0, y: 8.0, width: max(0.0, width - 114.0), height: 92.0)
        for (index, row) in self.rows.enumerated() {
            let y = 116.0 + 44.0 * CGFloat(index)
            row.0.frame = CGRect(x: 20.0, y: y, width: max(0.0, width - 140.0), height: 44.0)
            row.1.frame = CGRect(x: max(0.0, width - 140.0), y: y, width: 120.0, height: 44.0)
        }
        self.scroll.contentSize = CGSize(width: width, height: 116.0 + 44.0 * CGFloat(self.rows.count) + 16.0)
    }
}
