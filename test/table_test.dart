import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:bluff/core/powers.dart';
import 'package:bluff/core/table_host.dart';
import 'package:bluff/net/lan_address.dart';
import 'package:bluff/net/lan_server.dart';
import 'package:bluff/net/room_code.dart';
import 'package:bluff/net/table_link.dart';
import 'package:flutter_test/flutter_test.dart';

const fast = Pace(
  claimWindow: Duration(milliseconds: 6),
  lastCallWindow: Duration(milliseconds: 8),
  revealBase: Duration(milliseconds: 4),
  revealPerCard: Duration(milliseconds: 1),
  dealing: Duration(milliseconds: 2),
  botThink: Duration(milliseconds: 2),
  awayThink: Duration(milliseconds: 2),
  throwGap: Duration(milliseconds: 20),
  emoteGap: Duration(milliseconds: 20),
  flourish: Duration(milliseconds: 1),
);

Json hello(String name, {Json extra = const {}}) => {
  't': 'hello',
  'v': protocolVersion,
  'token': 'token-for-$name-0123456789',
  'name': name,
  ...extra,
};

/// Remembers what a client was told.
class Client {
  Client(this.link) {
    link.messages.listen((m) {
      all.add(m);
      if (m['t'] == 'table') {
        table = m['table']! as Json;
        events.addAll((m['events']! as List).cast<Json>());
      }
      _news.add(null);
    });
  }

  final TableLink link;
  final all = <Json>[];
  final events = <Json>[];
  final _news = StreamController<void>.broadcast();
  Json table = {};

  List<Json> get seats => ((table['seats'] ?? []) as List).cast<Json>();
  Json seat(String name) => seats.firstWhere((s) => s['name'] == name);

  Future<void> until(bool Function() test, {String? what}) async {
    final limit = DateTime.now().add(const Duration(seconds: 15));
    while (!test()) {
      if (DateTime.now().isAfter(limit)) fail('Timed out waiting for $what');
      await Future.any([
        _news.stream.first,
        Future<void>.delayed(const Duration(milliseconds: 20)),
      ]);
    }
  }
}

Client local(TableHost host, String name) {
  final link = LocalLink(host, hello(name));
  final client = Client(link);
  link.open();
  return client;
}

