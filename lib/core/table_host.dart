import 'dart:async';
import 'dart:math';

import 'bot.dart';
import 'game.dart';
import 'powers.dart';
import 'throwables.dart';

typedef Json = Map<String, Object?>;

/// Bump when hosts and clients of different versions can't play together.
const protocolVersion = 2;

/// One player's line to the host: a WebSocket for guests, a direct in-memory
/// link for the person hosting.
abstract interface class Connection {
  void send(Json message);
  void close();
}

/// How long everything takes. Tests shrink these.
class Pace {
  const Pace({
    this.claimWindow = const Duration(milliseconds: 3200),
    this.lastCallWindow = const Duration(seconds: 8),
    this.revealBase = const Duration(milliseconds: 4600),
    this.revealPerCard = const Duration(milliseconds: 450),
    this.dealing = const Duration(milliseconds: 2200),
    this.botThink = const Duration(milliseconds: 1100),
    this.awayThink = const Duration(milliseconds: 1500),
    this.throwGap = const Duration(milliseconds: 600),
    this.emoteGap = const Duration(milliseconds: 1500),
    this.flourish = const Duration(milliseconds: 1500),
  });

  final Duration claimWindow;
  final Duration lastCallWindow;
  final Duration revealBase;
  final Duration revealPerCard;
  final Duration dealing;
  final Duration botThink;
  final Duration awayThink;
  final Duration throwGap;
  final Duration emoteGap;

  /// Extra time to watch a power before a bot moves on.
  final Duration flourish;
}

class Settings {
  int cardsEach = 10;
  int turnSeconds = 30;
  bool powers = true;

  static const cardChoices = [7, 10, 13];
  static const secondChoices = [15, 30, 60];

  Json toJson() => {
    'cardsEach': cardsEach,
    'turnSeconds': turnSeconds,
    'powers': powers,
  };

  void apply(Json j) {
    if (cardChoices.contains(j['cardsEach'])) {
      cardsEach = j['cardsEach']! as int;
    }
    if (secondChoices.contains(j['turnSeconds'])) {
      turnSeconds = j['turnSeconds']! as int;
    }
    if (j['powers'] is bool) powers = j['powers']! as bool;
  }
}

class Seat {
  Seat(this.id, this.name, this.face, {this.token, this.bot});

  final String id;
  String name;
  String face;
  String back = 'sunburst';
  bool premium = false;
  SuperPower superPower = SuperPower.xray;
  Map<PowerUp, int> tray = {};

  /// Secret the client proves its identity with when it reconnects.
  final String? token;
  Connection? connection;

  Bot? bot;

  /// The player's clock ran out twice, so the table plays for them.
  bool away = false;
  int timeouts = 0;
  DateTime lastThrow = DateTime(2000);
  DateTime lastEmote = DateTime(2000);

  bool get isBot => token == null;
  bool get connected => isBot || connection != null;

  /// Whether the table should make this seat's moves.
  bool get automatic => isBot || away || connection == null;
}

/// Runs one table on the hosting phone: who is seated, the clock, the bots,
/// and the [Game] itself. Clients only ever ask; this decides.
class TableHost {
  TableHost({Random? rng, this.pace = const Pace(), this.onClosed})
    : _rng = rng ?? Random.secure();

  final Pace pace;
  final Random _rng;
  final void Function()? onClosed;
  final Settings settings = Settings();
  final List<Seat> seats = [];

  Game? game;

  /// `lobby`, `playing` or `results`.
  String status = 'lobby';
  String? hostId;
  Json? _reveal;
  List<Json>? _results;
  int _match = 0;
  int _nextSeat = 1;
  int _reveals = 0;
  int _antics = 0;
  bool _flourish = false;
  bool _dealing = false;
  bool _paused = false;
  bool _closed = false;

  Timer? _clock;
  final List<Timer> _botTimers = [];
  String _clockKey = '';
  DateTime _deadline = DateTime.now();
  Duration _span = Duration.zero;

  static const _botCast = [
    ('Guddu', 'elephant'),
    ('Rosie', 'fox'),
    ('Bholu', 'bear'),
    ('Sheru', 'tiger'),
    ('Pinky', 'panda'),
    ('Magan', 'crocodile'),
    ('Bajrang', 'gorilla'),
    ('Raja', 'lion'),
  ];

  // --------------------------------------------------------------- connections

