part of 'stage.dart';

/// What thrown things, powers and moods look like. Like the rest of the
/// stage, none of it touches the game.
extension _Stunts on Stage {
  /// A spot [by] metres above someone's head, wherever it is right now.
  Vector3 _above(_Place p, [double by = 0]) =>
      p.actor.headNode.globalTransform.transformed3(
        Vector3(0, p.actor.crownHeight, 0),
      ) +
      Vector3(0, by, 0);

  // ------------------------------------------------------------------- throws

  void _performThrow(String by, String at, Throwable item) {
    final from = _places[by], to = _places[at];
    final mine = by == _me, atMe = at == _me;
    if (to == null) return;
    Vector3 target() => atMe
        ? _eye.value + (_look.value - _eye.value).normalized() * 0.55
        : to.actor.faceAt;
    final heavy = item == Throwable.anvil;
    // Anvils arrive from above, however they were ordered.
    from?.actor.throwAt(target() + Vector3(0, heavy ? 2.5 : 0, 0));
    final release = mine ? 0.05 : Actor.release;
    if (heavy) {
      _at(release, () {
        _sound(Sfx.fall);
        if (!atMe) to.actor.dread();
      });
      _at(release + 0.45, () {
        final node = _bits.make('anvil', size: 1.5);
        scene.add(node);
        _missiles.add(
          _Missile(
            node,
            target() + Vector3(0, 4.2, 0),
            () => atMe ? target() : _above(to),
            () => _land(node, from, to, item),
            seconds: 0.42,
            height: 0,
            spin: 0,
          ),
        );
      });
      return;
    }
    _at(release, () {
      _sound(Sfx.whoosh);
      final start = mine
          ? _eye.value + Vector3(0.5, -0.9, -0.8)
          : from?.actor.handAt ?? Stage.pileAt;
      final node = _prop(item);
      scene.add(node..scale = Vector3.all(1.5));
      final soft = item == Throwable.cloud;
      _missiles.add(
        _Missile(
          node,
          start,
          target,
          () => _land(node, from, to, item),
          seconds: soft ? 0.95 : 0.62,
          spin: soft ? 0.1 : 1,
        ),
      );
    });
  }

  void _land(Node node, _Place? from, _Place to, Throwable item) {
    node.detach();
    for (final s in switch (item) {
      Throwable.slipper => const [Sfx.thwack],
      Throwable.balloon => const [Sfx.splash],
      Throwable.rose || Throwable.crown => const [Sfx.coin],
      Throwable.duck => const [Sfx.squeak],
      Throwable.trout => const [Sfx.slap],
      Throwable.cactus => const [Sfx.boing],
      Throwable.clock => const [Sfx.warp],
      Throwable.cloud => const [Sfx.gust],
      Throwable.hive => const [Sfx.thwack, Sfx.bees],
      Throwable.anvil => const [Sfx.clang],
      _ => const [Sfx.splat],
    }) {
      _sound(s);
    }
    if (to.id == _me) {
      _shake = item == Throwable.anvil ? 0.16 : 0.05;
      _dress(to, item);
      onSplat?.call(item);
      return;
    }
    _strike(to, item);
    for (final p in _places.values) {
      if (p != to && p != from && p.id != _me && !p.actor.busy) {
        p.actor.laugh(delay: 0.1 + _rng.nextDouble() * 0.4);
      }
    }
  }

