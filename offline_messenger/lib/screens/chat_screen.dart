import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/bluetooth_device_info.dart';
import '../models/chat_message.dart';
import '../state/chat_provider.dart';
import '../theme.dart';
import '../widgets/connection_status_badge.dart';
import '../widgets/date_separator.dart';
import '../widgets/message_bubble.dart';
import '../widgets/pairing_overlay.dart';
import '../widgets/reaction_picker.dart';
import '../widgets/signal_strength_indicator.dart';
import '../widgets/typing_indicator.dart';

/// The conversation screen: top bar with device name + live connection
/// status, scrollable message bubbles, and a bottom text input + send
/// button. Loads prior history immediately, then connects in the
/// background so the user sees past messages right away.
class ChatScreen extends StatelessWidget {
  final BluetoothDeviceInfo device;

  const ChatScreen({super.key, required this.device});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ChatProvider()..openConversation(device),
      child: _ChatScreenBody(device: device),
    );
  }
}

class _ChatScreenBody extends StatefulWidget {
  final BluetoothDeviceInfo device;
  const _ChatScreenBody({required this.device});

  @override
  State<_ChatScreenBody> createState() => _ChatScreenBodyState();
}

class _ChatScreenBodyState extends State<_ChatScreenBody> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // Non-null while the reaction picker overlay is shown; holds the
  // message the user long-pressed so the picker knows which message
  // to react to (and which emoji is currently active on it).
  ChatMessage? _showingReactionFor;

  void _showReactionPicker(ChatMessage message) {
    setState(() => _showingReactionFor = message);
  }

  void _dismissReactionPicker() {
    setState(() => _showingReactionFor = null);
  }

  void _handleReactionSelected(String emoji) {
    final message = _showingReactionFor;
    if (message == null) return;
    _dismissReactionPicker();
    context.read<ChatProvider>().sendReaction(message.id, emoji);
  }

  /// Builds a flat list of items (date separators + bubbles + typing
  /// indicator) from the chat message list. Date separators are inserted
  /// before the first message of each new day.
  int _itemCount(ChatProvider chat) {
    final msgs = chat.messages;
    if (msgs.isEmpty) return 0;
    int separators = 1; // always one before the first message
    for (int i = 1; i < msgs.length; i++) {
      final prev = msgs[i - 1].timestamp;
      final curr = msgs[i].timestamp;
      if (prev.day != curr.day ||
          prev.month != curr.month ||
          prev.year != curr.year) {
        separators++;
      }
    }
    return msgs.length + separators + (chat.isPeerTyping ? 1 : 0);
  }

  Widget _buildItem(BuildContext context, ChatProvider chat, int index) {
    final msgs = chat.messages;

    // Walk through messages inserting date separators
    int msgIndex = 0;
    int listIndex = 0;

    // First separator (always)
    if (listIndex == index) {
      return DateSeparator(date: msgs[0].timestamp);
    }
    listIndex++;

    for (msgIndex = 0; msgIndex < msgs.length; msgIndex++) {
      if (listIndex == index) {
        final msg = msgs[msgIndex];
        return MessageBubble(
          message: msg,
          onLongPress: () => _showReactionPicker(msg),
        );
      }
      listIndex++;

      // Insert separator before next message if day changed
      if (msgIndex + 1 < msgs.length) {
        final curr = msgs[msgIndex].timestamp;
        final next = msgs[msgIndex + 1].timestamp;
        if (curr.day != next.day ||
            curr.month != next.month ||
            curr.year != next.year) {
          if (listIndex == index) {
            return DateSeparator(date: next);
          }
          listIndex++;
        }
      }
    }

    // Typing indicator is the last item
    return const TypingIndicator();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent + 80,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _handleSend(ChatProvider chat) {
    final text = _textController.text;
    if (text.trim().isEmpty) return;
    chat.sendMessage(text);
    _textController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final isConnected =
        chat.connectionState == DeviceConnectionState.connected;

    // Auto-scroll whenever a new message lands.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.signalSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person_rounded,
                  color: AppColors.signal, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.device.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      ConnectionStatusBadge(
                        state: chat.connectionState,
                        label: chat.connectionStatusLabel,
                      ),
                      if (chat.connectionState ==
                              DeviceConnectionState.connected &&
                          chat.rssi != null) ...[
                        const SizedBox(width: 8),
                        SignalStrengthIndicator(rssi: chat.rssi),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Disconnect',
            icon: const Icon(Icons.link_off_rounded),
            onPressed: () => context.read<ChatProvider>().disconnect(),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: chat.messages.isEmpty
                    ? const _EmptyChatState()
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount: _itemCount(chat),
                        itemBuilder: (context, index) =>
                            _buildItem(context, chat, index),
                      ),
              ),
              _MessageInputBar(
                controller: _textController,
                enabled: isConnected,
                onSend: () => _handleSend(chat),
                onChanged: (text) =>
                    context.read<ChatProvider>().onInputChanged(text),
              ),
            ],
          ),
          if (chat.outgoingPairingCode != null ||
              chat.incomingPairingCode != null)
            Positioned.fill(
              child: PairingOverlay(
                outgoingCode: chat.outgoingPairingCode,
                incomingCode: chat.incomingPairingCode,
                onRespond: (accept) =>
                    context.read<ChatProvider>().respondToPairing(accept),
              ),
            ),
          if (_showingReactionFor != null)
            Positioned.fill(
              child: ReactionPicker(
                currentReaction: _showingReactionFor!.reaction,
                onSelect: _handleReactionSelected,
                onDismiss: _dismissReactionPicker,
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyChatState extends StatelessWidget {
  const _EmptyChatState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline_rounded,
                size: 40, color: AppColors.textSecondary.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            const Text(
              'No messages yet',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            const SizedBox(height: 4),
            const Text(
              'Say hello once you\'re connected.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;
  final ValueChanged<String> onChanged;

  const _MessageInputBar({
    required this.controller,
    required this.enabled,
    required this.onSend,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.divider, width: 1)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: onChanged,
                  decoration: InputDecoration(
                    hintText: enabled ? 'Message' : 'Connect to start chatting',
                    hintStyle: const TextStyle(color: AppColors.textSecondary),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: enabled ? AppColors.signal : AppColors.divider,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled ? onSend : null,
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    size: 19,
                    color: enabled ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
