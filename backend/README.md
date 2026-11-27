# Мой AI-помощник — Backend (FastAPI + Gemini)

Нужно только: **Python 3.11+** и **VS Code**. Docker, PostgreSQL и DataGrip не нужны — база это файл `app.db` (SQLite), он создаётся сам.

## Запуск (один раз)

1. Откройте папку `backend` в VS Code (File → Open Folder).
2. Откройте терминал: **Terminal → New Terminal** и выполните:

   ```powershell
   python -m venv .venv
   .venv\Scripts\activate
   pip install -r requirements.txt
   ```
   (Если PowerShell ругается на activate: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, потом повторить.)
   На macOS/Linux: `python3 -m venv .venv` и `source .venv/bin/activate`.

3. Получите бесплатный ключ: https://aistudio.google.com/apikey
4. Скопируйте `.env.example` → `.env` и вставьте ключ в `GEMINI_API_KEY`, придумайте `ADMIN_TOKEN`.

## Запуск сервера

```powershell
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
или просто **F5** (конфигурация «Запустить backend (FastAPI)»).

## Проверка

- http://localhost:8000/docs — Swagger: здесь можно отправить любой запрос кнопкой «Try it out».
- http://localhost:8000/admin — админ-панель (ввести ADMIN_TOKEN).
- Файл `requests.http` — готовые запросы (расширение REST Client, кнопка «Send Request»).
- Базу смотреть расширением **SQLite Viewer**: клик по `app.db`.
- Журнал запросов: `logs/app.log`.

## API

| Метод | Путь | Что делает |
|---|---|---|
| GET | `/api/health` | Сервер жив? |
| GET | `/api/roles` | Роли AI |
| POST | `/api/chat` | Сообщение → ответ AI |
| POST | `/api/chat/stream` | То же, но ответ по частям (SSE) |
| GET | `/api/conversations` | Список чатов |
| POST | `/api/conversations` | Новый чат |
| GET | `/api/conversations/{id}` | Открыть чат с сообщениями |
| DELETE | `/api/conversations/{id}` | Удалить чат |
| GET | `/api/messages/{id}/image` | Фото из сообщения |
| GET | `/api/admin/stats` | Статистика (заголовок `X-Admin-Token`) |

Запрос `/api/chat`:
```json
{ "message": "Что такое Flutter?", "conversationId": "conv_001", "role": "teacher" }
```
`role`: `general`, `teacher`, `programmer`, `translator`, `consultant`.
Для фото добавить `"imageBase64": "...", "imageMimeType": "image/jpeg"`.

Ответ:
```json
{ "success": true, "reply": "Flutter — это...", "conversationId": "conv_001" }
```
Ошибка (всегда одинаковый формат):
```json
{ "success": false, "error": { "code": "AI_TIMEOUT", "message": "AI не ответил вовремя..." } }
```
Коды: `VALIDATION_ERROR`, `RATE_LIMIT`, `AI_TIMEOUT`, `AI_RATE_LIMIT`, `AI_UNAVAILABLE`, `AI_AUTH`, `AI_EMPTY`, `NOT_FOUND`, `SERVER_ERROR`.

## Подключение Flutter

- Эмулятор Android: `http://10.0.2.2:8000`
- Телефон по Wi-Fi: `http://IP_компьютера:8000` (IP: команда `ipconfig`). Телефон и ПК в одной сети; Windows может спросить про брандмауэр — разрешить.
- Отправляйте заголовок `X-Client-Id` (id устройства) — по нему считается лимит и статистика.
- API-ключ хранится только на сервере, во Flutter его нет.

## Как выполнены требования

- Проверка данных — `app/schemas.py`; ошибки — `app/main.py`, `app/ai.py`
- System Prompt и роли, контекст диалога — `app/ai.py`
- Лимит запросов — `app/rate_limit.py`; журнал — `app/logging_setup.py`, таблица `request_logs`
- История — `app/models.py`, `app/routers/conversations.py`
- Доп. функции: роли AI, streaming, анализ изображений, админ-панель (голос делается во Flutter через пакет `speech_to_text`)
