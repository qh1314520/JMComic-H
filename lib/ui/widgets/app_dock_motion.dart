import 'dart:math' as math;
import 'dart:ui';

// GlassTabBar motion adapted from ui.mxme.cn and unzoid/liquid-glass, MIT.
// See assets/licenses/liquid-glass-LICENSE.txt for copyright and license.
class DockMotion {
  DockMotion(this.selected) {
    rest(selected);
  }
  static const height = 62.0;
  double width = 360;
  int selected;
  final _position = _Spring(), _pillWidth = _Spring(94);
  final _lift = _Spring(), _clear = _Spring(), _grow = _Spring(1);
  final _pullX = _Spring(), _pullY = _Spring(), _strain = _Spring();
  final _flex = _Flex();
  Offset? _from;
  int _pressed = 0, _over = 0;
  bool _dragged = false,
      _raised = false,
      _lowering = false,
      _arriving = false,
      _bending = false;
  double _raisedFor = 0,
      _goal = 0,
      _response = .4,
      _toX = 0,
      _toY = 0,
      _toStrain = 0;
  double get pitch => (width - 16) / 4;
  double get pillWidth => pitch + 8;
  double centre(int i) => 8 + pitch * (i + .5);
  double get x => _position.x;
  double get amount => _lift.x;
  double get opacity => _clear.x.clamp(0, 1);
  bool get held => _from != null;
  double get scaleX => math.max(.01, _grow.x + _strain.x);
  double get scaleY => math.max(.01, _grow.x - _strain.x);
  // Keep the lens and hit targets in host coordinates. Counter the host's
  // press zoom before insetting the face, retaining directional drag strain.
  double get _pressGrowth => 16 - 12 * ((height - 44) / 116).clamp(0.0, 1.0);
  double get _pressure => (_grow.x - 1) * width / _pressGrowth;
  Rect get face => Rect.fromCenter(
    center: Offset(width / 2, height / 2),
    width: (width - 16 * _pressure) / _grow.x,
    height: (height - 6 * _pressure) / _grow.x,
  );
  Offset get translation => Offset(_pullX.x * scaleX, _pullY.x * scaleY);
  Rect get selection => lens;
  Rect get lens => Rect.fromCenter(
    center: Offset(x + _flex.drift.x * _flex.width.x, height / 2),
    width: (_pillWidth.x + 16 * amount) * _flex.width.x,
    height: (height - 8 + 16 * amount) * _flex.height.x,
  );
  int tabAt(double px) {
    bool inside(int i) =>
        px >= centre(i) - pillWidth / 2 && px < centre(i) + pillWidth / 2;
    if (inside(selected)) return selected;
    for (var i = 0; i < 4; i++) {
      if (inside(i)) return i;
    }
    return ((px - 8) / pitch - .5).round().clamp(0, 3);
  }

  void layout(double next) {
    if (width == next) return;
    width = next;
    if (!held) _travel(centre(selected), .4);
    if (!_raised && opacity == 0) rest(selected);
  }

  void _travel(double target, double response) {
    _goal = target;
    _response = response;
  }

  void rest(int index) {
    selected = index;
    _travel(centre(index), .4);
    _position.reset(_goal);
    _pillWidth.reset(pillWidth);
    _lift.reset();
    _clear.reset();
    _grow.reset(1);
    _pullX.reset();
    _pullY.reset();
    _strain.reset();
    _flex.reset();
    _from = null;
    _raised = _lowering = _arriving = _bending = false;
    _raisedFor = _toX = _toY = _toStrain = 0;
  }

  void _pullTo(Offset point) {
    final from = _from;
    if (from == null) return;
    final t = ((height - 44) / 116).clamp(0.0, 1.0);
    final threshold = 6000 + 18000 * t;
    double along(double now, double start, double length) {
      final way = now - start;
      final inside = now.clamp(0, length) - start.clamp(0, length);
      return way.sign *
          math.min(
            32 / math.max(1, length),
            (way.abs() - .75 * inside.abs()) / threshold,
          );
    }

    final dx = along(point.dx, from.dx, width),
        dy = along(point.dy, from.dy, height);
    _toX = dx * width;
    _toY = dy * height;
    _toStrain = dx.abs() - dy.abs();
  }

  void press(Offset point, {Duration? timeStamp}) {
    _pressed = _over = tabAt(point.dx);
    _from = point;
    _dragged = false;
    _arriving = _lowering = false;
    _pullTo(point);
    _travel(centre(_pressed), .4);
    _raised = true;
    _raisedFor = 0;
  }

  void move(Offset point, {Duration? timeStamp}) {
    final from = _from;
    if (from == null) return;
    final way = point.dx - from.dx;
    _over = tabAt(point.dx);
    _pullTo(point);
    if (way == 0 && !_dragged) return;
    _dragged = true;
    final half = pillWidth / 2;
    _travel(
      (centre(_pressed) + way).clamp(half, math.max(half, width - half)),
      .2,
    );
  }

  int release({required bool choose}) {
    if (!held) return selected;
    _from = null;
    _toX = _toY = _toStrain = 0;
    if (choose) selected = _over;
    _travel(centre(selected), .4);
    _arriving = (x - _goal).abs() >= 8;
    _lowering = !_arriving;
    return selected;
  }

  void select(int index) {
    if (held || index == selected) return;
    selected = index;
    _travel(centre(index), .4);
  }