void main() {
  group('room codes', () {
    test('round-trip for any address on the same network', () {
      final rng = Random(1);
      for (var i = 0; i < 2000; i++) {
        final host = '192.168.${rng.nextInt(256)}.${rng.nextInt(256)}';
        final port = RoomCode.firstPort + rng.nextInt(RoomCode.portCount);
        final code = RoomCode.encode(host, port);
        expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}$')));
        final back = RoomCode.decode(code, '192.168.7.9')!;
        expect((back.address, back.port), (host, port));
      }
    });

    test('forgive lower case, spaces and lookalikes', () {
      final code = RoomCode.encode('10.0.0.7', RoomCode.firstPort);
      expect(
        RoomCode.decode(' ${code.toLowerCase()} ', '10.0.9.9')!.address,
        '10.0.0.7',
      );
      expect(RoomCode.normalize('o1li'), '0111');
      expect(RoomCode.decode('ABC', '10.0.0.1'), isNull);
      expect(RoomCode.decode('ABCU', '10.0.0.1'), isNull);
    });
  });

  test('mobile data, VPN and public addresses are not offered', () {
    expect(isLanAddress('wlan0', '192.168.1.4'), isTrue);
    expect(isLanAddress('en0', '172.20.10.1'), isTrue);
    expect(isLanAddress('ap0', '10.42.0.1'), isTrue);
    expect(isLanAddress('rmnet_data0', '10.12.4.4'), isFalse);
    expect(isLanAddress('pdp_ip0', '10.1.1.1'), isFalse);
    expect(isLanAddress('utun3', '10.8.0.2'), isFalse);
    expect(isLanAddress('wlan0', '100.64.0.1'), isFalse);
    expect(isLanAddress('wlan0', '169.254.3.3'), isFalse);
  });

  group('at the table', () {
    late TableHost host;
    setUp(() => host = TableHost(rng: Random(5), pace: fast));
    tearDown(() => host.close('test over'));

    test(
      'only the host can change settings, add bots, kick or start',
      () async {
        final a = local(host, 'Asha');
        final b = local(host, 'Ben');
        await b.until(() => b.table.isNotEmpty);
        for (final t in ['settings', 'bot', 'kick', 'start']) {
          b.link.send({'t': t, 'cardsEach': 7, 'id': a.table['you']});
        }
        await b.until(() => b.all.where((m) => m['t'] == 'error').length == 4);
        expect(host.seats, hasLength(2));
        a.link.send({'t': 'settings', 'cardsEach': 7, 'turnSeconds': 999});
        a.link.send({'t': 'bot'});
        await a.until(() => a.seats.length == 3);
        expect(host.settings.cardsEach, 7);
        expect(host.settings.turnSeconds, 30);
      },
    );

    test('same names are told apart and long ones cut', () async {
      final a = local(host, 'Asha');
      host.join(_Sink(), {...hello('x'), 'name': 'Asha'});
      host.join(_Sink(), {...hello('y'), 'name': '  \u202e${'z' * 50}'});
      await a.until(() => a.seats.length == 3);
      expect(a.seats.map((s) => s['name']), ['Asha', 'Asha 2', 'z' * 14]);
    });

    test('refuses other versions, junk tokens and late arrivals', () async {
      local(host, 'Asha');
      final sink = _Sink();
      expect(host.join(sink, {...hello('x'), 'v': 99}), isNull);
      expect(host.join(sink, {...hello('x'), 'token': 5}), isNull);
      host.receive(host.seats.first, {'t': 'bot'});
      host.receive(host.seats.first, {'t': 'start'});
      expect(host.join(sink, hello('late')), isNull);
      expect(sink.sent.map((m) => m['t']), everyElement('refused'));
      expect(sink.sent, hasLength(3));
    });

    test('a person takes a bot seat when the table is full', () async {
      final a = local(host, 'Asha');
      for (var i = 0; i < 9; i++) {
        a.link.send({'t': 'bot'});
      }
      expect(host.seats, hasLength(8));
      local(host, 'Ben');
      expect(host.seats, hasLength(8));
      expect(host.seats.map((s) => s.name), contains('Ben'));
    });

    test('malformed moves are refused without breaking the match', () async {
      final a = local(host, 'Asha');
      a.link.send({'t': 'bot'});
      a.link.send({'t': 'start'});
      await a.until(() => a.table['dealing'] == false);
      for (final bad in <Json>[
        {'t': 'play'},
        {'t': 'play', 'cards': 'nope'},
        {
          't': 'play',
          'cards': [1, null],
        },
        {'t': 'call', 'play': 'x'},
        {'t': 'power', 'power': 'godmode'},
        {'t': 'super', 'cards': {}},
        {'t': 'throw', 'item': 4, 'target': []},
        {'t': null},
      ]) {
        a.link.send(bad);
      }
      expect(host.status, 'playing');
    });

    test('throws are rate limited, and gold is for premium players', () async {
      final a = local(host, 'Asha');
      final b = local(host, 'Ben');
      await b.until(() => b.seats.length == 2);
      final target = b.table['you'];
      a.link.send({'t': 'throw', 'item': 'goldTomato', 'target': target});
      a.link.send({'t': 'throw', 'item': 'tomato', 'target': target});
      a.link.send({'t': 'throw', 'item': 'egg', 'target': target});
      await b.until(() => b.events.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(b.events.map((e) => e['item']), ['tomato']);
    });

    test('animals act on demand, but not too often', () async {
      final a = local(host, 'Asha');
      final b = local(host, 'Ben');
      await b.until(() => b.seats.length == 2);
      a.link.send({'t': 'emote', 'emote': 'moonwalk'});
      a.link.send({'t': 'emote', 'emote': 'sweat'});
      a.link.send({'t': 'emote', 'emote': 'laugh'});
      await b.until(() => b.events.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(b.events.map((e) => e['emote']), ['sweat']);
    });

    test('a dared player whose clock runs out still plays a card', () async {
      final a = local(host, 'Asha');
      final b = local(host, 'Ben');
      await b.until(() => b.seats.length == 2);
      a.link.send({'t': 'start'});
      await b.until(() => host.status == 'playing' && b.table['clock'] != null);
      for (final p in host.game!.players) {
        p.dared = true;
      }
      for (final s in host.seats) {
        s.away = true;
      }
      a.link.send({'t': 'settings'});
      await a.until(() => a.table['status'] == 'results', what: 'the results');
    });

    test(
      'someone who stops responding is played for until they return',
      () async {
        final a = local(host, 'Asha');
        final b = local(host, 'Ben');
        await b.until(() => b.seats.length == 2);
        a.link.send({'t': 'start'});
        final seat = host.seats.firstWhere((s) => s.name == 'Ben');
        host.disconnected(seat, seat.connection!);
        await a.until(() => a.seat('Ben')['connected'] == false);
        expect(host.seats, hasLength(2));
        final back = local(host, 'Ben');
        await back.until(() => back.table['game'] != null);
        expect(back.table['you'], seat.id);
        expect(host.seats, hasLength(2));
      },
    );
  });

  test('tables of bots use every kind of power and always finish', () async {
    final used = <String>{};
    await Future.wait([
      for (var seed = 0; seed < 24; seed++)
        () async {
          final host = TableHost(rng: Random(seed), pace: fast);
          final a = local(host, 'Asha');
          await a.until(() => a.seats.length == 1);
          for (var i = 0; i < 1 + seed % 6; i++) {
            a.link.send({'t': 'bot'});
          }
          a.link.send({'t': 'start'});
          host.seats.firstWhere((s) => !s.isBot).away = true;
          for (final p in host.game!.players) {
            p.charge = 100;
          }
          await a.until(
            () => a.table['status'] == 'results',
            what: 'match $seed to finish',
          );
          used.addAll([
            for (final e in a.events)
              if (e['type'] == 'power' || e['type'] == 'super')
                e['power']! as String,
          ]);
          host.close('test over');
        }(),
    ]);
    expect(
      used,
      containsAll([
        for (final p in PowerUp.values)
          if (p != PowerUp.shield) p.name,
        for (final s in SuperPower.values)
          if (s != SuperPower.mirror) s.name,
      ]),
    );
  });

  test('five phones play a whole match over real sockets', () async {
    final host = TableHost(rng: Random(8), pace: fast);
    final server = await LanServer.start(host);
    addTearDown(() async {
      host.close('test over');
      await server.stop();
    });
    final a = local(host, 'Asha');
    final guests = <Client>[];
    for (final name in ['Ben', 'Chitra', 'Dev', 'Esha']) {
      final link = SocketLink('127.0.0.1', server.port, hello(name));
      guests.add(Client(link));
      expect(await link.open(), isTrue);
    }
    await a.until(() => a.seats.length == 5, what: 'everyone to sit');
    a.link.send({'t': 'settings', 'cardsEach': 7});
    a.link.send({'t': 'start'});

    // Nobody touches anything except Ben, who calls everything he can.
    final ben = guests.first;
    ben.link.messages.listen((m) {
      final play = ((ben.table['game'] as Json?)?['lastPlay']) as Json?;
      if (play != null && play['by'] != ben.table['you']) {
        ben.link.send({'t': 'call', 'play': play['id']});
      }
    });
    for (final s in host.seats) {
      if (s.name != 'Ben') s.away = true;
    }

    // One phone drops out and comes back by itself mid-match.
    await a.until(() => a.table['dealing'] == false, what: 'the deal');
    final chitra = host.seats.firstWhere((s) => s.name == 'Chitra');
    chitra.connection!.close();
    await a.until(
      () => a.seat('Chitra')['connected'] == false,
      what: 'Chitra to drop',
    );
    await a.until(
      () => a.seat('Chitra')['connected'] == true,
      what: 'Chitra to return',
    );
    chitra.away = true;

    await a.until(() => a.table['status'] == 'results', what: 'the results');
    await ben.until(() => ben.table['status'] == 'results');
    final results = (a.table['results']! as List).cast<Json>();
    expect(results, hasLength(5));
    expect(results.first['place'], 1);
    expect(results.first['cards'], 0);
    expect(ben.events.where((e) => e['type'] == 'call'), isNotEmpty);

    a.link.send({'t': 'leave'});
    await ben.until(() => ben.all.last['t'] == 'closed', what: 'the close');
  });

  test('the server turns away browsers and rubbish', () async {
    final host = TableHost(pace: fast);
    final server = await LanServer.start(host);
    addTearDown(server.stop);
    final url = 'ws://127.0.0.1:${server.port}/bluff';
    await expectLater(
      WebSocket.connect(url, headers: {'Origin': 'http://evil.example'}),
      throwsA(isA<WebSocketException>()),
    );
    final socket = await WebSocket.connect(url);
    socket.add('{"t":"start"}');
    await expectLater(socket, emitsDone);
    expect(host.seats, isEmpty);
  });
}

class _Sink implements Connection {
  final sent = <Json>[];
  @override
  void send(Json message) => sent.add(message);
  @override
  void close() {}
}
