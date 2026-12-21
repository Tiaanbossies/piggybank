/// Plain JSON model for `/api/subscription` — mirrors
/// `backend/app/subscriptions/schemas.py`'s `SubscriptionOut`/
/// `SubscriptionUpgradeOut` (the two share every field this client needs;
/// `message` is only ever present on the upgrade response).
library;

enum SubscriptionTier { free, pro }

SubscriptionTier subscriptionTierFromJson(String value) =>
    SubscriptionTier.values.firstWhere((t) => t.name == value);

enum SubscriptionStatus { active, cancelled, pastDue }

SubscriptionStatus subscriptionStatusFromJson(String value) => switch (value) {
      'active' => SubscriptionStatus.active,
      'cancelled' => SubscriptionStatus.cancelled,
      'past_due' => SubscriptionStatus.pastDue,
      _ => throw ArgumentError('Unknown subscription status: $value'),
    };

class Subscription {
  const Subscription({
    required this.tier,
    required this.status,
    required this.currentPeriodEnd,
    this.source,
    this.message,
    SubscriptionTier? effectiveTier,
    this.betaFreePro = false,
  }) : effectiveTier = effectiveTier ?? tier;

  final SubscriptionTier tier;
  final SubscriptionStatus status;
  final DateTime? currentPeriodEnd;

  /// Where Pro came from: `promo` (the free beta grant), `play` or `manual`.
  /// Null on Free, and from a backend older than founder-review-fixes PR 1.
  final String? source;
  final String? message;

  /// Tier after the backend's beta gate. Equals [tier] when the backend
  /// omits `effective_tier` (older backend).
  final SubscriptionTier effectiveTier;

  /// True while the backend's `BETA_FREE_PRO_ENABLED` gate is on: every
  /// signed-in user has Pro access, whatever [tier] says.
  final bool betaFreePro;

  /// Whether the app should treat this user as Pro (no locked badges, no
  /// upgrade prompts).
  bool get hasProAccess => effectiveTier == SubscriptionTier.pro || betaFreePro;

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
        tier: subscriptionTierFromJson(json['tier'] as String),
        status: subscriptionStatusFromJson(json['status'] as String),
        currentPeriodEnd:
            json['current_period_end'] == null ? null : DateTime.parse(json['current_period_end'] as String),
        source: json['source'] as String?,
        message: json['message'] as String?,
        effectiveTier:
            json['effective_tier'] == null ? null : subscriptionTierFromJson(json['effective_tier'] as String),
        betaFreePro: (json['beta_free_pro'] as bool?) ?? false,
      );
}
