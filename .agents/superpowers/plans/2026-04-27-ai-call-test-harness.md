# AI Call Test Harness — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform the starter template into a test harness for AI-powered phone calls — press a button, receive a VoIP push, answer a CallKit call, and have a real-time multi-turn voice conversation with an AI over WebSocket.

**Architecture:** iOS sends mic audio over a persistent WebSocket; backend runs STT (Whisper) → LLM (GPT-4o) → TTS (ElevenLabs) and streams audio chunks back. CallKit + PushKit handle the native call UI. All three AI providers are behind abstract protocols, swappable via env vars. A local debug trigger skips PushKit for simulator testing.

**Tech Stack:** PushKit, CallKit (CXProvider / CXCallController), AVFoundation (AVAudioEngine, AVAudioPlayerNode, AVAudioSession), URLSessionWebSocketTask, FastAPI WebSocket, OpenAI (GPT-4o + Whisper), ElevenLabs TTS, httpx (APNs HTTP/2), Swift Testing (`@Suite` / `@Test` / `#expect`)

---

## File Map

### iOS — New files

| Path | Responsibility |
|---|---|
| `ios/PhoneAppTest/PhoneAppTest/Services/DeviceTokenService.swift` | APNs + VoIP token registration and upload |
| `ios/PhoneAppTest/PhoneAppTest/Services/PushKitService.swift` | VoIP push registration + incoming push → CallKit handoff |
| `ios/PhoneAppTest/PhoneAppTest/Services/CallKitService.swift` | CXProvider + CXCallController; reports/ends calls, audio session |
| `ios/PhoneAppTest/PhoneAppTest/Services/WebSocketClient.swift` | URLSessionWebSocketTask wrapper, JSON message send/receive |
| `ios/PhoneAppTest/PhoneAppTest/Services/MicCaptureService.swift` | AVAudioEngine mic tap, PCM chunks + RMS interrupt detection |
| `ios/PhoneAppTest/PhoneAppTest/Services/AudioStreamPlayer.swift` | Queues and plays streamed audio chunks, supports clear_buffer |
| `ios/PhoneAppTest/PhoneAppTest/Services/CallManager.swift` | State machine orchestrating the full call conversation |
| `ios/PhoneAppTest/PhoneAppTest/ViewModels/CallTestViewModel.swift` | Drives call test UI, exposes state + transcript |
| `ios/PhoneAppTest/PhoneAppTest/Views/CallTestView.swift` | Main UI: call buttons, status, live transcript |

### iOS — Modified files

| Path | Change |
|---|---|
| `ios/PhoneAppTest/Project.swift` | Add push notifications + background modes (voip, audio), mic + speech plist keys, remove RevenueCat dep |
| `ios/PhoneAppTest/Tuist/Package.swift` | Remove RevenueCat package |
| `ios/PhoneAppTest/PhoneAppTest.entitlements` | Add `aps-environment`, PushKit VoIP entitlement |
| `ios/PhoneAppTest/PhoneAppTest/PhoneAppTestApp.swift` | Remove RevenueCat/PurchaseService, init call services |
| `ios/PhoneAppTest/PhoneAppTest/Services/BackendAPIService.swift` | Remove notes methods, add `uploadDeviceTokens` + `triggerCall` |
| `ios/PhoneAppTest/PhoneAppTest/Views/RootView.swift` | Replace `ContentView()` with `CallTestView()` |
| `ios/PhoneAppTest/PhoneAppTest/Utilities/AppLog.swift` | Replace `purchases` logger with `call` logger |
| `ios/PhoneAppTest/PhoneAppTest/Models/GeneratedModels.swift` | Remove note models, keep profile models |

### iOS — Removed files

| Path | Reason |
|---|---|
| `ios/PhoneAppTest/PhoneAppTest/ContentView.swift` | Replaced by CallTestView |
| `ios/PhoneAppTest/PhoneAppTest/ViewModels/ContentViewModel.swift` | Replaced by CallTestViewModel |
| `ios/PhoneAppTest/PhoneAppTest/Views/PaywallView.swift` | No paywall |
| `ios/PhoneAppTest/PhoneAppTest/Services/PurchaseService.swift` | No RevenueCat |
| `ios/PhoneAppTest/PhoneAppTest/Models/NoteOut+Identifiable.swift` | No notes |

### Backend — New files

| Path | Responsibility |
|---|---|
| `backend/app/api/v1/call.py` | Call router: `/call/trigger` + `/call/ws` |
| `backend/app/services/call_session.py` | CallSessionManager — orchestrates call over WebSocket |
| `backend/app/services/llm/__init__.py` | LLMProvider ABC + factory |
| `backend/app/services/llm/openai_provider.py` | OpenAI GPT-4o implementation |
| `backend/app/services/tts/__init__.py` | TTSProvider ABC + factory |
| `backend/app/services/tts/elevenlabs_provider.py` | ElevenLabs streaming implementation |
| `backend/app/services/stt/__init__.py` | STTProvider ABC + factory |
| `backend/app/services/stt/whisper_provider.py` | OpenAI Whisper implementation |
| `backend/app/services/apns.py` | APNs VoIP push sending via HTTP/2 |
| `backend/app/schemas/call.py` | Device token + WebSocket message schemas |
| `backend/tests/unit/test_call_schemas.py` | Unit tests for call schemas |
| `backend/tests/api/test_call_routes.py` | Tests for call trigger endpoint |

### Backend — Modified files

| Path | Change |
|---|---|
| `backend/app/api/v1/router.py` | Remove notes + webhooks routers, add call router |
| `backend/app/core/config.py` | Add call-related settings |
| `backend/app/schemas/profile.py` | Add device token fields |
| `backend/pyproject.toml` | Add `openai` dependency |
| `backend/.env.example` | Add call env vars, remove RevenueCat vars |

### Backend — Removed files

| Path | Reason |
|---|---|
| `backend/app/api/v1/notes.py` | No notes |
| `backend/app/api/v1/webhooks.py` | No RevenueCat webhook |
| `backend/app/schemas/notes.py` | No notes |
| `backend/app/schemas/placeholder.py` | Cleanup |

### Supabase — New migration

| Path | Change |
|---|---|
| `supabase/migrations/2026042700001_add_device_tokens.sql` | Add `apns_device_token`, `apns_voip_token` to profiles |

---

## Task 1: Strip Notes, PaywallView, RevenueCat, and Unused Code

**Files:**
- Delete: `ios/PhoneAppTest/PhoneAppTest/ContentView.swift`
- Delete: `ios/PhoneAppTest/PhoneAppTest/ViewModels/ContentViewModel.swift`
- Delete: `ios/PhoneAppTest/PhoneAppTest/Views/PaywallView.swift`
- Delete: `ios/PhoneAppTest/PhoneAppTest/Services/PurchaseService.swift`
- Delete: `ios/PhoneAppTest/PhoneAppTest/Models/NoteOut+Identifiable.swift`
- Delete: `backend/app/api/v1/notes.py`
- Delete: `backend/app/api/v1/webhooks.py`
- Delete: `backend/app/schemas/notes.py`
- Delete: `backend/app/schemas/placeholder.py`
- Modify: `ios/PhoneAppTest/PhoneAppTest/Models/GeneratedModels.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/Services/BackendAPIService.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/Utilities/AppLog.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/PhoneAppTestApp.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/Views/RootView.swift`
- Modify: `ios/PhoneAppTest/Project.swift`
- Modify: `ios/PhoneAppTest/Tuist/Package.swift`
- Modify: `backend/app/api/v1/router.py`
- Modify: `backend/.env.example`

- [ ] **Step 1: Delete iOS files**

Delete these files:
- `ios/PhoneAppTest/PhoneAppTest/ContentView.swift`
- `ios/PhoneAppTest/PhoneAppTest/ViewModels/ContentViewModel.swift`
- `ios/PhoneAppTest/PhoneAppTest/Views/PaywallView.swift`
- `ios/PhoneAppTest/PhoneAppTest/Services/PurchaseService.swift`
- `ios/PhoneAppTest/PhoneAppTest/Models/NoteOut+Identifiable.swift`

