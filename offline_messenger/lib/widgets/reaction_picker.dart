import 'package:flutter/material.dart';
import '../theme.dart';

/// A small floating emoji tray that appears when the user long-presses a
/// message bubble. Contains a curated set of 6 common reactions so the
/// interaction is a single tap, not a full emoji keyboard.
///
/// Returns the selected emoji via [onSelect], or null if the user tapped
/// outside (dismissed without selecting). Passing a currently-set
/// [currentReaction] highlights that emoji so the user can see which one
/// is active, and a secondary "remove" button appears if a reaction is
/// already set.
class ReactionPicker extends StatelessWidget {
  final String? currentReaction;
  final ValueChanged<String> onSelect; // empty string = remove reaction
  final VoidCallback onDismiss;

  static const _reactions = ['❤️', '😂', '😮', '😢', '👍', '👎'];

  const ReactionPicker({
    super.key,
    required this.onSelect,
    required this.onDismiss,
    this.currentReaction,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss,
      child: Center(
        child: GestureDetector(
          onTap: () {}, // absorb taps inside the tray
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ..._reactions.map((emoji) {
                  final isActive = emoji == currentReaction;
                  return GestureDetector(
                    onTap: () => onSelect(emoji),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isActive
                            ? AppColors.signalSoft
                            : Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        emoji,
                        style: TextStyle(
                          fontSize: isActive ? 26 : 22,
                        ),
                      ),
                    ),
                  );
                }),
                if (currentReaction != null) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 1,
                    height: 24,
                    color: AppColors.divider,
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () => onSelect(''),
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
