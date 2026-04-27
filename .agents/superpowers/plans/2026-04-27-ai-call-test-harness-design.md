# AI Call Test Harness — Design Spec

**Date:** 2026-04-27
**Status:** Draft
**Goal:** Build a test harness for AI-powered in-app phone calls. User presses a button, backend triggers a VoIP push, phone rings with native CallKit UI, user picks up and has a real-time multi-turn voice conversation with an AI.

---

## 1. Overview

This app repurposes the iOS-FastAPI-Supabase starter template into a focused test harness for AI voice calls. Auth is kept (user identity, device tokens, secured endpoints). Everything else (notes, paywall, RevenueCat) is stripped. The main UI becomes a single call-testing screen.

The architecture prioritises **provider swappability** — LLM, TTS, and STT are all behind backend abstractions, configurable via environment variables. The default stack is OpenAI GPT-4o (LLM), ElevenLabs (TTS), and OpenAI Whisper (STT), but any provider can be swapped without touching iOS code.

Conversation audio flows over a **persistent WebSocket** during the call for real-time streaming. Speech-to-text runs on the backend (not on-device) so STT providers can be swapped freely.

---

## 2. Call Flow

### 2.1 Full VoIP Push Path ("Call me" button)

1. User taps **"Call me"** in the app.
2. iOS sends `POST /api/v1/call/trigger` with the user's JWT.
3. Backend looks up the user's VoIP device token, sends a VoIP push via APNs.
4. iOS `PushKitService` receives the push → reports an incoming call to `CallKitService`.
5. System call UI appears (lock screen / in-app). Caller name: "AI Call Test".
6. User taps **Answer**.
7. `CallKitService` activates the audio session, notifies `CallManager`.
8. `CallManager` opens a WebSocket to `WS /api/v1/call/ws`.
9. Backend sends `call_started`, then immediately begins generating the AI's opening line (LLM → TTS → stream audio chunks).
10. Conversation loops (see §3) until max turns, user hangup, or error.

### 2.2 Local Debug Path ("Test call locally" button)

1. User taps **"Test call locally"** (debug builds only).
2. iOS skips PushKit entirely — `CallKitService.reportIncomingCall()` is called directly on-device.
3. Flow continues from step 6 above.
4. Works in simulator (no VoIP push required).

### 2.3 Device Token Registration

- On auth, iOS registers for standard APNs push (future use) and PushKit VoIP push.
- Both tokens are uploaded to `PATCH /api/v1/me/device-tokens`.
- Backend stores tokens in the `profiles` table (new columns: `apns_device_token`, `apns_voip_token`).

---

## 3. Conversation Loop (State Machine)

`CallManager` runs the following state machine:

```
idle → connecting → ai_speaking → user_speaking → processing → ai_speaking → ... → done
```

### States

| State | Description |
|---|---|
| `idle` | No call active |
| `connecting` | WebSocket opening after user answers CallKit |
| `ai_speaking` | Receiving and playing AI audio chunks from backend |
| `user_speaking` | Mic audio streaming to backend via WebSocket |
| `processing` | Backend running STT → LLM → TTS pipeline (brief transition) |
| `done` | Call ended |

### Transitions

| From | To | Trigger |
|---|---|---|
| `idle` | `connecting` | User answers call |
| `connecting` | `ai_speaking` | WebSocket connected, backend sends `call_started` |
| `ai_speaking` | `user_speaking` | Backend sends `{"type": "ai_done"}` after last audio chunk |
| `user_speaking` | `processing` | Backend detects user silence (via VAD/STT) |
| `processing` | `ai_speaking` | Backend starts streaming AI response |
| `ai_speaking` | `user_speaking` | **Interrupt:** user speaks over AI (see §3.1) |
| any | `done` | Max turns reached, user hangup, error |

### 3.1 Interruption Flow

1. iOS detects mic activity above RMS threshold → immediately stops local audio playback.
2. iOS sends `{"type": "interrupt"}` via WebSocket.
3. Backend stops LLM generation and TTS streaming.
4. Backend sends `{"type": "clear_buffer"}` to iOS.
5. iOS flushes any queued audio chunks that haven't played yet.
6. State transitions to `user_speaking`, backend begins processing incoming mic audio.

