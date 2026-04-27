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
