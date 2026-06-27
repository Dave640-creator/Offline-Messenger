import 'package:flutter/material.dart';
import '../models/chat_message.dart';
import '../theme.dart';

/// A single chat bubble. Sent messages align right with signal-indigo fill;
/// received messages align left with a quiet neutral fill.
///
/// If [message.reaction] is set, a small emoji badge floats at the bottom
/// corner of the bubble. Long-pressing triggers [onLongPress] so the chat
/// screen can show the [ReactionPicker] overlay.
class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onLongPress;

  const MessageBubble({
    super.key,
    required this.message,
    this.onLongPress,
  });

  String _formatTime(DateTime t) {
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = t.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final isMe = message.isMe;
    final hasReaction = message.reaction != null;

    final bubbleContent = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.72,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isMe ? AppColors.signal : AppColors.bubbleReceived,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMe ? 18 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message.text,
            style: TextStyle(
              fontSize: 15.5,
              height: 1.3,
              color: isMe ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatTime(message.timestamp),
                style: TextStyle(
                  fontSize: 11,
                  color: isMe
                      ? Colors.white.withValues(alpha: 0.7)
                      : AppColors.textSecondary,
                ),
              ),
              if (isMe) ...[
                const SizedBox(width: 4),
                Icon(
                  _statusIcon(message.status),
                  size: 13,
                  color: message.status == MessageStatus.failed
                      ? AppColors.danger
                      : Colors.white.withValues(alpha: 0.7),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    // The reaction badge floats at the bottom corner of the bubble.
    final bubbleWithReaction = Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onLongPress: onLongPress,
          child: bubbleContent,
        ),
        if (hasReaction)
          Positioned(
            bottom: -10,
            right: isMe ? null : 4,
            left: isMe ? 4 : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                message.reaction!,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(
        top: 3,
        bottom: hasReaction ? 16 : 3,
        left: 16,
        right: 16,
      ),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [bubbleWithReaction],
      ),
    );
  }

  IconData _statusIcon(MessageStatus status) {
    switch (status) {
      case MessageStatus.sending:
        return Icons.access_time_rounded;
      case MessageStatus.sent:
        return Icons.check_rounded;
      case MessageStatus.delivered:
        return Icons.done_all_rounded;
      case MessageStatus.failed:
        return Icons.error_outline_rounded;
    }
  }
}