  /// Seats a new or returning player. Returns their seat, or null after
  /// telling them why not.
  Seat? join(Connection connection, Json hello) {
    Null refuse(String reason) {
      connection.send({'t': 'refused', 'reason': reason});
      connection.close();
      return null;
    }

    final token = hello['token'];
    if (_closed) return refuse('This table has closed.');
    if (hello['v'] != protocolVersion) {
      return refuse(
        'You and the host have different versions of Bluff. '
        'Update both phones and try again.',
      );
    }
    if (token is! String || token.length < 16 || token.length > 128) {
      return refuse("That didn't look like a Bluff player.");
    }

    var seat = seats.where((s) => s.token == token).firstOrNull;
    if (seat == null) {
      if (status == 'playing') {
        return refuse('A match is on. Join when it finishes.');
      }
      if (seats.length >= Game.maxPlayers) {
        final bot = seats.where((s) => s.isBot).lastOrNull;
        if (bot == null) return refuse('This table is full.');
        seats.remove(bot);
      }
      seat = Seat('s${_nextSeat++}', '', '', token: token);
      seats.add(seat);
    } else {
      // Same player on a fresh connection: the newest one wins.
      final old = seat.connection;
      seat.connection = null;
      old?.close();
    }
    seat.connection = connection;
    seat.away = false;
    seat.timeouts = 0;
    _readLook(seat, hello);
    hostId ??= seat.id;
    connection.send({'t': 'welcome', 'you': seat.id});
    _changed();
    return seat;
  }

  void _readLook(Seat seat, Json j) {
    final name = '${j['name'] ?? ''}'
        .replaceAll(
          RegExp(r'[\u0000-\u001f\u007f\u200b-\u200f\u202a-\u202e]'),
          '',
        )
        .trim();
    final base = name.isEmpty
        ? 'Player'
        : String.fromCharCodes(name.runes.take(14));
    var unique = base;
    for (var n = 2; seats.any((s) => s != seat && s.name == unique); n++) {
      unique = '$base $n';
    }
    seat.name = unique;
    seat.face = _short(j['face'], 'tiger');
    seat.back = _short(j['back'], 'sunburst');
    seat.premium = j['premium'] == true;
    seat.superPower =
        enumByName(SuperPower.values, j['super']) ?? SuperPower.xray;
    final tray = j['tray'];
    seat.tray = {
      for (final p in PowerUp.values)
        p: tray is Map && tray[p.name] is int
            ? (tray[p.name] as int).clamp(0, 99)
            : 0,
    };
  }

  static String _short(Object? v, String fallback) =>
      v is String && v.isNotEmpty && v.length <= 20 ? v : fallback;

  /// The connection dropped. Mid-match the seat is kept for them to return to.
  void disconnected(Seat seat, Connection connection) {
    if (_closed || seat.connection != connection) return;
    seat.connection = null;
    if (status == 'playing') {
      _changed();
    } else {
      _remove(seat);
    }
  }

  void _remove(Seat seat) {
    final connection = seat.connection;
    seat.connection = null;
    connection?.close();
    if (status == 'playing' && !seat.isBot) {
      // Their hand stays in the match and is played for them.
      seat.away = true;
    } else {
      seats.remove(seat);
    }
    _changed();
  }

  /// Ends the table for everyone, for example when the host leaves.
  void close(String reason) {
    if (_closed) return;
    _closed = true;
    _clock?.cancel();
    _cancelBots();
    for (final s in seats) {
      s.connection?.send({'t': 'closed', 'reason': reason});
      s.connection?.close();
      s.connection = null;
    }
    onClosed?.call();
  }

  /// Stops the clock while the hosting phone is in the background, where the
  /// app may be suspended at any moment.
  set paused(bool value) {
    if (_paused == value || _closed) return;
    _paused = value;
    if (value) {
      _clock?.cancel();
      _cancelBots();
    }
    _clockKey = '';
    _changed();
  }

  // ------------------------------------------------------------------ messages

  void receive(Seat seat, Json m) {
    if (_closed || seat.connection == null) return;
    try {
      _handle(seat, m);
    } on RuleError catch (e) {
      seat.connection?.send({'t': 'error', 'message': e.message});
    } on TypeError {
      // A malformed message from a broken or hostile client: ignore it.
      seat.connection?.send({'t': 'error', 'message': "That didn't work."});
    }
  }

