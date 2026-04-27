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
