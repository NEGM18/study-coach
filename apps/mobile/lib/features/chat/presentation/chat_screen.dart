import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/connectivity.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/mic_permission.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';
import 'package:study_coach/features/chat/presentation/app_drawer.dart';
import 'package:study_coach/features/chat/presentation/chat_cards.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';
import 'package:study_coach/features/chat/presentation/voice_controller.dart';
import 'package:study_coach/features/lectures/presentation/upload_status_banner.dart';
import 'package:study_coach/features/notifications/presentation/notifications_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Home: an AI chat with the study coach. Answers come as rich cards, and
/// quick chips under the chat open the other screens.
/// Starts or stops a voice question; the first time, explains why the app
/// wants the microphone before the phone asks.
Future<void> _toggleVoice(
  BuildContext context,
  WidgetRef ref, {
  required bool isStarting,
}) async {
  if (isStarting && !await explainMicOnce(context, MicUse.voice)) {
    return;
  }
  await ref.read(voiceControllerProvider.notifier).toggle();
}

class ChatScreen extends ConsumerStatefulWidget {
  const new({super.key});

  static const Key inputKey = ValueKey<String>('chat_input');
  static const Key newChatKey = ValueKey<String>('chat_new');
  static const Key micKey = ValueKey<String>('chat_mic');

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 400,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    ref.read(chatControllerProvider.notifier).sendText(_input.text);
    _input.clear();
    _scrollToEnd();
  }

  /// The phone refused the microphone: say how to allow it, and try again.
  Future<void> _explainDeniedMic() async {
    if (await showMicDenied(context, MicUse.voice) && mounted) {
      await ref.read(voiceControllerProvider.notifier).toggle();
    }
  }

  void _ask(String text, CoachReplyKind kind) {
    ref.read(chatControllerProvider.notifier).ask(text, kind);
    _scrollToEnd();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(chatControllerProvider, (_, _) => _scrollToEnd())
      ..listen(voiceControllerProvider, (previous, next) {
        if (next.issue == VoiceIssue.none || previous?.issue == next.issue) {
          return;
        }
        if (next.issue == VoiceIssue.noPermission) {
          ref.read(voiceControllerProvider.notifier).clearIssue();
          unawaited(_explainDeniedMic());
          return;
        }
        final l10n = AppLocalizations.of(context);
        showAppSnack(context, switch (next.issue) {
          VoiceIssue.noPermission => l10n.voiceMicPermission,
          VoiceIssue.notHeard => l10n.voiceNotHeard,
          VoiceIssue.limitReached => l10n.usageLimitTitle,
          VoiceIssue.failed || VoiceIssue.none => l10n.voiceFailed,
        });
        ref.read(voiceControllerProvider.notifier).clearIssue();
      });
    final chat = ref.watch(chatControllerProvider);
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      scaffoldKey: _scaffoldKey,
      drawer: const AppDrawer(),
      body: Column(
        children: <Widget>[
          _ChatHeader(
            hasMessages: chat.messages.isNotEmpty,
            onMenu: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const UploadStatusBanner(),
          if (ref.watch(connectivityProvider).isOffline)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
              child: OfflineBanner(),
            ),
          Expanded(
            child: chat.messages.isEmpty
                ? _EmptyChat(onAsk: _ask)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      8,
                      20,
                      16,
                    ),
                    itemCount:
                        chat.messages.length + (chat.isCoachTyping ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= chat.messages.length) {
                        return const _TypingBubble();
                      }
                      return _MessageView(message: chat.messages[index]);
                    },
                  ),
          ),
          _QuickActions(l10n: l10n),
          _Composer(controller: _input, onSend: _send),
        ],
      ),
    );
  }
}

class _ChatHeader extends ConsumerWidget {
  const new({required this.hasMessages, required this.onMenu});

