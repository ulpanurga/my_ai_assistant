import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../providers/settings_provider.dart';

/// Типы ошибок — по ним интерфейс решает, что показать.
enum ApiErrorType { offline, noServer, timeout, rateLimit, validation, notFound, server }

class ApiException implements Exception {
  final ApiErrorType type;
  final String message;
  final String? code;

  ApiException(this.type, this.message, {this.code});

  factory ApiException.offline() =>
      ApiException(ApiErrorType.offline, 'Нет подключения к интернету');

  factory ApiException.noServer() => ApiException(ApiErrorType.noServer,
      'Не удалось подключиться к серверу. Проверьте, что backend запущен и адрес в настройках верный.');

  factory ApiException.timeout() => ApiException(
      ApiErrorType.timeout, 'Превышено время ожидания ответа. Попробуйте ещё раз.');

  /// Ошибка из ответа сервера: {"success": false, "error": {"code": ..., "message": ...}}
  factory ApiException.fromServer(int status, String body) {
    String? code;
    String message = 'Ошибка сервера ($status)';
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final err = json['error'] as Map<String, dynamic>?;
      code = err?['code'] as String?;
      message = err?['message'] as String? ?? message;
    } catch (_) {}
    return ApiException(_typeFor(code, status), message, code: code);
  }

  factory ApiException.fromCode(String? code, String? message) =>
      ApiException(_typeFor(code, 500), message ?? 'Ошибка AI', code: code);

  static ApiErrorType _typeFor(String? code, int status) {
    switch (code) {
      case 'VALIDATION_ERROR':
        return ApiErrorType.validation;
      case 'RATE_LIMIT':
      case 'AI_RATE_LIMIT':
        return ApiErrorType.rateLimit;
      case 'AI_TIMEOUT':
        return ApiErrorType.timeout;
      case 'NOT_FOUND':
        return ApiErrorType.notFound;
    }
    if (status == 429) return ApiErrorType.rateLimit;
    if (status == 504) return ApiErrorType.timeout;
    return ApiErrorType.server;
  }

  @override
  String toString() => message;
}

class ChatReply {
  final String reply;
  final String conversationId;
  final int? messageId;
  final DateTime createdAt;

  ChatReply(this.reply, this.conversationId, this.messageId, this.createdAt);

  factory ChatReply.fromJson(Map<String, dynamic> json) => ChatReply(
        json['reply'] as String,
        json['conversationId'] as String,
        json['messageId'] as int?,
        json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String).toLocal()
            : DateTime.now(),
      );
}

/// Все запросы к backend. API-ключа Gemini здесь НЕТ — он хранится только на сервере.
class ApiService {
  ApiService(this._settings);

  final SettingsProvider _settings;

  Uri _uri(String path) => Uri.parse('${_settings.baseUrl}$path');

  String imageUrl(String path) => '${_settings.baseUrl}$path';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
        'X-Client-Id': _settings.clientId,
      };

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    final http.Response res;
    try {
      res = await call().timeout(requestTimeout);
    } on TimeoutException {
      throw ApiException.timeout();
    } on SocketException {
      throw ApiException.noServer();
    } on http.ClientException {
      throw ApiException.noServer();
    }

    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException.fromServer(res.statusCode, body);
    }
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(ApiErrorType.server, 'Сервер вернул некорректный ответ');
    }
  }

  Map<String, dynamic> _chatBody({
    required String message,
    String? conversationId,
    String? role,
    String? imageBase64,
    String? imageMime,
  }) =>
      {
        'message': message,
        if (conversationId != null) 'conversationId': conversationId,
        if (role != null) 'role': role,
        if (imageBase64 != null) 'imageBase64': imageBase64,
        if (imageBase64 != null) 'imageMimeType': imageMime ?? 'image/jpeg',
      };

  /// POST /api/chat — обычный ответ целиком.
  Future<ChatReply> sendMessage({
    required String message,
    String? conversationId,
    String? role,
    String? imageBase64,
    String? imageMime,
  }) async {
    final body = _chatBody(
        message: message,
        conversationId: conversationId,
        role: role,
        imageBase64: imageBase64,
        imageMime: imageMime);
    final json = await _send(
        () => http.post(_uri('/api/chat'), headers: _headers, body: jsonEncode(body)));
    return ChatReply.fromJson(json);
  }

  /// POST /api/chat/stream — ответ приходит по частям (Server-Sent Events).
  /// Отдаёт события: {"type": "start"|"delta"|"done", ...}
  Stream<Map<String, dynamic>> streamMessage({
    required String message,
    String? conversationId,
    String? role,
    String? imageBase64,
    String? imageMime,
  }) async* {
    final client = http.Client();
    try {
      final request = http.Request('POST', _uri('/api/chat/stream'))
        ..headers.addAll(_headers)
        ..body = jsonEncode(_chatBody(
            message: message,
            conversationId: conversationId,
            role: role,
            imageBase64: imageBase64,
            imageMime: imageMime));

      final response = await client.send(request).timeout(requestTimeout);
      if (response.statusCode != 200) {
        final text = await response.stream.bytesToString();
        throw ApiException.fromServer(response.statusCode, text);
      }

      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(requestTimeout);

      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final event = jsonDecode(line.substring(5).trim()) as Map<String, dynamic>;
        if (event['type'] == 'error') {
          throw ApiException.fromCode(event['code'] as String?, event['message'] as String?);
        }
        yield event;
      }
    } on TimeoutException {
      throw ApiException.timeout();
    } on SocketException {
      throw ApiException.noServer();
    } on http.ClientException {
      throw ApiException.noServer();
    } finally {
      client.close();
    }
  }

  Future<List<Conversation>> getConversations() async {
    final json = await _send(() => http.get(_uri('/api/conversations'), headers: _headers));
    return (json['conversations'] as List)
        .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<(Conversation, List<ChatMessage>)> getConversation(String id) async {
    final json = await _send(() => http.get(_uri('/api/conversations/$id'), headers: _headers));
    final conv = Conversation.fromJson(json['conversation'] as Map<String, dynamic>);
    final messages = (json['messages'] as List)
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    return (conv, messages);
  }

  Future<void> deleteConversation(String id) async {
    await _send(() => http.delete(_uri('/api/conversations/$id'), headers: _headers));
  }
}
