import AppAnalytics
import AvatarEditorUI
import CallsUI
import ChatCore
import ChatHistoryModel
import ChatListUI
import ChatModeTypes
import ChatUI
import FeatureScreensUI
import Foundation
import GroupCallScreenUI
import HostedRows
import HTMLBubbles
import InputDataUI
import InviteLinksUI
import Localization
import LoomUI
import PeerInfoUI
import PeerMediaUI
import PeerModerationUI
import PlatformServices
import Postbox
import StarsUI
import StoriesUI
import StatisticsUI
import SwiftSignalKit
import TelegramContext
import TelegramCore
import TelegramEngineBackend
import TelegramHelpers
import TelegramLinks
import TelegramTheme
import TelegramUtils

extension PeerMediaPhotosPage: @retroactive PeerInfoMediaPhotosSearchable {}
extension GiftAlbumAssets: @retroactive PeerInfoGiftAlbums {}

extension StoryMediaSession: @retroactive PeerMediaMyStoriesPage, @retroactive PeerInfoStoryMediaController {
    public func setPeerInfoProfileTheme(_ colors: PeerInfoStoryMediaColors?) {
        setProfileTheme(colors.map {
            StoryMediaColors(text: storyMediaHex($0.textColor), grayText: storyMediaHex($0.grayTextColor), accent: storyMediaHex($0.accentColor), background: storyMediaHex($0.backgroundColor), selectedImage: $0.selectedImage)
        })
    }
}

public extension AppHooks {
    static func installProfile() {
        PeerInfoUIHooks.addBotAsMember = { context, bot, group, added, failed in
            let request = addBotAsMember(context: context, peer: bot, to: group)
            _ = pendingToast(request, for: context.window).start(error: failed, completed: { added(group.id) })
        }
        PeerInfoUIHooks.makeMediaPhotosPage = { PeerMediaPhotosPage() }
        PeerInfoUIHooks.openForum = { ForumUI.open($0, addition: $1, context: $2) }
        PeerInfoUIHooks.selectReportReason = reportReasonSelector(context:)
        PeerInfoUIHooks.selectVideoAvatar = { context, path, localize, signal, confirm in
            selectVideoAvatar(context: context, path: path, localize: localize, signal: { signal($0 |> map(profileVideoAvatarState)) }, confirm: confirm)
        }
        PeerInfoUIHooks.showAvatarConstructor = { context, photo, video in
            presentAvatarConstructor(context: context) { makeAvatarVideo($0, updatePhoto: photo, updateVideo: { video($0 |> map(profileVideoAvatarState)) }) }
        }
        PeerInfoUIHooks.makeBotProfileWidgetRow = PeerInfoBotProfileWidgetRowItem.init
        PeerInfoUIHooks.install()
        register(.peerInfoMakeInviteLinksManager, or: nil) { context, peerId in
            let store = InviteLinkStore.shared(context, peerId)
            return (store, store.state |> map { LoomSkinHost.token("profileFieldLayout", screen: "peerinfo.root") == 1 ? $0.totalCount : $0.effectiveCount })
        }
        installFragments()
    }

    private static func installFragments() {
        var loading = Set<PeerId>()
        register(.peerInfoOpenFragment, or: ()) { context, input in
            let peerId = input.0
            guard loading.insert(peerId).inserted else { return }
            let subject: FragmentItemInfoScreenSubject
            switch input.1 {
            case let .username(value, _): subject = .username(value)
            case let .phoneNumber(value): subject = .phoneNumber(value)
            }
            let item = FragmentItemInitialData(context: context, peerId: peerId, subject: subject) |> deliverOnMainQueue |> afterDisposed { loading.remove(peerId) }
            _ = (peerInfoActionWait()?(item) ?? pendingToast(item, for: context.window)).startStandalone(next: { data in
                switch input.1 {
                case let .username(value, isMain):
                    if !isMain, let data {
                        LoomScreens.present("wallet.collectible", context: context, state: data.screenState)
                    } else {
                        let link = ShareLinkObject(context, link: "https://t.me/\(value)")
                        LoomScreens.present("share.modal", context: link.context, state: ["collectible": data?.usernameDetails ?? .null], native: ["share": link], window: context.window)
                    }
                case let .phoneNumber(value):
                    if let data {
                        LoomScreens.present("fragment.collectible", context: context, state: data.screenState)
                    } else {
                        input.2(formatPhoneNumber(context: context, number: value))
                    }
                }
            })
        }
    }
}

