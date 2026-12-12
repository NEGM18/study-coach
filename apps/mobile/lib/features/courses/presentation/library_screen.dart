import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/theme/illustration.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/courses/data/courses.dart';
import 'package:study_coach/features/courses/domain/models.dart';

class LibraryScreen extends ConsumerWidget {
  const new({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Wordmark(),
        actions: [
          const LanguageButton(),
          PopupMenuButton<int>(
            tooltip: context.t.account,
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (_) async {
              try {
                await session.signOut();
              } on Exception {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.t.failedLogout)),
                  );
                }
              }
            },
            itemBuilder: (context) => [
              if (session.name case final String name)
                PopupMenuItem(enabled: false, child: Text(name)),
              PopupMenuItem(value: 1, child: Text(context.t.signout)),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: PageWidth(
        RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(coursesProvider);
            await ref
                .read(coursesProvider.future)
                .then<void>((_) {}, onError: (Object _) {});
          },
          child: ListView(
            padding: gutters,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 24),
                child: Text(
                  context.t.courses,
                  style: context.fonts.headlineLarge,
                ),
              ),
              DataView(
                ref.watch(coursesProvider),
                (courses) => courses.isEmpty
                    ? Notice(context.t.noCourses)
                    : Column(
                        children: [
                          for (final c in courses)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                bottom: 16,
                              ),
                              child: CourseCover(
                                c,
                                onTap: () =>
                                    context.go('/courses/${c.courseId}'),
                              ),
                            ),
                        ],
                      ),
                () => ref.invalidate(coursesProvider),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CourseCover extends StatelessWidget {
  const new(this.course, {super.key, this.onTap});
  final Course course;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final i = course.courseId - 1;
    final title = context.arabic && course.nameAr.isNotEmpty
        ? course.nameAr
        : course.name;
    final large =
        MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 355;
    return Material(
      color: Ink.covers[i % Ink.covers.length],
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 12, 20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.code,
                      textDirection: TextDirection.ltr,
                      style: context.fonts.labelMedium?.copyWith(
                        color: Ink.navy,
                        letterSpacing: .6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      style: context.fonts.titleLarge?.copyWith(
                        color: Ink.navy,
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(height: 16),
                      const CircleAvatar(
                        backgroundColor: Ink.navy,
                        radius: 17,
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!large)
                Hero(
                  tag: 'cover-${course.courseId}',
                  child: CoverArt(
                    i + 1,
                    width: MediaQuery.sizeOf(context).width < 400 ? 120 : 144,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