  void _handle(Seat seat, Json m) {
    switch (m['t']) {
      case 'leave':
        if (seat.id == hostId) {
          close('${seat.name} closed the table.');
        } else {
          _remove(seat);
        }
        return;
      case 'throw':
        _throwAt(seat, m);
        return;
      case 'emote':
        _emote(seat, enumByName(Emote.values, m['emote']));
        return;
      case 'look':
        if (status == 'playing') return;
        _readLook(seat, m);
        _changed();
        return;
      case 'back':
        seat.away = false;
        seat.timeouts = 0;
        _changed();
        return;
      case 'settings' || 'bot' || 'kick' || 'start' || 'lobby':
        if (seat.id != hostId) {
          throw RuleError('Only the host can do that.');
        }
        _hostCommand(m);
        return;
    }

    final g = game;
    if (g == null || status != 'playing') return;
    if (_reveal != null || _dealing || _paused) {
      throw RuleError('Hang on a second.');
    }
    switch (m['t']) {
      case 'play':
        final cards = (m['cards']! as List).cast<String>();
        g.play(seat.id, cards.toList(), m['rank'] as String?);
      case 'pass':
        g.pass(seat.id);
      case 'call':
        g.call(seat.id, m['play'] as int?);
      case 'power' || 'super':
        _usePower(g, seat, m);
      default:
        return;
    }
    seat.away = false;
    seat.timeouts = 0;
    _changed();
  }

  void _usePower(Game g, Seat seat, Json m) {
    if (m['t'] == 'super') {
      g.useSuper(
        seat.id,
        target: m['target'] as String?,
        cards: ((m['cards'] ?? const []) as List).cast<String>().toList(),
      );
    } else {
      final p = enumByName(PowerUp.values, m['power']);
      if (p == null) return;
      g.usePowerUp(
        seat.id,
        p,
        target: m['target'] as String?,
        card: m['card'] as String?,
      );
    }
    _flourish = true;
  }

  void _hostCommand(Json m) {
    switch (m['t']) {
      case 'settings':
        if (status == 'lobby') settings.apply(m);
      case 'bot':
        if (status != 'lobby' || seats.length >= Game.maxPlayers) return;
        final free = _botCast.where((c) => !seats.any((s) => s.name == c.$1));
        if (free.isEmpty) return;
        // Prefer an animal that isn't at the table yet.
        final fresh = free.where((c) => !seats.any((s) => s.face == c.$2));
        final from = (fresh.isEmpty ? free : fresh).toList();
        final (name, face) = from[_rng.nextInt(from.length)];
        seats.add(
          Seat('s${_nextSeat++}', name, face)
            ..superPower = _any(SuperPower.values),
        );
      case 'kick':
        final target = seats
            .where((s) => s.id == m['id'] && s.id != hostId)
            .firstOrNull;
        if (status != 'lobby' || target == null) return;
        target.connection?.send({
          't': 'closed',
          'reason': 'The host removed you from the table.',
        });
        _remove(target);
        return;
      case 'start':
        if (status == 'playing') return;
        _start();
      case 'lobby':
        if (status != 'results') return;
        status = 'lobby';
        game = null;
        _results = null;
        _dropAbsent();
    }
    _changed();
  }

  void _throwAt(Seat from, Json m) {
    final item = enumByName(Throwable.values, m['item']);
    final to = seats.where((s) => s.id == m['target']).firstOrNull;
    if (item == null || to == null || to == from) return;
    if (item.premium && !from.premium) return;
    final now = DateTime.now();
    if (now.difference(from.lastThrow) < pace.throwGap) return;
    from.lastThrow = now;
    _broadcast([_thrown(from, to, item)]);
    // Bots sometimes throw one back.
    if (to.isBot && _rng.nextDouble() < 0.35) {
      Timer(
        Duration(milliseconds: 900 + _rng.nextInt(900)),
        () => _botThrows(to, from),
      );
    }
  }

  T _any<T>(List<T> from) => from[_rng.nextInt(from.length)];

  void _botThrows(Seat from, Seat to) {
    if (_closed || !seats.contains(to) || !seats.contains(from)) return;
    // Mostly tomatoes, so the rest stay a surprise.
    final item = _rng.nextBool()
        ? Throwable.tomato
        : _any(Throwable.values.where((t) => !t.premium).toList());
    _broadcast([_thrown(from, to, item)]);
  }

