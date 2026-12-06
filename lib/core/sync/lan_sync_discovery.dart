import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_sync_models.dart';

class LanSyncDiscovery {
  LanSyncDiscovery({
    this.discoveryPort = defaultDiscoveryPort,
    this.broadcastInterval = const Duration(seconds: 2),
    this.peerStaleTimeout = const Duration(seconds: 6),
  });

  static const int defaultDiscoveryPort = 45821;
  static const String protocolId = 'neopass-lan-sync-v1';

  final int discoveryPort;
  final Duration broadcastInterval;
  final Duration peerStaleTimeout;

  RawDatagramSocket? _socket;
  Timer? _timer;
  LanSyncIdentity? _identity;
  String? _pubKeyFingerprint;
  int? _tcpPort;

  final Map<String, DiscoveredPeer> _peers = {};
  final StreamController<List<DiscoveredPeer>> _peersController =
      StreamController<List<DiscoveredPeer>>.broadcast();

  bool get isRunning => _socket != null;

  Stream<List<DiscoveredPeer>> get peersStream => _peersController.stream;

  List<DiscoveredPeer> get currentPeers {
    final list = _peers.values.toList()
      ..sort((a, b) => a.deviceName.toLowerCase().compareTo(
            b.deviceName.toLowerCase(),
          ));
    return List.unmodifiable(list);
  }

  Future<void> start({
    required LanSyncIdentity identity,
    required String pubKeyFingerprint,
    required int tcpPort,
  }) async {
    await stop();
    _identity = identity;
    _pubKeyFingerprint = pubKeyFingerprint;
    _tcpPort = tcpPort;

    _socket = await _bindSocket();
    _socket!.broadcastEnabled = true;
    _socket!.listen(_handleSocketEvent, onError: (_) {});

    await _broadcastBeacon();
    _timer = Timer.periodic(broadcastInterval, (_) {
      _pruneStalePeers();
      unawaited(_broadcastBeacon());
    });
  }

  void updateIdentity(LanSyncIdentity identity, String pubKeyFingerprint) {
    _identity = identity;
    _pubKeyFingerprint = pubKeyFingerprint;
    if (isRunning) {
      unawaited(_broadcastBeacon());
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
    if (_peers.isNotEmpty) {
      _peers.clear();
      if (!_peersController.isClosed) {
        _peersController.add(const []);
      }
    }
  }

  Future<void> dispose() async {
    await stop();
    await _peersController.close();
  }

  Future<RawDatagramSocket> _bindSocket() async {
    if (!Platform.isWindows) {
      try {
        return await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          discoveryPort,
          reuseAddress: true,
          reusePort: true,
        );
      } on SocketException {
        // Fallback when platform denies reusePort.
      }
    }
    return RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
    );
  }

  void _handleSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _socket;
    if (socket == null) return;

    while (true) {
      final datagram = socket.receive();
      if (datagram == null) break;
      _handleDatagram(datagram);
    }
  }

  void _handleDatagram(Datagram datagram) {
    final identity = _identity;
    if (identity == null) return;

    try {
      final raw = utf8.decode(datagram.data);
      final json = jsonDecode(raw);
      if (json is! Map) return;
      final map = json.cast<String, Object?>();
      if (map['proto'] != protocolId) return;

      final deviceId = map['deviceId'] as String?;
      final deviceName = map['deviceName'] as String?;
      final platform = map['platform'] as String? ?? 'unknown';
      final tcpPort = (map['tcpPort'] as num?)?.toInt();
      final pubKeyFp = map['pubKeyFp'] as String? ?? '';

      if (deviceId == null ||
          deviceId.isEmpty ||
          deviceId == identity.deviceId ||
          deviceName == null ||
          deviceName.isEmpty ||
          tcpPort == null ||
          tcpPort <= 0 ||
          tcpPort > 65535) {
        return;
      }

      final now = DateTime.now().toUtc();
      _peers[deviceId] = DiscoveredPeer(
        deviceId: deviceId,
        deviceName: deviceName,
        platform: platform,
        host: datagram.address.address,
        tcpPort: tcpPort,
        pubKeyFingerprint: pubKeyFp,
        lastSeen: now,
      );
      if (!_peersController.isClosed) {
        _peersController.add(currentPeers);
      }
    } catch (_) {
      // Ignore malformed LAN packets.
    }
  }

  Future<void> _broadcastBeacon() async {
    final socket = _socket;
    final identity = _identity;
    final tcpPort = _tcpPort;
    final fp = _pubKeyFingerprint;
    if (socket == null || identity == null || tcpPort == null || fp == null) {
      return;
    }

    final payload = utf8.encode(
      jsonEncode({
        'proto': protocolId,
        'deviceId': identity.deviceId,
        'deviceName': identity.deviceName,
        'platform': identity.platform,
        'tcpPort': tcpPort,
        'pubKeyFp': fp,
      }),
    );

    final targets = await _broadcastTargets();
    for (final target in targets) {
      try {
        socket.send(payload, target, discoveryPort);
      } catch (_) {
        // Best-effort per interface.
      }
    }
  }

  void _pruneStalePeers() {
    final now = DateTime.now().toUtc();
    final before = _peers.length;
    _peers.removeWhere(
      (_, peer) => now.difference(peer.lastSeen) > peerStaleTimeout,
    );
    if (_peers.length != before && !_peersController.isClosed) {
      _peersController.add(currentPeers);
    }
  }

  Future<List<InternetAddress>> _broadcastTargets() async {
    final addresses = <String, InternetAddress>{
      '255.255.255.255': InternetAddress('255.255.255.255'),
    };
    try {
      final localIps = await listLocalLanAddresses();
      for (final ip in localIps) {
        final parts = ip.split('.');
        if (parts.length == 4) {
          final directed = '${parts[0]}.${parts[1]}.${parts[2]}.255';
          addresses.putIfAbsent(directed, () => InternetAddress(directed));
        }
      }
    } catch (_) {
      // Fall back to global broadcast only.
    }
    return addresses.values.toList();
  }
}

Future<List<String>> listLocalLanAddresses() async {
  final result = <String>[];
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (!addr.isLoopback && !ip.startsWith('169.254.')) {
          result.add(ip);
        }
      }
    }
  } catch (_) {
    return const [];
  }
  result.sort((a, b) => _lanPriority(a).compareTo(_lanPriority(b)));
  return result;
}

int _lanPriority(String ip) {
  if (ip.startsWith('192.168.')) return 0;
  if (ip.startsWith('10.')) return 1;
  if (_is172Private(ip)) return 2;
  return 3;
}

bool _is172Private(String ip) {
  if (!ip.startsWith('172.')) return false;
  final parts = ip.split('.');
  if (parts.length < 2) return false;
  final second = int.tryParse(parts[1]) ?? -1;
  return second >= 16 && second <= 31;
}
