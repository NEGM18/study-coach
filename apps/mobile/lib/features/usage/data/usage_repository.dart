import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/usage/domain/usage_summary.dart';

class UsageRepository {
  const new(this._api);

  final StudyCoachApi _api;

  Future<UsageSummary?> load() async =>
      UsageSummary.fromJson(await _api.getUsage());
}

final usageRepositoryProvider = Provider<UsageRepository>(
  (ref) => UsageRepository(ref.watch(studyCoachApiProvider)),
);

/// This month's usage; read again each time a screen shows it.
final FutureProvider<UsageSummary?> usageProvider =
    FutureProvider.autoDispose<UsageSummary?>(
      (ref) => ref.watch(usageRepositoryProvider).load(),
    );