The double-action (local stop + backend `clear_buffer`) handles both the local playback buffer and any in-flight audio chunks still arriving over the wire.

### 3.2 Turn Counting

- Each AI response counts as one turn.
- Configurable `max_turns` (backend config, default: unlimited / 0).
- When `max_turns` is reached, backend sends `{"type": "call_ended", "reason": "max_turns"}` and the call ends gracefully.

---

## 4. WebSocket Protocol

Endpoint: `WS /api/v1/call/ws?token=<JWT>` (JWT passed as query parameter — `URLSessionWebSocketTask` cannot set custom headers).

### 4.1 iOS → Backend

| Type | Payload | Description |
|---|---|---|
| `user_audio` | `{"type": "user_audio", "data": "<base64>"}` | Raw mic audio chunk, streamed continuously while in `user_speaking` state |
| `interrupt` | `{"type": "interrupt"}` | User started speaking while AI was talking |
| `hangup` | `{"type": "hangup"}` | User or system ended the call |

### 4.2 Backend → iOS

| Type | Payload | Description |
|---|---|---|
| `call_started` | `{"type": "call_started"}` | Session ready, AI will begin speaking |
| `ai_audio` | `{"type": "ai_audio", "data": "<base64>"}` | Streamed TTS audio chunk |
| `ai_text` | `{"type": "ai_text", "text": "..."}` | AI's text response (for debug display) |
| `user_transcript` | `{"type": "user_transcript", "text": "...", "is_final": bool}` | STT result sent back for display on iOS |
| `clear_buffer` | `{"type": "clear_buffer"}` | Flush queued audio immediately (after interrupt) |
| `ai_done` | `{"type": "ai_done"}` | AI finished speaking, iOS should switch to listening |
| `call_ended` | `{"type": "call_ended", "reason": "max_turns\|hangup\|error"}` | Call is over |

### 4.3 Audio Format

- **iOS → Backend (mic audio):** Linear PCM 16-bit, 16kHz mono, base64 encoded. Sent in ~100ms chunks.
- **Backend → iOS (TTS audio):** MP3 (as returned by ElevenLabs), base64 encoded. Chunk size determined by TTS provider streaming.

---

## 5. Backend Architecture

### 5.1 Provider Abstractions

Three abstract base classes, each with a concrete default implementation:

**`LLMProvider`** (protocol/ABC)
- Method: `async def generate_response(messages: list[dict], system_prompt: str) -> AsyncIterator[str]`
- Streams text chunks as the LLM generates them.
- Default: `OpenAILLMProvider` (GPT-4o)
- Config: `LLM_PROVIDER=openai`, `OPENAI_API_KEY`, `LLM_MODEL=gpt-4o`

**`TTSProvider`** (protocol/ABC)
- Method: `async def synthesize(text_stream: AsyncIterator[str]) -> AsyncIterator[bytes]`
- Accepts streaming text, yields audio chunks.
- Default: `ElevenLabsTTSProvider`
- Config: `TTS_PROVIDER=elevenlabs`, `ELEVENLABS_API_KEY`, `ELEVENLABS_VOICE_ID`

**`STTProvider`** (protocol/ABC)
- Method: `async def transcribe(audio_stream: AsyncIterator[bytes]) -> AsyncIterator[TranscriptionResult]`
- Accepts streaming audio, yields partial/final transcription results.
- `TranscriptionResult`: `text: str`, `is_final: bool`
- Default: `WhisperSTTProvider` (OpenAI Whisper API)
- Config: `STT_PROVIDER=whisper`, `OPENAI_API_KEY` (shared with LLM)

Provider selection via `CALL_LLM_PROVIDER`, `CALL_TTS_PROVIDER`, `CALL_STT_PROVIDER` env vars. A factory function maps the string to the concrete class.

### 5.2 Call Session Manager

`CallSessionManager` orchestrates a single call:

1. Receives WebSocket connection.
2. Sends `call_started`.
3. Generates AI opening: system prompt → LLM → TTS → stream `ai_audio` chunks.
4. Switches to listening: receives `user_audio` chunks → pipes to STT provider.
5. On final transcription: appends to conversation history, sends `user_transcript`, starts next AI turn.
6. Handles `interrupt`: cancels current LLM/TTS tasks, sends `clear_buffer`.
7. Tracks turn count, enforces `max_turns`.
8. On `hangup` or max turns: sends `call_ended`, closes WebSocket.

Conversation history is kept in-memory for the duration of the call (list of `{"role": "user"|"assistant", "content": "..."}`).

### 5.3 VoIP Push Sending

`POST /api/v1/call/trigger`:
1. Authenticates user via JWT.
2. Looks up `apns_voip_token` from `profiles` table.
3. Sends VoIP push via APNs HTTP/2 (using `httpx` or `aioapns`).
4. Returns 200 with `{"status": "push_sent"}`.

Requires: APNs auth key (.p8 file), team ID, bundle ID — configured via env vars.

### 5.4 New Endpoints Summary

| Method | Path | Auth | Description |
|---|---|---|---|
| `PATCH` | `/api/v1/me/device-tokens` | JWT | Upload APNs + VoIP tokens |
| `POST` | `/api/v1/call/trigger` | JWT | Send VoIP push to trigger a call |
| `WS` | `/api/v1/call/ws` | JWT | WebSocket for live call session |

### 5.5 Call Configuration (env vars)

| Variable | Default | Description |
|---|---|---|
| `CALL_SYSTEM_PROMPT` | "You are a helpful AI assistant on a phone call. Be conversational and concise." | System prompt for the AI |
| `CALL_MAX_TURNS` | `0` (unlimited) | Max AI responses per call. 0 = unlimited. |
| `CALL_LLM_PROVIDER` | `openai` | LLM provider |
| `CALL_TTS_PROVIDER` | `elevenlabs` | TTS provider |
| `CALL_STT_PROVIDER` | `whisper` | STT provider |
| `LLM_MODEL` | `gpt-4o` | Model name for the LLM provider |
| `OPENAI_API_KEY` | — | OpenAI API key (LLM + Whisper STT) |
| `ELEVENLABS_API_KEY` | — | ElevenLabs API key |
| `ELEVENLABS_VOICE_ID` | — | ElevenLabs voice to use |
| `APNS_KEY_PATH` | — | Path to APNs .p8 auth key |
| `APNS_KEY_ID` | — | APNs key ID |
| `APNS_TEAM_ID` | — | Apple Developer team ID |

---

## 6. iOS Architecture

### 6.1 New Files

| Path | Responsibility |
|---|---|
| `Services/PushKitService.swift` | VoIP push registration + incoming push → CallKit handoff |
| `Services/CallKitService.swift` | CXProvider + CXCallController; reports and ends calls, audio session |
| `Services/CallManager.swift` | State machine orchestrating the conversation |
| `Services/WebSocketClient.swift` | URLSessionWebSocketTask wrapper, sends/receives JSON messages |
| `Services/AudioStreamPlayer.swift` | Queues and plays streamed audio chunks (behind protocol for swappability) |
| `Services/MicCaptureService.swift` | AVAudioEngine mic tap, produces audio chunks for WebSocket streaming |
| `Services/DeviceTokenService.swift` | APNs + VoIP token registration and upload |
| `ViewModels/CallTestViewModel.swift` | Drives the call test UI, exposes call state and debug info |
| `Views/CallTestView.swift` | Main UI: "Call me" / "Test locally" buttons, call status, debug transcript |

### 6.2 Modified Files

| Path | Change |
|---|---|
| `Project.swift` | Add push notifications + background modes (voip, audio) capabilities, mic + speech plist keys |
| `PhoneAppTest.entitlements` | Add `aps-environment`, PushKit VoIP entitlement |
| `PhoneAppTestApp.swift` | Initialize call services, wire token providers, remove RevenueCat/PaywallView |
| `BackendAPIService.swift` | Add `uploadDeviceTokens`, `triggerCall` methods |

### 6.3 Removed Files

| Path | Reason |
|---|---|
| `ContentView.swift` | Replaced by `CallTestView` |
| `ViewModels/ContentViewModel.swift` | Replaced by `CallTestViewModel` |
| `Views/PaywallView.swift` | No paywall needed |
| `Services/PurchaseService.swift` | No RevenueCat needed |
| `Models/NoteOut+Identifiable.swift` | No notes |
| `Models/GeneratedModels.swift` | Regenerated without note schemas (keep profile schemas only) |

### 6.4 Removed Dependencies

