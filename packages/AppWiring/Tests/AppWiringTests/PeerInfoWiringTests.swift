@testable import AppWiring
import ChatCore
import InputDataUI
import LoomCore
import PeerMediaUI
import PlatformServices
import StarsUI
import SwiftSignalKit
import TelegramContext
import XCTest
@testable import PeerInfoUI

final class PeerInfoWiringTests: XCTestCase {
    func testMediaTabsOfAProfileTakeTheColorsOfItsCard() throws {
        let image = try XCTUnwrap(LoomPixelImage(width: 1, height: 1, bytesPerRow: 4, pixels: [0, 0, 0, 255]))
        let color = { (value: CGFloat) in PlatformColor(red: value, green: 0.5, blue: 0.25, alpha: 1) }
        let card = PeerInfoRowTheme(backgroundColor: color(0.1), grayForeground: color(0.2), borderColor: color(0.4), accentColor: color(0.5), textColor: color(0.7), grayTextColor: color(0.8),
                                    unselectedImage: image, selectedImage: image)
        connectPeerMedia()
        var seen: PeerMediaProfileColors??
        _ = PeerMediaUIHooks.profileColors(LoomScreenArguments(native: ["colors": Signal<PeerInfoRowTheme?, NoError>.single(card)])).start(next: { seen = $0 })
        XCTAssertEqual(try XCTUnwrap(try XCTUnwrap(seen)), PeerMediaProfileColors(backgroundColor: color(0.1), textColor: color(0.7), accentColor: color(0.5), borderColor: color(0.4), grayForeground: color(0.2), grayTextColor: color(0.8), selectedImage: image, unselectedImage: image))
        _ = PeerMediaUIHooks.profileColors(LoomScreenArguments()).start(next: { seen = $0 })
        XCTAssertNil(try XCTUnwrap(seen))
    }

    func testSharedHistoryAndStarsWiringInstallsUpdateCheckAndBlockchainGiftOption() {
        let previousLinks = AppLinks.shared, previousCheck = ChatHistoryUIHooks.checkForUpdates
        defer {
            if let previousLinks { installLinks(previousLinks) }
            ChatHistoryUIHooks.checkForUpdates = previousCheck
            AppActions.unregister(.starsGiftTransferBlockchainOption)
        }
        var updated: [Bool] = []
        var links = AppLinks(window: { PortableWindow(size: CGSize(width: 400, height: 400)) })
        links.update = { updated.append($0) }
        installLinks(links)
        AppHooks.connectHistory()
        ChatHistoryUIHooks.checkForUpdates()
        XCTAssertEqual(updated, [true])
        AppActions.unregister(.starsGiftTransferBlockchainOption)
        AppHooks.installStars()
        XCTAssertTrue(AppActions.isRegistered(.starsGiftTransferBlockchainOption))
    }
}