- [ ] **Step 2: Delete backend files**

Delete these files:
- `backend/app/api/v1/notes.py`
- `backend/app/api/v1/webhooks.py`
- `backend/app/schemas/notes.py`
- `backend/app/schemas/placeholder.py`

- [ ] **Step 3: Strip note models from GeneratedModels.swift**

Replace the full contents of `ios/PhoneAppTest/PhoneAppTest/Models/GeneratedModels.swift` with:

```swift
// Generated by scripts/sync_models.py — DO NOT EDIT MANUALLY.
// Re-run `make sync-models` after changing any file in backend/app/schemas/.
//
// JSONDecoder setup required in your app (BackendAPIService or a shared decoder):
//   decoder.dateDecodingStrategy = .iso8601
//   (CodingKeys handle snake_case → camelCase; no keyDecodingStrategy override needed)

import Foundation

/// Auto-generated from `ProfileOut` (backend/app/schemas).
struct ProfileOut: Codable, Equatable {
    let id: UUID
    let displayName: String?
    let avatarUrl: String?
    let createdAt: Date
    let isPro: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case createdAt = "created_at"
        case isPro = "is_pro"
    }
}

/// PATCH /me/profile request body — all fields optional (partial update).
struct ProfileUpdate: Codable, Equatable {
    let displayName: String?
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
    }
}
```

- [ ] **Step 4: Strip notes methods from BackendAPIService.swift**

Remove the entire `// MARK: - Notes` section (lines 121–167) from `ios/PhoneAppTest/PhoneAppTest/Services/BackendAPIService.swift`. Keep `// MARK: - Auth / demo` and `// MARK: - Profile` sections intact.

- [ ] **Step 5: Update AppLog.swift**

Replace the contents of `ios/PhoneAppTest/PhoneAppTest/Utilities/AppLog.swift` with:

```swift
import OSLog

/// Shared loggers for simulator / Console (`subsystem` = app bundle id).
enum AppLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "PhoneAppTest"

    static let general = Logger(subsystem: subsystem, category: "general")
    static let auth = Logger(subsystem: subsystem, category: "auth")
    static let api = Logger(subsystem: subsystem, category: "api")
    static let call = Logger(subsystem: subsystem, category: "call")
}
```

- [ ] **Step 6: Update PhoneAppTestApp.swift — remove RevenueCat**

Replace the full contents of `ios/PhoneAppTest/PhoneAppTest/PhoneAppTestApp.swift` with:

```swift
import OSLog
import PostHog
import SwiftUI

@main
struct PhoneAppTestApp: App {
    @State private var authService: AuthService

    init() {
        Self.configurePostHogIfNeeded()

        guard let url = URL(string: APIConfig.supabaseURL) else {
            fatalError("Invalid Supabase URL in config")
        }
        _authService = State(
            initialValue: AuthService(supabaseURL: url, supabaseAnonKey: APIConfig.supabaseAnonKey)
        )
        let supabaseHost = url.host ?? url.absoluteString
        let posthogOn = APIConfig.isPostHogConfigured
        AppLog.general.info(
            "App init — Supabase host=\(supabaseHost, privacy: .public), PostHog=\(posthogOn, privacy: .public)"
        )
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
```

- [ ] **Step 7: Update RootView.swift — replace ContentView with placeholder**

Replace `ContentView()` with a temporary placeholder in `ios/PhoneAppTest/PhoneAppTest/Views/RootView.swift`. Replace the full contents with:

```swift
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
```

- [ ] **Step 8: Remove RevenueCat from Project.swift**

In `ios/PhoneAppTest/Project.swift`, remove `.external(name: "RevenueCat"),` from the `dependencies` array of the main app target.

Also remove from the `infoPlist` dictionary:
```
"RevenueCatAPIKey": "$(REVENUECAT_API_KEY)",
```

- [ ] **Step 9: Remove RevenueCat from Tuist/Package.swift**

In `ios/PhoneAppTest/Tuist/Package.swift`, remove:
- `"RevenueCat": .staticFramework,` from the `productTypes` dictionary
- The entire `.package(url: "https://github.com/RevenueCat/purchases-ios.git", from: "5.0.0"),` entry from `dependencies`

- [ ] **Step 10: Remove RevenueCat API key from APIConfig.swift**

In `ios/PhoneAppTest/PhoneAppTest/Utilities/APIConfig.swift`, remove the entire `revenueCatAPIKey` computed property (lines ~73–80).

- [ ] **Step 11: Update backend router.py — remove notes + webhooks**

Replace the contents of `backend/app/api/v1/router.py` with:

```python
"""Aggregate v1 routes.

Route handler convention — async def
--------------------------------------
All handlers that touch Supabase use ``async def`` and ``await`` every
``.execute()`` call.  The project uses ``acreate_client`` (the async Supabase
client), so the event loop is never blocked by database I/O.

Router organisation — inline routes vs feature sub-routers
-----------------------------------------------------------
Simple utility endpoints (``/ping``, ``/secure-test``, ``/me/profile``) live
here inline so the file doubles as a quick reference for common patterns.

For any non-trivial feature — multiple endpoints, its own service layer, or
its own tests — create a dedicated sub-router file and mount it with
``api_router.include_router(...)``.
"""

from fastapi import APIRouter, Depends, HTTPException

from app.core.auth import AuthenticatedClient, get_authenticated_client, verify_jwt
from app.schemas.profile import ProfileOut, ProfileUpdate

api_router = APIRouter()


@api_router.get("/ping")
def ping() -> dict:
    return {"ok": True}


@api_router.get("/secure-test")
async def secure_test(auth_data: dict = Depends(verify_jwt)) -> dict:
    return {
        "message": "Token valid",
        "user_id": auth_data["payload"].get("sub"),
    }


@api_router.get("/me/profile", response_model=ProfileOut)
async def get_my_profile(
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> ProfileOut:
    """Load the signed-in user's row from `public.profiles`."""
    user_id = auth.payload["sub"]
    res = await (
        auth.client.table("profiles")
        .select("id, display_name, avatar_url, created_at")
        .eq("id", user_id)
        .limit(1)
        .execute()
    )
    rows = res.data or []
    if not rows:
        raise HTTPException(
            status_code=404,
            detail=(
                "No profile row found. Run migrations and sign up again, or run "
                "supabase db reset locally."
            ),
        )
    return ProfileOut.model_validate(rows[0])


@api_router.patch("/me/profile", response_model=ProfileOut)
async def update_my_profile(
    payload: ProfileUpdate,
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> ProfileOut:
    """Partially update the signed-in user's profile (PATCH semantics)."""
    user_id = auth.payload["sub"]
    changes = payload.model_dump(exclude_none=True)
    if not changes:
        raise HTTPException(
            status_code=422,
            detail="Request body must include at least one field to update.",
        )
    res = await auth.client.table("profiles").update(changes).eq("id", user_id).execute()
    rows = res.data or []
    if not rows:
        raise HTTPException(status_code=404, detail="Profile not found.")
    return ProfileOut.model_validate(rows[0])
```

- [ ] **Step 12: Update .env.example — remove RevenueCat, add call vars**

In `backend/.env.example`, remove the RevenueCat section and add call configuration. Replace lines 32–40 (the RevenueCat section) with:

```
# ── AI Call ──────────────────────────────────────────────────────────────────
# CALL_SYSTEM_PROMPT="You are a helpful AI assistant on a phone call. Be conversational and concise."
# CALL_MAX_TURNS=0              # 0 = unlimited
# CALL_LLM_PROVIDER=openai
# CALL_TTS_PROVIDER=elevenlabs
# CALL_STT_PROVIDER=whisper
# LLM_MODEL=gpt-4o
# OPENAI_API_KEY=sk-...
# ELEVENLABS_API_KEY=...
# ELEVENLABS_VOICE_ID=...

# ── APNs (VoIP push) ────────────────────────────────────────────────────────
# APNS_KEY_PATH=path/to/AuthKey_XXXX.p8
# APNS_KEY_ID=XXXX
# APNS_TEAM_ID=XXXX
# APP_BUNDLE_ID=com.example.phoneapptest
```