public func openVoiceChat(context: any AccountContextProtocol, peerId: PeerId, current: CachedChannelData.ActiveCall?, callJoinPeerId: PeerId?) {
    guard let activeCall = current else {
        createVoiceChat(context: context, peerId: peerId, canBeScheduled: true)
        return
    }
    let join: (PeerId, Date?, Bool) -> Void = { joinAs, _, _ in
        _ = requestOrJoinGroupCall(context: context, peerId: peerId, joinAs: joinAs, initialCall: activeCall, initialInfo: nil, joinHash: nil, reference: nil).start()
    }
    if let callJoinPeerId {
        join(callJoinPeerId, nil, false)
    } else { selectGroupCallJoiner(context: context, peerId: peerId, completion: join, waiting: peerInfoActionWait(link: true) ?? ambientInlineWait(context.window, bound: true)) }
}

func pushProfile<Context: AccountContextProtocol>(_ context: Context, _ peerId: PeerId, from screen: LoomScreenController? = nil, thread: ThreadInfo? = nil, stories: PeerExpiringStoryListContext? = nil, media: PeerMediaCollectionMode? = nil, album: Int32? = nil, reaction: MessageId? = nil, editing: Bool = false, origin: AnalyticsContext? = nil) {
    PeerInfoSession.push(navigation: screen?.navigationController ?? context.bindings.rootNavigation(), context: context, peerId: peerId, threadInfo: thread, stories: stories, source: reaction.map { .reaction($0) } ?? .none, mediaMode: media, albumId: album, initialState: editing ? .Edit : .Normal, analyticsContext: origin)
}

func peerMediaProfileColors(_ arguments: LoomScreenArguments) -> Signal<PeerMediaProfileColors?, NoError> {
    let colors: Signal<PeerInfoRowTheme?, NoError> = arguments.native("colors") ?? .single(nil)
    return colors |> map { $0.map { PeerMediaProfileColors(backgroundColor: $0.backgroundColor, textColor: $0.textColor, accentColor: $0.accentColor, borderColor: $0.borderColor, grayForeground: $0.grayForeground,
                                                           grayTextColor: $0.grayTextColor, selectedImage: $0.selectedImage, unselectedImage: $0.unselectedImage) } }
}

private func profileVideoAvatarState(_ state: VideoAvatarGeneratorState) -> PeerInfoVideoAvatarState {
    switch state {
    case let .start(thumb): return .start(thumb: thumb)
    case let .progress(progress): return .progress(progress)
    case let .complete(thumb, video, keyFrame): return .complete(thumb: thumb, video: video, keyFrame: keyFrame)
    case .error: return .error
    }
}

private func storyMediaHex(_ color: PlatformColor) -> String {
    let rgb = color.sRGB
    let r = Int((rgb.redComponent * 255).rounded()), g = Int((rgb.greenComponent * 255).rounded()), b = Int((rgb.blueComponent * 255).rounded()), a = Int((rgb.alphaComponent * 255).rounded())
    return String(format: "#%02x%02x%02x%02x", r, g, b, a)
}

private final class PeerInfoBotProfileWidgetRowItem: HostedRowItem, HTMLTwidgetRow, PeerInfoBotProfileWidgetRow {
    let state: HTMLBubbleState
    let appearance: HTMLBubbleAppearance
    let context: any AccountContextProtocol
    let peer: TelegramUser
    private let linkHandler: BotProfileWidgetLinkHandler
    private(set) var renderWidth: CGFloat = 0
    private let contentHeight: BotProfileWidgetHeight
    private var viewportHeight: CGFloat?
    private var widget: HTMLInteractiveBubble?

