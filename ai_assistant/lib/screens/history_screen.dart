import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/conversation.dart';
import '../providers/chat_provider.dart';
import '../providers/history_provider.dart';
import '../widgets/common.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<HistoryProvider>().load());
  }

  void _open(Conversation c) {
    context.read<ChatProvider>().openConversation(c.id);
    Navigator.pop(context);
  }

  void _newChat() {
    context.read<ChatProvider>().newChat();
    Navigator.pop(context);
  }

  Future<void> _delete(Conversation c) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить диалог?'),
        content: Text('«${c.title}» будет удалён без возможности восстановления.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final error = await context.read<HistoryProvider>().delete(c.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final chat = context.read<ChatProvider>();
    if (chat.conversationId == c.id) chat.newChat(); // удалили открытый чат
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Диалог удалён')));
  }

  @override
  Widget build(BuildContext context) {
    final history = context.watch<HistoryProvider>();
    final currentId = context.watch<ChatProvider>().conversationId;

    return Scaffold(
      appBar: AppBar(title: const Text('История диалогов')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newChat,
        icon: const Icon(Icons.add),
        label: const Text('Новый чат'),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(child: _buildList(history, currentId)),
        ],
      ),
    );
  }

  Widget _buildList(HistoryProvider history, String? currentId) {
    final scheme = Theme.of(context).colorScheme;

    if (history.isLoading && history.conversations.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (history.error != null && history.conversations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 64, color: scheme.outline),
              const SizedBox(height: 16),
              Text(history.error!.message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: history.load,
                icon: const Icon(Icons.refresh),
                label: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: history.load,
      child: history.conversations.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 160),
                Icon(Icons.forum_outlined, size: 64, color: scheme.outline),
                const SizedBox(height: 16),
                const Center(child: Text('Пока нет диалогов')),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: history.conversations.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (_, i) {
                final c = history.conversations[i];
                final role = roleById(c.role);
                return ListTile(
                  selected: c.id == currentId,
                  leading: CircleAvatar(child: Icon(role.icon)),
                  title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    'Создан: ${formatDateTime(c.createdAt)} · ${c.messageCount} сообщ.'
                    '${c.lastMessage != null ? '\n${c.lastMessage}' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isThreeLine: c.lastMessage != null,
                  trailing: IconButton(
                    tooltip: 'Удалить',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(c),
                  ),
                  onTap: () => _open(c),
                );
              },
            ),
    );
  }
}
