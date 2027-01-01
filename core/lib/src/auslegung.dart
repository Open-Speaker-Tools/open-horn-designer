/// Startwerte aus Lehrbuchformeln und Aendern der Groesse.
library;

import 'dart:math' as m;

import 'entwurf.dart';
import 'text.dart';
import 'kennzahlen.dart';
import 'netzbau.dart';
import 'tabellen.dart';

const auslegbar = {
  'closed': 'Volumen fuer Qtc 0,71 (nach Small)',
  'br': 'Volumen und Abstimmung nach Margolis und Small',
  'horn': 'Exponentialhorn nach Keele, Rueckkammer gleicht den Hals aus (Leach)',
  'tl': 'Viertelwelle auf fs, Flaeche 1,25 Sd',
  'od': 'Offset-Horn, Viertelwelle auf die Zielfrequenz',
  'th': 'Tapped Horn, Viertelwelle auf die Zielfrequenz',
};

/// Entwurf auf seinen Treiber auslegen. [f]: Zielfrequenz in Hz, gebraucht von horn, od und th.
Json auslegen(Json d0, [double f = 40]) {
  final d = kopie(d0) as Json, typ = d['type'] as String, b = d[typ] as Json, c = zahl(d['env'], 'c'), rho = zahl(d['env'], 'rho');
  if (!auslegbar.containsKey(typ)) throw Fehler(meldung('Auslegen geht mit {0}, nicht mit {1}', [auslegbar.keys.join(', '), typ]));
  if (!(f >= 10 && f <= 500)) throw Fehler(meldung('Die Zielfrequenz muss zwischen 10 und 500 Hz liegen'));
  final D = ersatztreiber(d['drv']), T = thieleSmall(d['drv'], c: c, rho: rho), n = zahl(D, 'n'), S = zahl(D, 'sd') * n, vas = T.vas * n;
  double r(double x, [int stellen = 0]) => double.parse(x.toStringAsFixed(stellen));
  double vol(double x, double min) => r(m.min(3000, m.max(min, x)), 1);
  final qts = T.qts.toStringAsFixed(2).replaceFirst('.', ',');
  b.removeWhere((k, _) => const ['atc', 'ap', 'lp', 'pa', 'pl', 'pq', 'zu'].contains(k) && !(k == 'lp' && typ == 'br') || const ['od', 'th'].contains(typ) && k == 'vtc' || typ == 'th' && const ['vrc', 'lrc'].contains(k) || typ != 'od' && k == 'tal' || typ == 'closed' && k == 'lrc');
  for (final k in ['fill', 'fr', 'lrc']) if (b.containsKey(k) && typ != 'od') b[k] = 0;
  switch (typ) {
    case 'closed':
      final a = m.pow(.7071 / T.qts, 2) - 1;
      if (!(a > .05)) throw Fehler(meldung('Der Treiber hat Qts {0}. Fuer eine geschlossene Box mit Qtc 0,71 ist das zu hoch.', [qts]));
      b['vb'] = vol(vas / a, 1);
    case 'br':
      if (T.qts > .7) throw Fehler(meldung('Der Treiber hat Qts {0}. Diese Faustformel gilt nur bis etwa 0,7.', [qts]));
      b['vb'] = vol(15 * m.pow(T.qts, 2.87) * vas, 1);
      final fb = .42 * m.pow(T.qts, -.9) * T.fs, np = portEckig(b) ? b['np'] as num : m.max(1, m.min(4, n.toInt() * 2));
      b['np'] = np;
      b['d'] = r(m.sqrt(S * .3 / np * 4 / m.pi), 1);
      b['lp'] = r(portlaenge(d, fb), 1);
      while (b['lp'] > 60 && b['d'] > 4) {
        b['d'] = r(b['d'] * .9, 1);
        b['lp'] = r(portlaenge(d, fb), 1);
      }
      // Ein eckiger Port behaelt Anzahl und Breite, die gibt meist die Box vor
      if (portEckig(b)) {
        b['ph'] = r(m.pi * zahl(b, 'd') * zahl(b, 'd') / 4 / zahl(b, 'pb'), 1).clamp(1.5, 200);
        b['lp'] = r(portlaenge(d, fb), 1);
      }
      if (!(b['lp'] >= .5)) b['lp'] = .5;
    case 'horn':
      // Muendung: Umfang = Wellenlaenge im freien Raum, im kleineren Raumwinkel entsprechend kleiner
      final lam = c / f, hals = m.min(S * 1.5, m.max(S * .15, 2 * m.pi * T.fs * T.qes * vas / 1000 / c * 1e4)), mund = lam * lam / (4 * m.pi) * raumwinkel(d) / 4 * 1e4;
      if (mund <= hals) throw Fehler(meldung('Bei {0} Hz waere die Muendung kleiner als der Hals. Nimm eine tiefere Zielfrequenz.', [r(f)]));
      final l = m.log(mund / hals) * c / (4 * m.pi * f) * 100;
      b['a0'] = r(hals);
      b['vtc'] = 0;
      b['segs'] = [for (var i = 1; i < 4; i++) <String, dynamic>{'s': r(hals * m.pow(mund / hals, i / 3)), 'l': r(l / 3, 1), 'form': 'exp'}];
      final k = 2 * m.pi * f * rho * c / (hals / 1e4) - n / (zahl(D, 'cms') / 1e3 * m.pow(S / 1e4, 2));
      b['vrc'] = k > 0 ? vol(rho * c * c / k * 1000, .5) : 3000.0;
    case 'tl':
      final l = c / (4 * T.fs) * 100 - .6 * m.sqrt(S * 1.25 / m.pi);
      b['a0'] = r(S * 1.25);
      b['segs'] = [<String, dynamic>{'s': r(S * 1.25), 'l': r(l, 1), 'form': 'con'}];
    default:
      final l = c / (4 * f) * 95, a = S * .9, q = typ == 'th' ? 4 / .9 : 5 / .9;
      Json teil(double bis, double laenge) => {'s': r(a * m.pow(q, bis)), 'l': r(l * laenge, 1), 'form': 'con'};
      b['a0'] = r(a);
      if (typ == 'th') {
        b.addAll({'tap1': 1, 'tap2': 2, 'segs': [teil(.08, .08), teil(.86, .78), teil(1, .14)]});
      } else {
        b.addAll({'tap': 1, 'segs': [teil(.08, .08), teil(1, .92)]});
      }
  }
  return pruefe(d);
}

