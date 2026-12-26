import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/table_host.dart';
import '../net/discovery.dart';
import '../net/lan_address.dart';
import '../net/lan_server.dart';
import '../net/room_code.dart';
import '../net/table_link.dart';
import '../player/profile.dart';
import 'table_view.dart';

/// This phone's place at one table, whether it hosts, joined or practises.
class TableSession extends ChangeNotifier {
  TableSession._(this._link, this.kind, {this._host, this._server, this.code});

  final TableLink _link;
  final SessionKind kind;
  final TableHost? _host;
  final LanServer? _server;
  final _announcer = TableAnnouncer();
  late final StreamSubscription<LinkState> _states;
  late final StreamSubscription<Json> _messages;

  /// Four letters others can type to join, when this phone hosts on a network.
  final String? code;

  TableView? view;

  /// Why the table is gone, once it is.
  String? ended;

  /// When the message with the current clock arrived.
  DateTime _clockAt = DateTime.now();
  bool _closed = false;

  void Function(TableView view, List<Json> events)? onTable;
  void Function(String message)? onError;

  bool get reconnecting => _link.state == LinkState.reconnecting;

  /// Opens a table on this phone. Practice tables stay off the network.
  static Future<TableSession> host(
    Profile profile, {
    bool practice = false,
  }) async {
    final host = TableHost();
    LanServer? server;
    String? address, code;
    if (!practice) {
      address = (await lanAddresses()).firstOrNull;
      if (address == null) throw const SessionError(_noNetwork);
      try {
        server = await LanServer.start(host);
      } on Exception {
        throw const SessionError(
          "This phone wouldn't open a table. Restart the app and try again.",
        );
      }
      code = RoomCode.encode(address, server.port);
    }
    final link = LocalLink(host, profile.hello());
    final s = TableSession._(
      link,
      practice ? SessionKind.practice : SessionKind.host,
      host: host,
      server: server,
      code: code,
    ).._listen();
    link.open();
    if (server != null) {
      unawaited(
        s._announcer.start(
          hostName: profile.name,
          address: address!,
          port: server.port,
        ),
      );
    }
    return s;
  }

  static const _noNetwork =
      'Connect to Wi-Fi first, or turn on your hotspot and let the others '
      'join it.';

  static Future<TableSession> joinCode(Profile profile, String code) async {
    final mine = await lanAddresses();
    if (mine.isEmpty) throw const SessionError(_noNetwork);
    if (RoomCode.decode(code, mine.first) == null) {
      throw const SessionError('A code is 4 letters and numbers.');
    }
    for (final address in mine) {
      final at = RoomCode.decode(code, address)!;
      final s = await _join(profile, at.address, at.port);
      if (s != null) return s;
    }
    throw const SessionError(
      'No table answered. Check the code, and that both phones are on the '
      'same Wi-Fi.',
    );
  }

  static Future<TableSession> joinNearby(
    Profile profile,
    NearbyTable table,
  ) async =>
      await _join(profile, table.address, table.port) ??
      (throw const SessionError("That table didn't answer. Try its code."));

  static Future<TableSession?> _join(
    Profile profile,
    String address,
    int port,
  ) async {
    final link = SocketLink(address, port, profile.hello());
    final s = TableSession._(link, SessionKind.guest).._listen();
    if (await link.open()) return s;
    await s.leave();
    return null;
  }

  void _listen() {
    _states = _link.states.listen((state) {
      if (state == LinkState.closed && !_closed) {
        ended ??= 'Lost the table. The host may have left the Wi-Fi.';
      }
      if (!_closed) notifyListeners();
    });
    _messages = _link.messages.listen((m) {
      switch (m['t']) {
        case 'table':
          final v = view = TableView(m['table']! as Json);
          _clockAt = DateTime.now();
          onTable?.call(v, (m['events']! as List).cast<Json>());
          notifyListeners();
        case 'error':
          onError?.call('${m['message']}');
        case 'refused' || 'closed':
          ended = '${m['reason']}';
          notifyListeners();
      }
    });
  }

  /// Time left on the current clock.
  ({double fraction, double seconds})? get clock {
    final c = view?.clock;
    if (c == null || view!.paused) return null;
    final total = c['total']! as int;
    if (total == 0) return null;
    final gone = DateTime.now().difference(_clockAt).inMilliseconds;
    final left = ((c['left']! as int) - gone).clamp(0, total);
    return (fraction: left / total, seconds: left / 1000);
  }

  void send(Json message) => _link.send(message);

  void lookChanged(Profile profile) {
    if (_link case final SocketLink l) l.hello = profile.hello();
    send({'t': 'look', ...profile.look()});
  }

  /// The hosting phone may be suspended while it's in the background, so the
  /// clock waits for it.
  void appPaused() => _host?.paused = true;

  Future<void> appResumed() async {
    try {
      await _server?.ensureListening();
    } on Exception catch (e) {
      debugPrint('Could not reopen the table: $e');
    }
    _host?.paused = false;
  }

  Future<void> leave() async {
    if (_closed) return;
    _closed = true;
    send({'t': 'leave'});
    unawaited(_announcer.stop());
    await _states.cancel();
    await _messages.cancel();
    _host?.close('The host closed the table.');
    // Give the goodbye a moment to reach everyone.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await _link.close();
    await _server?.stop();
    dispose();
  }
}

enum SessionKind { host, guest, practice }

class SessionError implements Exception {
  const SessionError(this.message);
  final String message;
}
