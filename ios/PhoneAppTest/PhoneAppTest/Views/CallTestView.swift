import SwiftUI

struct CallTestView: View {
    @Environment(AuthService.self) private var authService
    @State private var vm: CallTestViewModel?
    @Environment(CallManager.self) private var callManager

    var body: some View {
        NavigationStack {
            if let vm {
                callContent(vm: vm)
            } else {
                ProgressView()
                    .task {
                        vm = CallTestViewModel(callManager: callManager, authService: authService)
                    }
            }
        }
    }

    @ViewBuilder
    private func callContent(vm: CallTestViewModel) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                statusSection
                controlsSection(vm: vm)
                transcriptSection
            }
            .padding()
        }
        .navigationTitle("AI Call Test")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Sign Out") {
                    vm.signOut()
                }
                .font(.caption)
            }
        }
    }

    private var statusSection: some View {
        VStack(spacing: 8) {
            Text(statusText)
                .font(.system(.title2, design: .monospaced, weight: .bold))
                .foregroundStyle(statusColor)

            if callManager.turnCount > 0 {
                Text("Turn \(callManager.turnCount)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func controlsSection(vm: CallTestViewModel) -> some View {
        VStack(spacing: 12) {
            if callManager.state == .idle || callManager.state == .done {
                Button {
                    Task { await vm.triggerCall() }
                } label: {
                    Label(vm.isTriggeringCall ? "Sending…" : "Call Me", systemImage: "phone.arrow.down.left")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(vm.isTriggeringCall)

                #if DEBUG
                Button {
                    vm.testCallLocally()
                } label: {
                    Label("Test Call Locally", systemImage: "ladybug")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.bordered)
                #endif
            } else {
                Button {
                    vm.hangUp()
                } label: {
                    Label("Hang Up", systemImage: "phone.down")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }

            if let error = vm.triggerError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !callManager.transcript.isEmpty {
                Text("Transcript")
                    .font(.system(.headline, design: .monospaced))

                ForEach(Array(callManager.transcript.enumerated()), id: \.offset) { _, entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text(entry.role == "ai" ? "AI" : "You")
                            .font(.system(.caption, design: .monospaced, weight: .bold))
                            .foregroundStyle(entry.role == "ai" ? .blue : .green)
                            .frame(width: 30, alignment: .leading)
                        Text(entry.text)
                            .font(.system(.body, design: .monospaced))
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusText: String {
        switch callManager.state {
        case .idle: "Ready"
        case .connecting: "Connecting…"
        case .aiSpeaking: "AI Speaking"
        case .userSpeaking: "Listening…"
        case .processing: "Processing…"
        case .done: "Call Ended"
        }
    }

    private var statusColor: Color {
        switch callManager.state {
        case .idle, .done: .secondary
        case .connecting, .processing: .orange
        case .aiSpeaking: .blue
        case .userSpeaking: .green
        }
    }
}
