import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';

class ChatState {
  const new({required this.messages, required this.isCoachTyping});

  final List<ChatMessage> messages;
  final bool isCoachTyping;

  ChatState copyWith({List<ChatMessage>? messages, bool? isCoachTyping}) =>
      ChatState(
        messages: messages ?? this.messages,
        isCoachTyping: isCoachTyping ?? this.isCoachTyping,
      );
}

/// Holds the conversation and answers each message with a rich card.
class ChatController extends Notifier<ChatState> {
  static const Duration typingDelay = Duration(milliseconds: 900);

  int _nextId = 1;

  /// Bumped by [newChat] so a reply still typing for the old chat is
  /// dropped instead of landing in the new one.
  int _conversation = 0;

  @override
  ChatState build() =>
      const ChatState(messages: <ChatMessage>[], isCoachTyping: false);

  /// Clears the conversation and starts a fresh chat.
  void newChat() {
    _conversation++;
    state = const ChatState(messages: <ChatMessage>[], isCoachTyping: false);
  }

  /// Sends what the user typed; the reply kind comes from its keywords.
  void sendText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    ask(trimmed, detectIntent(trimmed));
  }

  /// Sends [text] as the user and answers with a [reply] card.
  void ask(String text, CoachReplyKind reply) {
    final courseId = ref.read(sessionProvider).focusCourseId;
    final conversation = _conversation;
    state = state.copyWith(
      messages: <ChatMessage>[
        ...state.messages,
        ChatMessage(
          id: _nextId++,
          isUser: true,
          text: text,
          sentAt: DateTime.now(),
        ),
      ],
      isCoachTyping: true,
    );
    unawaited(
      Future<void>.delayed(typingDelay, () {
        if (!ref.mounted || conversation != _conversation) {
          return;
        }
        state = state.copyWith(
          messages: <ChatMessage>[
            ...state.messages,
            ChatMessage(
              id: _nextId++,
              isUser: false,
              reply: reply,
              courseId: courseId,
              query: text,
              sentAt: DateTime.now(),
            ),
          ],
          isCoachTyping: false,
        );
      }),
    );
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