  /// Whatever [item] does to an animal's face.
  void _strike(_Place to, Throwable item) {
    final a = to.actor, face = a.faceAt;
    switch (item) {
      case Throwable.tomato || Throwable.egg || Throwable.cake:
        a.hit();
      case Throwable.goldTomato:
        a.hit();
        _bits.burst('coin', face, count: 8, size: 0.6);
      case Throwable.balloon:
        a.hit();
        _bits.burst('drop', face, count: 16, out: 1.6, up: 1.8);
      case Throwable.slipper:
        a.hit();
        _bits.burst('star', face, count: 6);
        _bounceOff(to, item);
      case Throwable.rose:
        a.hit(nice: true);
        _bits.burst('heart', face, count: 7, out: 0.4, up: 0.7, pull: -0.3);
      case Throwable.duck:
        a.wonder();
        _at(1.4, () => _sound(Sfx.squeak));
      case Throwable.crown:
        a.preen();
        _bits.burst('star', _above(to), count: 10, out: 0.7, up: 1.4, pull: 3);
      case Throwable.pie:
        a.hit();
        _bits.burst('puff', face, count: 7, out: 1.3, up: 1.2);
        _pieSlides(to);
      case Throwable.trout:
        a.slapped();
        _bits.burst('drop', face, count: 7);
        _at(0.38, () {
          _sound(Sfx.slap);
          _bits.burst('drop', a.faceAt, count: 7);
        });
        _fishSwings(to);
      case Throwable.cactus:
        a.prickled();
        _bits.burst('star', face, count: 5);
      case Throwable.clock:
        a
          ..wonder()
          ..slowFor = 5.5;
      case Throwable.cloud:
        _rain(to, 5.5);
      case Throwable.hive:
        a.swat(5.2);
        _bees(to, 5.2);
      case Throwable.anvil:
        _flatten(to);
    }
    _dress(to, item);
  }

  /// Leaves a mess on the face, or something on the head.
  void _dress(_Place p, Throwable item) {
    final a = p.actor;
    switch (item) {
      case Throwable.slipper ||
          Throwable.trout ||
          Throwable.cloud ||
          Throwable.anvil:
        return;
      case Throwable.rose:
        _wear(
          p,
          _prop(item),
          at: Vector3(0.16, 0.24, 0.10),
          turn: euler(0.5, 0.4, -0.9),
          size: 1.3,
          life: 14,
        );
      case Throwable.duck || Throwable.crown || Throwable.hive:
        final size = switch (item) {
          Throwable.duck => 1.35,
          Throwable.crown => 1.25,
          _ => 1.4,
        };
        _wear(
          p,
          _prop(item),
          at: Vector3(
            0,
            a.crownHeight + (item == Throwable.hive ? 0.075 : -0.02),
            0.01,
          ),
          turn: euler(0, 0, item == Throwable.crown ? 0.12 : 0),
          size: size,
          life: switch (item) {
            Throwable.duck => 12,
            Throwable.crown => 20,
            _ => 5.2,
          },
          hat: true,
        );
      case Throwable.clock:
        _wear(
          p,
          _prop(item),
          at: Vector3(0, a.crownHeight + 0.005, 0.10),
          turn: Quaternion.identity(),
          size: 1.5,
          life: 6,
          hat: true,
        );
      case Throwable.cactus:
        _wear(
          p,
          _prop(item),
          at: Vector3(0, 0.12, a.snout + 0.07),
          turn: euler(0, 1.25, 0),
          size: 1.05,
          life: 4.6,
        );
      default:
        final n = _props['splat']!.clone();
        _paint(n, Stage._juice[item]!, rough: 0.15);
        final muzzle = switch (p.face) {
          'crocodile' => 0.40,
          'elephant' || 'fox' => 0.24,
          _ => 0.245,
        };
        final pie = item == Throwable.pie;
        _wear(
          p,
          n,
          at: Vector3(
            pie ? 0 : (_rng.nextDouble() - 0.5) * 0.10,
            0.13 + (pie ? 0.02 : _rng.nextDouble() * 0.05),
            muzzle + (pie ? 0.02 : 0),
          ),
          turn: euler(0, 0, _rng.nextDouble() * 6),
          size: pie ? 1.9 : 1.15,
          life: item == Throwable.balloon ? 2.2 : 6,
        );
    }
  }

