import Foundation
import InputDataUI
import LockdownMode
import PlatformServices
import Postbox
import TelegramContext
import TelegramCore
import WidgetSandbox

public enum HTMLWidgetWallet {
    public static var open: (any AccountContextProtocol, Message, WalletCall, @escaping (Result<WidgetRequestAnswer, WidgetRequestFailure>) -> Void) -> Void = { _, _, _, complete in complete(.failure(.notAllowed)) }
    public static var openProfile: (any AccountContextProtocol, TelegramUser, WalletCall, @escaping (Result<WidgetRequestAnswer, WidgetRequestFailure>) -> Void) -> Void = { _, _, _, complete in complete(.failure(.notAllowed)) }
}

public extension HTMLWidgetStore {
    func profileState(widget: BotProfileWidget, context: HTMLWidgetContext, viewportHeight: CGFloat, contentSafeAreaTop: Double) -> HTMLBubbleState {
        profileState(widget: widget, context: context, viewportHeight: viewportHeight, safeArea: WidgetSafeArea(), contentSafeArea: WidgetContentSafeArea(top: contentSafeAreaTop))
    }
}

public extension HTMLBubbleState {
    func configureProfilePage(viewportHeight: CGFloat, contentSafeAreaTop: Double) {
        configureProfilePage(viewportHeight: viewportHeight, safeArea: WidgetSafeArea(), contentSafeArea: WidgetContentSafeArea(top: contentSafeAreaTop))
    }

    func installProfileHandlers(context: any AccountContextProtocol, peer: TelegramUser, walletAvailable: @escaping (any AccountContextProtocol) -> Bool,
                                openLink: @escaping (URL) -> Void, openTelegramLink: @escaping (URL) -> Void) {
        let botId = peer.id
        widgetActionHandler = { _, action in
            switch action {
            case let .openLink(url): openLink(url)
            case let .openTelegramLink(url): openTelegramLink(url)
            }
        }
        widgetRequestHandler = { [weak context] request, complete in
            guard LockdownMode.effectiveRule(for: .miniApps, scope: .extended) != .never else { return complete(.failure(.notAllowed)) }
            guard let context else { return complete(.failure(.failed)) }
            guard !request.wallet || walletAvailable(context) else { return complete(.failure(.notAllowed)) }
            _ = context.engine.peers.requestBotProfileWidgetQueryAnswer(botId: botId, data: Data(request.data.utf8), queryType: .data(withWallet: request.wallet)).start(next: { data in
                complete(.success(WidgetRequestAnswer(result: data.flatMap { String(data: $0, encoding: .utf8) })))
            }, error: { error in
                complete(.failure(error == .timeout ? .timeout : error == .rateLimited ? .rateLimited : .failed))
            })
        }
        widgetWalletHandler = { [weak context] call, complete in
            guard LockdownMode.effectiveRule(for: .miniApps, scope: .extended) != .never else { return complete(.failure(.notAllowed)) }
            guard let context else { return complete(.failure(.failed)) }
            HTMLWidgetWallet.openProfile(context, peer, call, complete)
        }
        widgetCopyHandler = { [weak context] text in
            guard let context else { return }
            Platform.current.pasteboard.copy(text)
            LoomAppUI.toast(text, for: context.window)
        }
    }
}
