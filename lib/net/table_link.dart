import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/table_host.dart';

enum LinkState { connecting, open, reconnecting, closed }

/// A client's line to a table, wherever the table is running.
abstract class TableLink {
  final _messages = StreamController<Json>.broadcast();
  final _states = StreamController<LinkState>.broadcast();
  LinkState _state = LinkState.connecting;

  Stream<Json> get messages => _messages.stream;
  Stream<LinkState> get states => _states.stream;
  LinkState get state => _state;

  void send(Json message);
  Future<void> close();

  void _setState(LinkState s) {
    if (_state == s || _states.isClosed) return;
    _state = s;
    _states.add(s);
  }

  void _receive(Json message) {
    if (!_messages.isClosed) _messages.add(message);
  }

  Future<void> _dispose() async {
    _setState(LinkState.closed);
    await _messages.close();
    await _states.close();
  }
}

/// The hosting phone's own seat: no network, so it also works offline.
class LocalLink extends TableLink {
  LocalLink(this.host, this.hello);

  final TableHost host;
  final Json hello;
  late final _HostSide _hostSide = _HostSide(this);
  Seat? _seat;

  void open() {
    _setState(LinkState.open);
    _seat = host.join(_hostSide, _copy(hello));
  }

  // Messages are copied both ways, exactly as a socket would, so neither side
  // can hold on to the other's objects.
  static Json _copy(Json m) => jsonDecode(jsonEncode(m)) as Json;

  @override
  void send(Json message) {
    final seat = _seat;
    if (seat != null) host.receive(seat, _copy(message));
  }

  @override
  Future<void> close() => _dispose();
}

class _HostSide implements Connection {
  _HostSide(this.link);
  final LocalLink link;

  @override
  void send(Json message) {
    final copy = LocalLink._copy(message);
    scheduleMicrotask(() => link._receive(copy));
  }

  @override
  void close() {}
}

/// A guest's WebSocket to the hosting phone. Drops and quick returns are
/// normal on phones (locked screens, weak Wi-Fi), so it reconnects by itself
/// and the host recognises the player by their token.
class SocketLink extends TableLink {
  SocketLink(this.address, this.port, this.hello);

  final String address;
  final int port;

  /// Sent on every connection.
  Json hello;

  static const giveUpAfter = Duration(seconds: 90);
  WebSocket? _socket;
  bool _done = false;

  /// Connects once and reports whether it worked.
  Future<bool> open({Duration timeout = const Duration(seconds: 5)}) async {
    try {
      final socket = await WebSocket.connect('ws://$address:$port/bluff')
          .timeout(timeout);
      if (_done) {
        unawaited(socket.close());
        return false;
      }
      socket.pingInterval = const Duration(seconds: 4);
      _socket = socket;
      _setState(LinkState.open);
      socket.listen(
        (data) {
          if (data is! String) return;
          final message = jsonDecode(data);
          if (message is! Json) return;
          // These two mean the host is finished with us, so don't come back.
          if (message['t'] == 'closed' || message['t'] == 'refused') {
            _done = true;
          }
          _receive(message);
        },
        onDone: _dropped,
        onError: (Object _) => _dropped(),
        cancelOnError: true,
      );
      socket.add(jsonEncode(hello));
      return true;
    } on Exception {
      return false;
    }
  }

  Future<void> _dropped() async {
    if (_socket == null) return;
    _socket = null;
    if (_done) return _setState(LinkState.closed);
    _setState(LinkState.reconnecting);
    final started = DateTime.now();
    var wait = const Duration(milliseconds: 400);
    while (!_done && DateTime.now().difference(started) < giveUpAfter) {
      await Future<void>.delayed(wait);
      if (_done) return;
      if (await open()) return;
      if (wait < const Duration(seconds: 3)) wait *= 1.6;
    }
    _setState(LinkState.closed);
  }

  @override
  void send(Json message) {
    try {
      _socket?.add(jsonEncode(message));
    } on StateError {
      // The host just hung up. `onDone` starts the reconnect.
    }
  }

  @override
  Future<void> close() async {
    _done = true;
    final socket = _socket;
    _socket = null;
    // Don't make the UI wait for a host that may be gone.
    unawaited(
      socket?.close().timeout(const Duration(seconds: 2)).catchError((_) {}),
    );
    await _dispose();
  }
}
