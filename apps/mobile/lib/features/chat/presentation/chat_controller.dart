import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/offline/outbox.dart';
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

  /// Where the conversation is kept on the phone, so it reads offline and
  /// after a restart.
  static const String historyBox = chatHistoryBox;

  /// How many messages are kept on the phone.
  static const int keptMessages = 60;

  bool _isSendingPending = false;

  @override
  ChatState build() {
    ref.listen<NetworkStatus>(connectivityProvider, (previous, next) {
      if (next == NetworkStatus.online && previous != next) {
        unawaited(sendPending());
      }
    });
    // A new student on the phone starts with an empty chat.
    ref.listen<bool>(sessionProvider.select((s) => s.isSignedIn), (_, isIn) {
      if (!isIn) {
        _conversation++;
        state = const ChatState(
          messages: <ChatMessage>[],
          isCoachTyping: false,
        );
      }
    });
    scheduleMicrotask(() => unawaited(_restore()));
    return const ChatState(messages: <ChatMessage>[], isCoachTyping: false);
  }

  /// Clears the conversation and starts a fresh chat.
  void newChat() {
    _conversation++;
    state = const ChatState(messages: <ChatMessage>[], isCoachTyping: false);
    unawaited(_persist());
  }

  bool get _isOffline => ref.read(connectivityProvider).isOffline;

  Future<void> _restore() async {
    final List<Map<String, Object?>> saved;
    try {
      saved = await ref.read(outboxStoreProvider).load(historyBox);
    } on Object catch (error) {
      developer.log('chat history not read: $error', name: 'chat');
      return;
    }
    if (!ref.mounted || saved.isEmpty || state.messages.isNotEmpty) {
      return;
    }
    final messages = <ChatMessage>[
      for (final row in saved) ?ChatMessage.fromJson(row),
    ];
    for (final message in messages) {
      if (message.id >= _nextId) {
        _nextId = message.id + 1;
      }
    }
    state = state.copyWith(messages: messages);
    if (!_isOffline) {
      await sendPending();
    }
  }

  Future<void> _persist() async {
    final messages = state.messages;
    final kept = messages.length > keptMessages
        ? messages.sublist(messages.length - keptMessages)
        : messages;
    try {
      await ref.read(outboxStoreProvider).save(
        historyBox,
        <Map<String, Object?>>[for (final message in kept) message.toJson()],
      );
    } on Object catch (error) {
      developer.log('chat history not saved: $error', name: 'chat');
    }
  }

  /// Asks the coach the questions sent without a connection, in order.
  Future<void> sendPending() async {
    if (_isSendingPending) {
      return;
    }
    _isSendingPending = true;
    try {
      while (ref.mounted) {
        final index = state.messages.indexWhere((m) => m.isUser && m.isPending);
        if (index < 0) {
          break;
        }
        final question = state.messages[index];
        final messages = List<ChatMessage>.of(state.messages);
        messages[index] = question.copyWith(isPending: false);
        state = state.copyWith(messages: messages, isCoachTyping: true);
        await _reply(
          question.text,
          CoachReplyKind.grounded,
          question.courseId ?? ref.read(sessionProvider).focusCourseId,
          _conversation,
          _historyBefore(index),
          questionId: question.id,
        );
        final now = state.messages.where((m) => m.id == question.id);
        if (now.isEmpty || now.first.isPending) {
          break; // still offline: try again when the connection is back
        }
      }
    } finally {
      _isSendingPending = false;
    }
  }

  List<Json> _historyBefore(int index) => <Json>[
    for (final message in state.messages.take(index))
      if (!message.isPending)
        <String, Object?>{
          'is_user': message.isUser,
          'text': message.isUser ? message.text : (message.answer ?? ''),
        },
  ];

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
    final history = _historyBefore(state.messages.length);
    // Without a connection a question for the coach waits on the phone;
    // cards still open from what is saved there.
    final isPending = reply == CoachReplyKind.grounded && _isOffline;
    final question = ChatMessage(
      id: _nextId++,
      isUser: true,
      text: text,
      isVoice: isVoice,
      courseId: courseId,
      sentAt: DateTime.now(),
      isPending: isPending,
    );
    state = state.copyWith(
      messages: <ChatMessage>[...state.messages, question],
      isCoachTyping: !isPending,
    );
    unawaited(_persist());
    if (isPending) {
      return Future<ChatMessage?>.value();
    }
    return _reply(
      text,
      reply,
      courseId,
      conversation,
      history,
      questionId: question.id,
    );
  }

  Future<ChatMessage?> _reply(
    String text,
    CoachReplyKind reply,
    int courseId,
    int conversation,
    List<Json> history, {
    required int questionId,
  }) async {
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
        if (isConnectionProblem(error)) {
          _markPending(questionId, conversation);
          return null;
        }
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
    // Right after its question, so answers to questions sent offline keep
    // their order.
    final messages = List<ChatMessage>.of(state.messages);
    final at = messages.indexWhere((m) => m.id == questionId);
    var insertAt = at < 0 ? messages.length : at + 1;
    while (insertAt < messages.length && !messages[insertAt].isUser) {
      insertAt++;
    }
    messages.insert(insertAt, message);
    state = state.copyWith(messages: messages, isCoachTyping: false);
    unawaited(_persist());
    return message;
  }

  /// The question couldn't reach the coach: it waits for the connection.
  void _markPending(int questionId, int conversation) {
    if (!ref.mounted || conversation != _conversation) {
      return;
    }
    state = state.copyWith(
      messages: <ChatMessage>[
        for (final message in state.messages)
          if (message.id == questionId)
            message.copyWith(isPending: true)
          else
            message,
      ],
      isCoachTyping: false,
    );
    unawaited(_persist());
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
