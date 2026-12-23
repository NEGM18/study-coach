import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/course_invites.dart';
import 'package:study_coach/core/data/course_membership.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/auth/presentation/auth_controller.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Whether an error means the invite link ran out (links work 7 days).
bool isInviteExpired(Object error) =>
    error is ApiException && error.statusCode == 410;

/// Whether an error means the invite code itself is wrong or gone.
bool isInviteNotFound(Object error) =>
    error is ApiException &&
    (error.statusCode == 404 || error.statusCode == 422);

void _leave(BuildContext context) =>
    context.canPop() ? context.pop() : context.go('/');

/// `/join`: type or paste a classmate's invite code or link. The fallback for
/// chat apps that don't make a studycoach:// link tappable.
class JoinCodeScreen extends StatefulWidget {
  const new({super.key});

  @override
  State<JoinCodeScreen> createState() => _JoinCodeScreenState();
}

class _JoinCodeScreenState extends State<JoinCodeScreen> {
  final TextEditingController _input = TextEditingController();
  bool _isInvalid = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final code = parseInviteCode(_input.text);
    if (code == null) {
      setState(() => _isInvalid = true);
      return;
    }
    unawaited(context.push(inviteRoutePath(code)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ScreenHeader(
            title: l10n.joinCodeTitle,
            onBack: () => _leave(context),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  l10n.joinCodeBody,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey<String>('join-code-field'),
                  controller: _input,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  textInputAction: TextInputAction.go,
                  onChanged: (_) {
                    if (_isInvalid) {
                      setState(() => _isInvalid = false);
                    }
                  },
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: l10n.joinCodeHint,
                    prefixIcon: const Icon(Icons.vpn_key_rounded),
                    errorText: _isInvalid ? l10n.joinCodeInvalid : null,
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(label: l10n.joinContinue, onPressed: _submit),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `/join/:code`: where an invite link lands. Shows the course and joins it.
/// A student who isn't signed in is sent to sign in first and comes back.
class JoinInviteScreen extends ConsumerStatefulWidget {
  const new({required this.code, super.key});

  final String code;

  @override
  ConsumerState<JoinInviteScreen> createState() => _JoinInviteScreenState();
}

class _JoinInviteScreenState extends ConsumerState<JoinInviteScreen> {
  bool _isReady = false;
  bool _isJoining = false;

  String? get _code => parseInviteCode(widget.code);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requireSignIn());
  }

  /// An invite link can open the app straight here, before the splash
  /// screen restores the saved session, so restore it here too.
  void _requireSignIn() {
    if (!mounted) {
      return;
    }
    final session = ref.read(sessionProvider);
    final isSignedIn =
        session.isSignedIn || ref.read(authControllerProvider).restore();
    final code = _code;
    if (isSignedIn || code == null) {
      setState(() => _isReady = true);
      return;
    }
    ref.read(pendingInviteProvider.notifier).hold(code);
    showAppSnack(context, AppLocalizations.of(context).joinSignInFirst);
    context.go(session.isOnboarded ? '/welcome' : '/onboarding');
  }

  Future<void> _join(String code, String courseName) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isJoining = true);
    try {
      final courseId = await ref
          .read(courseMembershipProvider)
          .joinByInvite(code);
      if (!mounted) {
        return;
      }
      showAppSnack(context, l10n.joinDone(courseName));
      context.go('/courses/$courseId');
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isJoining = false);
      showAppSnack(
        context,
        isInviteExpired(error)
            ? l10n.joinInviteExpiredBody
            : isInviteNotFound(error)
            ? l10n.joinInviteNotFound
            : l10n.joinFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = _code;
    return AppScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ScreenHeader(
            title: l10n.joinCodeTitle,
            onBack: () => _leave(context),
          ),
          Expanded(
            child: code == null
                ? const _InviteNotFound()
                : !_isReady
                ? const LoadingView()
                : ref
                      .watch(invitePreviewProvider(code))
                      .when(
                        loading: () => const LoadingView(),
                        error: (error, _) => isInviteExpired(error)
                            ? const _InviteNotFound(isExpired: true)
                            : isInviteNotFound(error)
                            ? const _InviteNotFound()
                            : ErrorView(
                                onRetry: () =>
                                    ref.invalidate(invitePreviewProvider(code)),
                              ),
                        data: (preview) => _InviteCard(
                          preview: preview,
                          isJoining: _isJoining,
                          onJoin: (name) => _join(code, name),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const new({
    required this.preview,
    required this.isJoining,
    required this.onJoin,
  });

  final InvitePreview preview;
  final bool isJoining;
  final ValueChanged<String> onJoin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final course = preview.course;
    final name = course.displayName(isArabic: isArabicContext(context));
    final students = preview.studentCount;
    final lectures = preview.lectureCount;
    final classSize = students == null || lectures == null
        ? null
        : '${l10n.inviteStudents(students)} · ${l10n.inviteLectures(lectures)}';
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        GlassCard(
          padding: const EdgeInsetsDirectional.all(20),
          child: Column(
            children: <Widget>[
              IconTile(icon: courseIcon(course.id), size: 64),
              const SizedBox(height: 14),
              Text(
                l10n.joinInviteTitle,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                key: const ValueKey<String>('invite-course-name'),
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall,
              ),
              if (course.code.isNotEmpty)
                Text(
                  course.code,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              if (classSize != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  classSize,
                  key: const ValueKey<String>('invite-class-size'),
                  style: textTheme.labelLarge?.copyWith(
                    color: AppColors.accent,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                course.isMember ? l10n.joinAlreadyMember : l10n.joinInviteBody,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (course.isMember)
          AppButton(
            label: l10n.joinOpenCourse,
            icon: Icons.menu_book_rounded,
            onPressed: () => context.go('/courses/${course.id}'),
          )
        else
          AppButton(
            label: l10n.joinCourseButton,
            icon: Icons.group_add_rounded,
            isLoading: isJoining,
            onPressed: isJoining ? null : () => onJoin(name),
          ),
      ],
    );
  }
}

class _InviteNotFound extends StatelessWidget {
  const new({this.isExpired = false});

  /// The link worked once and ran out, rather than never existing.
  final bool isExpired;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EmptyState(
      icon: isExpired ? Icons.timer_off_rounded : Icons.link_off_rounded,
      title: isExpired ? l10n.joinInviteExpiredTitle : l10n.errorTitle,
      body: isExpired ? l10n.joinInviteExpiredBody : l10n.joinInviteNotFound,
      action: AppButton(
        label: l10n.joinEnterCode,
        icon: Icons.vpn_key_rounded,
        isExpanded: false,
        onPressed: () => context.pushReplacement('/join'),
      ),
    );
  }
}
