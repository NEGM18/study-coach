import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/theme/app_theme.dart';
import 'package:study_coach/core/widgets/ui_kit.dart';
import 'package:study_coach/features/flashcards/data/flashcards_repository.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

/// Flashcards: tap to flip, swipe right if you know it, left to review again.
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

  void _restart(List<Flashcard> deck) => setState(() {
    _deck = deck;
    _index = 0;
    _isFlipped = false;
    _known.clear();
    _again.clear();
  });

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
          final deck = _deck ??= all;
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
    return Padding(
      padding: const EdgeInsetsDirectional.all(20),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Dismissible(
              key: ValueKey<String>('${card.front}-$_index'),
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
                                caption: '${l10n.source} · ${card.source}',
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
  final String caption;
  final bool isBack;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
                  style: textTheme.bodySmall?.copyWith(color: AppColors.accent),
                ),
              ],
            ),
          ],
        ),
      ),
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
