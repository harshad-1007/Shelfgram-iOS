import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import AccountContext
import ShelfgramFlicks

/// Shelfgram: Flicks, followers and following in one row of the profile.
final class PeerInfoScreenFlicksItem: PeerInfoScreenItem {
    let id: AnyHashable
    let userId: Int64
    let open: (Int) -> Void
    
    init(id: AnyHashable, userId: Int64, open: @escaping (Int) -> Void) {
        self.id = id
        self.userId = userId
        self.open = open
    }
    
    func node() -> PeerInfoScreenItemNode {
        return PeerInfoScreenFlicksItemNode()
    }
}

private final class PeerInfoScreenFlicksItemNode: PeerInfoScreenItemNode {
    private let separatorNode: ASDisplayNode
    private var strip: FlicksProfileStripView?
    private var stripUserId: Int64?
    
    override init() {
        self.separatorNode = ASDisplayNode()
        self.separatorNode.isLayerBacked = true
        
        super.init()
        
        self.addSubnode(self.separatorNode)
    }
    
    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let item = item as? PeerInfoScreenFlicksItem else {
            return 10.0
        }
        
        let strip: FlicksProfileStripView
        if let current = self.strip, self.stripUserId == item.userId {
            strip = current
        } else {
            self.strip?.removeFromSuperview()
            strip = FlicksProfileStripView(context: context, userId: item.userId)
            self.strip = strip
            self.stripUserId = item.userId
            self.view.addSubview(strip)
        }
        strip.open = item.open
        
        let height = FlicksProfileStripView.height
        let contentWidth = max(0.0, width - safeInsets.left - safeInsets.right)
        strip.frame = CGRect(origin: CGPoint(x: safeInsets.left, y: 0.0), size: CGSize(width: contentWidth, height: height))
        strip.update(width: contentWidth, text: presentationData.theme.list.itemPrimaryTextColor, gray: presentationData.theme.list.itemSecondaryTextColor)
        
        let separatorInset = safeInsets.left + 16.0
        self.separatorNode.backgroundColor = presentationData.theme.list.itemBlocksSeparatorColor
        transition.updateFrame(node: self.separatorNode, frame: CGRect(origin: CGPoint(x: separatorInset, y: height - UIScreenPixel), size: CGSize(width: max(0.0, width - separatorInset - safeInsets.right - 16.0), height: UIScreenPixel)))
        transition.updateAlpha(node: self.separatorNode, alpha: bottomItem == nil ? 0.0 : 1.0)
        
        return height
    }
}
