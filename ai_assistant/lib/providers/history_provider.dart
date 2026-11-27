import 'package:flutter/foundation.dart';

import '../models/conversation.dart';
import '../services/api_service.dart';

/// Список прошлых диалогов.
class HistoryProvider extends ChangeNotifier {
  HistoryProvider(this._api);

  final ApiService _api;

  List<Conversation> conversations = [];
  bool isLoading = false;
  ApiException? error;

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      conversations = await _api.getConversations();
    } on ApiException catch (e) {
      error = e;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Удаляет диалог. Возвращает текст ошибки или null при успехе.
  Future<String?> delete(String id) async {
    try {
      await _api.deleteConversation(id);
      conversations.removeWhere((c) => c.id == id);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}
