"""Панель администратора: статистика запросов, активность пользователей, расходы на API."""
import secrets
from collections import Counter, defaultdict
from datetime import timedelta

from fastapi import APIRouter, Depends, Header
from fastapi.responses import FileResponse
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..config import BASE_DIR, settings
from ..database import get_db
from ..errors import ApiError
from ..models import Conversation, Message, RequestLog, to_iso, utcnow

router = APIRouter(tags=["Администратор"])


def require_admin(x_admin_token: str | None = Header(None)) -> None:
    if not settings.admin_token:
        raise ApiError(503, "ADMIN_DISABLED", "Админ-панель выключена: задайте ADMIN_TOKEN в .env")
    if not secrets.compare_digest((x_admin_token or "").encode("utf-8"), settings.admin_token.encode("utf-8")):
         raise ApiError(401, "UNAUTHORIZED", "Неверный токен администратора")


@router.get("/admin", include_in_schema=False)
def admin_page():
    return FileResponse(BASE_DIR / "app" / "static" / "admin.html")


@router.get("/api/admin/stats", summary="Статистика (заголовок X-Admin-Token)", dependencies=[Depends(require_admin)])
def stats(db: Session = Depends(get_db)):
    logs = db.scalars(select(RequestLog).order_by(RequestLog.id)).all()

    total = len(logs)
    ok = sum(1 for r in logs if r.success)
    pt = sum(r.prompt_tokens for r in logs)
    ct = sum(r.completion_tokens for r in logs)
    cost = pt / 1_000_000 * settings.price_input_per_1m + ct / 1_000_000 * settings.price_output_per_1m
    avg_ms = int(sum(r.duration_ms for r in logs if r.success) / ok) if ok else 0

    # Запросы по дням за последние 7 дней
    today = utcnow().date()
    days = [(today - timedelta(days=i)).isoformat() for i in range(6, -1, -1)]
    per_day = {d: {"date": d, "requests": 0, "errors": 0, "tokens": 0} for d in days}
    for r in logs:
        d = r.created_at.date().isoformat()
        if d in per_day:
            per_day[d]["requests"] += 1
            per_day[d]["errors"] += 0 if r.success else 1
            per_day[d]["tokens"] += r.prompt_tokens + r.completion_tokens

    by_role = Counter(r.ai_role or "general" for r in logs if r.success)
    by_error = Counter(r.error_code for r in logs if not r.success)

    clients: dict[str, dict] = defaultdict(lambda: {"requests": 0, "tokens": 0, "lastSeen": None})
    for r in logs:
        c = clients[r.client_id]
        c["requests"] += 1
        c["tokens"] += r.prompt_tokens + r.completion_tokens
        c["lastSeen"] = to_iso(r.created_at)
    top_clients = sorted(
        ({"clientId": k, **v} for k, v in clients.items()), key=lambda x: x["requests"], reverse=True
    )[:10]

    recent_errors = [
        {"time": to_iso(r.created_at), "code": r.error_code, "endpoint": r.endpoint,
         "conversationId": r.conversation_id, "clientId": r.client_id}
        for r in reversed(logs) if not r.success
    ][:10]

    return {
        "success": True,
        "model": settings.gemini_model,
        "totals": {
            "requests": total,
            "successful": ok,
            "errors": total - ok,
            "conversations": db.scalar(select(func.count(Conversation.id))) or 0,
            "messages": db.scalar(select(func.count(Message.id))) or 0,
            "uniqueClients": len(clients),
            "promptTokens": pt,
            "completionTokens": ct,
            "estimatedCostUsd": round(cost, 4),
            "avgResponseMs": avg_ms,
        },
        "byDay": list(per_day.values()),
        "byRole": [{"role": k, "requests": v} for k, v in by_role.most_common()],
        "byError": [{"code": k, "count": v} for k, v in by_error.most_common()],
        "topClients": top_clients,
        "recentErrors": recent_errors,
    }
