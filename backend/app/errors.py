"""Единый формат ошибок API.

Любая ошибка возвращается так:
{"success": false, "error": {"code": "AI_TIMEOUT", "message": "..."}}
По полю code Flutter-приложение понимает, что показать пользователю.
"""


class ApiError(Exception):
    def __init__(self, status_code: int, code: str, message: str, headers: dict | None = None):
        self.status_code = status_code
        self.code = code
        self.message = message
        self.headers = headers
        super().__init__(message)


def error_body(code: str, message: str, **extra) -> dict:
    return {"success": False, "error": {"code": code, "message": message, **extra}}