- [ ] **Step 13: Run backend tests to verify nothing is broken**

```bash
make backend-test
```

Expected: Existing tests pass. Tests referencing notes/webhooks routes will fail — delete `backend/tests/api/test_notes_routes.py` and any webhook test files if they exist.

- [ ] **Step 14: Commit**

```bash
git add -A
git commit -m "refactor: strip notes, paywall, RevenueCat — prepare for AI call test harness"
```

---

## Task 2: Supabase Migration — Device Token Columns

**Files:**
- Create: `supabase/migrations/20260427000001_add_device_tokens.sql`
- Modify: `backend/app/schemas/profile.py`

- [ ] **Step 1: Create the migration**

Create `supabase/migrations/20260427000001_add_device_tokens.sql`:

```sql
-- Add device token columns for push notifications (APNs + VoIP).
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS apns_device_token text,
  ADD COLUMN IF NOT EXISTS apns_voip_token text;

-- Users can update their own token columns.
-- The existing RLS policy on profiles already allows owner updates;
-- this ensures the new columns are included in those updates.
COMMENT ON COLUMN public.profiles.apns_device_token IS 'Standard APNs push token (hex)';
COMMENT ON COLUMN public.profiles.apns_voip_token IS 'PushKit VoIP push token (hex)';
```

- [ ] **Step 2: Add token fields to ProfileUpdate schema**

In `backend/app/schemas/profile.py`, add two fields to `ProfileUpdate`:

```python
class ProfileUpdate(BaseModel):
    """PATCH /me/profile request body — all fields optional (partial update)."""

    display_name: str | None = Field(None, max_length=100)
    avatar_url: str | None = Field(None, max_length=2048)
    apns_device_token: str | None = Field(None, max_length=200)
    apns_voip_token: str | None = Field(None, max_length=200)
```

- [ ] **Step 3: Reset local Supabase to apply migration**

```bash
supabase db reset
```

Expected: Migration applies cleanly, `profiles` table has new columns.

- [ ] **Step 4: Run backend tests**

```bash
make backend-test
```

Expected: All tests pass.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20260427000001_add_device_tokens.sql backend/app/schemas/profile.py
git commit -m "feat(db): add apns_device_token and apns_voip_token columns to profiles"
```

---

## Task 3: Backend — Provider Abstractions (LLM, TTS, STT)

**Files:**
- Create: `backend/app/services/__init__.py`
- Create: `backend/app/services/llm/__init__.py`
- Create: `backend/app/services/llm/openai_provider.py`
- Create: `backend/app/services/tts/__init__.py`
- Create: `backend/app/services/tts/elevenlabs_provider.py`
- Create: `backend/app/services/stt/__init__.py`
- Create: `backend/app/services/stt/whisper_provider.py`
- Modify: `backend/app/core/config.py`
- Modify: `backend/pyproject.toml`

- [ ] **Step 1: Add openai dependency**

In `backend/pyproject.toml`, add to the `dependencies` list:

```
"openai>=1.30.0",
```

Then run:

```bash
cd backend && uv sync
```

- [ ] **Step 2: Add call settings to config.py**

In `backend/app/core/config.py`, add these fields to the `Settings` class (after `resend_from_email`):

```python
    # ── AI Call settings ─────────────────────────────────────────────────
    call_system_prompt: str = "You are a helpful AI assistant on a phone call. Be conversational and concise."
    call_max_turns: int = Field(default=0, ge=0)
    call_llm_provider: str = "openai"
    call_tts_provider: str = "elevenlabs"
    call_stt_provider: str = "whisper"
    llm_model: str = "gpt-4o"
    openai_api_key: OptionalStr = None
    elevenlabs_api_key: OptionalStr = None
    elevenlabs_voice_id: OptionalStr = None
    apns_key_path: OptionalStr = None
    apns_key_id: OptionalStr = None
    apns_team_id: OptionalStr = None
    app_bundle_id: OptionalStr = None
```

- [ ] **Step 3: Create services package init**

Create `backend/app/services/__init__.py`:

```python
```

(Empty `__init__.py` — just makes `services` a package.)

- [ ] **Step 4: Create LLM provider abstraction**

Create `backend/app/services/llm/__init__.py`:

```python
from abc import ABC, abstractmethod
from collections.abc import AsyncIterator


class LLMProvider(ABC):
    """Abstract base for LLM text generation providers."""

    @abstractmethod
    async def generate_response(
        self, messages: list[dict], system_prompt: str
    ) -> AsyncIterator[str]:
        """Stream text chunks from the LLM."""
        ...


def get_llm_provider(provider_name: str, **kwargs) -> LLMProvider:
    if provider_name == "openai":
        from app.services.llm.openai_provider import OpenAILLMProvider

        return OpenAILLMProvider(**kwargs)
    raise ValueError(f"Unknown LLM provider: {provider_name}")
```

- [ ] **Step 5: Create OpenAI LLM provider**

Create `backend/app/services/llm/openai_provider.py`:

```python
from collections.abc import AsyncIterator

from openai import AsyncOpenAI

from app.services.llm import LLMProvider


class OpenAILLMProvider(LLMProvider):
    def __init__(self, api_key: str, model: str = "gpt-4o"):
        self._client = AsyncOpenAI(api_key=api_key)
        self._model = model

    async def generate_response(
        self, messages: list[dict], system_prompt: str
    ) -> AsyncIterator[str]:
        full_messages = [{"role": "system", "content": system_prompt}, *messages]
        stream = await self._client.chat.completions.create(
            model=self._model,
            messages=full_messages,
            stream=True,
        )
        async for chunk in stream:
            delta = chunk.choices[0].delta if chunk.choices else None
            if delta and delta.content:
                yield delta.content
```

- [ ] **Step 6: Create TTS provider abstraction**

Create `backend/app/services/tts/__init__.py`:

```python
from abc import ABC, abstractmethod
from collections.abc import AsyncIterator


class TTSProvider(ABC):
    """Abstract base for text-to-speech providers."""

    @abstractmethod
    async def synthesize(self, text: str) -> AsyncIterator[bytes]:
        """Convert text to audio bytes, yielding chunks as available."""
        ...


def get_tts_provider(provider_name: str, **kwargs) -> TTSProvider:
    if provider_name == "elevenlabs":
        from app.services.tts.elevenlabs_provider import ElevenLabsTTSProvider

        return ElevenLabsTTSProvider(**kwargs)
    raise ValueError(f"Unknown TTS provider: {provider_name}")
```

- [ ] **Step 7: Create ElevenLabs TTS provider**

Create `backend/app/services/tts/elevenlabs_provider.py`:

```python
from collections.abc import AsyncIterator

import httpx

from app.services.tts import TTSProvider


class ElevenLabsTTSProvider(TTSProvider):
    BASE_URL = "https://api.elevenlabs.io/v1"

    def __init__(self, api_key: str, voice_id: str):
        self._api_key = api_key
        self._voice_id = voice_id

    async def synthesize(self, text: str) -> AsyncIterator[bytes]:
        url = f"{self.BASE_URL}/text-to-speech/{self._voice_id}/stream"
        headers = {"xi-api-key": self._api_key, "Content-Type": "application/json"}
        payload = {
            "text": text,
            "model_id": "eleven_turbo_v2_5",
            "output_format": "mp3_44100_128",
        }
        async with httpx.AsyncClient(timeout=30.0) as client:
            async with client.stream("POST", url, json=payload, headers=headers) as resp:
                resp.raise_for_status()
                async for chunk in resp.aiter_bytes(chunk_size=4096):
                    yield chunk
```

- [ ] **Step 8: Create STT provider abstraction**

Create `backend/app/services/stt/__init__.py`:

```python
from abc import ABC, abstractmethod
from dataclasses import dataclass


@dataclass
class TranscriptionResult:
    text: str
    is_final: bool


class STTProvider(ABC):
    """Abstract base for speech-to-text providers."""

    @abstractmethod
    async def transcribe(self, audio_data: bytes) -> TranscriptionResult:
        """Transcribe a chunk of audio data."""
        ...