  final bool hasMessages;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final unreadNotices = ref.watch(unreadNoticeCountProvider);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 8),
      child: Row(
        children: <Widget>[
          RoundIconButton(
            icon: Icons.menu_rounded,
            tooltip: l10n.menu,
            onPressed: onMenu,
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: () => context.push('/profile'),
            child: UserAvatar(initial: session.initial),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.helloName(session.firstName),
                  style: textTheme.titleMedium,
                ),
                Text(
                  hasMessages ? l10n.coachOnline : l10n.readyToStudy,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (hasMessages) ...<Widget>[
            RoundIconButton(
              key: ChatScreen.newChatKey,
              icon: Icons.add_comment_outlined,
              tooltip: l10n.newChat,
              onPressed: () {
                unawaited(ref.read(voiceControllerProvider.notifier).cancel());
                ref.read(chatControllerProvider.notifier).newChat();
              },
            ),
            const SizedBox(width: 8),
          ],
          Badge(
            isLabelVisible: unreadNotices > 0,
            label: Text('$unreadNotices'),
            backgroundColor: AppColors.primaryStrong,
            child: RoundIconButton(
              icon: Icons.notifications_none_rounded,
              tooltip: l10n.notifications,
              onPressed: () => context.push('/notifications'),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const new({required this.onAsk});

  final void Function(String text, CoachReplyKind kind) onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final suggestions = <(String, IconData, CoachReplyKind)>[
      (l10n.suggestPlan, Icons.calendar_today_rounded, CoachReplyKind.plan),
      (l10n.suggestQuiz, Icons.checklist_rounded, CoachReplyKind.quiz),
      (l10n.suggestSummary, Icons.description_outlined, CoachReplyKind.summary),
      (
        l10n.suggestReadiness,
        Icons.track_changes_rounded,
        CoachReplyKind.readiness,
      ),
      (
        l10n.suggestWeak,
        Icons.trending_down_rounded,
        CoachReplyKind.weakTopics,
      ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 16),
      child: Column(
        children: <Widget>[
          const AppLogo(),
          const SizedBox(height: 28),
          Text(
            l10n.coachIntroTitle,
            style: textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.coachIntroBody,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            l10n.tryAsking,
            style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 10,
            children: <Widget>[
              for (final (label, icon, kind) in suggestions)
                AppChip(
                  label: label,
                  icon: icon,
                  onTap: () => onAsk(label, kind),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const new({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final time = intl.DateFormat.jm(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(message.sentAt);
    final textTheme = Theme.of(context).textTheme;
    if (!message.isUser) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 20),
        child: _AnimatedIn(child: CoachReply(message: message)),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            time,
            style: textTheme.labelSmall?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
          _AnimatedIn(
            child: Opacity(
              opacity: message.isPending ? 0.65 : 1,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 290),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.primaryStrong,
                  borderRadius: BorderRadiusDirectional.only(
                    topStart: Radius.circular(AppRadius.lg),
                    topEnd: Radius.circular(AppRadius.lg),
                    bottomEnd: Radius.circular(AppRadius.lg),
                    bottomStart: Radius.circular(6),
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(color: Color(0x4D8B5CF6), blurRadius: 16),
                  ],
                ),
                child: message.isVoice
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Padding(
                            padding: EdgeInsetsDirectional.only(top: 2, end: 6),
                            child: Icon(
                              Icons.mic_rounded,
                              size: 16,
                              color: Colors.white70,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              message.text,
                              style: textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      )
                    : Text(message.text, style: textTheme.bodyMedium),
              ),
            ),
          ),
          if (message.isPending) ...<Widget>[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  AppLocalizations.of(context).chatPendingNote,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AnimatedIn extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const new();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Row(
        children: <Widget>[
          const AppLogo(size: 30),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: AppColors.glass,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 2,
                      ),
                      child: Opacity(
                        opacity:
                            0.35 +
                            0.65 *
                                (((_controller.value * 3) - i) % 3 < 1 ? 1 : 0),
                        child: const CircleAvatar(
                          radius: 3.5,
                          backgroundColor: AppColors.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            l10n.coachTyping,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final actions = <(String, IconData, String)>[
      (l10n.navPlan, Icons.calendar_today_rounded, '/plan'),
      (l10n.navProgress, Icons.bar_chart_rounded, '/progress'),
      (l10n.navCourses, Icons.menu_book_rounded, '/courses'),
      (l10n.navUpload, Icons.upload_rounded, '/upload'),
      (l10n.navRecord, Icons.mic_rounded, '/record'),
      (l10n.navQuizzes, Icons.checklist_rounded, '/quizzes'),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 20,
          vertical: 6,
        ),
        itemCount: actions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (label, icon, route) = actions[index];
          return AppChip(
            label: label,
            icon: icon,
            onTap: () => context.push(route),
          );
        },
      ),
    );
  }
}

class _Composer extends ConsumerWidget {
  const new({required this.controller, required this.onSend});

  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final voice = ref.watch(voiceControllerProvider);
    final voiceLabel = _voiceLabel(l10n, voice);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (voiceLabel != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 6),
              child: Text(
                voiceLabel,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: voice.phase == VoicePhase.recording
                      ? AppColors.textPrimary
                      : AppColors.textMuted,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsetsDirectional.all(6),
            decoration: BoxDecoration(
              color: AppColors.glass,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: <Widget>[
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final hasText = value.text.trim().isNotEmpty;
                    if (hasText && voice.phase == VoicePhase.idle) {
                      return _OrbButton(
                        icon: Icons.send_rounded,
                        tooltip: l10n.send,
                        onPressed: onSend,
                      );
                    }
                    return _OrbButton(
                      key: ChatScreen.micKey,
                      icon: switch (voice.phase) {
                        VoicePhase.idle => Icons.mic_none_rounded,
                        VoicePhase.recording => Icons.stop_rounded,
                        VoicePhase.transcribing ||
                        VoicePhase.thinking => Icons.more_horiz_rounded,
                        VoicePhase.speaking => Icons.volume_off_rounded,
                      },
                      tooltip: switch (voice.phase) {
                        VoicePhase.idle => l10n.voiceTalk,
                        VoicePhase.recording => l10n.voiceSend,
                        VoicePhase.transcribing ||
                        VoicePhase.thinking => l10n.voiceWorking,
                        VoicePhase.speaking => l10n.voiceStopSpeaking,
                      },
                      isActive: voice.phase == VoicePhase.recording,
                      onPressed: voice.isBusy
                          ? null
                          : () {
                              final notifier = ref.read(
                                voiceControllerProvider.notifier,
                              );
                              unawaited(
                                voice.phase == VoicePhase.speaking
                                    ? notifier.stopSpeaking()
                                    : _toggleVoice(
                                        context,
                                        ref,
                                        isStarting:
                                            voice.phase == VoicePhase.idle,
                                      ),
                              );
                            },
                    );
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: ChatScreen.inputKey,
                    controller: controller,
                    enabled:
                        voice.phase == VoicePhase.idle ||
                        voice.phase == VoicePhase.speaking,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: l10n.chatHint,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: const EdgeInsetsDirectional.symmetric(
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.uploadLecture,
                  onPressed: () => context.push('/upload'),
                  icon: const Icon(
                    Icons.attach_file_rounded,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String? _voiceLabel(AppLocalizations l10n, VoiceState voice) {
    switch (voice.phase) {
      case VoicePhase.idle:
        return null;
      case VoicePhase.recording:
        final minutes = voice.seconds ~/ 60;
        final seconds = (voice.seconds % 60).toString().padLeft(2, '0');
        return l10n.voiceListening('$minutes:$seconds');
      case VoicePhase.transcribing:
        return l10n.voiceTranscribing;
      case VoicePhase.thinking:
        return null; // the typing bubble already shows this
      case VoicePhase.speaking:
        return l10n.voiceSpeaking;
    }
  }
}

class _OrbButton extends StatelessWidget {
  const new({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    super.key,
    this.isActive = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;

  /// Red while recording, so it's clear the mic is on.
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(0, -0.3),
          colors: isActive
              ? const <Color>[Color(0xFFF87171), Color(0xFFDC2626)]
              : const <Color>[Color(0xFFA78BFA), AppColors.primaryStrong],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: isActive ? const Color(0x73DC2626) : const Color(0x738B5CF6),
            blurRadius: 18,
          ),
        ],
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Icon(icon, key: ValueKey<IconData>(icon), color: Colors.white),
        ),
      ),
    );
  }
}