  void _emote(Seat from, Emote? emote) {
    if (emote == null || _reveal != null || _dealing) return;
    final now = DateTime.now();
    if (now.difference(from.lastEmote) < pace.emoteGap) return;
    from.lastEmote = now;
    _broadcast([_emoted(from, emote)]);
    // Moods are catching.
    final bots = seats.where((s) => s.isBot && s != from).toList();
    if (bots.isEmpty || _rng.nextDouble() > 0.4) return;
    final bot = _any(bots);
    Timer(Duration(milliseconds: 900 + _rng.nextInt(1200)), () {
      if (_closed || _reveal != null || !seats.contains(bot)) return;
      _broadcast([_emoted(bot, _any(Emote.values))]);
    });
  }

  Json _emoted(Seat from, Emote emote) => {
    'type': 'emote',
    'n': ++_antics,
    'by': from.id,
    'emote': emote.name,
  };

  /// A bot may throw something at whoever just lost a call, once everyone has
  /// seen who that was.
  void _botsHeckle(Json call) {
    final loser = _seat(call['loser']! as String);
    final bots = seats.where((s) => s.isBot && s != loser).toList();
    if (bots.isEmpty || _rng.nextDouble() > 0.45) return;
    final cards = (call['cards']! as List).length;
    Timer(
      pace.revealBase * 0.8 + pace.revealPerCard * cards,
      () => _botThrows(_any(bots), loser),
    );
  }

  Json _thrown(Seat from, Seat to, Throwable item) => {
    'type': 'throw',
    'n': ++_antics,
    'by': from.id,
    'target': to.id,
    'item': item.name,
  };

  // --------------------------------------------------------------------- match

  /// People who left mid-match keep their seat until the next one is set up.
  void _dropAbsent() => seats.removeWhere((s) => !s.connected);

  void _start() {
    _dropAbsent();
    if (seats.length < 2) throw RuleError('You need at least 2 players.');
    final order = seats.toList()..shuffle(_rng);
    // Seats go round the table in play order.
    seats
      ..clear()
      ..addAll(order);
    for (final s in seats) {
      s.away = false;
      s.timeouts = 0;
      s.bot = Bot(_rng);
    }
    game = Game(
      [
        for (final s in seats)
          Player(s.id, superPower: s.superPower, tray: s.tray),
      ],
      rng: _rng,
      powersOn: settings.powers,
      cardsEach: settings.cardsEach,
    );
    _match++;
    _results = null;
    _reveal = null;
    status = 'playing';
    _dealing = true;
    _clockKey = '';
  }

  void _finish() {
    status = 'results';
    final g = game!;
    final humans = seats.where((s) => !s.isBot).length;
    _results = [
      for (final s in g.standings())
        {
          'id': s.player.id,
          'name': _seat(s.player.id).name,
          'face': _seat(s.player.id).face,
          'place': s.place,
          'cards': s.player.hand.length,
          'caught': s.player.caught,
          'lies': s.player.liesSurvived,
          'powers': s.player.powersUsed,
          'active': s.player.actions > 0,
          'humans': humans,
        },
    ];
  }

  /// Something happened: tell everyone, then make sure the right clock runs.
  void _changed() {
    if (_closed) return;
    final g = game;
    final events = g?.takeEvents() ?? const <Json>[];
    for (final e in events) {
      if (e['type'] == 'call') {
        _reveal = {...e, 'id': ++_reveals};
        _clockKey = '';
        _botsHeckle(e);
      }
    }
    if (g != null && status == 'playing') {
      for (final s in seats) {
        s.bot?.observe(g.viewFor(s.id));
      }
    }
    if (g?.phase == Phase.over && _reveal == null && status == 'playing') {
      _finish();
    }
    _schedule();
    _broadcast(events);
  }