/// Ausgelegte Paraflex je Art fuer einen 18-Zoeller (18SW115ND, Sd 1210 cm²), nutzbar ab etwa 35 Hz, glatt bis 150 Hz und ohne Loch bis 200 Hz.
/// So gesucht, dass auch kein schmaler Ausloeschpunkt in den Nutzbereich faellt, den ein Rechner ohne Verluste als Nadel zeigt.
/// S1, S6, L5, S8, L6, S9, L7 und die vier Hornabschnitte (Endflaeche, Laenge), alle parabolisch.
const _paraflex = <int, (List<num>, List<(num, num)>)>{
  1: ([899, 1809, 23.5, 243, 34.5, 243, 64.4], [(802, 9.8), (2268, 27.9), (377, 10.6), (1867, 72)]),
  2: ([247, 1325, 10.8, 265, 55.7, 243, 57], [(1629, 24.6), (2762, 8.7), (555, 8.7), (1645, 85.2)]),
  3: ([272, 243, 25.1, 2085, 45.3, 265, 45.9], [(240, 8.1), (291, 76.7), (255, 13.3), (2057, 67.1)]),
  4: ([359, 272, 17.6, 686, 36.8, 1399, 11.2], [(1791, 47.6), (428, 9.9), (465, 89.6), (2245, 8.6)]),
};

/// Startmasse der Paraflex [art] (1 bis 4) fuer die Membranflaeche [sd] (cm², alle Treiber zusammen).
/// Die Laengen bestimmen die Abstimmung und bleiben, die Flaechen wachsen mit der Membran.
Json paraflexStart(int art, double sd) {
  final ([s1, s6, l5, s8, l6, s9, l7], segs) = _paraflex[art]!;
  double f(num x) => m.max(1, double.parse((x * sd / 1210).toStringAsFixed(0)));
  return {
    'a0': f(s1), 'art': art, 's6': f(s6), 'l5': l5, 's8': f(s8), 'l6': l6, 's9': f(s9), 'l7': l7, //
    'segs': [for (final (s, l) in segs) <String, dynamic>{'s': f(s), 'l': l, 'form': 'par'}],
  };
}

/// Startmasse, mit denen die erste Kurve schon brauchbar aussieht. Gesucht an sieben Treibern von 8 bis 21 Zoll:
/// moeglichst glatt ueber gut eine Oktave ab der Abstimmung eines Bassreflex mit demselben Treiber.
/// Volumen als Vielfaches von Vas Qts², dann die Abstimmungen der Kanaele als Vielfaches davon.
const _startKammern = <String, (List<double>, List<double>)>{
  'bp6s': ([4.122, 3.202], [1.567, 1.036]),
  'bp6p': ([2.017, 12.51], [1.927, .82]),
  'bp8s': ([1.867, 2.666, 4.376], [2.889, .965, 1.708]),
  'bp8p': ([4.306, 2.151, 6.713], [.852, 2.416, 1.634]),
  'bpa': ([3.487, 5.644], [1.658, .671, .941]),
  'bpb': ([2.045, 5.857, 7.454], [1.831, 1.341]),
  'bpc': ([7.259, 2.137, 7.55], [1.011, 1.94, 1.53]),
  'dbr': ([3.313, 3.726], [2.534, 1.174]),
  'abc': ([8.86, 1.998], [.905, 1.146, 1.483]),
};

