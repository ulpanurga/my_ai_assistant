"""Точка входа backend-сервера «Мой AI-помощник».

Запуск: uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
Документация и тестирование API: http://localhost:8000/docs
"""
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from .ai import ROLES
from .config import settings
from .database import Base, engine
from .errors import ApiError, error_body
from .logging_setup import logger
from .rate_limit import client_key
from .routers import admin, chat, conversations


@asynccontextmanager
async def lifespan(_: FastAPI):
    Base.metadata.create_all(engine)  # создаёт таблицы при первом запуске
    logger.info("Сервер запущен. Модель: %s. AI-ключ задан: %s", settings.gemini_model, bool(settings.gemini_api_key))
    if not settings.gemini_api_key:
        logger.warning("GEMINI_API_KEY не задан — заполните файл .env")
    yield


app = FastAPI(
    title="Мой AI-помощник — Backend",
    description="FastAPI + Gemini. Принимает сообщения от Flutter, отправляет их в AI и хранит историю.",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"],
)


# ---------- Журнал всех HTTP-запросов ----------

@app.middleware("http")
async def access_log(request: Request, call_next):
    started = time.perf_counter()
    response = await call_next(request)
    ms = int((time.perf_counter() - started) * 1000)
    logger.info("%s %s -> %d (%d ms) client=%s", request.method, request.url.path,
                response.status_code, ms, client_key(request))
    return response


# ---------- Обработка ошибок: всегда {"success": false, "error": {...}} ----------

@app.exception_handler(ApiError)
async def api_error_handler(_: Request, exc: ApiError):
    return JSONResponse(error_body(exc.code, exc.message), status_code=exc.status_code, headers=exc.headers)


@app.exception_handler(RequestValidationError)
async def validation_error_handler(_: Request, exc: RequestValidationError):
    details = []
    for err in exc.errors():
        field = ".".join(str(p) for p in err.get("loc", []) if p != "body")
        msg = str(err.get("msg", "")).removeprefix("Value error, ")
        details.append({"field": field, "message": msg})
    first = details[0]["message"] if details else "Некорректные данные"
    return JSONResponse(error_body("VALIDATION_ERROR", first, details=details), status_code=422)


@app.exception_handler(StarletteHTTPException)
async def http_error_handler(_: Request, exc: StarletteHTTPException):
    codes = {404: "NOT_FOUND", 405: "METHOD_NOT_ALLOWED"}
    return JSONResponse(error_body(codes.get(exc.status_code, "HTTP_ERROR"), str(exc.detail)),
                        status_code=exc.status_code)


@app.exception_handler(Exception)
async def unhandled_error_handler(request: Request, exc: Exception):
    logger.exception("Ошибка сервера на %s %s", request.method, request.url.path)
    return JSONResponse(error_body("SERVER_ERROR", "Внутренняя ошибка сервера"), status_code=500)


# ---------- Маршруты ----------

@app.get("/api/health", tags=["Служебное"], summary="Проверка, что сервер работает")
def health():
    return {
        "success": True,
        "status": "ok",
        "model": settings.gemini_model,
        "aiConfigured": bool(settings.gemini_api_key),
        "roles": list(ROLES.keys()),
    }


app.include_router(chat.router)
app.include_router(conversations.router)
app.include_router(admin.router)
