class Conversation {
  final String id;
  final String title;
  final String role;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int messageCount;
  final String? lastMessage;

  Conversation({
    required this.id,
    required this.title,
    required this.role,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
    this.lastMessage,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String,
        title: json['title'] as String,
        role: json['role'] as String? ?? 'general',
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
        messageCount: json['messageCount'] as int? ?? 0,
        lastMessage: json['lastMessage'] as String?,
      );
}