  void _wear(
    _Place p,
    Node n, {
    required Vector3 at,
    required Quaternion turn,
    required double size,
    required double life,
    bool hat = false,
  }) {
    n
      ..position = at
      ..rotation = turn
      ..scale = Vector3.all(size);
    p.actor.headNode.add(n);
    p.stuck.removeWhere((s) {
      if (hat && s.hat) s.node.detach();
      return hat && s.hat;
    });
    p.stuck.add((node: n, born: _time, life: life, size: size, hat: hat));
    while (p.stuck.length > 4) {
      p.stuck.removeAt(0).node.detach();
    }
  }

  void _bounceOff(_Place p, Throwable item) {
    final n = _prop(item), from = p.actor.faceAt;
    scene.add(n);
    final out = Vector3(-p.spot.x * 0.5 + 0.5, 0, -p.spot.z * 0.4);
    _bits.trick(0.8, (t) {
      n
        ..position = from + out * t + Vector3(0, 2.4 * t - 4.2 * t * t, 0)
        ..rotation = euler(t * 9, t * 14, 0)
        ..scale = Vector3.all(max(0.01, 1.4 * (1 - ramp(t, 0.55, 0.8))));
    }, nodes: [n]);
  }

  /// The tin hangs on for a moment, then slides off.
  void _pieSlides(_Place p) {
    final n = _prop(Throwable.pie);
    p.actor.headNode.add(n);
    final z = p.actor.snout + 0.05;
    _bits.trick(1.5, (t) {
      final s = max(0.0, t - 0.45);
      n
        ..position = Vector3(0, 0.13 - 0.9 * s * s, z + 0.10 * s)
        ..rotation = euler(0, -pi / 2 + 1.1 * s, 0.2)
        ..scale = Vector3.all(max(0.01, 1.35 * (1 - ramp(t, 1.2, 1.5))));
    }, nodes: [n]);
  }

  /// Held by nobody, there and back.
  void _fishSwings(_Place p) {
    final n = _prop(Throwable.trout);
    p.node.add(n);
    final z = 0.05 + p.actor.snout + 0.08;
    _bits.trick(1.25, (t) {
      final x = t < 0.30
          ? mix(0.28, -0.46, ramp(t, 0, 0.16))
          : mix(-0.46, 0.46, ramp(t, 0.32, 0.50));
      final fall = max(0.0, t - 0.55);
      n
        ..position = Vector3(
          x * (1 + fall),
          1.34 + 0.9 * fall - 4 * fall * fall,
          z,
        )
        ..rotation = euler(0, -pi / 2, 0) * euler(0.9 * x, 0, 9 * fall)
        ..scale = Vector3.all(max(0.01, 1.6 * (1 - ramp(t, 1, 1.25))));
    }, nodes: [n]);
  }

  /// Somebody's own private weather.
  void _rain(_Place p, double seconds) {
    const zap = 2.6;
    p.actor.rainedOn(seconds, zap: zap);
    final n = _prop(Throwable.cloud);
    final bolt = _bits.make('bolt', size: 1.2, shadow: false)..visible = false;
    scene
      ..add(n)
      ..add(bolt);
    final from = p.actor.faceAt;
    _at(zap, () {
      _sound(Sfx.thunder);
      _shake = 0.06;
      _bits.burst('star', _above(p), count: 9);
    });
    var due = 0.6;
    _bits.trick(seconds, (t) {
      final home = _above(p, 0.33);
      final at =
          mix3(from, home, ramp(t, 0, 0.6)) +
          Vector3(0.05 * sin(t * 2.2), 0.02 * sin(t * 3), 0);
      n
        ..position = at
        ..rotation = euler(yawOf(-p.spot), 0, 0.06 * sin(t * 2.2))
        ..scale = Vector3.all(
          max(0.01, 1.9 * (1 - ramp(t, seconds - 0.4, seconds))) *
              (1 + 0.10 * bump(t, zap - 0.4, zap - 0.05, zap, zap + 0.2)),
        );
      bolt
        ..visible = t > zap && t < zap + 0.32 && sin(t * 60) > -0.4
        ..position = _above(p, -0.03);
      while (due < min(t, seconds - 0.5)) {
        due += 0.045;
        _bits.burst(
          'drop',
          at +
              Vector3(
                (_rng.nextDouble() - 0.5) * 0.5,
                -0.08,
                (_rng.nextDouble() - 0.5) * 0.22,
              ),
          count: 1,
          out: 0.05,
          up: -0.8,
          life: 0.5,
          pull: 7,
          size: 1.5,
        );
      }
    }, nodes: [n, bolt]);
  }

