import 'package:flutter/material.dart';

/// Адрес сервера по умолчанию.
/// 10.0.2.2 — это «компьютер» с точки зрения эмулятора Android.
/// Для настоящего телефона укажите IP компьютера в настройках приложения.
const String defaultBaseUrl = 'http://10.0.2.2:8000';

/// Сколько ждём ответа сервера до ошибки Timeout.
const Duration requestTimeout = Duration(seconds: 120);

class AiRole {
  final String id;
  final String title;
  final String description;
  final IconData icon;

  const AiRole(this.id, this.title, this.description, this.icon);
}

/// Роли должны совпадать с ROLES в backend/app/ai.py
const List<AiRole> aiRoles = [
  AiRole('general', 'Помощник', 'Универсальный ассистент', Icons.smart_toy_outlined),
  AiRole('teacher', 'Преподаватель', 'Объясняет простыми словами', Icons.school_outlined),
  AiRole('programmer', 'Программист', 'Код и разбор ошибок', Icons.code),
  AiRole('translator', 'Переводчик', 'Переводы и идиомы', Icons.translate),
  AiRole('consultant', 'Консультант', 'Советы и варианты решений', Icons.work_outline),
];

AiRole roleById(String id) =>
    aiRoles.firstWhere((r) => r.id == id, orElse: () => aiRoles.first);
