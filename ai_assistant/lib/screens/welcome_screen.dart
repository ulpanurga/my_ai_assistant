import 'package:flutter/material.dart';

import '../widgets/common.dart';
import 'chat_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const _features = [
    (Icons.chat_bubble_outline, 'Задавайте любые вопросы и получайте ответы в реальном времени'),
    (Icons.history, 'История диалогов сохраняется — можно продолжить старый разговор'),
    (Icons.person_outline, 'Выбор роли: преподаватель, программист, переводчик, консультант'),
    (Icons.mic_none, 'Голосовой ввод и вопросы по фотографиям'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsDialog(context),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
            children: [
              const Spacer(),
              // Логотип
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.tertiary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(32),
                ),
                child: Icon(Icons.smart_toy_outlined, size: 60, color: scheme.onPrimary),
              ),
              const SizedBox(height: 24),
              Text('Мой AI-помощник',
                  style: text.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                'Умный чат-ассистент на базе искусственного интеллекта',
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 32),
              ..._features.map(
                (f) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(f.$1, color: scheme.primary),
                      const SizedBox(width: 16),
                      Expanded(child: Text(f.$2, style: text.bodyMedium)),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Начать общение', style: TextStyle(fontSize: 16)),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const ChatScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
