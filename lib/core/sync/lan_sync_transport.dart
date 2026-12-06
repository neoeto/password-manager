import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class LanSyncTransportException implements Exception {
  const LanSyncTransportException(this.message);

  final String message;

  @override
  String toString() => 'LanSyncTransportException: $message';
}

/// Length-prefixed TCP frame channel (`[4-byte big-endian length][payload]`).
class FramedSocketChannel {
  FramedSocketChannel(this._socket) {
    _subscription = _socket.listen(
      _onData,
      onError: _onError,
      onDone: _onDone,
      cancelOnError: true,
    );
  }

  static const int maxFrameBytes = 16 * 1024 * 1024;

  final Socket _socket;
  late final StreamSubscription<Uint8List> _subscription;
  Uint8List _buffer = Uint8List(0);
  Completer<void>? _dataAvailable;
  bool _closed = false;
  Object? _streamError;
  Future<void> _writeQueue = Future<void>.value();

  String get remoteAddress => _socket.remoteAddress.address;
  int get remotePort => _socket.remotePort;
  bool get isClosed => _closed;

  Future<void> sendFrame(Uint8List payload) {
    if (payload.length > maxFrameBytes) {
      throw const LanSyncTransportException('Outgoing frame exceeds 16 MB limit');
    }
    final next = _writeQueue.then((_) async {
      if (_closed) {
        throw const LanSyncTransportException('Cannot send on closed socket');
      }
      final header = ByteData(4)..setUint32(0, payload.length, Endian.big);
      _socket.add(header.buffer.asUint8List());
      _socket.add(payload);
      await _socket.flush();
    });
    // Keep queue alive for subsequent callers if an error occurred cleanly.
    _writeQueue = next.catchError((_) {});
    return next;
  }

  Future<void> sendJsonFrame(Map<String, Object?> json) {
    return sendFrame(Uint8List.fromList(utf8.encode(jsonEncode(json))));
  }

  Future<Uint8List> readFrame({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final frame = _tryConsumeFrame();
      if (frame != null) return frame;

      if (_streamError != null) {
        throw LanSyncTransportException('Socket error: $_streamError');
      }
      if (_closed) {
        throw const LanSyncTransportException('Connection closed by peer');
      }

      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const LanSyncTransportException('Timed out waiting for frame');
      }

      final waiter = _dataAvailable ??= Completer<void>();
      await waiter.future.timeout(
        remaining,
        onTimeout: () =>
            throw const LanSyncTransportException('Timed out waiting for frame'),
      );
    }
  }

  Future<Map<String, Object?>> readJsonFrame({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final bytes = await readFrame(timeout: timeout);
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) {
      throw const LanSyncTransportException('Received non-object JSON frame');
    }
    return decoded.cast<String, Object?>();
  }

  Uint8List? _tryConsumeFrame() {
    if (_buffer.length < 4) return null;
    final length = ByteData.sublistView(_buffer, 0, 4).getUint32(0, Endian.big);
    if (length > maxFrameBytes) {
      throw LanSyncTransportException(
        'Incoming frame length ($length) exceeds limit',
      );
    }
    if (_buffer.length < 4 + length) return null;

    final frame = Uint8List.fromList(_buffer.sublist(4, 4 + length));
    _buffer = Uint8List.fromList(_buffer.sublist(4 + length));
    return frame;
  }

  void _onData(Uint8List chunk) {
    if (chunk.isEmpty) return;
    final merged = Uint8List(_buffer.length + chunk.length);
    merged.setRange(0, _buffer.length, _buffer);
    merged.setRange(_buffer.length, merged.length, chunk);
    _buffer = merged;
    _wakeWaiter();
  }

  void _onError(Object error) {
    _streamError = error;
    _closed = true;
    _wakeWaiter();
  }

  void _onDone() {
    _closed = true;
    _wakeWaiter();
  }

  void _wakeWaiter() {
    final waiter = _dataAvailable;
    if (waiter != null && !waiter.isCompleted) {
      _dataAvailable = null;
      waiter.complete();
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _wakeWaiter();
    try {
      await _subscription.cancel();
    } catch (_) {}
    try {
      await _socket.close();
    } catch (_) {
      _socket.destroy();
    }
  }
}

class LanSyncServer {
  static const int defaultPort = 45822;

  ServerSocket? _server;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  Future<int> start({
    int preferredPort = defaultPort,
    required Future<void> Function(Socket socket) onConnection,
  }) async {
    await stop();
    try {
      _server = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        preferredPort,
      );
    } on SocketException {
      if (preferredPort == 0) rethrow;
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(
      (socket) {
        unawaited(onConnection(socket));
      },
      onError: (_) {},
    );
    return _server!.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
  }
}
