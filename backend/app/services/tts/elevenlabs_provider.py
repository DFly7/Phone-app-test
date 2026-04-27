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
