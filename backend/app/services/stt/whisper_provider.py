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