  void _schedule() {
    final g = game;
    if (_paused) return;
    if (g == null || status != 'playing') {
      _clock?.cancel();
      _cancelBots();
      _clockKey = '';
      return;
    }
    final Duration span;
    final void Function() onEnd;
    final String key;
    if (_dealing) {
      key = 'deal$_match';
      span = pace.dealing;
      onEnd = () => _dealing = false;
    } else if (_reveal != null) {
      key = 'reveal${_reveal!['id']}';
      final cards = (_reveal!['cards']! as List).length;
      span = pace.revealBase + pace.revealPerCard * cards;
      onEnd = () => _reveal = null;
    } else if (g.phase == Phase.turn) {
      final seat = _seat(g.turnPlayer.id);
      key = '$_match:${g.step}:${seat.automatic}';
      span = seat.automatic
          ? (seat.isBot ? pace.botThink : pace.awayThink) *
                    (0.7 + _rng.nextDouble()) +
                (_flourish ? pace.flourish : Duration.zero)
          : Duration(seconds: settings.turnSeconds);
      onEnd = () => _autoMove(seat);
    } else {
      key = '$_match:${g.step}';
      span = g.phase == Phase.lastCall ? pace.lastCallWindow : pace.claimWindow;
      onEnd = g.closeWindow;
    }
    if (key == _clockKey) return;
    _clockKey = key;
    _flourish = false;
    _clock?.cancel();
    _cancelBots();
    _span = span;
    _deadline = DateTime.now().add(span);
    _clock = Timer(span, () {
      _clockKey = '';
      onEnd();
      _changed();
    });
    if (_reveal == null &&
        (g.phase == Phase.claim || g.phase == Phase.lastCall)) {
      _botsConsiderCalling(g, span);
    }
  }

  void _botsConsiderCalling(Game g, Duration window) {
    for (final s in seats.where((s) => s.isBot)) {
      if (!s.bot!.wantsToCall(g.viewFor(s.id), s.id)) continue;
      final playId = g.lastPlay!.id;
      // Late enough that people get the first shot at it.
      _botTimers.add(
        Timer(window * (0.45 + _rng.nextDouble() * 0.45), () {
          if (_closed || _reveal != null || g.lastPlay?.id != playId) return;
          try {
            g.call(s.id, playId);
          } on RuleError {
            // Zipped up since it made up its mind.
            return;
          }
          _changed();
        }),
      );
    }
  }

  void _autoMove(Seat seat) {
    final g = game!;
    final view = g.viewFor(seat.id);
    if (!seat.isBot) {
      if (++seat.timeouts >= 2) seat.away = true;
    }
    if (seat.isBot) {
      final power = seat.bot!.wantsPower(view, seat.id);
      if (power != null) {
        try {
          // Its move comes after everyone has seen this.
          return _usePower(g, seat, power);
        } on RuleError {
          // Not now, then.
        }
      }
      if (seat.bot!.knowsLie(view)) return g.call(seat.id, g.lastPlay!.id);
    }
    final move = seat.automatic ? seat.bot!.takeTurn(view) : Bot.timeout(view);
    if (move == null) {
      g.pass(seat.id);
    } else {
      g.play(seat.id, move.cards, move.rank);
    }
  }

  Seat _seat(String id) => seats.firstWhere((s) => s.id == id);

  void _cancelBots() {
    for (final t in _botTimers) {
      t.cancel();
    }
    _botTimers.clear();
  }

  // ---------------------------------------------------------------- snapshots

  void _broadcast(List<Json> events) {
    for (final s in seats.toList()) {
      final c = s.connection;
      if (c == null) continue;
      c.send({
        't': 'table',
        'table': _snapshot(s),
        'events': [
          for (final e in events)
            if (!e.containsKey('to') || e['to'] == s.id) e,
        ],
      });
    }
  }

  /// Someone who joined during the results wasn't in the match.
  bool _seated(Seat s) => game?.players.any((p) => p.id == s.id) ?? false;

  Json _snapshot(Seat me) => {
    'you': me.id,
    'host': hostId,
    'status': status,
    'match': _match,
    'settings': settings.toJson(),
    'paused': _paused,
    'dealing': _dealing,
    'seats': [
      for (final s in seats)
        {
          'id': s.id,
          'name': s.name,
          'face': s.face,
          'back': s.back,
          'premium': s.premium,
          'bot': s.isBot,
          'connected': s.connected,
          'away': s.away,
        },
    ],
    'game': _seated(me) ? game!.viewFor(me.id) : null,
    'reveal': _reveal,
    'results': _results,
    'clock': status == 'playing'
        ? {
            'left': max(0, _deadline.difference(DateTime.now()).inMilliseconds),
            'total': _span.inMilliseconds,
            'key': _clockKey,
          }
        : null,
  };
}
