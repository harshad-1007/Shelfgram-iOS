import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import AccountContext
import ShelfgramFlicks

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
    private let maskNode: ASImageNode
    
    override init() {
        self.maskNode = ASImageNode()
        self.maskNode.isUserInteractionEnabled = false
        
        super.init()
        
        self.addSubnode(self.maskNode)
    }
    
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
        
        // the round corners every section has
        let hasCorners = hasCorners && (topItem == nil || bottomItem == nil)
        self.maskNode.image = hasCorners ? PresentationResourcesItemList.cornersImage(presentationData.theme, top: topItem == nil, bottom: bottomItem == nil, glass: true) : nil
        self.maskNode.frame = CGRect(origin: CGPoint(x: safeInsets.left, y: 0.0), size: CGSize(width: contentWidth, height: height))
        self.view.bringSubviewToFront(self.maskNode.view)
        return height
    }
}
