import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// The name of a fair-use metric (`lecture_minutes`, `quiz_generations`,
/// `coach_messages`) in the app's language.
String usageMetricLabel(AppLocalizations l10n, String metric) =>
    switch (metric) {
      'lecture_minutes' => l10n.usageLectureMinutes,
      'quiz_generations' => l10n.usageQuizGenerations,
      'coach_messages' => l10n.usageCoachMessages,
      _ => metric,
    };

/// A reset date such as "Jan 1, 2027", in the app's language. Falls back to
/// the first day of next month when the server sent none.
String usageResetDate(BuildContext context, DateTime? resetsOn) {
  final now = DateTime.now();
  final date = resetsOn ?? DateTime(now.year, now.month + 1);
  final locale = Localizations.localeOf(context).toLanguageTag();
  return intl.DateFormat.yMMMd(locale).format(date);
}

/// What a student is told when a fair-use limit stops a request.
String usageLimitMessage(BuildContext context, UsageLimit limit) {
  final l10n = AppLocalizations.of(context);
  return l10n.usageLimitBody(
    usageMetricLabel(l10n, limit.metric),
    _count(limit.used),
    _count(limit.limit),
    usageResetDate(context, limit.resetsOn),
  );
}

String _count(num value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';

/// A friendly "limit reached" note for a screen or a chat reply.
class UsageLimitNotice extends StatelessWidget {
  const new({required this.limit, super.key});

  final UsageLimit limit;

  @override
  Widget build(BuildContext context) => InfoBanner(
    title: AppLocalizations.of(context).usageLimitTitle,
    text: usageLimitMessage(context, limit),
    color: AppColors.warning,
    icon: Icons.hourglass_bottom_rounded,
  );
}