def get_stt_provider(provider_name: str, **kwargs) -> STTProvider:
    if provider_name == "whisper":
        from app.services.stt.whisper_provider import WhisperSTTProvider

        return WhisperSTTProvider(**kwargs)
    raise ValueError(f"Unknown STT provider: {provider_name}")
```

- [ ] **Step 9: Create Whisper STT provider**

Create `backend/app/services/stt/whisper_provider.py`:

```python
import io

from openai import AsyncOpenAI

from app.services.stt import STTProvider, TranscriptionResult


class WhisperSTTProvider(STTProvider):
    def __init__(self, api_key: str):
        self._client = AsyncOpenAI(api_key=api_key)

    async def transcribe(self, audio_data: bytes) -> TranscriptionResult:
        audio_file = io.BytesIO(audio_data)
        audio_file.name = "audio.wav"
        transcript = await self._client.audio.transcriptions.create(
            model="whisper-1",
            file=audio_file,
            response_format="text",
        )
        return TranscriptionResult(text=transcript.strip(), is_final=True)
```

- [ ] **Step 10: Run backend tests**

```bash
make backend-test
```

Expected: All existing tests pass. Provider code is not yet wired to routes.

- [ ] **Step 11: Commit**

```bash
git add -A
git commit -m "feat(backend): add LLM, TTS, STT provider abstractions with OpenAI + ElevenLabs defaults"
```

---

## Task 4: Backend — APNs Push Service

**Files:**
- Create: `backend/app/services/apns.py`

- [ ] **Step 1: Create APNs service**

Create `backend/app/services/apns.py`:

```python
import time

import httpx
import jwt

from app.core.config import get_settings
from app.logging_config import get_logger

logger = get_logger(__name__)

_apns_token: str | None = None
_apns_token_expiry: float = 0


def _get_apns_auth_token() -> str:
    """Generate or reuse a short-lived APNs JWT (valid ~50 minutes)."""
    global _apns_token, _apns_token_expiry
    now = time.time()
    if _apns_token and now < _apns_token_expiry:
        return _apns_token

    settings = get_settings()
    if not settings.apns_key_path or not settings.apns_key_id or not settings.apns_team_id:
        raise ValueError("APNs credentials not configured (APNS_KEY_PATH, APNS_KEY_ID, APNS_TEAM_ID)")

    with open(settings.apns_key_path) as f:
        private_key = f.read()

    token = jwt.encode(
        {"iss": settings.apns_team_id, "iat": int(now)},
        private_key,
        algorithm="ES256",
        headers={"kid": settings.apns_key_id},
    )
    _apns_token = token
    _apns_token_expiry = now + 3000  # refresh before 60-min expiry
    return token


async def send_voip_push(device_token: str, payload: dict | None = None) -> bool:
    """Send a VoIP push notification via APNs HTTP/2."""
    settings = get_settings()
    if not settings.app_bundle_id:
        raise ValueError("APP_BUNDLE_ID not configured")

    # Use sandbox for development, production for release
    host = "https://api.sandbox.push.apple.com"
    url = f"{host}/3/device/{device_token}"

    apns_payload = payload or {"aps": {}, "type": "call"}
    headers = {
        "authorization": f"bearer {_get_apns_auth_token()}",
        "apns-topic": f"{settings.app_bundle_id}.voip",
        "apns-push-type": "voip",
        "apns-priority": "10",
        "apns-expiration": "0",
    }

    async with httpx.AsyncClient(http2=True) as client:
        resp = await client.post(url, json=apns_payload, headers=headers)

    if resp.status_code == 200:
        logger.info("voip_push_sent", device_token=device_token[:8])
        return True
    else:
        logger.error(
            "voip_push_failed",
            status=resp.status_code,
            body=resp.text,
            device_token=device_token[:8],
        )
        return False
```

- [ ] **Step 2: Commit**

```bash
git add backend/app/services/apns.py
git commit -m "feat(backend): add APNs VoIP push service"
```

---

## Task 5: Backend — Call Router and WebSocket Session

**Files:**
- Create: `backend/app/schemas/call.py`
- Create: `backend/app/services/call_session.py`
- Create: `backend/app/api/v1/call.py`
- Modify: `backend/app/api/v1/router.py`

- [ ] **Step 1: Create call schemas**

Create `backend/app/schemas/call.py`:

```python
from pydantic import BaseModel, Field


class DeviceTokenUpdate(BaseModel):
    apns_device_token: str | None = Field(None, max_length=200)
    apns_voip_token: str | None = Field(None, max_length=200)


class CallTriggerResponse(BaseModel):
    status: str
    detail: str | None = None
```

- [ ] **Step 2: Create CallSessionManager**

Create `backend/app/services/call_session.py`:

```python
import asyncio
import base64
import json

from fastapi import WebSocket

from app.core.config import get_settings
from app.logging_config import get_logger
from app.services.llm import get_llm_provider
from app.services.stt import get_stt_provider
from app.services.tts import get_tts_provider

logger = get_logger(__name__)


class CallSessionManager:
    """Orchestrates a single AI call over WebSocket."""

    def __init__(self, ws: WebSocket, user_id: str):
        self._ws = ws
        self._user_id = user_id
        self._settings = get_settings()
        self._messages: list[dict] = []
        self._turn_count = 0
        self._audio_buffer = bytearray()
        self._is_ai_speaking = False
        self._cancelled = False

        self._llm = get_llm_provider(
            self._settings.call_llm_provider,
            api_key=self._settings.openai_api_key or "",
            model=self._settings.llm_model,
        )
        self._tts = get_tts_provider(
            self._settings.call_tts_provider,
            api_key=self._settings.elevenlabs_api_key or "",
            voice_id=self._settings.elevenlabs_voice_id or "",
        )
        self._stt = get_stt_provider(
            self._settings.call_stt_provider,
            api_key=self._settings.openai_api_key or "",
        )

    async def run(self):
        """Main call loop."""
        await self._send({"type": "call_started"})
        logger.info("call_started", user_id=self._user_id[:8])

        # AI speaks first
        await self._ai_speak()

        # Listen for messages from iOS
        try:
            while not self._cancelled:
                raw = await self._ws.receive_text()
                msg = json.loads(raw)
                await self._handle_message(msg)
        except Exception:
            logger.info("websocket_closed", user_id=self._user_id[:8])
        finally:
            if not self._cancelled:
                await self._end_call("hangup")

    async def _handle_message(self, msg: dict):
        msg_type = msg.get("type")

        if msg_type == "user_audio":
            audio_bytes = base64.b64decode(msg["data"])
            self._audio_buffer.extend(audio_bytes)

        elif msg_type == "interrupt":
            logger.info("user_interrupted", user_id=self._user_id[:8])
            self._is_ai_speaking = False
            await self._send({"type": "clear_buffer"})

        elif msg_type == "hangup":
            await self._end_call("hangup")

        elif msg_type == "user_done_speaking":
            await self._process_user_audio()

    async def _process_user_audio(self):
        """Run STT on accumulated audio, then generate AI response."""
        if not self._audio_buffer:
            return

        audio_data = bytes(self._audio_buffer)
        self._audio_buffer.clear()

        # STT
        result = await self._stt.transcribe(audio_data)
        await self._send({
            "type": "user_transcript",
            "text": result.text,
            "is_final": result.is_final,
        })

        if not result.text.strip():
            await self._send({"type": "ai_done"})
            return

        self._messages.append({"role": "user", "content": result.text})
        logger.info("user_transcript", text=result.text[:50], user_id=self._user_id[:8])

        await self._ai_speak()

    async def _ai_speak(self):
        """Generate LLM response, convert to speech, stream audio chunks."""
        self._is_ai_speaking = True
        self._turn_count += 1

        # Check max turns
        max_turns = self._settings.call_max_turns
        if max_turns > 0 and self._turn_count > max_turns:
            await self._end_call("max_turns")
            return

        # LLM — collect full text (TTS needs complete sentences for quality)
        full_text = ""
        async for chunk in self._llm.generate_response(
            self._messages, self._settings.call_system_prompt
        ):
            if not self._is_ai_speaking:
                break
            full_text += chunk

        if not self._is_ai_speaking:
            return

        self._messages.append({"role": "assistant", "content": full_text})
        await self._send({"type": "ai_text", "text": full_text})

        # TTS — stream audio chunks
        async for audio_chunk in self._tts.synthesize(full_text):
            if not self._is_ai_speaking:
                break
            encoded = base64.b64encode(audio_chunk).decode("ascii")
            await self._send({"type": "ai_audio", "data": encoded})

        if self._is_ai_speaking:
            self._is_ai_speaking = False
            await self._send({"type": "ai_done"})

            # Check if this was the last allowed turn
            if max_turns > 0 and self._turn_count >= max_turns:
                await self._end_call("max_turns")

    async def _end_call(self, reason: str):
        self._cancelled = True
        self._is_ai_speaking = False
        logger.info("call_ended", reason=reason, turns=self._turn_count, user_id=self._user_id[:8])
        try:
            await self._send({"type": "call_ended", "reason": reason})
        except Exception:
            pass

    async def _send(self, data: dict):
        await self._ws.send_text(json.dumps(data))
