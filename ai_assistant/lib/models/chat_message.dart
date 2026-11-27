import 'dart:typed_data';

enum MessageStatus { sent, pending, failed, streaming }

class ChatMessage {
  int? id;
  final String sender; // 'user' или 'assistant'
  String content;
  final DateTime createdAt;
  MessageStatus status;
  String? errorText;

  /// Картинка, выбранная на телефоне (ещё не загружена с сервера).
  final Uint8List? imageBytes;
  final String? imageMime;

  /// Ссылка на картинку на сервере (для сообщений из истории).
  final String? imageUrl;

  ChatMessage({
    this.id,
    required this.sender,
    required this.content,
    DateTime? createdAt,
    this.status = MessageStatus.sent,
    this.errorText,
    this.imageBytes,
    this.imageMime,
    this.imageUrl,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isUser => sender == 'user';
  bool get hasImage => imageBytes != null || imageUrl != null;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as int?,
        sender: json['sender'] as String,
        content: json['content'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        imageUrl: json['imageUrl'] as String?,
      );
}
