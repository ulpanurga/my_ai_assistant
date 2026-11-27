import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/connectivity_provider.dart';
import '../providers/settings_provider.dart';

String two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

String formatDateTime(DateTime d) =>
    '${two(d.day)}.${two(d.month)}.${d.year} ${formatTime(d)}';

/// Баннер «Нет интернета» (состояние Offline).
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final online = context.watch<ConnectivityProvider>().isOnline;
    final scheme = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: online
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              color: scheme.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.wifi_off, size: 18, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Нет подключения к интернету',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Диалог настроек: адрес сервера и streaming.
Future<void> showSettingsDialog(BuildContext context) {
  final settings = context.read<SettingsProvider>();
  final controller = TextEditingController(text: settings.baseUrl);
  var streaming = settings.streaming;

  return showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Настройки'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Адрес сервера',
                helperText: 'Эмулятор: http://10.0.2.2:8000\nТелефон: http://IP_компьютера:8000',
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Streaming-ответы'),
              subtitle: const Text('Ответ появляется постепенно'),
              value: streaming,
              onChanged: (v) => setState(() => streaming = v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () async {
              await settings.setBaseUrl(controller.text);
              await settings.setStreaming(streaming);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    ),
  );
}
