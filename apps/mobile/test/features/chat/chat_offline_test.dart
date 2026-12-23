import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/offline/outbox.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

import '../../core/offline/offline_fakes.dart';

void main() {
  late SwitchableServer server;
  late MemoryOfflineCache cache;
  late MemoryOutboxStore outbox;
  late List<String> asked;

  ProviderContainer make() {
    final container = offlineContainer(server, cache, outbox);
    addTearDown(container.dispose);
    container
      ..listen(connectivityProvider, (_, _) {})
      ..listen(chatControllerProvider, (_, _) {});
    return container;
  }

  setUp(() {
    server = SwitchableServer();
    asked = <String>[];
    server.routes['GET /health'] = (_) => <String, Object?>{'status': 'ok'};
    server.routes['POST /chat'] = (options) {
      final message = (options.data as Map)['message'] as String;
      asked.add(message);
      return <String, Object?>{
        'answer': 'About: $message',
        'quotes': <Object?>[],
      };
    };
    cache = MemoryOfflineCache();
    outbox = MemoryOutboxStore();
  });

  const first = 'what are the four conditions for a deadlock exactly';
  const second = 'and how does the bankers algorithm avoid them';

  test(
    'questions asked offline wait, then go in order with their answers',
    () async {
      final container = make();
      final chat = container.read(chatControllerProvider.notifier);
      server.isOnline = false;

      chat.sendText(first);
      await pumpEventQueue();
      expect(container.read(connectivityProvider), NetworkStatus.offline);
      chat.sendText(second); // already offline: not even tried
      await pumpEventQueue();

      var messages = container.read(chatControllerProvider).messages;
      expect(messages.map((m) => m.isPending), <bool>[true, true]);
      expect(container.read(chatControllerProvider).isCoachTyping, isFalse);
      expect(outbox.boxes[chatHistoryBox], hasLength(2));

      server.isOnline = true;
      await container.read(connectivityProvider.notifier).checkNow();
      await pumpEventQueue();

      messages = container.read(chatControllerProvider).messages;
      expect(asked, <String>[first, second]);
      expect(messages.map((m) => m.isUser), <bool>[true, false, true, false]);
      expect(messages[1].answer, 'About: $first');
      expect(messages[3].answer, 'About: $second');
      expect(messages.any((m) => m.isPending), isFalse);
    },
  );

  test('the conversation reads again after a restart', () async {
    final container = make();
    container.read(chatControllerProvider.notifier).sendText(first);
    await pumpEventQueue();
    expect(container.read(chatControllerProvider).messages, hasLength(2));

    final restarted = make();
    await pumpEventQueue();
    final messages = restarted.read(chatControllerProvider).messages;
    expect(messages, hasLength(2));
    expect(messages.last.answer, 'About: $first');
    expect(messages.last.reply, CoachReplyKind.grounded);
  });

  testWidgets(
    'the error view becomes the offline screen without a connection',
    (tester) async {
      var retried = 0;
      var checked = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NetworkStatusScope(
            status: NetworkStatus.offline,
            onCheckNow: () => checked++,
            child: Scaffold(body: ErrorView(onRetry: () => retried++)),
          ),
        ),
      );
      expect(find.text('مفيش إنترنت'), findsOneWidget);
      expect(find.text('افتح المحفوظ'), findsOneWidget);
      await tester.tap(find.text('جرّب تاني'));
      expect((retried, checked), (1, 1));
    },
  );
}
