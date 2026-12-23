import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/data/study_providers.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/core/widgets/usage_limit_notice.dart';
import 'package:study_coach/features/flashcards/data/flashcards_repository.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Flashcards the server wrote from the lecture: tap to flip, swipe right if
/// you know it, left to review again. A finished lecture without cards (one
/// processed before cards existed) can have them made here.
class FlashcardsScreen extends ConsumerStatefulWidget {
  const new({required this.lectureId, super.key});

  final int lectureId;

  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  int _index = 0;
  bool _isFlipped = false;
  final List<Flashcard> _known = <Flashcard>[];
  final List<Flashcard> _again = <Flashcard>[];
  List<Flashcard>? _deck;
  List<Flashcard>? _loaded;
  bool _isMaking = false;
  bool _isMadeEmpty = false;

  void _answer({required bool isKnown}) {
    final deck = _deck;
    if (deck == null || _index >= deck.length) {
      return;
    }
    setState(() {
      (isKnown ? _known : _again).add(deck[_index]);
      _index++;
      _isFlipped = false;
    });
  }

  void _restart(List<Flashcard> deck) => setState(() => _reset(deck));

  void _reset(List<Flashcard> deck) {
    _deck = deck;
    _index = 0;
    _isFlipped = false;
    _known.clear();
    _again.clear();
  }

