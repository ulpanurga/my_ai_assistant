"""Журнал запросов: пишется в консоль VS Code и в файл logs/app.log."""
import logging
from logging.handlers import RotatingFileHandler

from .config import settings


def setup_logging() -> logging.Logger:
    logger = logging.getLogger("ai_assistant")
    if logger.handlers:  # уже настроен (при --reload)
        return logger

    settings.logs_dir.mkdir(exist_ok=True)
    fmt = logging.Formatter("%(asctime)s | %(levelname)-7s | %(message)s", "%Y-%m-%d %H:%M:%S")

    file_handler = RotatingFileHandler(
        settings.logs_dir / "app.log", maxBytes=2_000_000, backupCount=3, encoding="utf-8"
    )
    file_handler.setFormatter(fmt)
    console = logging.StreamHandler()
    console.setFormatter(fmt)

    logger.addHandler(file_handler)
    logger.addHandler(console)
    logger.setLevel(logging.INFO)
    logger.propagate = False
    return logger


logger = setup_logging()
