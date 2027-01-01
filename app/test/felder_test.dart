import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horn_kern/horn_kern.dart';
import 'package:open_horn_designer/src/beschriftung.dart';
import 'package:open_horn_designer/src/modell.dart';

/// Felder, die erst mit einem anderen Wert etwas bewirken.
final _vorher = <String, Map<String, Object>>{
  'closed.tal': {'closed.fr': 20000}, 'horn.tal': {'horn.fr': 20000}, 'od.tal': {'od.fr': 20000}, //
  for (final t in ['br', 'bp']) for (final k in ['pb', 'ph']) '$t.$k': {'$t.pb': 12, '$t.ph': 10},
  'horn.pl': {'horn.pa': 200}, 'horn.pq': {'horn.pa': 200},
  for (final t in ['th', 'od', 'horn']) ...{'$t.atc': {'$t.vtc': 5}, '$t.ap': {'$t.vtc': 5}, '$t.lp': {'$t.vtc': 5, '$t.ap': 300}},
  'od.pa': {'od.vrc': 40}, 'od.pl': {'od.vrc': 40, 'od.pa': 200}, 'od.pq': {'od.vrc': 40, 'od.pa': 200},
  'th.lrc': {'th.vrc': 20}, 'th.pa': {'th.vrc': 20}, 'th.pl': {'th.vrc': 20, 'th.pa': 150},
  'ch.atc': {'ch.vtc': 5}, 'ch.ap': {'ch.vtc': 5}, 'ch.lp': {'ch.vtc': 5, 'ch.ap': 300},
  'th.tap1': {'th.tap2': 3}, 'od.tap': {'od.segs': [for (final (s, l) in [(540, 20), (1500, 100), (3600, 120)]) {'s': s, 'l': l, 'form': 'con'}]},
  'env.raumd': {'env.raumf': 30}, 'drv.leb': {'drv.ke': .05},
};

void main() {
  final db = ausDatenbank(Treiberdb(jsonDecode(File('assets/daten/treiberdatenbank.json').readAsStringSync())));
  final drv = db.firstWhere((t) => t.name == '15LEX1600ND').drv;

  List<double> spur(Json d) {
    final r = rein(d), f = logRaster(10, 2000, 60), k = kurven(r, f, alles: true);
    return [...k.spl, ...k.z, ...k.hub, ...k.splMax, ...kompression(r, f)];
  }

  test('Jedes Eingabefeld wirkt, und bis an seine Grenzen kommt eine Kurve heraus', () {
    final ohne = <String>[], kaputt = <String>[];
    for (final t in bauformen.keys) {
      final gemeinsam = t == 'br' ? [for (final k in ['drv', 'drv2', 'env', 'amp', 'ort', 'raum', 'luft', 'warm']) ...werte[k]!] : const <Wert>[];
      for (final w in [...werte[t]!, ...gemeinsam]) {
        final d = neuerEntwurf('x', t, drv);
        for (final e in (_vorher[w.pfad] ?? const <String, Object>{}).entries) setzeWert(d, e.key, e.value);
        final a = spur(d), v = hole(d, w.pfad);
        Json mit(double x) {
          final y = kopie(d) as Json;
          setzeWert(y, w.pfad, x);
          return y;
        }

        final neu = w.pfad == 'env.iamp' ? 5.0 : ganz.contains(w.pfad.split('.').last) ? (v < w.max ? v + 1 : v - 1) : v == 0 ? w.einheit == 'cm' ? 20.0 : w.einheit == 'Ω' ? 5.0 : w.einheit == 'mH' || w.einheit == 'sH' ? .2 : w.einheit == 'mm/N' ? .01 : (w.max > 1000 ? 500.0 : w.max / 10) : v * .9;
        final b = spur(mit(neu));
        if ([for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs()].every((x) => x < 1e-6)) ohne.add('${w.pfad} $v -> $neu');
        for (final x in [w.min, w.max]) {
          if (w.pfad.contains('tap')) continue;
          try {
            if (spur(mit(x)).any((y) => !y.isFinite)) kaputt.add('${w.pfad} = $x');
            kennwerte(rein(mit(x)));
          } catch (e) {
            kaputt.add('${w.pfad} = $x: $e');
          }
        }
      }
    }
    expect(ohne, isEmpty);
    expect(kaputt, isEmpty);
  });
}