  bool step(double dt) {
    final active = <bool>[];
    active.add(_position.step(_goal, _response, .85, dt));
    active.add(_pillWidth.step(pillWidth, .25, 1, dt));
    if (_arriving && (x - _goal).abs() < 8) {
      _arriving = false;
      _lowering = true;
    }
    _raisedFor += dt;
    if (_lowering && _raisedFor >= .22) _raised = _lowering = false;
    final lifting = _lift.step(_raised ? 1 : 0, .25, 1, dt, 16);
    final clearing = _clear.step(_raised ? 1 : 0, _raised ? .25 : .4, 1, dt, 2);
    active.addAll([lifting, clearing]);
    final response = held ? .314 : .36, damping = held ? .625 : .6;
    active.add(
      _grow.step(
        held ? 1 + _pressGrowth / width : 1,
        response,
        damping,
        dt,
        width,
      ),
    );
    active.add(_pullX.step(_toX, response, damping, dt));
    active.add(_pullY.step(_toY, response, damping, dt));
    active.add(_strain.step(_toStrain, response, damping, dt, width));
    if (_raised || lifting || clearing || _bending) {
      _bending = _flex.step(
        dt,
        width / 2 + translation.dx + (x - width / 2) * scaleX,
        pillWidth + (_raised ? 16 : 0),
        height - 8 + (_raised ? 16 : 0),
      );
    } else {
      _flex.reset();
    }
    final moving = active.any((v) => v) || _bending || _arriving || _lowering;
    // The reference clears animated geometry once its driver stops.
    if (!moving && !held) rest(selected);
    return moving;
  }
}

class _Spring {
  _Spring([this.x = 0]);
  double x, v = 0;
  void reset([double value = 0]) {
    x = value;
    v = 0;
  }

  bool step(
    double target,
    double response,
    double damping,
    double dt, [
    double unit = 1,
  ]) {
    final omega = 2 * math.pi / response, d = x - target;
    if (damping > .9995) {
      final b = v + omega * d, e = math.exp(-omega * dt);
      x = target + (d + b * dt) * e;
      v = (v - omega * b * dt) * e;
    } else {
      final wd = omega * math.sqrt(1 - damping * damping);
      final b = (v + damping * omega * d) / wd,
          e = math.exp(-damping * omega * dt);
      final c = math.cos(wd * dt), s = math.sin(wd * dt);
      final offset = (d * c + b * s) * e;
      x = target + offset;
      v = e * wd * (b * c - d * s) - damping * omega * offset;
    }
    final scale = math.max(1, target.abs());
    if (((x - target).abs() < .0005 * scale && v.abs() < .005 * scale) ||
        ((x - target).abs() * unit < .01 && v.abs() * unit < .2)) {
      reset(target);
      return false;
    }
    return true;
  }
}

class _Flex {
  final width = _Spring(1), height = _Spring(1), drift = _Spring();
  double? _at;
  double _speed = 0, _change = 0, _since = 0;
  bool _sampled = false;
  double _w = 1, _h = 1, _x = 0, _response = .444, _damping = .56;
  void reset() {
    _at = null;
    _sampled = false;
    _speed = _change = _since = _x = 0;
    _w = _h = 1;
    width.reset(1);
    height.reset(1);
    drift.reset();
  }

  double _soft(double x, double low, double high) {
    final edge = x.clamp(low, high), tail = (high - low) / 3;
    final z = tail > 0 ? (.55 * (x - edge) / tail).clamp(-20.0, 20.0) : 0.0;
    final e = math.exp(2 * z);
    return tail > 0 ? edge + tail * (e - 1) / (e + 1) : edge;
  }

  bool step(double dt, double x, double w, double h) {
    _since += dt;
    final drawn = x + drift.x * width.x;
    if (_at == null || _since > .05 + 1e-9) {
      _sampled = false;
      _at = drawn;
      _speed = _change = _since = 0;
    } else if (_since >= .4 / 120) {
      final next = _at! + .3 * (drawn - _at!), weight = _sampled ? .3 : 1;
      final now = _speed + weight * ((next - _at!) / _since - _speed);
      _change += weight * ((now.abs() - _speed.abs()) / _since - _change);
      _speed = now;
      _at = next;
      _sampled = true;
      _since = 0;
    }
    final a = width.step(_w, _response, _damping, dt, w);
    final b = height.step(_h, _response, _damping, dt, h);
    final c = drift.step(_x, _response, _damping, dt);
    final t = ((math.min(w, h) - 37) / 33).clamp(0.0, 1.0);
    final room = 10 + 90 * t, low = .9 - .15 * t, high = 1.1 + .05 * t;
    final push = _change.abs() < .001 ? 0 : _change / (2000 + 500 * t);
    final widest = math.min(high, 1 + room / w),
        thinnest = math.max(low, 1 - room / h);
    _w = _soft(1 + push * (widest - 1), math.max(low, 1 - room / w), widest);
    _h = _soft(
      1 + push * (thinnest - 1),
      thinnest,
      math.min(high, 1 + room / h),
    );
    _x = (1 - _w) * w / 2 * (_speed < -.001 ? -1 : 1);
    _response = .444 + .056 * t;
    _damping = .56 + .34 * t;
    return a ||
        b ||
        c ||
        (_w - width.x).abs() > .0001 ||
        (_h - height.x).abs() > .0001;
  }
}