  /// The tenants come out to complain.
  void _bees(_Place p, double seconds) {
    _at(2.3, () => _sound(Sfx.bees));
    for (var i = 0; i < 6; i++) {
      final bee = _bits.make('bee', shadow: false);
      scene.add(bee);
      final way = i.isEven ? 1.0 : -1.0;
      Vector3 where(double t) {
        final a = way * t * (5.2 + i * 0.5) + i * 1.05;
        final r = 0.30 + 0.07 * sin(t * 3 + i * 2);
        return p.actor.headAt +
            Vector3(
              cos(a) * r,
              0.10 + 0.16 * sin(t * 4.1 + i * 1.7),
              sin(a) * r,
            );
      }

      _bits.trick(seconds + 0.6, (t) {
        final at = where(t), ahead = where(t + 0.03) - at;
        // They fly out of the hive, and off home at the end.
        final out = ramp(t, 0, 0.4), off = ramp(t, seconds, seconds + 0.6);
        bee
          ..position =
              mix3(_above(p, 0.1), at, out) + Vector3(way * 0.8, 1.6, 0) * off
          ..rotation = euler(yawOf(ahead), 0, 0.3 * sin(t * 40))
          ..scale = Vector3.all(max(0.01, 2.3 * out * (1 - off)));
      }, nodes: [bee]);
    }
  }

  void _flatten(_Place p) {
    const off = 1.8;
    p.actor.squashed();
    _shake = 0.13;
    _hop();
    final n = _prop(Throwable.anvil);
    scene.add(n);
    _bits
      ..burst('puff', p.actor.faceAt, count: 8, out: 1.6, up: 0.6, pull: 0.4)
      ..burst('star', _above(p), count: 8, up: 2.6);
    _at(off - 0.05, () => _sound(Sfx.boing));
    var last = _above(p);
    _bits.trick(3, (t) {
      final s = t - off;
      if (s < 0) last = _above(p, -0.01);
      n
        ..position =
            last +
            (s < 0
                ? Vector3.zero()
                : Vector3(1.1 * s, 3.4 * s - 3.2 * s * s, -0.6 * s))
        ..rotation = euler(yawOf(-p.spot) + 0.4, 0, max(0, s) * -7)
        ..scale = Vector3.all(max(0.01, 1.6 * (1 - ramp(t, 2.6, 3))));
    }, nodes: [n]);
    _stars(p, 1.5, delay: off + 0.15);
  }

  /// Stars going round someone's head.
  void _stars(_Place p, double seconds, {double delay = 0}) => _at(delay, () {
    for (var i = 0; i < 4; i++) {
      final star = _bits.make('star', shadow: false);
      scene.add(star);
      _bits.trick(seconds, (t) {
        final a = t * 5 + i * pi / 2;
        star
          ..position =
              _above(p, 0.07 + 0.02 * sin(t * 6 + i)) +
              Vector3(cos(a) * 0.24, 0, sin(a) * 0.24)
          ..rotation = euler(t * 6, 0, 0)
          ..scale = Vector3.all(
            max(0.01, 1.1 * bump(t, 0, 0.2, seconds - 0.3, seconds)),
          );
      }, nodes: [star]);
    }
  });

  // ------------------------------------------------------- caught, and not

  /// The same lie gets the same reaction on every phone.
  int _pick(Json call, int of) =>
      ((call['cards']! as List).join() + (call['by']! as String)).codeUnits
          .fold(7, (a, c) => (a * 31 + c) & 0xFFFFFF) %
      of;

