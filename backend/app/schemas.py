"""Проверка входящих данных (Pydantic)."""
import base64
import binascii
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from .config import settings

ID_PATTERN = r"^[A-Za-z0-9_-]{1,64}$"
AIRole = Literal["general", "teacher", "programmer", "translator", "consultant"]
ImageMime = Literal["image/jpeg", "image/png", "image/webp"]


class ChatRequest(BaseModel):
    """Тело запроса POST /api/chat и POST /api/chat/stream."""
    model_config = ConfigDict(populate_by_name=True, extra="ignore")

    message: str = Field(..., description="Текст сообщения пользователя")
    conversation_id: str | None = Field(None, alias="conversationId", pattern=ID_PATTERN)
    role: AIRole | None = Field(None, description="Роль AI-помощника")
    image_base64: str | None = Field(None, alias="imageBase64", description="Фото в base64 (необязательно)")
    image_mime_type: ImageMime | None = Field(None, alias="imageMimeType")

    @field_validator("message")
    @classmethod
    def check_message(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Сообщение не может быть пустым")
        if len(value) > settings.max_message_length:
            raise ValueError(f"Сообщение длиннее {settings.max_message_length} символов")
        return value

    @model_validator(mode="after")
    def check_image(self):
        if not self.image_base64:
            self.image_base64 = None
            return self

        data = self.image_base64.strip()
        # Разрешаем формат "data:image/png;base64,...."
        if data.startswith("data:"):
            header, _, data = data.partition(",")
            mime = header[5:].split(";")[0]
            if mime in ("image/jpeg", "image/png", "image/webp"):
                self.image_mime_type = mime
        try:
            raw = base64.b64decode(data, validate=True)
        except (binascii.Error, ValueError):
            raise ValueError("imageBase64: некорректная строка base64")
        if len(raw) > settings.max_image_mb * 1024 * 1024:
            raise ValueError(f"Изображение больше {settings.max_image_mb:g} МБ")

        self.image_base64 = data
        self.image_mime_type = self.image_mime_type or "image/jpeg"
        return self


class ConversationCreate(BaseModel):
    """Тело запроса POST /api/conversations."""
    title: str | None = Field(None, max_length=200)
    role: AIRole = "general"
