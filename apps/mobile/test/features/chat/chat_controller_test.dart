import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';

void main() {
  testWidgets('new chat clears messages and ignores the old reply', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final chat = container.read(chatControllerProvider.notifier)
      ..ask('lakhasli', CoachReplyKind.summary);
    expect(container.read(chatControllerProvider).messages, hasLength(1));

    chat.newChat();
    await tester.pump(ChatController.typingDelay * 2);

    final state = container.read(chatControllerProvider);
    expect(state.messages, isEmpty);
    expect(state.isCoachTyping, isFalse);
  });
}
