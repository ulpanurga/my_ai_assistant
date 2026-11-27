"""Чат: POST /api/chat (обычный ответ) и POST /api/chat/stream (ответ по частям)."""
import json
import time

from fastapi import APIRouter, Depends, Request
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from .. import ai
from ..database import SessionLocal, get_db
from ..errors import ApiError
from ..models import Conversation, to_iso, utcnow
from ..rate_limit import client_key, rate_limit
from ..schemas import ChatRequest
from ..services import log_request, new_conversation_id, save_exchange

router = APIRouter(prefix="/api", tags=["Чат"])


def _prepare(db: Session, body: ChatRequest) -> tuple[str, str, list[dict]]:
    """Определяет диалог и роль, собирает контекст для AI."""
    conv_id = body.conversation_id or new_conversation_id()
    conv = db.get(Conversation, conv_id)
    role = body.role or (conv.role if conv else "general")
    history = list(conv.messages) if conv else []
    messages = ai.build_messages(role, history, body.message, body.image_base64, body.image_mime_type)
    return conv_id, role, messages


@router.post("/chat", summary="Отправить сообщение и получить ответ AI")
async def chat(
    body: ChatRequest,
    request: Request,
    db: Session = Depends(get_db),
    _: None = Depends(rate_limit),
):
    started = time.perf_counter()
    client = client_key(request)
    user_time = utcnow()
    conv_id, role, messages = _prepare(db, body)

    try:
        reply, pt, ct = await ai.ask(messages)
    except ai.AIError as e:
        log_request(db, client_id=client, endpoint="chat", conversation_id=conv_id, ai_role=role,
                    status_code=e.status_code, error_code=e.code, started=started)
        raise ApiError(e.status_code, e.code, e.message) from e

    _, ai_msg = save_exchange(
        db, conversation_id=conv_id, role=role, user_text=body.message,
        image_b64=body.image_base64, image_mime=body.image_mime_type, reply=reply, user_time=user_time,
    )
    log_request(db, client_id=client, endpoint="chat", conversation_id=conv_id, ai_role=role,
                status_code=200, error_code=None, started=started, prompt_tokens=pt, completion_tokens=ct)

    return {
        "success": True,
        "reply": reply,
        "conversationId": conv_id,
        "role": role,
        "messageId": ai_msg.id,
        "createdAt": to_iso(ai_msg.created_at),
    }


def _sse(data: dict) -> str:
    return f"data: {json.dumps(data, ensure_ascii=False)}\n\n"


@router.post("/chat/stream", summary="Streaming: ответ AI приходит по частям (Server-Sent Events)")
async def chat_stream(
    body: ChatRequest,
    request: Request,
    db: Session = Depends(get_db),
    _: None = Depends(rate_limit),
):
    """Формат событий (каждая строка `data: {...}`):

    - `{"type": "start", "conversationId": "...", "role": "..."}`
    - `{"type": "delta", "text": "кусок ответа"}` — много раз
    - `{"type": "done", "conversationId": "...", "reply": "полный ответ", ...}`
    - `{"type": "error", "code": "AI_TIMEOUT", "message": "..."}` — при ошибке
    """
    started = time.perf_counter()
    client = client_key(request)
    user_time = utcnow()
    conv_id, role, messages = _prepare(db, body)
    db.close()  # дальше работаем с отдельной сессией внутри генератора

    async def events():
        usage: dict = {}
        parts: list[str] = []
        yield _sse({"type": "start", "conversationId": conv_id, "role": role})
        try:
            async for delta in ai.ask_stream(messages, usage):
                parts.append(delta)
                yield _sse({"type": "delta", "text": delta})
            reply = "".join(parts).strip()
            if not reply:
                raise ai.AIError(502, "AI_EMPTY", "AI вернул пустой ответ. Попробуйте переформулировать вопрос.")
        except ai.AIError as e:
            with SessionLocal() as s:
                log_request(s, client_id=client, endpoint="chat_stream", conversation_id=conv_id,
                            ai_role=role, status_code=e.status_code, error_code=e.code, started=started)
            yield _sse({"type": "error", "code": e.code, "message": e.message})
            return

        with SessionLocal() as s:
            _, ai_msg = save_exchange(
                s, conversation_id=conv_id, role=role, user_text=body.message,
                image_b64=body.image_base64, image_mime=body.image_mime_type, reply=reply, user_time=user_time,
            )
            log_request(s, client_id=client, endpoint="chat_stream", conversation_id=conv_id, ai_role=role,
                        status_code=200, error_code=None, started=started,
                        prompt_tokens=usage.get("prompt_tokens", 0),
                        completion_tokens=usage.get("completion_tokens", 0))
            yield _sse({
                "type": "done", "success": True, "conversationId": conv_id, "role": role,
                "reply": reply, "messageId": ai_msg.id, "createdAt": to_iso(ai_msg.created_at),
            })

    return StreamingResponse(
        events(),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )
