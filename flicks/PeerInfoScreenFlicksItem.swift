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

/// Shelfgram: what somebody offers, with a title over it.
final class PeerInfoScreenProductsItem: PeerInfoScreenItem {
    let id: AnyHashable
    let userId: Int64
    let interaction: PeerInfoInteraction
    let openAll: () -> Void
    
    init(id: AnyHashable, userId: Int64, interaction: PeerInfoInteraction, openAll: @escaping () -> Void) {
        self.id = id
        self.userId = userId
        self.interaction = interaction
        self.openAll = openAll
    }
    
    func node() -> PeerInfoScreenItemNode {
        return PeerInfoScreenProductsItemNode()
    }
}

private final class PeerInfoScreenProductsItemNode: PeerInfoScreenItemNode {
    private var products: FlicksProductsView?
    private var productsUserId: Int64?
    
    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let item = item as? PeerInfoScreenProductsItem else {
            return 10.0
        }
        
        let products: FlicksProductsView
        if let current = self.products, self.productsUserId == item.userId {
            products = current
        } else {
            self.products?.removeFromSuperview()
            products = FlicksProductsView(context: context, userId: item.userId)
            self.products = products
            self.productsUserId = item.userId
            self.view.addSubview(products)
        }
        products.openAll = item.openAll
        products.changed = { [weak interaction = item.interaction] in
            interaction?.requestLayout(false)
        }
        
        let contentWidth = max(0.0, width - safeInsets.left - safeInsets.right)
        let height = products.update(width: contentWidth, text: presentationData.theme.list.itemPrimaryTextColor, gray: presentationData.theme.list.itemSecondaryTextColor, controller: item.interaction.getController())
        products.frame = CGRect(origin: CGPoint(x: safeInsets.left, y: 0.0), size: CGSize(width: contentWidth, height: height))
        return height
    }
}
