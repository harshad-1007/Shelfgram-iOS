import Foundation
import UIKit
import Display
import AccountContext

/// A page with a list that grows as one scrolls, and maybe something above it.
class FlicksTableScreen: FlicksPageScreen, UITableViewDataSource, UITableViewDelegate {
    let flicksController: FlicksController
    let table = UITableView(frame: CGRect(), style: .plain)
    private let refresh = UIRefreshControl()
    private let empty: UILabel
    private var more = false
    private var loading = false

    override init(context: AccountContext, title: String) {
        self.flicksController = FlicksController.get(context)
        self.empty = flicksLabel(15.0, color: FlicksColors(context).gray)
        super.init(context: context, title: title)
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: what a page fills in

    var count: Int {
        return 0
    }

    var emptyText: String {
        return ""
    }

    /// Stands above the rows; its height is asked for the width.
    var header: UIView? {
        return nil
    }

    func headerHeight(_ width: CGFloat) -> CGFloat {
        return 0.0
    }

    /// Asks for the next rows, or for all anew, and puts them into the page's own list.
    func fetch(fromStart: Bool, completion: @escaping (_ done: Bool, _ more: Bool, _ error: String) -> Void) {
    }

    func cell(_ index: Int) -> UITableViewCell {
        return UITableViewCell()
    }

    func open(row index: Int) {
    }

    // MARK: the list

    override func setupPage() {
        self.table.backgroundColor = .clear
        self.table.separatorStyle = .none
        self.table.rowHeight = UITableView.automaticDimension
        self.table.estimatedRowHeight = 70.0
        self.table.contentInsetAdjustmentBehavior = .never
        self.table.dataSource = self
        self.table.delegate = self
        self.refresh.tintColor = flicksOrange
        self.refresh.addTarget(self, action: #selector(self.refreshPulled), for: .valueChanged)
        self.table.refreshControl = self.refresh
        self.page.addSubview(self.table)
        self.empty.textAlignment = .center
        self.empty.numberOfLines = 0
        self.empty.isUserInteractionEnabled = false
        self.table.addSubview(self.empty)
        self.load(fromStart: true)
    }

    override func layoutPage() {
        let width = self.page.bounds.width
        self.table.frame = self.page.bounds
        self.table.contentInset = self.pageInsets
        var top: CGFloat = 0.0
        if let header = self.header, width > 0.0 {
            top = self.headerHeight(width)
            if header.frame.size != CGSize(width: width, height: top) || self.table.tableHeaderView !== header {
                header.frame = CGRect(x: 0.0, y: 0.0, width: width, height: top)
                self.table.tableHeaderView = header
            }
        }
        self.empty.frame = CGRect(x: 32.0, y: top + 24.0, width: max(0.0, width - 64.0), height: 70.0)
    }

    @objc private func refreshPulled() {
        self.load(fromStart: true)
    }

    func load(fromStart: Bool) {
        if self.loading {
            self.refresh.endRefreshing()
            return
        }
        self.loading = true
        self.empty.text = self.count == 0 ? "Loading…" : ""
        self.fetch(fromStart: fromStart, completion: { [weak self] done, more, error in
            guard let self else {
                return
            }
            self.loading = false
            self.refresh.endRefreshing()
            if done {
                self.more = more
                self.empty.text = self.count == 0 ? self.emptyText : ""
            } else {
                // not again at once after a failure: that would go on without end
                self.more = false
                if self.count == 0 {
                    self.empty.text = FlicksController.errorText(error) + "\nPull down to try again"
                } else {
                    self.toast(FlicksController.errorText(error))
                }
            }
            self.layoutPage()
            self.table.reloadData()
        })
    }

    /// Rows were taken out by the page itself.
    func rowsChanged() {
        self.empty.text = self.count == 0 ? self.emptyText : ""
        self.table.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        return self.cell(indexPath.row)
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if self.more && indexPath.row > self.count - 8 {
            self.load(fromStart: false)
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        self.open(row: indexPath.row)
    }
}

/// Puts `view` into a cell with a distance to its edges.
func flicksFill(_ cell: UITableViewCell, _ view: UIView, insets: UIEdgeInsets) {
    view.translatesAutoresizingMaskIntoConstraints = false
    cell.contentView.addSubview(view)
    let bottom = view.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -insets.bottom)
    bottom.priority = UILayoutPriority(999.0)
    NSLayoutConstraint.activate([
        view.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: insets.top),
        view.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: insets.left),
        view.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -insets.right),
        bottom
    ])
}

func flicksFixSize(_ view: UIView, _ width: CGFloat, _ height: CGFloat) {
    view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
        view.widthAnchor.constraint(equalToConstant: width),
        view.heightAnchor.constraint(equalToConstant: height)
    ])
}

func flicksStack(_ axis: NSLayoutConstraint.Axis, spacing: CGFloat, alignment: UIStackView.Alignment, _ views: [UIView]) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = axis
    stack.spacing = spacing
    stack.alignment = alignment
    return stack
}