    init(_ initialSize: CGSize, stableId: AnyHashable, context: any AccountContextProtocol, peer: TelegramUser, widget: BotProfileWidget, openPeer: @escaping (PeerId, Bool, MessageId?, ChatInitialAction?) -> Void) {
        self.context = context
        self.peer = peer
        linkHandler = BotProfileWidgetLinkHandler(context: context, peer: peer, openPeer: openPeer)
        let widgetContext = HTMLWidgetContext(botProfilePeerId: peer.id, accountPeerId: context.peerId, basePath: context.account.basePath, locale: appCurrentLanguage.languageCode, canQuery: widget.canQuery, backgroundQuery: widget.backgroundQuery, viewer: context.myPeer as? TelegramUser, isPremium: context.isPremium, walletAvailable: ChatNavigationHooks.widgetWalletAvailable(context))
        let state = HTMLWidgetStore.shared.profileState(widget: widget, context: widgetContext, viewportHeight: BotProfileWidgetPolicy.viewportHeight(profileHeight: initialSize.height), contentSafeAreaTop: BotProfileWidgetPolicy.contentSafeAreaTop)
        let appearance = HTMLBubbleStyle.appearance(theme: theme, incoming: true)
        (self.state, self.appearance) = (state, appearance)
        contentHeight = BotProfileWidgetHeight(layout: { state.layout(width: $0, appearance: appearance).height }, observe: { handler in
            let token = state.addObserver(handler)
            return ActionDisposable { DispatchQueue.main.async { state.removeObserver(token) } }
        })
        super.init(initialSize, stableId: stableId)
        _ = makeSize(initialSize.width)
        state.installProfileHandlers(context: context, peer: peer, walletAvailable: ChatNavigationHooks.widgetWalletAvailable,
                                     openLink: { [weak self] in self?.linkHandler.handle(.openLink($0)) },
                                     openTelegramLink: { [weak self] in self?.linkHandler.handle(.openTelegramLink($0)) })
        HTMLWidgetPublicData.shared.attachProfile(state: state, account: context.account, peers: context.engine.peers, botId: peer.id)
    }

    override var canBeAnchor: Bool { false }
    var htmlTwidgetState: HTMLBubbleState { state }
    var htmlTwidgetAppearance: HTMLBubbleAppearance { appearance }
    var htmlTwidgetWidth: CGFloat { renderWidth }
    override var height: CGFloat { max(contentHeight.value, 1) }
    override var accessibilityLabel: String? { peer.displayTitle }

    override func ownerDidUpdate() {
        super.ownerDidUpdate()
        if owner != nil { contentHeight.attach(self) }
    }

    override func makeSize(_ width: CGFloat, oldWidth: CGFloat = 0) -> Bool {
        let result = super.makeSize(width, oldWidth: oldWidth)
        renderWidth = floor(max(width, 40))
        _ = state.prepareTwidget(appearance: appearance, width: renderWidth, wait: 0.025)
        contentHeight.measure(width: renderWidth)
        return result
    }

    func updateViewport(height: CGFloat) {
        if let viewportHeight, abs(height - viewportHeight) <= 0.5 { return }
        viewportHeight = height
        state.configureProfilePage(viewportHeight: height, contentSafeAreaTop: BotProfileWidgetPolicy.contentSafeAreaTop)
        contentHeight.contentDidChange()
    }

    func mountWidget() -> LoomNativeControl? {
        guard let bubble = HTMLInteractiveBubble() else { return nil }
        bind(bubble)
        return LoomDocumentModalView.HostedControl(view: bubble.view)
    }

    func refreshWidget() { widget?.update(state: state, appearance: appearance, maxWidth: renderWidth) }

    func adoptWidget(from previous: PeerInfoBotProfileWidgetRow) {
        guard let previous = previous as? PeerInfoBotProfileWidgetRowItem, previous !== self, let bubble = previous.widget else { return }
        previous.widget = nil
        bind(bubble)
    }

    private func bind(_ bubble: HTMLInteractiveBubble) {
        widget = bubble
        bubble.onContentChanged = { [weak self] _, _ in self?.contentHeight.contentDidChange() }
        refreshWidget()
    }
}