  Future<void> _make() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isMaking = true);
    try {
      final made = await ref
          .read(flashcardsRepositoryProvider)
          .make(widget.lectureId);
      if (!mounted) {
        return;
      }
      setState(() {
        _isMaking = false;
        _isMadeEmpty = made.isEmpty;
      });
      if (made.isNotEmpty) {
        ref.invalidate(flashcardsProvider(widget.lectureId));
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isMaking = false);
      final limit = UsageLimit.of(error);
      showAppSnack(
        context,
        limit == null
            ? l10n.flashcardsMakeFailed
            : usageLimitMessage(context, limit),
      );
    }
  }

  void _refresh() => ref
    ..invalidate(flashcardsProvider(widget.lectureId))
    ..invalidate(lectureProvider(widget.lectureId));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cards = ref.watch(flashcardsProvider(widget.lectureId));
    return AppScaffold(
      body: cards.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          onRetry: () => ref.invalidate(flashcardsProvider(widget.lectureId)),
        ),
        data: (all) {
          if (!identical(all, _loaded)) {
            _loaded = all;
            _reset(all);
          }
          final deck = _deck ?? all;
          if (all.isEmpty) {
            return Column(
              children: <Widget>[
                ScreenHeader(title: l10n.flashcardsTitle),
                Expanded(
                  child: _NoCards(
                    lectureId: widget.lectureId,
                    isMaking: _isMaking,
                    isMadeEmpty: _isMadeEmpty,
                    onMake: _make,
                    onRefresh: _refresh,
                  ),
                ),
              ],
            );
          }
          final isFinished = _index >= deck.length;
          return Column(
            children: <Widget>[
              ScreenHeader(
                title: l10n.flashcardsTitle,
                trailing: isFinished
                    ? null
                    : Text(
                        '${_index + 1}/${deck.length}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
                child: ThinBar(
                  value: deck.isEmpty ? 0 : _index / deck.length,
                  height: 4,
                ),
              ),
              Expanded(
                child: isFinished
                    ? _EndOfDeck(
                        known: _known.length,
                        again: _again,
                        onReviewAgain: () => _restart(<Flashcard>[..._again]),
                      )
                    : _buildCard(context, deck[_index]),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCard(BuildContext context, Flashcard card) {
    final l10n = AppLocalizations.of(context);
    final startS = card.startS;
    final slideNo = card.slideNo;
    final where = startS != null
        ? formatClock(startS)
        : slideNo != null
        ? l10n.chatQuoteSlide(slideNo)
        : null;
    return Padding(
      padding: const EdgeInsetsDirectional.all(20),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Dismissible(
              key: ValueKey<String>('${card.id}-${card.front}-$_index'),
              onDismissed: (direction) =>
                  _answer(isKnown: direction == DismissDirection.startToEnd),
              child: GestureDetector(
                onTap: () => setState(() => _isFlipped = !_isFlipped),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _isFlipped ? math.pi : 0),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeInOutCubic,
                  builder: (context, angle, _) {
                    final showBack = angle > math.pi / 2;
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..rotateY(angle),
                      child: showBack
                          ? Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()..rotateY(math.pi),
                              child: _CardFace(
                                text: card.back,
                                caption: where == null
                                    ? null
                                    : '${l10n.source} · $where',
                                isBack: true,
                              ),
                            )
                          : _CardFace(
                              text: card.front,
                              caption: l10n.tapToFlip,
                              isBack: false,
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: l10n.reviewAgain,
                  kind: AppButtonKind.ghost,
                  icon: Icons.refresh_rounded,
                  onPressed: () => _answer(isKnown: false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  label: l10n.iKnowIt,
                  icon: Icons.check_rounded,
                  onPressed: () => _answer(isKnown: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l10n.swipeHint,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _CardFace extends StatelessWidget {
  const new({required this.text, required this.caption, required this.isBack});

  final String text;

  /// Hidden when null, as on the back of a card with no known source time.
  final String? caption;
  final bool isBack;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final caption = this.caption;
    return GlassCard(
      radius: AppRadius.xl,
      borderColor: isBack ? AppColors.success.withValues(alpha: 0.6) : null,
      color: isBack ? const Color(0x1A34D399) : const Color(0x338B5CF6),
      padding: const EdgeInsetsDirectional.all(28),
      child: SizedBox.expand(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              text,
              textAlign: TextAlign.center,
              style: isBack ? textTheme.titleLarge : textTheme.headlineSmall,
            ),
            if (caption != null) ...<Widget>[
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    isBack ? Icons.link_rounded : Icons.touch_app_outlined,
                    size: 15,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    caption,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a lecture without cards shows: wait while it is processing, or have
/// the cards made once it is done.
class _NoCards extends ConsumerWidget {
  const new({
    required this.lectureId,
    required this.isMaking,
    required this.isMadeEmpty,
    required this.onMake,
    required this.onRefresh,
  });

  final int lectureId;
  final bool isMaking;
  final bool isMadeEmpty;
  final VoidCallback onMake;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lecture = ref.watch(lectureProvider(lectureId));
    return lecture.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorView(onRetry: onRefresh),
      data: (value) => switch (value.status) {
        LectureStatus.done when isMadeEmpty => EmptyState(
          icon: Icons.style_rounded,
          title: l10n.flashcardsNoneTitle,
          body: l10n.flashcardsNoneBody,
        ),
        LectureStatus.done => EmptyState(
          icon: Icons.style_rounded,
          title: l10n.flashcardsEmptyTitle,
          body: l10n.flashcardsEmptyBody,
          action: AppButton(
            label: l10n.flashcardsMake,
            icon: Icons.auto_awesome_rounded,
            isExpanded: false,
            isLoading: isMaking,
            onPressed: onMake,
          ),
        ),
        LectureStatus.failed => EmptyState(
          icon: Icons.error_outline_rounded,
          title: l10n.processingFailedTitle,
          body: l10n.processingFailedBody,
        ),
        LectureStatus.pending || LectureStatus.processing => EmptyState(
          icon: Icons.hourglass_top_rounded,
          title: l10n.flashcardsProcessingTitle,
          body: l10n.flashcardsProcessingBody,
          action: AppButton(
            label: l10n.flashcardsCheckAgain,
            kind: AppButtonKind.ghost,
            icon: Icons.refresh_rounded,
            isExpanded: false,
            onPressed: onRefresh,
          ),
        ),
      },
    );
  }
}

class _EndOfDeck extends StatelessWidget {
  const new({
    required this.known,
    required this.again,
    required this.onReviewAgain,
  });

  final int known;
  final List<Flashcard> again;
  final VoidCallback onReviewAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsetsDirectional.all(20),
      children: <Widget>[
        GlassCard(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            children: <Widget>[
              const IconTile(icon: Icons.style_rounded, size: 64),
              const SizedBox(height: 14),
              Text(
                l10n.deckDone(known + again.length),
                style: textTheme.headlineSmall,
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _Count(
                    value: known,
                    label: l10n.known,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 40),
                  _Count(
                    value: again.length,
                    label: l10n.toReview,
                    color: AppColors.warning,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (again.isNotEmpty) ...<Widget>[
          SectionTitle(l10n.reviewTomorrow),
          GlassCard(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
            child: Column(
              children: <Widget>[
                for (final card in again)
                  ListTile(
                    leading: const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.warning,
                    ),
                    title: Text(card.front, style: textTheme.labelLarge),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: l10n.reviewTheseNow(again.length),
            icon: Icons.refresh_rounded,
            onPressed: onReviewAgain,
          ),
        ],
        const SizedBox(height: 12),
        AppButton(
          label: l10n.backToChat,
          kind: AppButtonKind.ghost,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const new({required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: <Widget>[
        Text('$value', style: textTheme.displayMedium?.copyWith(color: color)),
        Text(label, style: textTheme.bodySmall?.copyWith(color: color)),
      ],
    );
  }
}