/// Masse fuer einen neuen Entwurf mit diesem Treiber. null: Die Standardwerte der Bauform passen schon.
Json? startGehaeuse(Json d) {
  final typ = d['type'] as String, c = zahl(d['env'], 'c');
  final D = ersatztreiber(d['drv']), T = thieleSmall(d['drv'], c: c, rho: zahl(d['env'], 'rho')), n = zahl(D, 'n'), S = zahl(D, 'sd') * n;
  double r(num x, [int stellen = 0]) => double.parse(x.toStringAsFixed(stellen));
  if (typ == 'ch') {
    Json teil(double s, double l) => {'s': r(s * S), 'l': l, 'form': 'con'};
    return {'a0': r(.79 * S), 'vrc': m.max(.5, r(.143 * S, 1)), 'a5': r(.56 * S), 'segs': [teil(.795, 70), teil(3.58, 51)], 'segs2': [teil(1.41, 77)]};
  }
  final p = _startKammern[typ];
  if (p == null) return null;
  final q = T.qts.clamp(.2, .6), v0 = T.vas * n * q * q, f0 = T.fs * m.pow(.39 / q, .9), ports = familie[typ]!.$2, b = <String, dynamic>{};
  for (final (i, k) in kammern(typ).indexed) b['v$k'] = r((p.$1[i] * v0).clamp(.5, 3000), 1);
  for (final (i, k) in (ports.keys.toList()..sort()).indexed) {
    final (von, _, ek) = ports[k]!;
    final w = 2 * m.pi * p.$2[i] * f0;
    // Helmholtz-Abstimmung: erst die Flaeche waehlen, zu lange oder zu kurze Kanaele bekommen eine andere
    var a = (k == 2 ? .2 : .3) * S / 1e4;
    double l() => (a / (b['v$von'] / 1000) * m.pow(c / w, 2) - (ek > 0 ? ek : 1.46) * m.sqrt(a / m.pi)) * 100;
    while (l() > 60 && a > .1 * S / 1e4) a *= .93;
    while (l() < 3 && a < .47 * S / 1e4) a *= 1.07;
    b['a$k'] = m.max(1.0, r(a * 1e4));
    b['l$k'] = r(l().clamp(1, 300), 1);
  }
  return b;
}

final _laenge = RegExp(r'^(l\d|lrc|lp|pl|pb|ph|tal|d|ls|ll|le)$'), _flaeche = RegExp(r'^(a\d|ap|pa|atc|s\d|ss|sl|sm|sp)$'), _volumen = RegExp(r'^(v\d|vb|vr|vf|vrc|vtc|vc)$');

/// Alle Laengen mal [k], Flaechen mal k², Volumen mal k³. Der Treiber bleibt.
Json skaliere(Json d0, double k) {
  if (!(k >= .1 && k <= 10)) throw Fehler(meldung('Der Faktor muss zwischen 0,1 und 10 liegen'));
  final d = kopie(d0) as Json, b = d[d['type']] as Json;
  double r(num x) => double.parse(x.toStringAsPrecision(5));
  for (final e in b.entries.toList()) {
    if (e.value case final num v) {
      if (_laenge.hasMatch(e.key)) b[e.key] = r(v * k);
      if (_flaeche.hasMatch(e.key)) b[e.key] = r(v * k * k);
      if (_volumen.hasMatch(e.key)) b[e.key] = r(v * k * k * k);
    }
  }
  for (final s in [...(b['segs'] ?? const []) as List, ...(b['segs2'] ?? const []) as List]) {
    s['l'] = r(s['l'] * k);
    s['s'] = r(s['s'] * k * k);
    if (s['von'] != null) s['von'] = r(s['von'] * k * k);
  }
  return pruefe(d);
}

/// Luft (L) in einem Kegelstumpf mit Durchmessern [d1], [d2] und Hoehe [h] in cm, z. B. vor der Membran.
double kegelstumpf(double d1, double d2, double h) => m.pi * h / 12 * (d1 * d1 + d1 * d2 + d2 * d2) / 1000;