  void _caught(_Place? p, int how) {
    if (p == null) return;
    final a = p.actor;
    switch (how % 5) {
      case 0:
        a.guilty();
        p.ride = 1.9;
      case 1:
        a.spinOut();
        _sound(Sfx.gust);
        _stars(p, 1.5, delay: 1.7);
      case 2:
        a.inflate();
        _at(1.3, () {
          _sound(Sfx.boing);
          _bits.burst('puff', a.faceAt, count: 9, out: 1.2, up: 1, pull: 0.6);
        });
        _stars(p, 1.3, delay: 2.1);
      case 3:
        a.sinkAway();
        _at(0.1, () => _sound(Sfx.fall));
        for (final d in const [0.0, 0.4]) {
          _at(d, () => _bits.burst('drop', _above(p), count: 6, up: 1.6));
        }
      case 4:
        a.faint();
        _at(0.95, () {
          _sound(Sfx.thwack);
          _shake = 0.06;
          _hop();
          _stars(p, 2, delay: 0.1);
        });
    }
  }

  void _celebrate(_Place? p, int how, {double delay = 0}) {
    if (p == null) return;
    switch (how % 3) {
      case 0:
        p.actor.laugh(delay: delay);
      case 1:
        _at(delay, () => p.actor.dance(seconds: 3.2));
      case 2:
        _at(delay, () => p.actor.cheer(seconds: 2.8));
    }
  }

  void _regret(_Place? p, int how) {
    switch (how % 3) {
      case 0:
        p?.actor.facepalm();
      case 1:
        p?.actor.rage();
        _pound(6);
      case 2:
        p?.actor.cry();
        if (p != null) _weep(p, 3);
    }
  }

  // -------------------------------------------------------------------- moods

  void _pound(int times) {
    for (var i = 0; i < times; i++) {
      _at(0.32 + i * 0.42, () => _sound(Sfx.tap));
    }
    _at(0.32, () {
      _sound(Sfx.thwack);
      _hop();
    });
  }

  /// Tears, of the garden sprinkler kind.
  void _weep(_Place p, double seconds) {
    var due = 0.25;
    _bits.trick(seconds, (t) {
      while (due < t) {
        due += 0.06;
        final head = p.actor.headNode.globalTransform;
        for (final side in const [-1.0, 1.0]) {
          final eye = head.transformed3(Vector3(side * 0.10, 0.17, 0.24));
          final out = head.transformed3(Vector3(side * 0.40, 0.17, 0.42)) - eye;
          _bits.burst(
            'drop',
            eye,
            count: 1,
            out: 0.08,
            up: 1.3,
            pull: 6,
            life: 0.7,
            size: 1.5,
            along: out * 2.6,
          );
        }
      }
    });
  }

  void _performEmote(String by, Emote emote) {
    final p = _places[by];
    if (p == null || _callEnds > _time || _dealing) return;
    final a = p.actor;
    if (by == _me) _glimpse(emote == Emote.dance ? 4 : 3);
    switch (emote) {
      case Emote.laugh:
        a.laugh();
      case Emote.sweat:
        a.sweat(seconds: 2.8);
        for (var i = 0; i < 4; i++) {
          _at(
            0.2 + i * 0.5,
            () => _bits.burst('drop', _above(p), count: 3, up: 1.4),
          );
        }
      case Emote.wave:
        a.wave();
      case Emote.dance:
        a.dance();
        for (var i = 0; i < 8; i++) {
          _at(0.3 + i * 0.48, () {
            _sound(i.isEven ? Sfx.tap : Sfx.tick);
            if (i.isEven) {
              _bits.burst('star', _above(p), count: 3, up: 1.5, size: 0.8);
            }
          });
        }
      case Emote.cry:
        a.cry();
        _weep(p, 3);
      case Emote.rage:
        a.rage();
        _pound(5);
        for (var i = 0; i < 5; i++) {
          _at(
            0.3 + i * 0.4,
            () => _bits.burst(
              'puff',
              a.headAt + Vector3(0, 0.12, 0),
              count: 3,
              out: 1.3,
              up: 0.9,
              pull: -0.4,
              size: 0.7,
            ),
          );
        }
      case Emote.yawn:
        a.yawn();
      case Emote.kiss:
        a.kiss();
        _at(Actor.kissed, () => _blowKiss(p));
    }
  }

