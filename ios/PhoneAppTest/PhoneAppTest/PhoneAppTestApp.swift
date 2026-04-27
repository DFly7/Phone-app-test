import OSLog
import PostHog
import SwiftUI

@main
struct PhoneAppTestApp: App {
    @State private var authService: AuthService
    @State private var callKitService: CallKitService
    @State private var webSocket: WebSocketClient
    @State private var mic: MicCaptureService
    @State private var audioPlayer: AudioStreamPlayer
    @State private var callManager: CallManager
    @State private var deviceTokenService: DeviceTokenService
    @State private var pushKitService: PushKitService?

    init() {
        Self.configurePostHogIfNeeded()

        guard let url = URL(string: APIConfig.supabaseURL) else {
            fatalError("Invalid Supabase URL in config")
        }
        let auth = AuthService(supabaseURL: url, supabaseAnonKey: APIConfig.supabaseAnonKey)
        _authService = State(initialValue: auth)

        let callKit = CallKitService()
        let ws = WebSocketClient()
        let micCapture = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: micCapture, audioPlayer: player)
        _callKitService = State(initialValue: callKit)
        _webSocket = State(initialValue: ws)
        _mic = State(initialValue: micCapture)
        _audioPlayer = State(initialValue: player)
        _callManager = State(initialValue: manager)
        _deviceTokenService = State(initialValue: DeviceTokenService())

        let supabaseHost = url.host ?? url.absoluteString
        AppLog.general.info("App init — Supabase host=\(supabaseHost, privacy: .public)")
    }

    private static func configurePostHogIfNeeded() {
        guard APIConfig.isPostHogConfigured,
              let apiKey = Bundle.main.infoDictionary?["PostHogAPIKey"] as? String,
              !apiKey.isEmpty
        else {
            return
        }
        let hostString = (Bundle.main.infoDictionary?["PostHogHost"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let host = (hostString?.isEmpty == false ? hostString : nil) ?? "https://us.i.posthog.com"
        let config = PostHogConfig(apiKey: apiKey, host: host)
        PostHogSDK.shared.setup(config)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(authService)
                .environment(callManager)
                .task {
                    let token = { [authService] in authService.accessToken }
                    callManager.setAccessTokenProvider(token)

                    callKitService.onCallAnswered = { [callManager] _ in
                        callManager.startCall()
                    }
                    callKitService.onCallEnded = { [callManager] _ in
                        callManager.endCall()
                    }

                    let dts = deviceTokenService
                    let cks = callKitService
                    let pks = PushKitService(callKit: cks, deviceTokenService: dts)
                    pks.setAccessTokenProvider(token)
                    pushKitService = pks

                    deviceTokenService.registerForPushNotifications()
                }
                .task(id: authService.userId) {
                    if authService.userId != nil {
                        await deviceTokenService.uploadTokens(accessToken: authService.accessToken)
                    }
                }
                .onOpenURL { url in
                    let scheme = url.scheme ?? "nil"
                    let host = url.host ?? "nil"
                    AppLog.general.info(
                        "Open URL scheme=\(scheme, privacy: .public) host=\(host, privacy: .public)"
                    )
                    Task { @MainActor in
                        await authService.handleIncomingURL(url)
                    }
                }
        }
    }
}
