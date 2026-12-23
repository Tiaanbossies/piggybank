import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';
import '../../core/theme/app_tokens.dart';
import 'app_card.dart';
import 'icon_chip.dart';

/// One card per *group* (visual spec §1.6): Accounts, Transactions per date,
/// Settings sections, Invest holdings. Rows inside share the card and are
/// separated by space, not dividers. Contrast with [ProgressCard]
/// (Budgets/Goals), which genuinely is one card per item.
class GroupCard extends StatelessWidget {
  const GroupCard({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpace.rowGap),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
      child: Column(children: children),
    );
  }
}

/// A single row inside a [GroupCard] — no card/margin of its own, just an
/// optional leading [IconChip] (or category tile, with [family]),
/// title/subtitle, and trailing content. At least 64 dp tall. A press
/// tints it `sunk` at 60 % (M5: 100 ms in, 150 ms out), also under reduced
/// motion, since it's a colour change rather than movement.
class GroupRow extends StatefulWidget {
  const GroupRow({
    required this.title,
    this.subtitle,
    this.subtitleMaxLines = 1,
    this.titleMaxLines = 1,
    this.leadingIcon,
    this.leadingDanger = false,
    this.muted = false,
    this.family,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Subtitle line cap. Defaults to one line with an ellipsis; null means no
  /// cap, for rows whose copy carries a second sentence (Settings >
  /// Notifications), which must not stop mid-sentence.
  final int? subtitleMaxLines;
  final int titleMaxLines;
  final IconData? leadingIcon;
  final bool leadingDanger;
  final bool muted;
  final CategoryFamily? family;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Shortest a row may be (spec §3, list group).
  static const minHeight = 64.0;

  @override
  State<GroupRow> createState() => _GroupRowState();
}

class _GroupRowState extends State<GroupRow> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (widget.onTap != null && _pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final trailing = widget.trailing;
    final stacked = context.largeText && trailing != null && trailing is! Icon && trailing is! Switch;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        key: const Key('group-row-highlight'),
        duration: _pressed ? AppMotion.pressIn : AppMotion.feedback,
        color: t.sunk.withValues(alpha: _pressed ? 0.6 : 0),
        child: InkWell(
          onTap: widget.onTap,
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: GroupRow.minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.cardPad, vertical: AppSpace.s12),
              // At large text a wide trailing (a figure, a button) drops under the
              // title, still on the right edge (DEC-019), and shrinks only if it
              // is wider than the row; icons and switches stay beside it.
              child: Row(
                children: [
                  if (widget.leadingIcon != null) ...[
                    IconChip(
                      icon: widget.leadingIcon!,
                      danger: widget.leadingDanger,
                      muted: widget.muted,
                      family: widget.family,
                      size: 40,
                    ),
                    const SizedBox(width: AppSpace.s12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.title, style: text.titleSmall, maxLines: context.largeText ? 2 : widget.titleMaxLines, overflow: TextOverflow.ellipsis),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            style: text.bodySmall?.copyWith(color: t.muted),
                            maxLines: context.largeText && widget.subtitleMaxLines == 1 ? 2 : widget.subtitleMaxLines,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        if (stacked) ...[
                          const SizedBox(height: AppSpace.s4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(fit: BoxFit.scaleDown, child: widget.trailing),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.trailing != null && !stacked) ...[
                    const SizedBox(width: AppSpace.s12),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