  /// The heart goes to whoever's turn it is, or straight at the camera.
  void _blowKiss(_Place from) {
    _sound(Sfx.squeak);
    final dear = _places[_table?.turn ?? _table?.game?.turn];
    final to = dear == null || dear == from || dear.id == _me ? null : dear;
    final heart = _bits.make('heart', shadow: false);
    scene.add(heart);
    final start = from.actor.handAt;
    _bits.trick(
      1.1,
      (t) {
        final k = ramp(t, 0, 1.1);
        final end =
            to?.actor.faceAt ??
            _eye.value + (_look.value - _eye.value).normalized() * 0.9;
        heart
          ..position =
              mix3(start, end, k) +
              Vector3(0.06 * sin(t * 9), 0.25 * sin(k * pi), 0)
          ..rotation = euler(0.5 * sin(t * 5), 0, 0.2 * sin(t * 7))
          ..scale = Vector3.all(1 + 1.6 * bump(t, 0, 0.3, 0.9, 1.1));
      },
      nodes: [heart],
      end: () {
        final at = heart.position;
        _bits.burst('heart', at, count: 7, out: 0.5, up: 0.8, pull: -0.2);
        if (to != null && !to.actor.busy) to.actor.hit(nice: true);
      },
    );
  }

  /// Turns the camera on this phone's own animal for a moment.
  void _glimpse(double seconds) {
    if (_shot != _Shot.wide && _shot != _Shot.me) return;
    _shot = _Shot.me;
    final ticket = ++_glimpses;
    _at(seconds, () {
      if (ticket == _glimpses && _shot == _Shot.me) _shot = _Shot.wide;
    });
  }

  // ------------------------------------------------------------------- powers

