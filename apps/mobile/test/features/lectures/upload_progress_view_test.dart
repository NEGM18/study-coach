import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/features/lectures/domain/upload_task.dart';
import 'package:study_coach/features/lectures/presentation/upload_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

UploadTask _task(UploadPhase phase, int sent) => UploadTask(
  localId: 'u1',
  courseId: 3,
  title: 'Lecture 7',
  sourceType: 'audio',
  contentType: 'audio/mp4',
  fileName: 'lec7.m4a',
  filePath: '/x',
  totalBytes: 20 * 1000 * 1000,
  sentBytes: sent,
  phase: phase,
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    UploadTask task,
    VoidCallback onCancel, {
    Locale locale = const Locale('en'),
    VoidCallback? onRetry,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: UploadProgressView(
            task: task,
            onCancel: onCancel,
            onRetry: onRetry,
          ),
        ),
      ),
    );
  }

  testWidgets('shows the real share sent and cancels', (tester) async {
    var cancelled = 0;
    await pump(
      tester,
      _task(UploadPhase.sending, 9 * 1000 * 1000),
      () => cancelled++,
    );
    expect(find.text('45%'), findsOneWidget);
    expect(find.text('9.0 MB of 20.0 MB'), findsOneWidget);
    await tester.tap(find.text('Cancel upload'));
    expect(cancelled, 1);
  });

  testWidgets('says it waits for the connection and can try now', (
    tester,
  ) async {
    var retried = 0;
    await pump(
      tester,
      _task(UploadPhase.waitingForNetwork, 6 * 1000 * 1000),
      () {},
      onRetry: () => retried++,
    );
    expect(find.textContaining('No connection right now'), findsOneWidget);
    expect(find.text('Stopped at 30%'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retried, 1);
  });

  test('time left comes from the measured speed', () {
    const task = UploadTask(
      localId: 'u1',
      courseId: 3,
      title: 'Lecture 7',
      sourceType: 'pdf',
      contentType: 'application/pdf',
      fileName: 'lec7.pdf',
      filePath: '/x',
      totalBytes: 4200,
      sentBytes: 2700,
      bytesPerSecond: 150,
    );
    expect(task.timeLeft, const Duration(seconds: 10));
    expect(
      task.copyWith(phase: UploadPhase.waitingForNetwork).timeLeft,
      isNull,
    );
  });

  testWidgets('reads in Arabic', (tester) async {
    await pump(
      tester,
      _task(UploadPhase.finishing, 20 * 1000 * 1000),
      () {},
      locale: const Locale('ar'),
    );
    expect(find.text('خلاص تقريبًا، بنجمّع الملف…'), findsOneWidget);
    // Nothing left to cancel once every byte is on the server.
    expect(find.text('إلغاء الرفع'), findsNothing);
  });
}
