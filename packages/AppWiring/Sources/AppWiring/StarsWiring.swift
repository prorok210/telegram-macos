import FeatureNavigation
import PremiumUI
import StarsUI
import TelegramContext

extension AppHooks {
    static func installStars() {
        PremiumLoomScreens.register()
        PremiumAppActions.installLimit()
        StarsLoomScreens.register()
        AppActions.register(.starsGiftTransferBlockchainOption) { makeGiftBlockchainTransferOption(context: $0, window: $1.0, gift: $1.1, reference: $1.2, analyticsContext: $1.4) }
        AppActions.register(.starsOpenMarketplaceWallet) { $0.showStars(currency: .ton, in: $1) }
        AppActions.register(.starsCanManageOnchainGift) { _, _ in false }
        AppActions.register(.starsCanMakeOnchainGiftOffer) { _, _ in false }
        AppActions.register(.starsSendOnchainGiftOffer) { $1.4?.finishPreparation() }
        AppActions.register(.starsDepositForOnchainGiftOffer) { _, _ in }
        AppActions.register(.starsBuyCraftGift) { _, _ in }
        AppActions.register(.starsPerformOnchainGiftAction) { _, _ in }
        AppActions.register(.starsGiftMoveToGiftsAction) { _, _ in nil }
    }
}
