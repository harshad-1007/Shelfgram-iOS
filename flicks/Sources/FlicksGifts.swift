import Foundation
import UIKit
import Display
import TelegramCore

/// Telegram's pages of gifts when they were opened from a Flick: no Premium among the gifts, and after one was sent
/// the person is back at the Flick instead of in a chat.
public final class FlicksGifts {
    private static var peerId: EnginePeer.Id?
    private static weak var host: ViewController?

    static func open(for peerId: EnginePeer.Id, from host: ViewController) {
        self.peerId = peerId
        self.host = host
    }

    static func closed(by host: ViewController) {
        if self.host === host {
            self.peerId = nil
            self.host = nil
        }
    }

    public static func isOpen(for peerId: EnginePeer.Id) -> Bool {
        return self.peerId == peerId && self.host != nil
    }

    /// Closes the pages of gifts. Returns the page that is shown then.
    public static func close(_ navigationController: NavigationController) -> ViewController? {
        let controllers = navigationController.viewControllers
        var count = 1 // Flicks as a tab
        if let host = self.host, let index = controllers.firstIndex(where: { $0 === host }) {
            count = index + 1
        }
        navigationController.setViewControllers(Array(controllers.prefix(count)), animated: true)
        return navigationController.viewControllers.last as? ViewController
    }
}
