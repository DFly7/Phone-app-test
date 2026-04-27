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
        self._speak_task: asyncio.Task | None = None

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

        # Start AI opening concurrently with the receive loop
        self._speak_task = asyncio.create_task(self._ai_speak())

        # Receive loop runs concurrently with any active speak task
        try:
            while not self._cancelled:
                raw = await self._ws.receive_text()
                msg = json.loads(raw)
                await self._handle_message(msg)
        except Exception:
            logger.info("websocket_closed", user_id=self._user_id[:8])
        finally:
            if self._speak_task:
                self._speak_task.cancel()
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
            if self._speak_task and not self._speak_task.done():
                self._speak_task.cancel()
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
        await self._send(
            {
                "type": "user_transcript",
                "text": result.text,
                "is_final": result.is_final,
            }
        )

        if not result.text.strip():
            await self._send({"type": "ai_done"})
            return

        self._messages.append({"role": "user", "content": result.text})
        logger.info("user_transcript", text=result.text[:50], user_id=self._user_id[:8])

        self._speak_task = asyncio.create_task(self._ai_speak())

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