  void _performPower(String by, String power, String? target) {
    final from = _places[by], to = _places[target];
    final actor = from?.actor, other = to?.actor;
    final back = _table?.seat(by)?.back ?? 'sunburst';
    void toss(String from, String to, double delay) => _fly(
      Flight(
        _cards.make(back: back),
        delay: delay,
        seconds: 0.6,
        from: () => _handOf(from),
        to: () => _handOf(to),
        turnFrom: _held(from),
        turnTo: _held(to),
        height: 0.5,
        spins: 2,
        onLand: () => other?.gasp(),
      ),
    );
    switch (power) {
      case 'freeze':
        actor?.throwAt(other?.faceAt ?? Stage.pileAt);
        _sound(Sfx.freeze);
        _at(0.4, () => other?.gasp());
      case 'swap' || 'potato':
        if (target == null) return;
        actor?.throwAt(other?.faceAt ?? Stage.pileAt);
        _sound(Sfx.power);
        toss(by, target, 0.4);
        power == 'swap' ? toss(target, by, 0.52) : toss(by, target, 0.52);
      case 'wildfire':
        actor?.cheer(seconds: 1.6);
      case 'reverse':
        _sound(Sfx.gust);
        final way = (_table?.game?.clockwise ?? true) ? 1.0 : -1.0;
        for (final p in _places.values) {
          p.actor.headTurn(way);
        }
        _bits.burst(
          'star',
          Stage.pileAt + Vector3(0, 0.1, 0),
          count: 12,
          out: 2.4,
          up: 1,
          pull: 1.5,
        );
      case 'trap':
        actor?.scheme();
        _sound(Sfx.zip);
        _at(0.5, () {
          _sound(Sfx.boing);
          _hop();
        });
      case 'gag' when to != null:
        actor?.throwAt(other!.faceAt);
        to.zipFrom = _time + 1.0;
        final zip = _bits.make('zip', size: 1.5, shadow: false);
        _at(by == _me ? 0.05 : Actor.release, () {
          _sound(Sfx.whoosh);
          scene.add(zip);
          _missiles.add(
            _Missile(
              zip,
              by == _me
                  ? _eye.value + Vector3(0.5, -0.9, -0.8)
                  : actor?.handAt ?? Stage.pileAt,
              () => to.id == _me ? _handOf(to.id) : other!.faceAt,
              () {
                zip.detach();
                _sound(Sfx.zip);
                other!.gasp();
                to.zipFrom = 0;
                _settle();
              },
            ),
          );
        });
      case 'dare' when to != null:
        actor?.accuse(to.id == _me ? _eye.value : other!.faceAt);
        other?.gulp(delay: 0.5);
        _at(0.24, () {
          _sound(Sfx.thwack);
          _hop();
        });
      case 'spy':
        _sound(Sfx.warp);
        actor?.conjure();
        other?.gulp(delay: 0.6);
        final orb = _bits.make('orb');
        scene.add(orb);
        _bits.trick(2.8, (t) {
          orb
            ..position =
                (by == _me || actor == null
                    ? Stage.pileAt + Vector3(0, 0.55, 0.5)
                    : actor.toWorld(Actor.orbAt)) +
                Vector3(0, 0.02 * sin(t * 4), 0)
            ..rotation = euler(t * 2.4, 0, 0)
            ..scale = Vector3.all(
              max(0.01, (by == _me ? 1.7 : 1.2) * bump(t, 0, 0.3, 2.4, 2.8)),
            );
        }, nodes: [orb]);
        for (final d in const [0.3, 0.9, 1.5]) {
          _at(d, () => _bits.burst('star', orb.position, count: 4, size: 0.6));
        }
      case 'hole':
        _sound(Sfx.burn);
        _openHole(1.1);
        actor?.play(Stage.pileAt);
        _fly(
          Flight(
            _cards.make(back: back),
            delay: 0.3,
            seconds: 0.55,
            from: () => by == _me ? _handOf(by) : actor?.handAt ?? Stage.pileAt,
            to: () => Stage.pileAt - Vector3(0, 0.02, 0),
            turnFrom: _held(by),
            turnTo: Stage._faceDown(2),
            height: 0.35,
            spins: 2,
            sizeTo: 0.03,
          ),
        );
      case 'burp':
        _burp(by);
      case 'tornado':
        _tornado(by);
      default:
        actor?.scheme();
        _sound(Sfx.power);
    }
  }

  void _openHole(double seconds) {
    _hole.target = 1;
    _at(seconds, () => _hole.target = 0);
    for (final p in _places.values) {
      p.actor.gaze = p.actor.toOwn(Stage.pileAt);
    }
  }

  /// The hole has had a big lunch.
  void _burp(String by) {
    _busy++;
    _openHole(1.9);
    _dream.chaos = 0.6;
    _places[by]?.actor.scheme();
    _sound(Sfx.rattle);
    for (final p in _places.values) {
      if (p.id != by) p.actor.gasp(delay: 0.5);
    }
    _at(0.7, () {
      _sound(Sfx.burp);
      _shake = 0.10;
      _hop();
      _bits.burst(
        'puff',
        Stage.pileAt + Vector3(0, 0.05, 0),
        count: 14,
        out: 1.6,
        up: 2,
        pull: 1,
        size: 1.3,
      );
      for (final p in _places.values) {
        if (p.id == by) continue;
        _fly(
          Flight(
            _cards.make(back: _table?.seat(p.id)?.back ?? 'sunburst'),
            seconds: 0.75,
            from: () => Stage.pileAt,
            to: () => _handOf(p.id),
            turnFrom: Stage._faceDown(0),
            turnTo: _held(p.id),
            height: 0.9,
            spins: 3,
            sizeTo: 0.99,
            onLand: () => _sound(Sfx.card),
          ),
        );
      }
    });
    _at(2.1, () {
      _dream.chaos = 0;
      _busy--;
      _settle();
    });
  }

