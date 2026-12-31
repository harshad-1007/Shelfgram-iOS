import Foundation
import UIKit
import Display
import ComponentFlow
import AccountContext

/// The switch over Saved Messages: messages or Flicks.
public final class FlicksSavedSwitchComponent: Component {
    public let text: UIColor
    public let showsFlicks: Bool
    public let selected: (Bool) -> Void

    public init(text: UIColor, showsFlicks: Bool, selected: @escaping (Bool) -> Void) {
        self.text = text
        self.showsFlicks = showsFlicks
        self.selected = selected
    }

    public static func ==(lhs: FlicksSavedSwitchComponent, rhs: FlicksSavedSwitchComponent) -> Bool {
        return lhs.text == rhs.text && lhs.showsFlicks == rhs.showsFlicks
    }

    public final class View: UIView {
        private let pill = UIView()
        private let buttons = [FlicksButton.text("Saved Messages", size: 14.0), FlicksButton.text("Saved Flicks", size: 14.0)]
        private var selected: ((Bool) -> Void)?

        override public init(frame: CGRect) {
            super.init(frame: frame)
            self.pill.isUserInteractionEnabled = false
            self.addSubview(self.pill)
            for i in 0 ..< self.buttons.count {
                self.buttons[i].action = { [weak self] in
                    self?.selected?(i == 1)
                }
                self.addSubview(self.buttons[i])
            }
        }

        required public init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func update(component: FlicksSavedSwitchComponent, availableSize: CGSize, transition: ComponentTransition) -> CGSize {
            self.selected = component.selected
            let size = CGSize(width: availableSize.width, height: 40.0)
            let half = floor(size.width / 2.0)
            let index = component.showsFlicks ? 1 : 0
            for i in 0 ..< self.buttons.count {
                self.buttons[i].setTitleColor(i == index ? component.text : component.text.withAlphaComponent(0.6), for: .normal)
                self.buttons[i].bounds = CGRect(x: 0.0, y: 0.0, width: half, height: size.height)
                self.buttons[i].center = CGPoint(x: half * CGFloat(i) + half / 2.0, y: size.height / 2.0)
                self.buttons[i].accessibilityTraits = i == index ? [.button, .selected] : .button
            }
            self.pill.backgroundColor = component.text.withAlphaComponent(0.1)
            self.pill.layer.cornerRadius = 16.0
            transition.setFrame(view: self.pill, frame: CGRect(x: half * CGFloat(index) + 4.0, y: 4.0, width: half - 8.0, height: 32.0))
            return size
        }
    }

    public func makeView() -> View {
        return View(frame: CGRect())
    }

    public func update(view: View, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
        return view.update(component: self, availableSize: availableSize, transition: transition)
    }
}

/// The saved Flicks over the chat with oneself.
public final class FlicksSavedView: UIView {
    private let grid: FlicksGridView
    private var topInset: CGFloat = 0.0
    private var observer: NSObjectProtocol?

    public init(context: AccountContext, push: @escaping (ViewController) -> Void) {
        self.grid = FlicksGridView(context: context, source: .saved)
        super.init(frame: CGRect())
        self.backgroundColor = FlicksColors(context).background
        self.grid.open = { flicks, index in
            push(FlicksScreen(context: context, flicks: flicks, position: index))
        }
        self.addSubview(self.grid)
        self.grid.load(fromStart: true)
        self.observer = NotificationCenter.default.addObserver(forName: FlicksController.flicksChanged, object: FlicksController.get(context), queue: .main, using: { [weak self] notification in
            if notification.userInfo?["following"] == nil {
                self?.grid.load(fromStart: true)
            }
        })
    }

    deinit {
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func update(size: CGSize, insets: UIEdgeInsets) {
        self.topInset = insets.top
        self.frame = CGRect(origin: CGPoint(), size: size)
        self.grid.insets = UIEdgeInsets(top: insets.top + 8.0, left: 0.0, bottom: insets.bottom, right: 0.0)
        self.grid.frame = CGRect(x: insets.left, y: 0.0, width: max(0.0, size.width - insets.left - insets.right), height: size.height)
        self.grid.setNeedsLayout()
    }

    /// The panels above it stay in reach: their container asks its views from the lowest one on.
    override public func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if point.y < self.topInset {
            return nil
        }
        return super.hitTest(point, with: event)
    }
}
