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
