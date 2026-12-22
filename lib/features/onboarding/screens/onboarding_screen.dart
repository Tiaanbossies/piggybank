import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_haptics.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_tokens.dart';
import '../../budgets/providers/budgets_provider.dart';
import '../models/tour_page.dart';
import '../services/pot_amount.dart';
import '../widgets/penny_avatar.dart';
import '../widgets/speech_bubble.dart';

/// The Penny onboarding tour (Step 3 of
/// `plans/piggybank-penny-onboarding-tour.md`), shown once after
/// registration per the `onboardingRequired` gate in `app_router.dart`.
///
/// Three slides: welcome, the first real view on Home, and a closing slide.
/// The tour stops at Home on purpose; the other tabs are found after
/// activation.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  static const pennySize = 180.0;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  // Straight-line tour (PR 6): three steps to the first real view on Home.
  // Plan, Invest and Settings are found through the bottom nav after
  // activation, so their slides were cut. See the PR for the cut copy.
  static const _pages = <TourPage>[
    TourPage(
      title: "Hi, I'm Penny",
      body: "I'll be your guide to your money — let's take a quick look around.",
    ),
    TourPage(
      icon: Icons.home_outlined,
      title: 'Your day at a glance',
      body: "Home shows what's left to spend this month. Bank alerts, CSV imports or entries fill it in.",
    ),
    TourPage(
      title: "You're all set",
      body: "Time to take control of your money. Let's get started.",
    ),
  ];

  // DEC-026: the pot step is the page after the tour. It is not a tour slide,
  // so it is built from this copy rather than the list above.
  static const _potCopy = TourPage(
    title: 'One number for the month',
    body: "The amount to make last the month. Home shows what's left after what you log.",
    icon: Icons.account_balance_wallet_outlined,
  );

  final _pageController = PageController();
  final _potController = TextEditingController();
  int _page = 0;
  bool _potSaving = false;
  bool _potFailed = false;
  String? _potError;

  @override
  void dispose() {
    _pageController.dispose();
    _potController.dispose();
    super.dispose();
  }

  Future<void> _complete() {
    return ref.read(authControllerProvider.notifier).completeOnboarding();
  }

  /// Skip (M36): a selection tick, then the tour ends.
  Future<void> _skip() {
    unawaited(AppHaptics.selection());
    return _complete();
  }

  /// Saves the pot with one `POST /budgets/` (no category, the current month),
  /// then ends the tour. A failure keeps the page and offers a retry; there is
  /// no offline queue, so "Skip for now" is always the way out.
  Future<void> _savePot() async {
    final amount = normalisePotAmount(_potController.text);
    if (amount == null) {
      setState(() => _potError = 'Enter the amount, like R 1 245,50.');
      return;
    }
    setState(() {
      _potSaving = true;
      _potError = null;
    });
    try {
      final now = clock.now();
      await ref.read(budgetsApiProvider).create(month: DateTime(now.year, now.month), totalBudget: amount);
      ref.invalidate(currentMonthBudgetProgressProvider);
      await _complete();
    } on Exception catch (_) {
      if (!mounted) return;
      setState(() {
        _potSaving = false;
        _potFailed = true;
        _potError = "Couldn't save your pot. Check your connection and try again.";
      });
    }
  }

  Widget _potField() {
    final amount = normalisePotAmount(_potController.text);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
      child: Column(
        children: [
          TextFormField(
            key: const Key('pot-field'),
            controller: _potController,
            enabled: !_potSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount for the month', hintText: 'R 0,00'),
            onChanged: (_) => setState(() => _potError = null),
          ),
          const SizedBox(height: AppSpace.s8),
          if (amount != null) Text(formatZAR(amount), key: const Key('pot-preview'), style: text.titleMedium),
          if (_potError != null)
            Text(
              _potError!,
              key: const Key('pot-error'),
              style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  /// Next (M36): a selection tick and the page slides over 250 ms; under
  /// reduced motion it cuts.
  void _next() {
    unawaited(AppHaptics.selection());
    if (context.reducedMotion) {
      _pageController.jumpToPage(_page + 1);
    } else {
      _pageController.animateToPage(_page + 1, duration: AppMotion.pageTransition, curve: AppMotion.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _pages.length;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: isLast
                      ? null
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: TextButton(onPressed: _skip, child: const Text('Skip')),
                        ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length + 1,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (context, index) {
                    final page = index < _pages.length ? _pages[index] : _potCopy;
                    final isWelcome = index == 0;
                    // Center content vertically when it fits the viewport
                    // (the common case); ConstrainedBox's minHeight still
                    // lets SingleChildScrollView scroll on short screens or
                    // large text-scale factors instead of overflowing.
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: constraints.maxHeight),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Welcoming Penny at 180 dp on every page;
                                  // her entrance plays on the first only.
                                  PennyAvatar(size: OnboardingScreen.pennySize, entrance: isWelcome),
                                  const SizedBox(height: AppSpace.s12),
                                  SpeechBubble(title: page.title, body: page.body, icon: page.icon),
                                  if (index == _pages.length) ...[
                                    const SizedBox(height: AppSpace.s16),
                                    _potField(),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpace.s16),
              _PageDots(count: _pages.length + 1, page: _page),
              const SizedBox(height: AppSpace.s24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isLast ? (_potSaving ? null : _savePot) : _next,
                    child: Text(isLast ? (_potFailed ? 'Try again' : 'Save pot') : 'Next'),
                  ),
                ),
              ),
              if (isLast)
                TextButton(
                  key: const Key('pot-skip'),
                  onPressed: _potSaving ? null : _complete,
                  child: const Text('Skip for now'),
                ),
              const SizedBox(height: AppSpace.s24),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page dots (M36): the active one is an elongated pill. When the page
/// changes the pill stretches across on [AppMotion.springSettle]; under
/// reduced motion it jumps.
class _PageDots extends StatefulWidget {
  const _PageDots({required this.count, required this.page});

  final int count;
  final int page;

  static const dot = 8.0;
  static const active = 24.0;

  @override
  State<_PageDots> createState() => _PageDotsState();
}

class _PageDotsState extends State<_PageDots> with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(vsync: this, value: widget.page.toDouble());

  @override
  void didUpdateWidget(_PageDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page == oldWidget.page) return;
    final target = widget.page.toDouble();
    if (context.reducedMotion) {
      _position.value = target;
    } else {
      _position.animateWith(SpringSimulation(AppMotion.springSettle, _position.value, target, _position.velocity));
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: 'Page ${widget.page + 1} of ${widget.count}',
      child: AnimatedBuilder(
        animation: _position,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.count; i++)
              Builder(
                builder: (context) {
                  // How "active" this dot is as the pill passes over it.
                  final near = (1 - (_position.value - i).abs()).clamp(0.0, 1.0);
                  return Container(
                    key: Key('page-dot-$i'),
                    margin: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
                    width: _PageDots.dot + (_PageDots.active - _PageDots.dot) * near,
                    height: _PageDots.dot,
                    decoration: BoxDecoration(
                      color: Color.lerp(t.outline, t.primary, near),
                      borderRadius: AppRadius.pillAll,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
