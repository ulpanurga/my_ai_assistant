import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../services/api_service.dart';
import 'connectivity_provider.dart';
import 'settings_provider.dart';

/// Состояние текущего чата.
class ChatProvider extends ChangeNotifier {
  ChatProvider(this._api, this._settings, this._connectivity);

  final ApiService _api;
  final SettingsProvider _settings;
  final ConnectivityProvider _connectivity;

  String? conversationId; // null = новый чат, id выдаст сервер
  String role = 'general';
  final List<ChatMessage> messages = [];

  bool isSending = false; // запрет повторной отправки во время запроса
  bool isLoadingConversation = false;
  ApiException? loadError;

  /// AI уже начал печатать ответ (streaming) — индикатор набора больше не нужен.
  bool get isAiTyping =>
      isSending && !(messages.isNotEmpty && messages.last.status == MessageStatus.streaming);

  bool get isEmpty => messages.isEmpty && !isLoadingConversation && loadError == null;

  void newChat({String? withRole}) {
    conversationId = null;
    role = withRole ?? role;
    messages.clear();
    loadError = null;
    notifyListeners();
  }

  void setRole(String value) {
    role = value;
    notifyListeners();
  }

  Future<void> openConversation(String id) async {
    conversationId = id;
    messages.clear();
    loadError = null;
    isLoadingConversation = true;
    notifyListeners();
    try {
      final (conv, list) = await _api.getConversation(id);
      role = conv.role;
      messages.addAll(list);
    } on ApiException catch (e) {
      loadError = e;
    } finally {
      isLoadingConversation = false;
      notifyListeners();
    }
  }

  /// Отправка нового сообщения. Возвращает true при успехе.
  Future<bool> send(String text, {Uint8List? imageBytes, String? imageMime}) async {
    if (isSending) return false;
    // старое неотправленное сообщение заменяется новым (текст всё равно в поле ввода)
    messages.removeWhere((m) => m.status == MessageStatus.failed);
    _errorTypes.clear();
    final msg = ChatMessage(
      sender: 'user',
      content: text,
      imageBytes: imageBytes,
      imageMime: imageMime,
      status: MessageStatus.pending,
    );
    messages.add(msg);
    return _deliver(msg);
  }

  /// Повтор неудачного запроса.
  Future<bool> retry(ChatMessage failed) {
    if (isSending) return Future.value(false);
    failed.status = MessageStatus.pending;
    failed.errorText = null;
    _errorTypes.remove(failed);
    return _deliver(failed);
  }

  void removeMessage(ChatMessage msg) {
    messages.remove(msg);
    _errorTypes.remove(msg);
    notifyListeners();
  }

  Future<bool> _deliver(ChatMessage userMsg) async {
    isSending = true;
    notifyListeners();

    ChatMessage? aiMsg;
    try {
      if (!_connectivity.isOnline) throw ApiException.offline();

      final imageB64 = userMsg.imageBytes != null ? base64Encode(userMsg.imageBytes!) : null;

      if (_settings.streaming) {
        await for (final event in _api.streamMessage(
          message: userMsg.content,
          conversationId: conversationId,
          role: role,
          imageBase64: imageB64,
          imageMime: userMsg.imageMime,
        )) {
          switch (event['type']) {
            case 'start':
              conversationId = event['conversationId'] as String?;
              break;
            case 'delta':
              if (aiMsg == null) {
                aiMsg = ChatMessage(sender: 'assistant', content: '', status: MessageStatus.streaming);
                messages.add(aiMsg);
              }
              aiMsg.content += event['text'] as String;
              notifyListeners();
              break;
            case 'done':
              conversationId = event['conversationId'] as String?;
              if (aiMsg == null) {
                aiMsg = ChatMessage(sender: 'assistant', content: '');
                messages.add(aiMsg);
              }
              aiMsg
                ..content = event['reply'] as String
                ..id = event['messageId'] as int?
                ..status = MessageStatus.sent;
              break;
          }
        }
        if (aiMsg == null || aiMsg.status != MessageStatus.sent) {
          throw ApiException(ApiErrorType.server, 'Соединение прервалось до конца ответа');
        }
      } else {
        final reply = await _api.sendMessage(
          message: userMsg.content,
          conversationId: conversationId,
          role: role,
          imageBase64: imageB64,
          imageMime: userMsg.imageMime,
        );
        conversationId = reply.conversationId;
        messages.add(ChatMessage(
          id: reply.messageId,
          sender: 'assistant',
          content: reply.reply,
          createdAt: reply.createdAt,
        ));
      }
      userMsg.status = MessageStatus.sent;
      return true;
    } catch (e) {
      // убираем недописанный ответ и помечаем сообщение как неотправленное
      if (aiMsg != null) messages.remove(aiMsg);
      userMsg.status = MessageStatus.failed;
      userMsg.errorText = e is ApiException ? e.message : 'Неизвестная ошибка: $e';
      _errorTypes[userMsg] = e is ApiException ? e.type : ApiErrorType.server;
      return false;
    } finally {
      isSending = false;
      notifyListeners();
    }
  }

  /// Тип последней ошибки (для иконки в пузыре).
  ApiErrorType? errorTypeOf(ChatMessage msg) => _errorTypes[msg];
  final Map<ChatMessage, ApiErrorType> _errorTypes = {};
}
