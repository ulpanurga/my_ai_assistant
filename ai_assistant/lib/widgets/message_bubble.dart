import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_message.dart';
import '../services/api_service.dart';
import 'common.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.imageUrlBuilder,
    this.errorType,
    this.onRetry,
    this.onDelete,
  });

  final ChatMessage message;
  final String Function(String path) imageUrlBuilder;
  final ApiErrorType? errorType;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;

  IconData get _errorIcon => switch (errorType) {
        ApiErrorType.offline => Icons.wifi_off,
        ApiErrorType.timeout => Icons.timer_off_outlined,
        ApiErrorType.rateLimit => Icons.hourglass_top,
        ApiErrorType.noServer => Icons.cloud_off,
        _ => Icons.error_outline,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.isUser;
    final failed = message.status == MessageStatus.failed;

    final bg = failed
        ? scheme.errorContainer
        : isUser
            ? scheme.primary
            : scheme.surfaceContainerHighest;
    final fg = failed
        ? scheme.onErrorContainer
        : isUser
            ? scheme.onPrimary
            : scheme.onSurface;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: message.content));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Текст скопирован'), duration: Duration(seconds: 1)),
                );
              },
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isUser ? 16 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.hasImage) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: message.imageBytes != null
                            ? Image.memory(message.imageBytes!, height: 180, fit: BoxFit.cover)
                            : Image.network(
                                imageUrlBuilder(message.imageUrl!),
                                height: 180,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Icon(Icons.broken_image_outlined, color: fg, size: 40),
                              ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SelectableText(message.content, style: TextStyle(color: fg, fontSize: 15)),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatTime(message.createdAt),
                          style: TextStyle(color: fg.withAlpha(170), fontSize: 11),
                        ),
                        if (isUser) ...[
                          const SizedBox(width: 4),
                          Icon(
                            switch (message.status) {
                              MessageStatus.pending => Icons.schedule,
                              MessageStatus.failed => Icons.error_outline,
                              _ => Icons.done,
                            },
                            size: 13,
                            color: fg.withAlpha(170),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (failed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_errorIcon, size: 16, color: scheme.error),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            message.errorText ?? 'Не отправлено',
                            style: TextStyle(color: scheme.error, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: onDelete,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Удалить'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: onRetry,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Повторить'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Анимированные «три точки», пока AI набирает ответ (состояние Loading).
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (i) {
              final t = (_c.value * 3 - i).clamp(0.0, 1.0);
              final up = t < 0.5 ? t * 2 : (1 - t) * 2;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 8,
                height: 8,
                transform: Matrix4.translationValues(0, -4 * up, 0),
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withAlpha((120 + 135 * up).round()),
                  shape: BoxShape.circle,
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
