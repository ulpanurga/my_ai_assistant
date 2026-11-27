import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../config.dart';
import '../models/chat_message.dart';
import '../providers/chat_provider.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/message_bubble.dart';
import 'history_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _speech = stt.SpeechToText();
  bool _listening = false;

  Uint8List? _image;
  String? _imageMime;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _speech.stop();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool get _canSend =>
      !context.read<ChatProvider>().isSending &&
      (_input.text.trim().isNotEmpty || _image != null);

  // ---------- Отправка ----------

  Future<void> _send() async {
    final chat = context.read<ChatProvider>();
    if (chat.isSending) return; // запрет повторной отправки
    var text = _input.text.trim();
    if (text.isEmpty && _image == null) return;
    if (text.isEmpty) text = 'Что изображено на этой фотографии?';

    FocusScope.of(context).unfocus();
    final ok = await chat.send(text, imageBytes: _image, imageMime: _imageMime);
    if (ok && mounted) _clearInput(); // поле очищается только после успешной отправки
  }

  Future<void> _retry(ChatMessage msg) async {
    final ok = await context.read<ChatProvider>().retry(msg);
    if (ok && mounted) _clearInput();
  }

  void _clearInput() {
    _input.clear();
    setState(() {
      _image = null;
      _imageMime = null;
    });
  }

  // ---------- Голосовой ввод ----------

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final available = await _speech.initialize(
      onStatus: (s) {
        if ((s == 'done' || s == 'notListening') && mounted) setState(() => _listening = false);
      },
      onError: (e) {
        if (mounted) setState(() => _listening = false);
        _snack('Не удалось распознать речь');
      },
    );
    if (!available) {
      _snack('Распознавание речи недоступно (нужно разрешение на микрофон)');
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      localeId: 'ru_RU',
      onResult: (r) {
        if (!mounted) return;
        _input.text = r.recognizedWords;
        _input.selection = TextSelection.collapsed(offset: _input.text.length);
        if (r.finalResult) {
          setState(() => _listening = false);
          if (r.recognizedWords.trim().isNotEmpty) _send(); // распознанный текст сразу уходит AI
        }
      },
    );
  }

  // ---------- Фото ----------

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Галерея'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Камера'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      setState(() {
        _image = bytes;
        _imageMime = name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
      });
    } catch (e) {
      _snack('Не удалось загрузить фото');
    }
  }

  // ---------- Роль ----------

  Future<void> _chooseRole() async {
    final chat = context.read<ChatProvider>();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Выберите роль AI-помощника',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              for (final r in aiRoles)
                ListTile(
                  leading: Icon(r.icon),
                  title: Text(r.title),
                  subtitle: Text(r.description),
                  trailing: r.id == chat.role ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, r.id),
                ),
          ],
        ),
        ),
      ),
    );
    if (selected != null) chat.setRole(selected);  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final api = context.read<ApiService>();
    final role = roleById(chat.role);

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: _chooseRole,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(role.icon, size: 22),
                const SizedBox(width: 8),
                Flexible(child: Text(role.title, overflow: TextOverflow.ellipsis)),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Новый чат',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: chat.isSending ? null : () => chat.newChat(),
          ),
          IconButton(
            tooltip: 'История',
            icon: const Icon(Icons.history),
            onPressed: chat.isSending
                ? null
                : () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
          ),
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsDialog(context),
          ),
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(child: _buildBody(chat, api)),
          _buildInput(chat),
        ],
      ),
    );
  }

  Widget _buildBody(ChatProvider chat, ApiService api) {
    if (chat.isLoadingConversation) {
      return const Center(child: CircularProgressIndicator());
    }
    if (chat.loadError != null) {
      return _CenteredMessage(
        icon: Icons.error_outline,
        title: 'Не удалось открыть диалог',
        subtitle: chat.loadError!.message,
        action: FilledButton.icon(
          onPressed: () => chat.openConversation(chat.conversationId!),
          icon: const Icon(Icons.refresh),
          label: const Text('Повторить'),
        ),
      );
    }
    if (chat.messages.isEmpty) {
      return _EmptyChat(onSuggestion: (s) {
        _input.text = s;
        _send();
      });
    }

    final showTyping = chat.isAiTyping;
    final count = chat.messages.length + (showTyping ? 1 : 0);
    // reverse: true — новые сообщения снизу, список сам прокручивается к последнему
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: count,
      itemBuilder: (_, i) {
        if (showTyping && i == 0) return const TypingIndicator();
        final index = chat.messages.length - 1 - (showTyping ? i - 1 : i);
        final msg = chat.messages[index];
        return MessageBubble(
          key: ObjectKey(msg),
          message: msg,
          imageUrlBuilder: api.imageUrl,
          errorType: chat.errorTypeOf(msg),
          onRetry: chat.isSending ? null : () => _retry(msg),
          onDelete: chat.isSending ? null : () => chat.removeMessage(msg),
        );
      },
    );
  }

  Widget _buildInput(ChatProvider chat) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_image != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(_image!, height: 80, width: 80, fit: BoxFit.cover),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: InkWell(
                        onTap: chat.isSending ? null : () => setState(() => _image = null),
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: scheme.inverseSurface,
                          child: Icon(Icons.close, size: 14, color: scheme.onInverseSurface),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Фото',
                  onPressed: chat.isSending ? null : _pickImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !chat.isSending,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: _listening ? 'Говорите…' : 'Сообщение',
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Голосовой ввод',
                  onPressed: chat.isSending ? null : _toggleMic,
                  icon: Icon(_listening ? Icons.mic : Icons.mic_none,
                      color: _listening ? scheme.error : null),
                ),
                chat.isSending
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                      )
                    : IconButton.filled(
                        tooltip: 'Отправить',
                        onPressed: _canSend ? _send : null,
                        icon: const Icon(Icons.send),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Пустой чат (состояние Empty).
class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onSuggestion});

  final void Function(String) onSuggestion;

  static const _suggestions = [
    'Что такое Flutter?',
    'Объясни, что такое REST API',
    'Переведи «Good luck» на русский',
    'Составь план подготовки к экзамену',
  ];

  @override
  Widget build(BuildContext context) {
    return _CenteredMessage(
      icon: Icons.forum_outlined,
      title: 'Здесь пока пусто',
      subtitle: 'Задайте первый вопрос или выберите пример:',
      action: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final s in _suggestions)
            ActionChip(label: Text(s), onPressed: () => onSuggestion(s)),
        ],
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: scheme.outline),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(subtitle!,
                  textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
