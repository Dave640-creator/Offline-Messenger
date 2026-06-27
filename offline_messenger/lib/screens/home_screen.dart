import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/bluetooth_device_info.dart';
import '../models/known_peer.dart';
import '../state/recent_conversations_provider.dart';
import '../state/scan_provider.dart';
import '../theme.dart';
import '../widgets/device_card.dart';
import '../widgets/recent_peer_card.dart';
import 'chat_screen.dart';

/// Entry screen: a "Recent conversations" section (persisted, from SQLite)
/// above a live scan list. Both are visible at the same time -- no tabs --
/// so the user can jump back into a recent chat without needing to rescan,
/// OR pick a new nearby device they haven't talked to before.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ScanProvider()),
        ChangeNotifierProvider(create: (_) => RecentConversationsProvider()),
      ],
      child: const _HomeScreenBody(),
    );
  }
}

class _HomeScreenBody extends StatelessWidget {
  const _HomeScreenBody();

  void _openChat(BuildContext context, BluetoothDeviceInfo device) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChatScreen(device: device)),
    ).then((_) {
      // Reload recent list when returning from chat, so last-seen
      // timestamps and any new conversations appear immediately.
      context.read<RecentConversationsProvider>().load();
    });
  }

  void _openRecentChat(BuildContext context, KnownPeer peer) {
    // We don't have a live BluetoothDeviceInfo for a peer who isn't
    // currently in scan range. Build a lightweight stand-in so the
    // chat screen can load history immediately; the connection attempt
    // will show an appropriate "Disconnected" status if the device
    // isn't reachable right now.
    final scanDevices = context.read<ScanProvider>().devices;
    final liveDevice = scanDevices.where((d) => d.id == peer.deviceId).firstOrNull;

    if (liveDevice != null) {
      _openChat(context, liveDevice);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${peer.displayName} isn\'t in range right now. Tap "Scan Devices" to search.'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _showRenameDialog(
      BuildContext context, KnownPeer peer) async {
    final controller = TextEditingController(text: peer.nickname ?? '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename contact'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: peer.defaultName,
            helperText: 'Leave empty to use device name',
          ),
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context
          .read<RecentConversationsProvider>()
          .updateNickname(peer.deviceId, controller.text);
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scan = context.watch<ScanProvider>();
    final recent = context.watch<RecentConversationsProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Offline Messenger')),
      body: CustomScrollView(
        slivers: [
          // --- Recent conversations ---
          if (!recent.loading && !recent.isEmpty) ...[
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(
                  'Recent',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final peer = recent.peers[index];
                  return RecentPeerCard(
                    peer: peer,
                    onTap: () => _openRecentChat(context, peer),
                    onDelete: () => context
                        .read<RecentConversationsProvider>()
                        .deleteConversation(peer.deviceId),
                    onRename: () => _showRenameDialog(context, peer),
                  );
                },
                childCount: recent.peers.length,
              ),
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Divider(),
              ),
            ),
          ],

          // --- Scan button + advertising status + error banner ---
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    onPressed: scan.isScanning
                        ? null
                        : () => context.read<ScanProvider>().startScan(),
                    icon: scan.isScanning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.bluetooth_searching_rounded,
                            size: 18),
                    label:
                        Text(scan.isScanning ? 'Scanning…' : 'Scan Devices'),
                  ),
                  if (scan.isAdvertising)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Your phone is visible to nearby devices',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (scan.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded,
                                size: 18, color: AppColors.danger),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                scan.errorMessage!,
                                style: const TextStyle(
                                    fontSize: 13, color: AppColors.danger),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (scan.devices.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 16, 4, 0),
                      child: Text(
                        'Nearby',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // --- Live scan results ---
          if (scan.devices.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(isScanning: scan.isScanning),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => DeviceCard(
                  device: scan.devices[index],
                  onTap: () => _openChat(context, scan.devices[index]),
                ),
                childCount: scan.devices.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool isScanning;
  const _EmptyState({required this.isScanning});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isScanning
                  ? Icons.bluetooth_searching_rounded
                  : Icons.bluetooth_disabled_rounded,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              isScanning
                  ? 'Looking for nearby devices…'
                  : 'No devices found yet',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              isScanning
                  ? 'Make sure the other device has Offline Messenger open.'
                  : 'Tap "Scan Devices" to find people nearby.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
