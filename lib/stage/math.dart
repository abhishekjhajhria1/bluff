import 'dart:math';

import 'package:vector_math/vector_math.dart' hide mix;

export 'package:vector_math/vector_math.dart' hide Colors, mix;

/// A value that chases [target] like a weight on a spring.
class Spring {
  Spring(this.value, {this.stiffness = 90, this.damping = 14}) : target = value;

  double value;
  double target;
  double speed = 0;
  double stiffness;
  double damping;

  void tick(double dt) {
    // Small steps keep stiff springs steady when frames are slow.
    for (var left = dt; left > 1e-6; left -= 1 / 120) {
      final h = min(left, 1 / 120);
      speed += ((target - value) * stiffness - speed * damping) * h;
      value += speed * h;
    }
  }
}

class Spring3 {
  Spring3(Vector3 at, {double stiffness = 90, double damping = 14})
    : x = Spring(at.x, stiffness: stiffness, damping: damping),
      y = Spring(at.y, stiffness: stiffness, damping: damping),
      z = Spring(at.z, stiffness: stiffness, damping: damping);

  final Spring x, y, z;

  Vector3 get value => Vector3(x.value, y.value, z.value);
  set target(Vector3 v) {
    x.target = v.x;
    y.target = v.y;
    z.target = v.z;
  }

  Vector3 get target => Vector3(x.target, y.target, z.target);

  void jump(Vector3 v) {
    for (final (s, to) in [(x, v.x), (y, v.y), (z, v.z)]) {
      s
        ..value = to
        ..target = to
        ..speed = 0;
    }
  }

  void tick(double dt) {
    x.tick(dt);
    y.tick(dt);
    z.tick(dt);
  }
}

double mix(double a, double b, double t) => a + (b - a) * t;
Vector3 mix3(Vector3 a, Vector3 b, double t) => a + (b - a) * t;

/// Runs 0 to 1 as [t] goes from [a] to [b], easing at both ends.
double ramp(double t, double a, double b) {
  final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Up and back down: 0 before [a], 1 between [b] and [c], 0 after [d].
double bump(double t, double a, double b, double c, double d) =>
    ramp(t, a, b) * (1 - ramp(t, c, d));

/// Turns [v] by [q].
Vector3 turn(Quaternion q, Vector3 v) {
  final u = Vector3(q.x, q.y, q.z);
  final t = u.cross(v) * 2.0;
  return v + t * q.w + u.cross(t);
}

/// The shortest rotation that takes direction [a] to direction [b].
Quaternion between(Vector3 a, Vector3 b) {
  final u = a.normalized(), v = b.normalized();
  final d = u.dot(v);
  if (d < -0.9999) {
    final side = (u.x.abs() < 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)).cross(
      u,
    )..normalize();
    return Quaternion(side.x, side.y, side.z, 0);
  }
  final c = u.cross(v);
  return Quaternion(c.x, c.y, c.z, 1 + d)..normalize();
}

final _x = Vector3(1, 0, 0), _y = Vector3(0, 1, 0), _z = Vector3(0, 0, 1);

/// Turn right, then nod down, then tilt, in radians.
Quaternion euler(double yaw, double pitch, double roll) =>
    Quaternion.axisAngle(_y, yaw) *
    Quaternion.axisAngle(_x, pitch) *
    Quaternion.axisAngle(_z, roll);

/// Yaw that faces a character (looking down +Z) along [d].
double yawOf(Vector3 d) => atan2(d.x, d.z);
