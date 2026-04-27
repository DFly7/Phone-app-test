import SwiftUI

struct RootView: View {
    @Environment(AuthService.self) private var authService
    @State private var showingAuth = false

    var body: some View {
        Group {
            if authService.isCheckingInitialSession {
                ProgressView("Loading…")
            } else if authService.isAuthenticated {
                Text("Call Test View — coming soon")
            } else {
                signedOutPrompt
            }
        }
        .sheet(isPresented: $showingAuth) {
            AuthView()
                .environment(authService)
        }
        .onChange(of: authService.isAuthenticated) { _, isAuthed in
            if isAuthed { showingAuth = false }
        }
    }

    private var signedOutPrompt: some View {
        VStack(spacing: 24) {
            Text("AI Call Test")
                .font(.largeTitle.bold())
            Text("Sign in to continue")
                .foregroundStyle(.secondary)
            Button("Sign In") { showingAuth = true }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
