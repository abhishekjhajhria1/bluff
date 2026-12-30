import '../core/cards.dart';
import '../core/powers.dart';
import '../core/table_host.dart';

/// One player's picture of the table, as sent by the host.
class TableView {
  TableView(this.json)
    : seats = [for (final s in _list(json['seats'])) SeatView(s)],
      game = json['game'] == null ? null : GameView(json['game']! as Json),
      reveal = json['reveal'] as Json?,
      results = json['results'] == null
          ? null
          : [for (final r in _list(json['results'])) ResultRow(r)];

  final Json json;
  final List<SeatView> seats;

  /// Null in the lobby, or when this player joined after the match began.
  final GameView? game;
  final Json? reveal;
  final List<ResultRow>? results;

  String get you => json['you']! as String;
  String? get host => json['host'] as String?;
  bool get hosting => you == host;
  String get status => json['status']! as String;
  int get match => json['match']! as int;
  bool get paused => json['paused'] == true;
  bool get dealing => json['dealing'] == true;
  Settings get settings => Settings()..apply(json['settings']! as Json);
  Json? get clock => json['clock'] as Json?;

  SeatView get me => seats.firstWhere((s) => s.id == you);
  SeatView? seat(String? id) => seats.where((s) => s.id == id).firstOrNull;
  String nameOf(String? id) => id == you ? 'You' : seat(id)?.name ?? 'Someone';

  /// Whose move it is, once there's nothing left to watch.
  String? get turn =>
      status == 'playing' && !dealing && reveal == null ? game?.turn : null;
  bool get myTurn => turn == you;

  /// Whether the last play is there to be called, and not by its owner.
  bool get canCall {
    final play = game?.lastPlay;
    return status == 'playing' &&
        play != null &&
        play.by != you &&
        !dealing &&
        reveal == null &&
        (!game!.me.gagged || game!.phase == 'lastCall') &&
        game!.phase != 'over';
  }

  static Iterable<Json> _list(Object? v) => (v! as List).cast<Json>();
}

class SeatView {
  SeatView(this.json);
  final Json json;
  String get id => json['id']! as String;
  String get name => json['name']! as String;
  String get face => json['face']! as String;
  String get back => json['back']! as String;
  bool get premium => json['premium'] == true;
  bool get bot => json['bot'] == true;
  bool get connected => json['connected'] == true;
  bool get away => json['away'] == true;
}

class PlayView {
  PlayView(Json j)
    : id = j['id']! as int,
      by = j['by']! as String,
      count = j['count']! as int,
      rank = j['rank']! as String,
      seen = (j['seen']! as List).cast<CardId>();
  final int id;
  final String by;
  final int count;
  final String rank;

  /// Cards this player has peeked at.
  final List<CardId> seen;
}

class GameView {
  GameView(this._j)
    : me = MyHand(_j['me']! as Json),
      lastPlay = _j['lastPlay'] == null
          ? null
          : PlayView(_j['lastPlay']! as Json);
  final Json _j;
  final MyHand me;
  final PlayView? lastPlay;

  /// `claim`, `lastCall`, `turn` or `over`.
  String get phase => _j['phase']! as String;
  String? get turn => _j['turn'] as String?;
  String? get rank => _j['rank'] as String?;
  int get pile => _j['pile']! as int;
  bool get powersOn => _j['powersOn'] == true;
  String? get winner => _j['winner'] as String?;
  int count(String id) => (_j['counts']! as Json)[id] as int? ?? 0;
  bool frozen(String id) => (_j['frozen']! as List).contains(id);
  bool gagged(String id) => (_j['gagged']! as List).contains(id);
  bool get trapped => _j['trapped'] == true;

  /// Whether play goes clockwise.
  bool get clockwise => _j['direction'] != -1;
}

class MyHand {
  MyHand(Json j)
    : cards = (j['hand']! as List).cast<CardId>(),
      tray = {
        for (final p in PowerUp.values)
          p: (j['tray']! as Json)[p.name] as int? ?? 0,
      },
      gift = enumByName(PowerUp.values, j['gift']),
      usesLeft = j['usesLeft']! as int,
      charge = j['charge']! as int,
      superPower = enumByName(SuperPower.values, j['super'])!,
      shield = j['shield'] == true,
      mirror = j['mirror'] == true,
      gagged = j['gagged'] == true,
      dared = j['dared'] == true;
  final List<CardId> cards;
  final Map<PowerUp, int> tray;
  final PowerUp? gift;
  final int usesLeft;
  final int charge;
  final SuperPower superPower;
  final bool shield;
  final bool mirror;
  final bool gagged;
  final bool dared;

  int stock(PowerUp p) => (tray[p] ?? 0) + (gift == p ? 1 : 0);
}

class ResultRow {
  ResultRow(this.json);
  final Json json;
  String get id => json['id']! as String;
  String get name => json['name']! as String;
  String get face => json['face']! as String;
  int get place => json['place']! as int;
  int get cards => json['cards']! as int;
  int get caught => json['caught']! as int;
  int get lies => json['lies']! as int;
}
