"""История диалогов: список, открыть, создать, удалить."""
import base64
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Response
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..ai import ROLES
from ..database import get_db
from ..errors import ApiError
from ..models import Conversation, Message, to_iso
from ..schemas import ID_PATTERN, ConversationCreate
from ..services import new_conversation_id

router = APIRouter(prefix="/api", tags=["История диалогов"])

ConvId = Annotated[str, Path(pattern=ID_PATTERN)]


def _conv_dict(c: Conversation, count: int | None = None, last: str | None = None) -> dict:
    return {
        "id": c.id,
        "title": c.title,
        "role": c.role,
        "createdAt": to_iso(c.created_at),
        "updatedAt": to_iso(c.updated_at),
        "messageCount": count if count is not None else len(c.messages),
        "lastMessage": last,
    }


@router.get("/roles", summary="Список ролей AI-помощника")
def list_roles():
    return {"success": True, "roles": [{"id": k, "title": v["title"]} for k, v in ROLES.items()]}


@router.get("/conversations", summary="Список диалогов (новые сверху)")
def list_conversations(db: Session = Depends(get_db)):
    convs = db.scalars(select(Conversation).order_by(Conversation.updated_at.desc())).all()
    counts = dict(db.execute(
        select(Message.conversation_id, func.count(Message.id)).group_by(Message.conversation_id)
    ).all())
    last_ids = select(func.max(Message.id)).group_by(Message.conversation_id)
    last_texts = dict(db.execute(
        select(Message.conversation_id, Message.content).where(Message.id.in_(last_ids))
    ).all())
    items = []
    for c in convs:
        last = last_texts.get(c.id)
        if last and len(last) > 80:
            last = last[:79] + "…"
        items.append(_conv_dict(c, counts.get(c.id, 0), last))
    return {"success": True, "conversations": items}


@router.post("/conversations", status_code=201, summary="Создать новый пустой чат")
def create_conversation(body: ConversationCreate | None = None, db: Session = Depends(get_db)):
    body = body or ConversationCreate()
    conv = Conversation(id=new_conversation_id(), title=(body.title or "Новый чат").strip() or "Новый чат",
                        role=body.role)
    db.add(conv)
    db.commit()
    return {"success": True, "conversation": _conv_dict(conv, 0)}


@router.get("/conversations/{conversation_id}", summary="Открыть диалог со всеми сообщениями")
def get_conversation(conversation_id: ConvId, db: Session = Depends(get_db)):
    conv = db.get(Conversation, conversation_id)
    if conv is None:
        raise ApiError(404, "NOT_FOUND", "Диалог не найден")
    return {
        "success": True,
        "conversation": _conv_dict(conv),
        "messages": [m.to_dict() for m in conv.messages],
    }


@router.delete("/conversations/{conversation_id}", summary="Удалить диалог")
def delete_conversation(conversation_id: ConvId, db: Session = Depends(get_db)):
    conv = db.get(Conversation, conversation_id)
    if conv is None:
        raise ApiError(404, "NOT_FOUND", "Диалог не найден")
    db.delete(conv)
    db.commit()
    return {"success": True, "conversationId": conversation_id}


@router.get("/messages/{message_id}/image", summary="Картинка, прикреплённая к сообщению")
def get_message_image(message_id: int, db: Session = Depends(get_db)):
    msg = db.get(Message, message_id)
    if msg is None or not msg.image_data:
        raise ApiError(404, "NOT_FOUND", "Изображение не найдено")
    return Response(content=base64.b64decode(msg.image_data), media_type=msg.image_mime or "image/jpeg")