```

- [ ] **Step 3: Create call router**

Create `backend/app/api/v1/call.py`:

```python
"""Call endpoints — trigger VoIP push and WebSocket call session."""

from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect

from app.core.auth import AuthenticatedClient, get_authenticated_client, verify_jwt
from app.core.config import get_settings
from app.schemas.call import CallTriggerResponse, DeviceTokenUpdate
from app.services.apns import send_voip_push
from app.services.call_session import CallSessionManager

router = APIRouter(prefix="/call", tags=["call"])


@router.patch("/device-tokens")
async def update_device_tokens(
    payload: DeviceTokenUpdate,
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> dict:
    """Store APNs and/or VoIP push tokens for the authenticated user."""
    user_id = auth.payload["sub"]
    changes = payload.model_dump(exclude_none=True)
    if not changes:
        raise HTTPException(status_code=422, detail="No token fields provided.")
    await auth.client.table("profiles").update(changes).eq("id", user_id).execute()
    return {"status": "ok"}


@router.post("/trigger", response_model=CallTriggerResponse)
async def trigger_call(
    auth: AuthenticatedClient = Depends(get_authenticated_client),
) -> CallTriggerResponse:
    """Send a VoIP push to the authenticated user's device to start a call."""
    user_id = auth.payload["sub"]
    res = await (
        auth.client.table("profiles")
        .select("apns_voip_token")
        .eq("id", user_id)
        .limit(1)
        .execute()
    )
    rows = res.data or []
    if not rows or not rows[0].get("apns_voip_token"):
        raise HTTPException(status_code=400, detail="No VoIP token registered for this user.")

    token = rows[0]["apns_voip_token"]
    success = await send_voip_push(token, payload={"aps": {}, "user_id": user_id})
    if not success:
        raise HTTPException(status_code=502, detail="Failed to send VoIP push.")

    return CallTriggerResponse(status="push_sent")


@router.websocket("/ws")
async def call_websocket(ws: WebSocket, token: str = ""):
    """WebSocket endpoint for a live AI call session.

    Connect with: ws://host/api/v1/call/ws?token=<JWT>
    """
    if not token:
        await ws.close(code=4001, reason="Missing token")
        return

    # Verify JWT
    import jwt as pyjwt

    settings = get_settings()
    try:
        # Reuse the same verification logic as verify_jwt but inline for WS
        from app.core.auth import _get_jwks, _decode_token

        jwks = await _get_jwks()
        payload = _decode_token(token, jwks)
        user_id = payload.get("sub", "unknown")
    except Exception:
        await ws.close(code=4001, reason="Invalid token")
        return

    await ws.accept()
    session = CallSessionManager(ws, user_id=user_id)
    await session.run()
```

- [ ] **Step 4: Mount call router in router.py**

Add to the top of `backend/app/api/v1/router.py`, after the existing imports:

```python
from app.api.v1.call import router as call_router
```

And after `api_router = APIRouter()`, add:

```python
api_router.include_router(call_router)
```

- [ ] **Step 5: Run backend tests**

```bash
make backend-test
```

Expected: All tests pass.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(backend): add call router with VoIP trigger, WebSocket session, and provider pipeline"
```

---

## Task 6: iOS — Project Capabilities and Entitlements

**Files:**
- Modify: `ios/PhoneAppTest/Project.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest.entitlements`

- [ ] **Step 1: Add capabilities and Info.plist keys to Project.swift**

In `ios/PhoneAppTest/Project.swift`, add to the `infoPlist` dictionary (after the existing keys):

```swift
"NSMicrophoneUsageDescription": .string("This app needs your microphone to capture your voice during AI calls."),
"NSSpeechRecognitionUsageDescription": .string("This app uses speech recognition during calls."),
"UIBackgroundModes": .array([
    "voip",
    "audio",
]),
```

After `entitlements: .file(path: "PhoneAppTest.entitlements"),` add:

```swift
capabilities: [
    .pushNotifications,
    .backgroundModes(options: [.voip, .audio]),
],
```

- [ ] **Step 2: Update entitlements**

Replace the contents of `ios/PhoneAppTest/PhoneAppTest.entitlements` with:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.applesignin</key>
	<array>
		<string>Default</string>
	</array>
	<key>aps-environment</key>
	<string>development</string>
	<key>com.apple.developer.pushkit.token-list</key>
	<array>
		<string>voip</string>
	</array>
</dict>
</plist>
```

- [ ] **Step 3: Regenerate and build**

```bash
make ios-gen && make ios-build
```

Expected: Clean build.

- [ ] **Step 4: Commit**

```bash
git add ios/PhoneAppTest/Project.swift ios/PhoneAppTest/PhoneAppTest.entitlements
git commit -m "feat(ios): add push notifications, VoIP background mode, and mic entitlements"
```

---

## Task 7: iOS — Call Infrastructure Services

**Files:**
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/DeviceTokenService.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/PushKitService.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/CallKitService.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/WebSocketClient.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/MicCaptureService.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/AudioStreamPlayer.swift`

- [ ] **Step 1: Create DeviceTokenService**

Create `ios/PhoneAppTest/PhoneAppTest/Services/DeviceTokenService.swift`:

```swift
import OSLog
import UIKit
import UserNotifications

@Observable
@MainActor
final class DeviceTokenService: NSObject {
    private(set) var apnsToken: String?
    private(set) var voipToken: String?

    func registerForPushNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error {
                AppLog.call.error("Push auth error: \(error.localizedDescription, privacy: .public)")
                return
            }
            guard granted else {
                AppLog.call.info("Push notifications permission denied")
                return
            }
            Task { @MainActor in
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    func didRegisterForRemoteNotifications(deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        apnsToken = hex
        AppLog.call.info("APNs device token: \(hex.prefix(8), privacy: .public)…")
    }

    func setVoIPToken(_ hex: String) {
        voipToken = hex
    }

    func uploadTokens(accessToken: String?) async {
        do {
            try await BackendAPIService.uploadDeviceTokens(
                apnsToken: apnsToken,
                voipToken: voipToken,
                accessToken: accessToken
            )
            AppLog.call.info("Device tokens uploaded")
        } catch {
            AppLog.call.error("Token upload failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
```

- [ ] **Step 2: Create CallKitService**

Create `ios/PhoneAppTest/PhoneAppTest/Services/CallKitService.swift`:

```swift
import AVFoundation
import CallKit
import OSLog

@Observable
@MainActor
final class CallKitService: NSObject {
    var onCallAnswered: ((UUID) -> Void)?
    var onCallEnded: ((UUID) -> Void)?

    private let provider: CXProvider
    private let controller = CXCallController()
    private(set) var activeCallUUID: UUID?

    override init() {
        let config = CXProviderConfiguration()
        config.localizedName = "AI Call Test"
        config.supportsVideo = false
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    func reportIncomingCall(callerName: String = "AI Call Test") {
        let uuid = UUID()
        activeCallUUID = uuid
        let handle = CXHandle(type: .generic, value: callerName)
        let update = CXCallUpdate()
        update.remoteHandle = handle
        update.localizedCallerName = callerName
        update.hasVideo = false

        provider.reportNewIncomingCall(with: uuid, update: update) { error in
            if let error {
                AppLog.call.error("reportNewIncomingCall failed: \(error.localizedDescription, privacy: .public)")
            } else {
                AppLog.call.info("Incoming call reported: \(uuid.uuidString.prefix(8), privacy: .public)")
            }
        }
    }

    func endCall() {
        guard let uuid = activeCallUUID else { return }
        let action = CXEndCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { error in
            if let error {
                AppLog.call.error("endCall failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

extension CallKitService: CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        AppLog.call.info("CXProvider reset")
        if let uuid = activeCallUUID {
            onCallEnded?(uuid)
            activeCallUUID = nil
        }
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        AppLog.call.info("User answered call")
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true)
        action.fulfill()
        if let uuid = activeCallUUID {
            onCallAnswered?(uuid)
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        AppLog.call.info("Call ended")
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        action.fulfill()
        if let uuid = activeCallUUID {
            onCallEnded?(uuid)
            activeCallUUID = nil
        }
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        AppLog.call.info("CallKit audio session activated")
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        AppLog.call.info("CallKit audio session deactivated")
    }
}
```

- [ ] **Step 3: Create PushKitService**

Create `ios/PhoneAppTest/PhoneAppTest/Services/PushKitService.swift`:

```swift
import OSLog
import PushKit

final class PushKitService: NSObject, PKPushRegistryDelegate {
    private let registry = PKPushRegistry(queue: .main)
    private let callKit: CallKitService
    private let deviceTokenService: DeviceTokenService
    private var accessTokenProvider: (() -> String?)?

    init(callKit: CallKitService, deviceTokenService: DeviceTokenService) {
        self.callKit = callKit
        self.deviceTokenService = deviceTokenService
        super.init()
        registry.delegate = self
        registry.desiredPushTypes = [.voIP]
    }

    func setAccessTokenProvider(_ provider: @escaping () -> String?) {
        self.accessTokenProvider = provider
    }

    // MARK: - PKPushRegistryDelegate

    func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
        guard type == .voIP else { return }
        let hex = credentials.token.map { String(format: "%02x", $0) }.joined()
        AppLog.call.info("VoIP token: \(hex.prefix(8), privacy: .public)…")

        Task { @MainActor in
            deviceTokenService.setVoIPToken(hex)
            await deviceTokenService.uploadTokens(accessToken: accessTokenProvider?())
        }
    }

    func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        guard type == .voIP else {
            completion()
            return
        }
        AppLog.call.info("VoIP push received")
        Task { @MainActor in
            callKit.reportIncomingCall()
        }
        completion()
    }

    func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
        AppLog.call.warning("VoIP push token invalidated")
    }
}
```

- [ ] **Step 4: Create WebSocketClient**

Create `ios/PhoneAppTest/PhoneAppTest/Services/WebSocketClient.swift`:

```swift
import Foundation
import OSLog

@Observable
@MainActor
final class WebSocketClient {
    enum State: Equatable {
        case disconnected
        case connecting
        case connected
    }

    private(set) var state: State = .disconnected
    var onMessage: ((CallMessage) -> Void)?

    private var task: URLSessionWebSocketTask?

    func connect(token: String) {
        guard state == .disconnected else { return }
        state = .connecting

        let urlString = APIConfig.backendURL
            .absoluteString
            .replacingOccurrences(of: "http://", with: "ws://")
            .replacingOccurrences(of: "https://", with: "wss://")
        guard let url = URL(string: "\(urlString)api/v1/call/ws?token=\(token)") else {
            AppLog.call.error("Invalid WebSocket URL")
            state = .disconnected
            return
        }

        let session = URLSession(configuration: .default)
        task = session.webSocketTask(with: url)
        task?.resume()
        state = .connected
        AppLog.call.info("WebSocket connected")
        receiveLoop()
    }

    func send(_ message: CallMessage) {
        guard let task, state == .connected else { return }
        do {
            let data = try JSONEncoder().encode(message)
            let string = String(data: data, encoding: .utf8) ?? ""
            task.send(.string(string)) { error in
                if let error {
                    AppLog.call.error("WS send error: \(error.localizedDescription, privacy: .public)")
                }
            }
        } catch {
            AppLog.call.error("WS encode error: \(error.localizedDescription, privacy: .public)")
        }
    }

    func disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        state = .disconnected
        AppLog.call.info("WebSocket disconnected")
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.state == .connected else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let text):
                        if let data = text.data(using: .utf8),
                           let msg = try? JSONDecoder().decode(CallMessage.self, from: data) {
                            self.onMessage?(msg)
                        }
                    case .data:
                        break
                    @unknown default:
                        break
                    }
                    self.receiveLoop()
                case .failure(let error):
                    AppLog.call.error("WS receive error: \(error.localizedDescription, privacy: .public)")
                    self.state = .disconnected
                }
            }
        }
    }
}

/// Messages sent and received over the call WebSocket.
enum CallMessage: Codable {
    case userAudio(data: String)
    case userDoneSpeaking
    case interrupt
    case hangup
    case callStarted
    case aiAudio(data: String)
    case aiText(text: String)
    case aiDone
    case userTranscript(text: String, isFinal: Bool)
    case clearBuffer
    case callEnded(reason: String)

    enum CodingKeys: String, CodingKey {
        case type, data, text, reason
        case isFinal = "is_final"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "user_audio":
            self = .userAudio(data: try container.decode(String.self, forKey: .data))
        case "user_done_speaking":
            self = .userDoneSpeaking
        case "interrupt":
            self = .interrupt
        case "hangup":
            self = .hangup
        case "call_started":
            self = .callStarted
        case "ai_audio":
            self = .aiAudio(data: try container.decode(String.self, forKey: .data))
        case "ai_text":
            self = .aiText(text: try container.decode(String.self, forKey: .text))
        case "ai_done":
            self = .aiDone
        case "user_transcript":
            self = .userTranscript(
                text: try container.decode(String.self, forKey: .text),
                isFinal: try container.decode(Bool.self, forKey: .isFinal)
            )
        case "clear_buffer":
            self = .clearBuffer
        case "call_ended":
            self = .callEnded(reason: try container.decode(String.self, forKey: .reason))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "Unknown message type: \(type)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .userAudio(let data):
            try container.encode("user_audio", forKey: .type)
            try container.encode(data, forKey: .data)
        case .userDoneSpeaking:
            try container.encode("user_done_speaking", forKey: .type)
        case .interrupt:
            try container.encode("interrupt", forKey: .type)
        case .hangup:
            try container.encode("hangup", forKey: .type)
        case .callStarted:
            try container.encode("call_started", forKey: .type)
        case .aiAudio(let data):
            try container.encode("ai_audio", forKey: .type)
            try container.encode(data, forKey: .data)
        case .aiText(let text):
            try container.encode("ai_text", forKey: .type)
            try container.encode(text, forKey: .text)
        case .aiDone:
            try container.encode("ai_done", forKey: .type)
        case .userTranscript(let text, let isFinal):
            try container.encode("user_transcript", forKey: .type)
            try container.encode(text, forKey: .text)
            try container.encode(isFinal, forKey: .isFinal)
        case .clearBuffer:
            try container.encode("clear_buffer", forKey: .type)
        case .callEnded(let reason):
            try container.encode("call_ended", forKey: .type)
            try container.encode(reason, forKey: .reason)
        }
    }
}
```

- [ ] **Step 5: Create MicCaptureService**

Create `ios/PhoneAppTest/PhoneAppTest/Services/MicCaptureService.swift`:

```swift
import AVFoundation
import Foundation
import OSLog

@Observable
@MainActor
final class MicCaptureService {
    private(set) var isCapturing = false
    var onAudioChunk: ((Data) -> Void)?
    var onInterrupt: (() -> Void)?

    var interruptionThreshold: Float = 0.015

    private let engine = AVAudioEngine()
    private var isMonitoringOnly = false

    func startCapture() {
        guard !isCapturing else { return }
        isCapturing = true
        isMonitoringOnly = false
        installTap()
    }

    func startMonitoring() {
        guard !isCapturing else { return }
        isCapturing = true
        isMonitoringOnly = true
        installTap()
    }

    func stop() {
        guard isCapturing else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        isCapturing = false
        AppLog.call.info("Mic capture stopped")
    }

    private func installTap() {
        let inputNode = engine.inputNode
        let recordingFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
        let outputFormat = inputNode.outputFormat(forBus: 0)

        guard let converter = AVAudioConverter(from: outputFormat, to: recordingFormat) else {
            AppLog.call.error("Failed to create audio converter")
            isCapturing = false
            return
        }

        inputNode.installTap(onBus: 0, bufferSize: 1600, format: outputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let rms = Self.rms(buffer: buffer)

            if self.isMonitoringOnly {
                if rms > self.interruptionThreshold {
                    Task { @MainActor in self.onInterrupt?() }
                }
                return
            }

            let frameCount = AVAudioFrameCount(recordingFormat.sampleRate * 0.1)
            guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: recordingFormat, frameCapacity: frameCount) else { return }
            var error: NSError?
            converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }
            if let error {
                AppLog.call.error("Audio conversion error: \(error.localizedDescription, privacy: .public)")
                return
            }

            if let channelData = convertedBuffer.int16ChannelData {
                let data = Data(bytes: channelData[0], count: Int(convertedBuffer.frameLength) * 2)
                Task { @MainActor in self.onAudioChunk?(data) }
            }
        }

        engine.prepare()
        do {
            try engine.start()
            AppLog.call.info("Mic capture started (monitoring=\(self.isMonitoringOnly, privacy: .public))")
        } catch {
            AppLog.call.error("Mic engine start failed: \(error.localizedDescription, privacy: .public)")
            isCapturing = false
        }
    }

    private static func rms(buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData else { return 0 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }
        let ptr = data[0]
        var sum: Float = 0
        for i in 0 ..< frameCount {
            sum += ptr[i] * ptr[i]
        }
        return sqrt(sum / Float(frameCount))
    }
}
```

- [ ] **Step 6: Create AudioStreamPlayer**

Create `ios/PhoneAppTest/PhoneAppTest/Services/AudioStreamPlayer.swift`:

```swift
import AVFoundation
import Foundation
import OSLog

@Observable
@MainActor
final class AudioStreamPlayer {
    private(set) var isPlaying = false
    var onFinished: (() -> Void)?

    private var player: AVAudioPlayer?
    private var audioQueue: [Data] = []
    private var isProcessingQueue = false

    func enqueue(audioData: Data) {
        audioQueue.append(audioData)
        if !isProcessingQueue {
            playNext()
        }
    }

    func clearBuffer() {
        audioQueue.removeAll()
        player?.stop()
        player = nil
        isPlaying = false
        isProcessingQueue = false
        AppLog.call.info("Audio buffer cleared")
    }

    func stop() {
        clearBuffer()
    }

    private func playNext() {
        guard !audioQueue.isEmpty else {
            isPlaying = false
            isProcessingQueue = false
            onFinished?()
            return
        }

        isProcessingQueue = true
        isPlaying = true
        let data = audioQueue.removeFirst()

        do {
            player = try AVAudioPlayer(data: data, fileTypeHint: "mp3")
            player?.delegate = self
            player?.prepareToPlay()
            player?.play()
        } catch {
            AppLog.call.error("AVAudioPlayer error: \(error.localizedDescription, privacy: .public)")
            playNext()
        }
    }
}

extension AudioStreamPlayer: @preconcurrency AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playNext()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            AppLog.call.error("Audio decode error: \(error?.localizedDescription ?? "unknown", privacy: .public)")
            self.playNext()
        }
    }
}
```

- [ ] **Step 7: Add uploadDeviceTokens and triggerCall to BackendAPIService**

In `ios/PhoneAppTest/PhoneAppTest/Services/BackendAPIService.swift`, add after the `// MARK: - Profile` section:

```swift
    // MARK: - Call

    static func uploadDeviceTokens(
        apnsToken: String? = nil,
        voipToken: String? = nil,
        accessToken: String?
    ) async throws {
        struct Payload: Encodable {
            let apns_device_token: String?
            let apns_voip_token: String?
        }
        let body = try encoder.encode(Payload(apns_device_token: apnsToken, apns_voip_token: voipToken))
        _ = try await request(
            method: "PATCH",
            path: "api/v1/call/device-tokens",
            bodyData: body,
            accessToken: accessToken
        )
    }

    static func triggerCall(accessToken: String?) async throws {
        _ = try await request(
            method: "POST",
            path: "api/v1/call/trigger",
            accessToken: accessToken
        )
    }
```

- [ ] **Step 8: Build to verify**

```bash
make ios-gen && make ios-build
```

Expected: Clean build.

- [ ] **Step 9: Commit**

```bash
git add -A
git commit -m "feat(ios): add call infrastructure — DeviceTokenService, CallKit, PushKit, WebSocket, mic, audio player"
```

---

## Task 8: iOS — CallManager State Machine

**Files:**
- Create: `ios/PhoneAppTest/PhoneAppTest/Services/CallManager.swift`
- Create: `ios/PhoneAppTest/PhoneAppTestTests/CallManagerTests.swift`

- [ ] **Step 1: Write failing tests**

Create `ios/PhoneAppTest/PhoneAppTestTests/CallManagerTests.swift`:

```swift
import Testing
@testable import PhoneAppTest

@Suite("CallManager")
@MainActor
struct CallManagerTests {

    @Test("Initial state is idle")
    func initialStateIsIdle() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.state == .idle)
    }

    @Test("Turn count starts at zero")
    func turnCountStartsAtZero() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.turnCount == 0)
    }

    @Test("Transcript starts empty")
    func transcriptStartsEmpty() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.transcript.isEmpty)
    }

    @Test("endCall transitions to done")
    func endCallTransitionsToDone() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        manager.endCall()
        #expect(manager.state == .done)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
make ios-test
```

Expected: `CallManager` type not found.

- [ ] **Step 3: Create CallManager**

Create `ios/PhoneAppTest/PhoneAppTest/Services/CallManager.swift`:

```swift
import Foundation
import OSLog

@Observable
@MainActor
final class CallManager {
    enum State: Equatable {
        case idle
        case connecting
        case aiSpeaking
        case userSpeaking
        case processing
        case done
    }

    private(set) var state: State = .idle
    private(set) var turnCount: Int = 0
    private(set) var transcript: [(role: String, text: String)] = []

    private let callKit: CallKitService
    private let webSocket: WebSocketClient
    private let mic: MicCaptureService
    private let audioPlayer: AudioStreamPlayer
    private var accessTokenProvider: (() -> String?)?
    private var silenceTimer: Task<Void, Never>?
    var silenceThresholdSeconds: TimeInterval = 1.5

    init(callKit: CallKitService, webSocket: WebSocketClient, mic: MicCaptureService, audioPlayer: AudioStreamPlayer) {
        self.callKit = callKit
        self.webSocket = webSocket
        self.mic = mic
        self.audioPlayer = audioPlayer
        setupCallbacks()
    }

    func setAccessTokenProvider(_ provider: @escaping () -> String?) {
        self.accessTokenProvider = provider
    }

    func startCall() {
        guard state == .idle else { return }
        state = .connecting
        AppLog.call.info("Call starting — connecting WebSocket")

        guard let token = accessTokenProvider?() else {
            AppLog.call.error("No access token for WebSocket")
            state = .done
            return
        }
        webSocket.connect(token: token)
    }

    func endCall() {
        AppLog.call.info("Call ending")
        silenceTimer?.cancel()
        silenceTimer = nil
        mic.stop()
        audioPlayer.stop()
        webSocket.send(.hangup)
        webSocket.disconnect()
        state = .done
        callKit.endCall()
    }

    // MARK: - Private

    private func setupCallbacks() {
        webSocket.onMessage = { [weak self] message in
            self?.handleMessage(message)
        }

        audioPlayer.onFinished = { [weak self] in
            guard let self, self.state == .aiSpeaking else { return }
            self.startListening()
        }

        mic.onAudioChunk = { [weak self] data in
            guard let self, self.state == .userSpeaking else { return }
            let base64 = data.base64EncodedString()
            self.webSocket.send(.userAudio(data: base64))
            self.resetSilenceTimer()
        }

        mic.onInterrupt = { [weak self] in
            guard let self, self.state == .aiSpeaking else { return }
            AppLog.call.info("User interrupted AI")
            self.audioPlayer.clearBuffer()
            self.webSocket.send(.interrupt)
            self.startListening()
        }
    }

    private func handleMessage(_ message: CallMessage) {
        switch message {
        case .callStarted:
            state = .aiSpeaking
            mic.startMonitoring()
            AppLog.call.info("Call started — AI speaking")

        case .aiAudio(let data):
            guard state == .aiSpeaking, let audioData = Data(base64Encoded: data) else { return }
            audioPlayer.enqueue(audioData: audioData)

        case .aiText(let text):
            turnCount += 1
            transcript.append((role: "ai", text: text))

        case .aiDone:
            if state == .aiSpeaking {
                startListening()
            }

        case .userTranscript(let text, let isFinal):
            if isFinal && !text.isEmpty {
                transcript.append((role: "user", text: text))
            }

        case .clearBuffer:
            audioPlayer.clearBuffer()

        case .callEnded(let reason):
            AppLog.call.info("Call ended by backend: \(reason, privacy: .public)")
            silenceTimer?.cancel()
            mic.stop()
            audioPlayer.stop()
            webSocket.disconnect()
            state = .done

        default:
            break
        }
    }

    private func startListening() {
        state = .userSpeaking
        mic.stop()
        mic.startCapture()
        AppLog.call.info("Listening to user")
        resetSilenceTimer()
    }

    private func resetSilenceTimer() {
        silenceTimer?.cancel()
        let threshold = silenceThresholdSeconds
        silenceTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(threshold))
            guard !Task.isCancelled, let self, self.state == .userSpeaking else { return }
            AppLog.call.info("Silence detected — sending audio to backend")
            self.mic.stop()
            self.state = .processing
            self.webSocket.send(.userDoneSpeaking)
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
make ios-test
```

Expected: `CallManagerTests` suite passes (4 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(ios): add CallManager state machine with tests"
```

---

## Task 9: iOS — CallTestView and ViewModel

**Files:**
- Create: `ios/PhoneAppTest/PhoneAppTest/ViewModels/CallTestViewModel.swift`
- Create: `ios/PhoneAppTest/PhoneAppTest/Views/CallTestView.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/Views/RootView.swift`
- Modify: `ios/PhoneAppTest/PhoneAppTest/PhoneAppTestApp.swift`

- [ ] **Step 1: Create CallTestViewModel**

Create `ios/PhoneAppTest/PhoneAppTest/ViewModels/CallTestViewModel.swift`:

```swift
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

    func signOut() async {
        await authService.signOut()
    }
}
```

- [ ] **Step 2: Create CallTestView**

Create `ios/PhoneAppTest/PhoneAppTest/Views/CallTestView.swift`:

```swift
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
                    Task { await vm.signOut() }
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
```

- [ ] **Step 3: Update RootView to use CallTestView**

Replace the placeholder text in `ios/PhoneAppTest/PhoneAppTest/Views/RootView.swift`. Change:

```swift
Text("Call Test View — coming soon")
```

to:

```swift
CallTestView()
```

- [ ] **Step 4: Update PhoneAppTestApp.swift — wire call services**

Replace the full contents of `ios/PhoneAppTest/PhoneAppTest/PhoneAppTestApp.swift` with:

```swift
import OSLog
import PostHog
import SwiftUI

@main
struct PhoneAppTestApp: App {
    @State private var authService: AuthService
    @State private var callKitService = CallKitService()
    @State private var webSocket = WebSocketClient()
    @State private var mic = MicCaptureService()
    @State private var audioPlayer = AudioStreamPlayer()
    @State private var callManager: CallManager
    @State private var deviceTokenService = DeviceTokenService()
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
```

- [ ] **Step 5: Build to verify**

```bash
make ios-gen && make ios-build
```

Expected: Clean build.

- [ ] **Step 6: Run tests**

```bash
make ios-test
```

Expected: All tests pass including `CallManagerTests`.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(ios): add CallTestView UI and wire all call services into app lifecycle"
```

---

## Task 10: Backend Tests

**Files:**
- Create: `backend/tests/unit/test_call_schemas.py`
- Create: `backend/tests/api/test_call_routes.py`

- [ ] **Step 1: Write schema tests**

Create `backend/tests/unit/test_call_schemas.py`:

```python
from app.schemas.call import CallTriggerResponse, DeviceTokenUpdate


def test_device_token_update_accepts_partial():
    payload = DeviceTokenUpdate(apns_voip_token="abc123")
    assert payload.apns_voip_token == "abc123"
    assert payload.apns_device_token is None


def test_device_token_update_accepts_both():
    payload = DeviceTokenUpdate(apns_device_token="token1", apns_voip_token="token2")
    assert payload.apns_device_token == "token1"
    assert payload.apns_voip_token == "token2"


def test_call_trigger_response():
    resp = CallTriggerResponse(status="push_sent")
    assert resp.status == "push_sent"
    assert resp.detail is None
```

- [ ] **Step 2: Run tests**

```bash
make backend-test
```

Expected: All tests pass.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "test(backend): add unit tests for call schemas"
```

---

## Task 11: Final Validation

- [ ] **Step 1: Run full make validate**

```bash
make validate
```

Expected: lint + backend tests + iOS tests + iOS build all green.

- [ ] **Step 2: Verify backend starts locally**

```bash
cd backend && uv run uvicorn app.main:app --reload --port 8000
```

Expected: Server starts, `/docs` shows call endpoints.

- [ ] **Step 3: Commit**

```bash
git commit --allow-empty -m "chore: AI call test harness implementation complete"
```

---

## Self-Review

**Spec coverage check:**
- ✅ VoIP push path ("Call me" button) → `BackendAPIService.triggerCall` → `call.py:trigger_call` → `apns.py` → PushKit → CallKit
- ✅ Local debug path ("Test call locally") → `CallManager.startCall()` directly, `#if DEBUG`
- ✅ Device token registration → `DeviceTokenService` + `PushKitService` → `PATCH /call/device-tokens`
- ✅ WebSocket protocol (all message types) → `WebSocketClient` + `CallMessage` enum + `call_session.py`
- ✅ State machine (idle→connecting→aiSpeaking→userSpeaking→processing→done) → `CallManager`
- ✅ Interruption flow → `MicCaptureService.onInterrupt` → `interrupt` message → `clear_buffer` response
- ✅ LLM provider abstraction → `LLMProvider` ABC + `OpenAILLMProvider`
- ✅ TTS provider abstraction → `TTSProvider` ABC + `ElevenLabsTTSProvider`
- ✅ STT on backend → `STTProvider` ABC + `WhisperSTTProvider`
- ✅ Configurable max turns → `CALL_MAX_TURNS` env var + `CallSessionManager` enforcement
- ✅ System prompt configurable → `CALL_SYSTEM_PROMPT` env var
- ✅ Strip notes/paywall/RevenueCat → Task 1
- ✅ Keep auth → AuthService, AuthView, RootView preserved
- ✅ Call Test UI with status, transcript, turn counter → `CallTestView`
- ✅ Supabase migration for device tokens → Task 2

**Placeholder scan:** No TBD/TODO found.

**Type consistency check:**
- `CallMessage` enum cases match WebSocket protocol types ✅
- `CallManager.State` matches spec states ✅
- `BackendAPIService` methods match backend endpoints ✅
- Provider ABC method signatures consistent between `__init__.py` and implementations ✅
