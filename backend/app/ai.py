"""Работа с Gemini через OpenAI-совместимый API.

Используем официальную библиотеку openai, но base_url указывает на Google.
Поэтому код почти совпадает с требованием задания «подключить OpenAI API»:
чтобы перейти на настоящий OpenAI, достаточно поменять ключ, base_url и модель в .env.
"""
from collections.abc import AsyncIterator, Sequence

import openai
from openai import AsyncOpenAI

from .config import settings
from .models import Message

# ---------- Роли AI-помощника (System Prompt) ----------

BASE_RULES = (
    "Общие правила: отвечай на том языке, на котором пишет пользователь. "
    "Будь точным и по делу. Если не знаешь ответа или не уверен — честно скажи об этом. "
    "Можно использовать Markdown (списки, **жирный**, блоки кода)."
)

ROLES: dict[str, dict[str, str]] = {
    "general": {
        "title": "Универсальный помощник",
        "prompt": "Ты — «Мой AI-помощник», дружелюбный универсальный ассистент. "
                  "Отвечай понятно и структурированно.",
    },
    "teacher": {
        "title": "Преподаватель",
        "prompt": "Ты — терпеливый преподаватель. Объясняй тему простыми словами, "
                  "шаг за шагом, приводи примеры и в конце задавай один короткий вопрос для проверки понимания.",
    },
    "programmer": {
        "title": "Программист",
        "prompt": "Ты — опытный программист. Давай рабочий код с пояснениями, "
                  "указывай язык в блоках кода, предупреждай о типичных ошибках и проблемах безопасности.",
    },
    "translator": {
        "title": "Переводчик",
        "prompt": "Ты — профессиональный переводчик. Если язык перевода не указан: русский текст переводи "
                  "на английский, остальные языки — на русский. Сохраняй смысл и стиль, "
                  "при необходимости коротко поясняй идиомы.",
    },
    "consultant": {
        "title": "Консультант",
        "prompt": "Ты — бизнес-консультант. Задавай уточняющие вопросы, если данных мало, "
                  "предлагай варианты решений с плюсами и минусами и конкретные следующие шаги.",
    },
}


def system_prompt(role: str) -> str:
    return ROLES.get(role, ROLES["general"])["prompt"] + "\n\n" + BASE_RULES


# ---------- Ошибки ----------

class AIError(Exception):
    def __init__(self, status_code: int, code: str, message: str):
        self.status_code = status_code
        self.code = code
        self.message = message
        super().__init__(message)


def map_openai_error(e: Exception) -> AIError:
    """Переводит ошибки библиотеки openai в понятные коды для приложения."""
    text = str(e)
    from .logging_setup import logger
    logger.error("Ошибка Gemini: %r", e)
    if isinstance(e, openai.APITimeoutError):
        return AIError(504, "AI_TIMEOUT", "AI не ответил вовремя. Попробуйте ещё раз.")
    if isinstance(e, openai.APIConnectionError):
        return AIError(502, "AI_UNAVAILABLE", "Сервер не может связаться с AI. Проверьте интернет на сервере.")
    if isinstance(e, openai.RateLimitError):
        return AIError(429, "AI_RATE_LIMIT", "Превышен лимит бесплатного тарифа Gemini. Подождите минуту.")
    if isinstance(e, (openai.AuthenticationError, openai.PermissionDeniedError)) or "API key" in text:
        return AIError(500, "AI_AUTH", "Неверный или отсутствующий GEMINI_API_KEY на сервере.")
    if isinstance(e, openai.NotFoundError):
        return AIError(500, "AI_MODEL_NOT_FOUND", f"Модель «{settings.gemini_model}» не найдена. Проверьте GEMINI_MODEL в .env.")
    if isinstance(e, openai.BadRequestError):
        return AIError(400, "AI_BAD_REQUEST", "AI отклонил запрос (возможно, неподдерживаемое изображение).")
    return AIError(502, "AI_ERROR", "Ошибка AI-сервиса. Попробуйте позже.")


# ---------- Клиент ----------

_client = AsyncOpenAI(
    api_key=settings.gemini_api_key or "not-set",
    base_url=settings.gemini_base_url,
    timeout=settings.ai_timeout_seconds,
    max_retries=0,
)


def _ensure_key() -> None:
    if not settings.gemini_api_key:
        raise AIError(500, "AI_AUTH", "На сервере не задан GEMINI_API_KEY (файл .env).")

def _extra() -> dict:
    """Меньше «раздумий» — быстрее ответ."""
    if settings.ai_reasoning_effort:
        return {"reasoning_effort": settings.ai_reasoning_effort}
    return {}

def _content(text: str, image_b64: str | None, mime: str | None):
    """Текст или текст + картинка в формате OpenAI."""
    if not image_b64:
        return text
    return [
        {"type": "text", "text": text},
        {"type": "image_url", "image_url": {"url": f"data:{mime or 'image/jpeg'};base64,{image_b64}"}},
    ]


def build_messages(
    role: str,
    history: Sequence[Message],
    new_text: str,
    image_b64: str | None = None,
    image_mime: str | None = None,
) -> list[dict]:
    """Собирает контекст: system prompt + последние N сообщений + новое сообщение.

    Чтобы не тратить лимит, картинку из истории отправляем только одну — самую последнюю
    (и только если в новом сообщении нет своей картинки). Так можно задавать
    уточняющие вопросы по ранее загруженному фото.
    """
    recent = list(history)[-settings.context_messages:] if settings.context_messages > 0 else []

    last_image_idx = None
    if not image_b64:
        for i in range(len(recent) - 1, -1, -1):
            if recent[i].image_data:
                last_image_idx = i
                break

    messages: list[dict] = [{"role": "system", "content": system_prompt(role)}]
    for i, m in enumerate(recent):
        if i == last_image_idx:
            content = _content(m.content, m.image_data, m.image_mime)
        else:
            content = m.content
        messages.append({"role": "user" if m.sender == "user" else "assistant", "content": content})

    messages.append({"role": "user", "content": _content(new_text, image_b64, image_mime)})
    return messages


async def ask(messages: list[dict]) -> tuple[str, int, int]:
    """Обычный запрос. Возвращает (ответ, prompt_tokens, completion_tokens)."""
    _ensure_key()
    try:
        resp = await _client.chat.completions.create(
            model=settings.gemini_model, messages=messages, **_extra()
        )
    except openai.OpenAIError as e:
        raise map_openai_error(e) from e
    text = (resp.choices[0].message.content or "").strip() if resp.choices else ""
    if not text:
        raise AIError(502, "AI_EMPTY", "AI вернул пустой ответ. Попробуйте переформулировать вопрос.")
    usage = resp.usage
    return text, (usage.prompt_tokens or 0) if usage else 0, (usage.completion_tokens or 0) if usage else 0


async def ask_stream(messages: list[dict], usage: dict) -> AsyncIterator[str]:
    """Streaming: отдаёт ответ кусочками. Токены записываются в словарь usage."""
    _ensure_key()
    try:
        stream = await _client.chat.completions.create(
            model=settings.gemini_model, messages=messages, stream=True, **_extra()        )
        async for chunk in stream:
            if getattr(chunk, "usage", None):
                usage["prompt_tokens"] = chunk.usage.prompt_tokens or 0
                usage["completion_tokens"] = chunk.usage.completion_tokens or 0
            if chunk.choices:
                delta = chunk.choices[0].delta.content
                if delta:
                    yield delta
    except openai.OpenAIError as e:
        raise map_openai_error(e) from e
