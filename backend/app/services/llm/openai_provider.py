from collections.abc import AsyncIterator
from typing import cast

from openai import AsyncOpenAI
from openai._streaming import AsyncStream
from openai.types.chat import ChatCompletionChunk, ChatCompletionMessageParam

from app.services.llm import LLMProvider


class OpenAILLMProvider(LLMProvider):
    def __init__(self, api_key: str, model: str = "gpt-4o"):
        self._client = AsyncOpenAI(api_key=api_key)
        self._model = model

    async def generate_response(
        self, messages: list[dict], system_prompt: str
    ) -> AsyncIterator[str]:
        full_messages: list[ChatCompletionMessageParam] = [
            {"role": "system", "content": system_prompt},
            *[cast(ChatCompletionMessageParam, m) for m in messages],
        ]
        stream = cast(
            AsyncStream[ChatCompletionChunk],
            await self._client.chat.completions.create(
                model=self._model,
                messages=full_messages,
                stream=True,
            ),
        )
        async for chunk in stream:
            delta = chunk.choices[0].delta if chunk.choices else None
            if delta and delta.content:
                yield delta.content
