import 'dart:convert';
import 'dart:io';
import 'dart:math' as m;

import 'package:flutter_test/flutter_test.dart';
import 'package:horn_kern/horn_kern.dart';
import 'package:open_horn_designer/src/modell.dart';

void main() {
  final db = ausDatenbank(Treiberdb(jsonDecode(File('assets/daten/treiberdatenbank.json').readAsStringSync())));

  double welligkeit(Json d, double f0) {
    final y = kurven(rein(d), [for (var f = f0; f < f0 * 2.1; f += .1) f]).spl;
    return y.reduce(m.max) - y.reduce(m.min);
  }

  test('Compound Horn, Bandpaesse und Doppelkammern starten bei ueblichen Treibern mit einer brauchbaren Kurve', () {
    for (final name in ['15LEX1600ND', '12NDL88ND', '18SW115ND']) {
      final drv = db.firstWhere((t) => t.name == name).drv, T = thieleSmall(drv);
      for (final t in ['ch', 'bp6s', 'bp6p', 'bp8s', 'bp8p', 'bpa', 'bpb', 'bpc', 'dbr', 'abc']) {
        expect(welligkeit(neuerEntwurf('x', t, drv), t == 'ch' ? 52 : T.fs * m.pow(.39 / T.qts, .9)), lessThan(t == 'ch' ? 9 : 4), reason: '$t mit $name');
      }
    }
  });

  test('Startmasse ersetzen nur unveraenderte Standardwerte', () {
    final drv = db.first.drv, d = neuerEntwurf('x', 'br', drv);
    d['type'] = 'bpc';
    block(d)['v1'] = 33.0;
    final vorher = jsonEncode(block(d));
    startmasse(d);
    expect(jsonEncode(block(d)), vorher);
    d['type'] = 'bpb';
    startmasse(d);
    expect(block(d)['v3'], isNot(40));
  });
}
