import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/core/sync/lan_sync_models.dart';
import 'package:password_manager/core/sync/lan_sync_service.dart';
import 'package:password_manager/features/bootstrap/application/vault_controller.dart';
import 'package:password_manager/features/entries/data/vault_repository.dart';
import 'package:password_manager/features/entries/domain/vault_entry.dart';
import 'package:password_manager/features/settings/presentation/settings_screen.dart';
import 'package:password_manager/features/sync/application/lan_sync_controller.dart';
import 'package:password_manager/features/sync/presentation/lan_sync_screen.dart';
import 'package:password_manager/l10n/app_localizations.dart';
import 'package:password_manager/main.dart';

void main() {
  testWidgets('SettingsScreen includes LAN sync entry', (tester) async {
    final vault = _FakeVaultController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [vaultProvider.overrideWith((ref) => vault)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsScreen(),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('LAN sync'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LAN sync'), findsOneWidget);
  });

  testWidgets(
    'LanSyncScreen shows nearby devices, incoming approval dialog, and conflict preview',
    (tester) async {
      final vault = _FakeVaultController();
      final controller = _FakeLanSyncController(vault);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [vaultProvider.overrideWith((ref) => vault)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: LanSyncScreen(controller: controller),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('My Mac'), findsOneWidget);
      expect(find.text('Pixel Phone'), findsOneWidget);
      expect(find.text('192.168.1.42:45822'), findsOneWidget);

      // 1. Trigger incoming approval dialog for trusted peer
      final approvalFuture = controller.incomingApprovalDelegate!(
        const SyncApprovalRequest(
          peerDeviceId: 'peer-2',
          peerDeviceName: 'Work Laptop',
          peerPlatform: 'windows',
          peerHost: '192.168.1.50',
          sasCode: '482917',
          isTrusted: true,
          keyChanged: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Incoming sync request'), findsOneWidget);
      expect(find.text('482 917'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Allow'));
      await tester.pumpAndSettle();
      expect(await approvalFuture, isTrue);

      // 2. Tap discovered peer -> triggers SAS pairing + conflict preview dialog
      await tester.tap(find.text('Pixel Phone'));
      await tester.pumpAndSettle();

      // Outgoing pairing SAS dialog
      expect(find.text('Verify device'), findsOneWidget);
      expect(find.text('123 456'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Codes match'));
      await tester.pumpAndSettle();

      // Preview & conflict resolution dialog
      expect(find.text('Sync preview'), findsOneWidget);
      expect(find.text('Bank'), findsOneWidget);
      await tester.tap(find.text('Keep both'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply sync'));
      await tester.pumpAndSettle();

      expect(controller.lastResolutionChoice, SyncConflictChoice.keepBoth);
      expect(find.textContaining('Synced with Pixel Phone'), findsOneWidget);
    },
  );
}

class _FakeVaultController extends VaultController {
  _FakeVaultController() : super(VaultRepository()) {
    initialized = true;
    hasVault = true;
    unlocked = true;
  }
}

class _FakeLanSyncController extends LanSyncController {
  _FakeLanSyncController(super.vaultController) {
    identity = const LanSyncIdentity(
      deviceId: 'local-1',
      deviceName: 'My Mac',
      platform: 'macos',
      publicKeyBase64: 'pub',
      privateKeySeedBase64: 'seed',
    );
    localAddresses = const ['192.168.1.10'];
    listenPort = 45822;
    discoveredPeers = [
      DiscoveredPeer(
        deviceId: 'peer-1',
        deviceName: 'Pixel Phone',
        platform: 'android',
        host: '192.168.1.42',
        tcpPort: 45822,
        pubKeyFingerprint: 'abcdef1234567890',
        lastSeen: DateTime.now().toUtc(),
      ),
    ];
  }

  SyncConflictChoice? lastResolutionChoice;

  @override
  bool get isListening => true;

  @override
  Future<SyncSummary?> syncWithPeer({
    required String host,
    required int port,
    required OutgoingPairVerificationHandler onVerifyPairing,
    required PreviewConfirmationHandler onConfirmPreview,
  }) async {
    final verified = await onVerifyPairing(
      SyncApprovalRequest(
        peerDeviceId: 'peer-1',
        peerDeviceName: 'Pixel Phone',
        peerPlatform: 'android',
        peerHost: host,
        sasCode: '123456',
        isTrusted: false,
        keyChanged: false,
      ),
    );
    if (!verified) return null;

    final now = DateTime.now().toUtc();
    final local = VaultEntry(
      id: 'c1',
      siteName: 'Bank',
      username: 'neo',
      password: 'p1',
      website: '',
      notes: '',
      category: 'Finance',
      isFavorite: false,
      strengthScore: 4,
      createdAt: now,
      updatedAt: now,
    );
    final remote = local.copyWith(
      password: 'p2',
      updatedAt: now.add(const Duration(minutes: 1)),
    );

    final resolutions = await onConfirmPreview(
      SyncPreview(
        localAdds: 1,
        localUpdates: 0,
        localDeletes: 0,
        remoteAdds: 1,
        remoteUpdates: 0,
        remoteDeletes: 0,
        conflicts: [
          SyncConflict(
            localEntry: local,
            remoteEntry: remote,
            reason: SyncConflictReason.concurrentEdit,
          ),
        ],
        clockSkewMs: 0,
      ),
    );
    if (resolutions == null) return null;
    lastResolutionChoice = resolutions.single.choice;

    final summary = SyncSummary(
      added: 2,
      updated: 0,
      deleted: 0,
      pushed: 1,
      conflictsResolved: 1,
      peerDeviceName: 'Pixel Phone',
      syncedAt: now,
    );
    lastSummary = summary;
    stage = LanSyncStage.completed;
    notifyListeners();
    return summary;
  }
}
