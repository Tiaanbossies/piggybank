/// The name a detected item's source shows as on Pending review. A bank app
/// package (`com.fnb.app`) or a bank's sender address reads as the bank's own
/// name, so no raw package ID reaches the screen. Matching is by brand word,
/// so a package we have never seen still resolves when it names its bank.
/// Any other package falls back to "Bank app"; an email sender that names no
/// known bank is shown as typed.
String bankDisplayName(String sourceRef) {
  final lower = sourceRef.toLowerCase();
  for (final (keyword, name) in _bankKeywords) {
    if (lower.contains(keyword)) return name;
  }
  if (sourceRef.contains('@')) return sourceRef;
  return 'Bank app';
}

const _bankKeywords = <(String, String)>[
  ('fnb', 'FNB'),
  ('capitec', 'Capitec'),
  ('nedbank', 'Nedbank'),
  ('investec', 'Investec'),
  ('standardbank', 'Standard Bank'),
  ('sbg', 'Standard Bank'),
  ('absa', 'Absa'),
  ('tyme', 'TymeBank'),
  ('discovery', 'Discovery Bank'),
  ('africanbank', 'African Bank'),
  ('oldmutual', 'Old Mutual'),
];
