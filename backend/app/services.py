"""Общая логика: создание диалогов, сохранение истории, запись журнала."""
import secrets
import time

from sqlalchemy.orm import Session

from .logging_setup import logger
from .models import Conversation, Message, RequestLog, utcnow


def new_conversation_id() -> str:
    return "conv_" + secrets.token_hex(6)


def make_title(text: str, limit: int = 40) -> str:
    text = " ".join(text.split())
    return text if len(text) <= limit else text[: limit - 1].rstrip() + "…"


def save_exchange(
    db: Session,
    *,
    conversation_id: str,
    role: str,
    user_text: str,
    image_b64: str | None,
    image_mime: str | None,
    reply: str,
    user_time,
) -> tuple[Message, Message]:
    """Сохраняет вопрос и ответ одной транзакцией.

    Сообщение пользователя пишется в БД только вместе с ответом AI.
    Если AI упал — в истории не остаётся «вопроса без ответа», а повторная
    отправка того же сообщения не создаёт дубликатов.
    """
    conv = db.get(Conversation, conversation_id)
    if conv is None:
        conv = Conversation(id=conversation_id, role=role, title=make_title(user_text))
        db.add(conv)
    conv.role = role
    conv.updated_at = utcnow()

    user_msg = Message(
        conversation_id=conversation_id, sender="user", content=user_text,
        image_data=image_b64, image_mime=image_mime if image_b64 else None, created_at=user_time,
    )
    ai_msg = Message(conversation_id=conversation_id, sender="assistant", content=reply, created_at=utcnow())
    db.add_all([user_msg, ai_msg])
    db.commit()
    return user_msg, ai_msg


def log_request(
    db: Session,
    *,
    client_id: str,
    endpoint: str,
    conversation_id: str | None,
    ai_role: str | None,
    status_code: int,
    error_code: str | None,
    started: float,
    prompt_tokens: int = 0,
    completion_tokens: int = 0,
) -> None:
    """Пишет запрос к AI в таблицу request_logs и в лог-файл. Никогда не роняет запрос."""
    duration_ms = int((time.perf_counter() - started) * 1000)
    success = error_code is None
    logger.info(
        "AI %s | client=%s conv=%s role=%s | %s %s | %d ms | tokens %d/%d",
        endpoint, client_id, conversation_id, ai_role, status_code,
        "OK" if success else error_code, duration_ms, prompt_tokens, completion_tokens,
    )
    try:
        db.add(RequestLog(
            client_id=client_id, endpoint=endpoint, conversation_id=conversation_id,
            ai_role=ai_role, status_code=status_code, success=success, error_code=error_code,
            duration_ms=duration_ms, prompt_tokens=prompt_tokens, completion_tokens=completion_tokens,
        ))
        db.commit()
    except Exception:  # noqa: BLE001
        db.rollback()
        logger.exception("Не удалось записать request_log")
