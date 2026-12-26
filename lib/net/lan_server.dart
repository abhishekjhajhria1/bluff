import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/table_host.dart';
import 'room_code.dart';

/// Lets phones on the same Wi-Fi reach a [TableHost] on this one.
class LanServer {
  LanServer._(this.host, this._server) {
    _serve(_server);
  }

  final TableHost host;
  HttpServer _server;

  static const _maxSockets = 24;
  static const _maxMessage = 4096;
  int _open = 0;

  int get port => _server.port;

  /// Takes the first free port that a room code can describe.
  static Future<LanServer> start(TableHost host) async {
    SocketException? last;
    for (var i = 0; i < RoomCode.portCount; i++) {
      try {
        final server = await HttpServer.bind(
          InternetAddress.anyIPv4,
          RoomCode.firstPort + i,
        );
        return LanServer._(host, server);
      } on SocketException catch (e) {
        last = e;
      }
    }
    throw last!;
  }

  void _serve(HttpServer server) {
    server.listen((request) async {
      // Browsers always send an Origin. The app never does, so this keeps web
      // pages open on the same Wi-Fi from talking to the table.
      final fromBrowser = request.headers.value('origin') != null;
      if (request.uri.path != '/bluff' ||
          fromBrowser ||
          _open >= _maxSockets ||
          !WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final WebSocket socket;
      try {
        socket = await WebSocketTransformer.upgrade(request);
      } on Exception {
        return;
      }
      _attach(socket);
    }, onError: (Object _) {});
  }

  void _attach(WebSocket socket) {
    _open++;
    socket.pingInterval = const Duration(seconds: 4);
    final connection = _SocketConnection(socket);
    Seat? seat;
    // Anyone who connects but never says hello is dropped.
    final greeting = Timer(const Duration(seconds: 8), connection.close);
    socket.listen(
      (data) {
        if (data is! String || data.length > _maxMessage) {
          return connection.close();
        }
        final Object? message;
        try {
          message = jsonDecode(data);
        } on FormatException {
          return connection.close();
        }
        if (message is! Json) return connection.close();
        if (seat == null) {
          if (message['t'] != 'hello') return connection.close();
          greeting.cancel();
          seat = host.join(connection, message);
        } else {
          host.receive(seat!, message);
        }
      },
      onDone: () {
        greeting.cancel();
        _open--;
        final s = seat;
        if (s != null) host.disconnected(s, connection);
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
  }

  /// iOS tears down listening sockets while an app is suspended. Call this
  /// after coming back so guests can reconnect on the same port.
  Future<void> ensureListening() async {
    final port = _server.port;
    try {
      final probe = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 1),
      );
      probe.destroy();
    } on SocketException {
      await _server.close(force: true);
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
      _serve(_server);
    }
  }

  Future<void> stop() => _server.close(force: true);
}

class _SocketConnection implements Connection {
  _SocketConnection(this.socket);
  final WebSocket socket;
  bool _closing = false;

  @override
  void send(Json message) {
    if (_closing) return;
    try {
      socket.add(jsonEncode(message));
    } on StateError {
      // The other end is already hanging up. `onDone` will follow.
      _closing = true;
    }
  }

  @override
  void close() {
    _closing = true;
    unawaited(socket.close().catchError((_) {}));
  }
}
