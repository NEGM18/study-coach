import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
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
    final words = trimmed.split(RegExp(r'\s+')).length;
    ask(
      trimmed,
      words > maxShortcutWords
          ? CoachReplyKind.grounded
          : detectIntent(trimmed),
    );
  }

  /// Sends [text] as the user and answers with a [reply] card. A
  /// [CoachReplyKind.grounded] reply asks the AI coach on the server first.
  void ask(String text, CoachReplyKind reply) {
    unawaited(_ask(text, reply));
  }

  /// Sends a spoken question, already transcribed, to the AI coach and
  /// completes with the coach's reply so it can be read aloud. Null when the
  /// user started a new chat before the reply came.
  Future<ChatMessage?> askByVoice(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return Future<ChatMessage?>.value();
    }
    return _ask(trimmed, CoachReplyKind.grounded, isVoice: true);
  }

  Future<ChatMessage?> _ask(
    String text,
    CoachReplyKind reply, {
    bool isVoice = false,
  }) {
    final courseId = ref.read(sessionProvider).focusCourseId;
    final conversation = _conversation;
    final history = <Json>[
      for (final message in state.messages)
        <String, Object?>{
          'is_user': message.isUser,
          'text': message.isUser ? message.text : (message.answer ?? ''),
        },
    ];
    state = state.copyWith(
      messages: <ChatMessage>[
        ...state.messages,
        ChatMessage(
          id: _nextId++,
          isUser: true,
          text: text,
          isVoice: isVoice,
          sentAt: DateTime.now(),
        ),
      ],
      isCoachTyping: true,
    );
    return _reply(text, reply, courseId, conversation, history);
  }

  Future<ChatMessage?> _reply(
    String text,
    CoachReplyKind reply,
    int courseId,
    int conversation,
    List<Json> history,
  ) async {
    String? answer;
    int? lectureId;
    var isGrounded = false;
    var quotes = const <ChatQuote>[];
    UsageLimit? usageLimit;
    if (reply == CoachReplyKind.grounded) {
      try {
        final row = await ref
            .read(studyCoachApiProvider)
            .askCoach(courseId: courseId, message: text, history: history);
        final value = (row['answer'] as String? ?? '').trim();
        answer = value.isEmpty ? null : value;
        lectureId = (row['lecture_id'] as num?)?.toInt();
        quotes = <ChatQuote>[
          for (final item in row['quotes'] as List<Object?>? ?? <Object?>[])
            if (item is Map<String, Object?>) ?ChatQuote.fromRow(item),
        ];
        isGrounded = row['is_grounded'] == true && quotes.isNotEmpty;
      } on Object catch (error) {
        developer.log('coach answer failed: $error', name: 'chat');
        usageLimit = UsageLimit.of(error);
      }
    } else {
      // Cards that show "your latest lecture" must see a lecture recorded
      // or uploaded a moment ago, not the list cached when the app opened.
      ref.invalidate(lecturesProvider(courseId));
      await Future<void>.delayed(typingDelay);
    }
    if (!ref.mounted || conversation != _conversation) {
      return null;
    }
    final message = ChatMessage(
      id: _nextId++,
      isUser: false,
      reply: reply,
      courseId: courseId,
      query: text,
      answer: answer,
      lectureId: lectureId,
      isGrounded: isGrounded,
      quotes: quotes,
      usageLimit: usageLimit,
      sentAt: DateTime.now(),
    );
    state = state.copyWith(
      messages: <ChatMessage>[...state.messages, message],
      isCoachTyping: false,
    );
    return message;
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
