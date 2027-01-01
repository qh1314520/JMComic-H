import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RouteSample {
  int good = 0, bad = 0, ms = 0, kbps = 0, streak = 0, until = 0;
  int get score {
    final reliability = (good + 2) / (good + bad + 2);
    final latency = 1000 / (1000 + ms);
    final throughput = kbps > 0 ? kbps / (300 + kbps) : latency;
    return (100 * (.55 * reliability + .3 * latency + .15 * throughput))
        .round();
  }

  bool get cooling => until > DateTime.now().millisecondsSinceEpoch;
  List<int> encode() => [good, bad, ms, kbps, streak, until];
  void restore(List data) {
    final values = data.cast<int>();
    good = values[0];
    bad = values[1];
    ms = values[2];
    kbps = values[3];
    streak = values[4];
    until = values[5];
  }

  void record(int elapsed, bool ok, int bytes) {
    if (good + bad >= 40) {
      good ~/= 2;
      bad ~/= 2;
    }
    if (!ok) {
      bad++;
      if (++streak >= 2) until = DateTime.now().millisecondsSinceEpoch + 60000;
      return;
    }
    good++;
    streak = 0;
    until = 0;
    ms = ms == 0 ? elapsed : (ms * 2 + elapsed) ~/ 3;
    if (bytes > 0 && elapsed > 0) {
      final speed = bytes * 1000 ~/ elapsed ~/ 1024;
      kbps = kbps == 0 ? speed : (kbps * 2 + speed) ~/ 3;
    }
  }
}

class RouteBook extends ChangeNotifier {
  static final shared = RouteBook();
  final entries = <String, RouteSample>{};
  String network = '未知';
  int epoch = 0;
  bool weak = false;
  Timer? _write;
  SharedPreferences? _prefs;
  void init(SharedPreferences prefs) {
    _prefs = prefs;
    weak = prefs.getBool('network.weak') ?? false;
    try {
      final raw = jsonDecode(prefs.getString('network.routes') ?? '{}') as Map;
      for (final e in raw.entries) {
        entries[e.key] = RouteSample()..restore(e.value);
      }
    } catch (_) {
      entries.clear();
    }
  }

  void setWeak(bool value) {
    weak = value;
    _prefs?.setBool('network.weak', value);
    notifyListeners();
  }

  void links(List<ConnectivityResult> values) {
    final next = values.contains(ConnectivityResult.wifi)
        ? 'Wi-Fi'
        : values.contains(ConnectivityResult.mobile)
        ? '移动网络'
        : values.contains(ConnectivityResult.ethernet)
        ? '有线网络'
        : values.contains(ConnectivityResult.none)
        ? '离线'
        : '其他网络';
    if (next == network) return;
    network = next;
    epoch++;
    notifyListeners();
  }

  String key(String url, bool api) =>
      '$network|${api ? 'API' : 'CDN'}|${Uri.parse(url).host}';
  RouteSample? sample(String url, bool api) => entries[key(url, api)];
  void report(
    String url,
    bool api,
    int generation,
    int elapsed,
    bool success, [
    int bytes = 0,
  ]) {
    if (_prefs == null || generation != epoch || network == '离线') return;
    (entries[key(url, api)] ??= RouteSample()).record(elapsed, success, bytes);
    if (entries.length > 150) entries.remove(entries.keys.first);
    _write ??= Timer(const Duration(seconds: 2), () {
      _write = null;
      _prefs?.setString(
        'network.routes',
        jsonEncode(entries.map((k, v) => MapEntry(k, v.encode()))),
      );
      notifyListeners();
    });
  }

  int rank(String url, bool api) {
    final s = sample(url, api);
    return s == null
        ? 60
        : s.cooling
        ? -1
        : s.score;
  }
}
