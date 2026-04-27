import Foundation
import OSLog

@Observable
@MainActor
final class CallTestViewModel {
    let callManager: CallManager
    private let authService: AuthService

    var isTriggeringCall = false
    var triggerError: String?

    init(callManager: CallManager, authService: AuthService) {
        self.callManager = callManager
        self.authService = authService
    }

    var hasVoIPToken: Bool {
        true // For now; DeviceTokenService tracks this
    }

    func triggerCall() async {
        isTriggeringCall = true
        triggerError = nil
        defer { isTriggeringCall = false }

        do {
            try await BackendAPIService.triggerCall(accessToken: authService.accessToken)
            AppLog.call.info("Call trigger sent")
        } catch {
            triggerError = error.localizedDescription
            AppLog.call.error("Call trigger failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func testCallLocally() {
        callManager.startCall()
    }

    func hangUp() {
        callManager.endCall()
    }

    // signOut() is not async — AuthService.signOut() creates an internal Task
    func signOut() {
        authService.signOut()
    }
}