| Dependency | Reason |
|---|---|
| `purchases-ios` (RevenueCat) | No subscriptions/paywall in test harness |

PostHog stays (optional analytics, already gated on config). Supabase stays (auth).

### 6.5 Call Test UI

Single screen after auth, containing:

- **"Call me"** button — triggers full VoIP push path. Disabled if no VoIP token registered.
- **"Test call locally"** button — `#if DEBUG` only, triggers CallKit directly.
- **Call status indicator** — shows current state (idle, connecting, AI speaking, you speaking, processing, done).
- **Live transcript** — scrollable text area showing the conversation as it happens (AI text + user transcription sent back from backend).
- **Turn counter** — "Turn 2 / 5" or "Turn 3 / ∞".
- **Settings section** — max turns stepper (sent to backend on call start or read from config). Sign out button.

### 6.6 Audio Pipeline

**Playback (AI → speaker):**
- `AudioStreamPlayer` receives base64 audio chunks from WebSocket.
- Decodes and queues chunks in an `AVAudioPlayerNode` attached to an `AVAudioEngine`.
- Plays chunks sequentially as they arrive for seamless streaming.
- On `clear_buffer`: stops playback, flushes the queue.

**Capture (mic → backend):**
- `MicCaptureService` installs a tap on `AVAudioEngine.inputNode`.
- Produces PCM 16-bit 16kHz mono chunks (~100ms each).
- Base64 encodes and sends via `WebSocketClient`.
- Also monitors RMS level for local interrupt detection.

Both use the same `AVAudioEngine` instance, configured with `.playAndRecord` audio session category.

---

## 7. Backend File Map

### 7.1 New Files

| Path | Responsibility |
|---|---|
| `app/api/v1/call.py` | Call router: `/call/trigger` POST + `/call/ws` WebSocket |
| `app/services/call_session.py` | `CallSessionManager` — orchestrates a single call over WebSocket |
| `app/services/llm/__init__.py` | `LLMProvider` ABC + factory |
| `app/services/llm/openai_provider.py` | OpenAI GPT-4o implementation |
| `app/services/tts/__init__.py` | `TTSProvider` ABC + factory |
| `app/services/tts/elevenlabs_provider.py` | ElevenLabs implementation |
| `app/services/stt/__init__.py` | `STTProvider` ABC + factory |
| `app/services/stt/whisper_provider.py` | OpenAI Whisper implementation |
| `app/services/apns.py` | APNs VoIP push sending via HTTP/2 |
| `app/schemas/call.py` | WebSocket message schemas, device token schemas |

### 7.2 Modified Files

| Path | Change |
|---|---|
| `app/api/v1/router.py` | Add call router |
| `app/core/config.py` | Add call-related settings (providers, keys, system prompt, max turns) |
| `app/schemas/profile.py` | Add `apns_device_token`, `apns_voip_token` fields |

### 7.3 Removed Files

| Path | Reason |
|---|---|
| `app/api/v1/notes.py` | No notes feature |
| `app/api/v1/webhooks.py` | No RevenueCat webhook |
| `app/schemas/notes.py` | No notes |
| `app/schemas/placeholder.py` | Cleanup |

### 7.4 New Python Dependencies

| Package | Purpose |
|---|---|
| `openai` | GPT-4o (LLM) + Whisper (STT) |
| `httpx` (already present) | ElevenLabs streaming API, APNs HTTP/2 |
| `PyJWT` (already present) | APNs auth token generation |
| `websockets` | FastAPI WebSocket support (may already be included via starlette) |

---

## 8. Supabase Changes

### 8.1 New Migration

Add `apns_device_token` and `apns_voip_token` columns to `profiles`:

```sql
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS apns_device_token text,
  ADD COLUMN IF NOT EXISTS apns_voip_token text;
```

RLS: users can update their own token columns. Service role can read any user's tokens (needed for sending VoIP pushes).

---

## 9. What's Out of Scope

- **On-device STT** — all speech-to-text runs on the backend for provider swappability.
- **Multiple simultaneous calls** — one call at a time per user.
- **Call recording / persistence** — conversation history is in-memory only, discarded after call ends.
- **Production APNs** — uses development APNs environment. Switch to production for App Store.
- **Accountability / escalation logic** — this is a generic call test harness, not the Operator.
- **UI polish** — functional test UI, not a polished consumer experience.
