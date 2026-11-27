"""Ограничение количества запросов: не больше N запросов в минуту с одного клиента."""
import math
import threading
import time
from collections import defaultdict, deque

from fastapi import Request

from .config import settings
from .errors import ApiError


def client_key(request: Request) -> str:
    """Клиент определяется по заголовку X-Client-Id (его шлёт Flutter), иначе по IP."""
    client_id = (request.headers.get("X-Client-Id") or "").strip()[:100]
    if client_id:
        return client_id
    return request.client.host if request.client else "unknown"


class RateLimiter:
    def __init__(self, limit: int, window_seconds: int = 60):
        self.limit = limit
        self.window = window_seconds
        self._hits: dict[str, deque] = defaultdict(deque)
        self._lock = threading.Lock()

    def hit(self, key: str) -> int | None:
        """Регистрирует запрос. Возвращает None, если можно, или сколько секунд ждать."""
        now = time.monotonic()
        with self._lock:
            q = self._hits[key]
            while q and now - q[0] >= self.window:
                q.popleft()
            if len(q) >= self.limit:
                return max(1, math.ceil(self.window - (now - q[0])))
            q.append(now)
            return None


limiter = RateLimiter(settings.rate_limit_per_minute)


def rate_limit(request: Request) -> None:
    """Зависимость FastAPI для эндпоинтов чата."""
    if settings.rate_limit_per_minute <= 0:
        return
    retry_after = limiter.hit(client_key(request))
    if retry_after is not None:
        raise ApiError(
            429,
            "RATE_LIMIT",
            f"Слишком много запросов. Подождите {retry_after} с.",
            headers={"Retry-After": str(retry_after)},
        )