  /// Everybody's cards go for a ride and get off one seat later.
  void _tornado(String by) {
    const seconds = 2.8;
    _busy++;
    _sound(Sfx.gust);
    _at(1.2, () => _sound(Sfx.gust));
    _dream.chaos = 1;
    final all = _places.values.toList();
    for (final p in all) {
      p.actor.windblown(seconds);
    }
    final twister = _bits.make('twister', shadow: false);
    scene.add(twister);
    _bits.trick(seconds, (t) {
      final on = bump(t, 0, 0.5, seconds - 0.5, seconds);
      twister
        ..position =
            Stage.pileAt +
            Vector3(0.12 * sin(t * 3.1), 0, 0.12 * cos(t * 2.6)) * on
        ..rotation = euler(-t * 11, 0.06 * sin(t * 4), 0.06 * cos(t * 5))
        ..scale = Vector3(max(0.01, on), max(0.01, 1.15 * on), max(0.01, on));
    }, nodes: [twister]);
    _shake = 0.05;

    // The places are kept in table order, starting with this phone's own.
    final step = (_table?.game?.clockwise ?? true) ? 1 : -1;
    _at(0.45, () {
      for (final (i, p) in all.indexed) {
        final next = all[(i + step) % all.length];
        final n = min(5, p.id == _me ? 5 : p.cards);
        final from = _handOf(p.id), to = _handOf(next.id);
        _hold(p, 0, p.back);
        for (var k = 0; k < n; k++) {
          final card = _cards.make(back: p.back);
          scene.add(card);
          final late = k * 0.07;
          _bits.trick(seconds - 0.65, (t) {
            final s = max(0.0, t - late);
            final up = ramp(s, 0, 0.45), down = ramp(s, 1.35, 1.8);
            final a = i * 2 * pi / all.length + k * 0.35 + s * 8;
            final high = 0.45 + 0.16 * k + 0.06 * sin(s * 7 + i);
            final ring =
                Stage.pileAt +
                Vector3(
                  cos(a) * (0.30 + 0.30 * high),
                  high,
                  sin(a) * (0.30 + 0.30 * high),
                );
            card
              ..position = mix3(mix3(from, ring, up), to, down)
              ..rotation = euler(-a, s * 6 + k, s * 5)
              ..visible = s > 0 && down < 1;
          }, nodes: [card]);
        }
      }
    });
    _at(seconds, () {
      _dream.chaos = 0;
      _busy--;
      _settle();
    });
  }

  // ------------------------------------------------- what stays for a while

  /// The little flag on a booby-trapped pile, and zips on mouths.
  void _tickSigns(double dt) {
    _trapUp.tick(dt);
    final up = _trapUp.value;
    if (up > 0.02 && _flag == null) {
      scene.add(_flag = _bits.make('flag'));
    } else if (up <= 0.02 && _trapUp.target == 0 && _flag != null) {
      _flag!.detach();
      _flag = null;
    }
    _flag
      ?..position = Stage.pileAt + Vector3(0.02, 0, 0.02)
      ..rotation = euler(0.25 * sin(_time * 1.7), 0, 0.10 * sin(_time * 2.9))
      ..scale = Vector3.all(max(0.01, 1.45 * up));
    for (final p in _places.values) {
      if (p.actor.zipped && p.zip == null) {
        p.actor.headNode.add(
          p.zip = _bits.make('zip', size: 1.35, shadow: false)
            ..position = Vector3(
              0,
              p.face == 'crocodile' ? 0.06 : 0.035,
              p.actor.snout + 0.005,
            ),
        );
      } else if (!p.actor.zipped && p.zip != null) {
        p.zip!.detach();
        p.zip = null;
      }
    }
  }
}
