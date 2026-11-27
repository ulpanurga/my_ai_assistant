"""Настройки приложения. Все значения читаются из файла .env."""
import os
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


def _str(name: str, default: str) -> str:
    """Пустая строка в .env считается «не задано»."""
    return (os.getenv(name) or "").strip() or default


def _int(name: str, default: int) -> int:
    return int(_str(name, str(default)))


def _float(name: str, default: float) -> float:
    return float(_str(name, str(default)))


class Settings:
    # --- Gemini (через OpenAI-совместимый API) ---
    gemini_api_key: str = _str("GEMINI_API_KEY", "")
    gemini_model: str = _str("GEMINI_MODEL", "gemini-flash-latest")
    gemini_base_url: str = _str(
        "GEMINI_BASE_URL", "https://generativelanguage.googleapis.com/v1beta/openai/"
    )
    ai_timeout_seconds: float = _float("AI_TIMEOUT_SECONDS", 30)
    ai_reasoning_effort: str = _str("AI_REASONING_EFFORT", "")    # --- База данных: по умолчанию SQLite-файл app.db (без сервера и Docker) ---
    database_url: str = _str(
        "DATABASE_URL", f"sqlite:///{(BASE_DIR / 'app.db').as_posix()}"
    )

    # --- Ограничения ---
    context_messages: int = _int("CONTEXT_MESSAGES", 20)       # сколько прошлых сообщений отправлять в AI
    rate_limit_per_minute: int = _int("RATE_LIMIT_PER_MINUTE", 15)
    max_message_length: int = _int("MAX_MESSAGE_LENGTH", 4000)
    max_image_mb: float = _float("MAX_IMAGE_MB", 5)

    # --- Админ-панель ---
    admin_token: str = _str("ADMIN_TOKEN", "")

    # Цена за 1 млн токенов (USD) для расчёта расходов. Бесплатный Gemini = 0.
    price_input_per_1m: float = _float("PRICE_INPUT_PER_1M", 0)
    price_output_per_1m: float = _float("PRICE_OUTPUT_PER_1M", 0)

    logs_dir: Path = BASE_DIR / "logs"


settings = Settings()
