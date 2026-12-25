import 'package:flutter_test/flutter_test.dart';
import 'package:tacoguard/assistant.dart';
import 'package:tacoguard/law.dart';
import 'package:tacoguard/law_br.dart';
import 'package:tacoguard/models.dart';
import 'package:tacoguard/rules.dart';

/// 1.17.0: regras do Brasil (os mesmos casos do teste do GuardBox).
Shift mk(DateTime start, List<(Act, int)> parts,
    {bool close = true, bool br = true}) {
  final sh = Shift(start: start, br: br);
  var t = start;
  for (final p in parts) {
    final e = t.add(Duration(minutes: p.$2));
    sh.segments.add(Segment(act: p.$1, start: t, end: e));
    t = e;
  }
  if (close) sh.end = t;
  return sh;
}

Duration min(int m) => Duration(minutes: m);

void main() {
  // Segunda-feira, 9 de novembro de 2026, 06:00.
  final mon = DateTime(2026, 11, 9, 6);
  DateTime endOf(Shift s) => s.segments.last.end!;

  tearDown(() => rulesNotifier.value = false);

  test('5h30 de condução contínua', () {
    final a = mk(mon, [(Act.drive, 300)], close: false);
    final st = computeStatus([a], a, endOf(a));
    expect(st.br, true);
    expect(st.brk.left, min(30));
    expect(st.brk.breakNeeded, min(30));
    expect(shiftIssues([a], a, endOf(a)), isEmpty);
    final b = mk(mon, [(Act.drive, 331)]);
    expect(shiftIssues([b], b, b.end!).single, contains('5h30'));
  });

  test('pausa dividida 10 + 10 + 10 zera; martelo não conta', () {
    final parts = [
      (Act.drive, 60),
      (Act.pause, 10),
      (Act.drive, 60),
      (Act.work, 20),
      (Act.drive, 60),
      (Act.pause, 10),
      (Act.drive, 30),
    ];
    final a = mk(mon, parts);
    expect(breakState(a, a.end!).driven, min(210));
    expect(breakState(a, a.end!).breakNeeded, min(10));
    final b = mk(mon, [...parts, (Act.pause, 10)]);
    expect(breakState(b, b.end!).driven, Duration.zero);
    final c = mk(mon, [...parts, (Act.pause, 25), (Act.drive, 5)]);
    expect(breakState(c, c.end!).driven, min(5));
    // O que passou dos 30 min não fica guardado para a pausa seguinte.
    expect(breakState(c, c.end!).breakNeeded, min(30));
  });

  test('pausa antes de conduzir não adianta a seguinte', () {
    final a = mk(mon, [(Act.pause, 20), (Act.drive, 30)]);
    expect(breakState(a, a.end!).breakNeeded, min(30));
  });

  test('o dia conta condução + martelo + carga, até 10 h', () {
    final a = mk(mon, [
      (Act.drive, 300),
      (Act.pause, 31),
      (Act.load, 290),
    ], close: false);
    final st = computeStatus([a], a, endOf(a));
    expect(st.dayUsed, min(590));
    expect(st.dayDrive, min(300));
    expect(st.driveLeft, min(10));
    expect(st.nextLimit, 'dia');
    expect(st.weekWork, min(590));
    expect(shiftIssues([a], a, endOf(a)), isEmpty);
    final b = mk(mon, [(Act.drive, 300), (Act.pause, 31), (Act.load, 302)]);
    expect(shiftIssues([b], b, b.end!).single, contains('limite 10h'));
  });

  test('amplitude de 13 h, sem descanso reduzido', () {
    final a = mk(mon, [(Act.drive, 60), (Act.pause, 700)], close: false);
    final st = computeStatus([a], a, endOf(a));
    expect(st.amplitudeLimit, const Duration(hours: 13));
    expect(st.canExtendAmplitude, false);
    expect(st.driveLeft, min(20));
    expect(st.nextLimit, 'amplitude');
    final b = mk(mon, [(Act.drive, 60), (Act.pause, 721)]);
    expect(shiftIssues([b], b, b.end!).single, contains('limite 13h'));
  });

  test('descanso: 11 h seguidas por dia e 35 h por semana', () {
    expect(restKind(const Duration(hours: 10), br: true), RestKind.tooShort);
    expect(restKind(const Duration(hours: 11), br: true), RestKind.daily);
    expect(restKind(const Duration(hours: 34), br: true), RestKind.daily);
    expect(restKind(const Duration(hours: 35), br: true), RestKind.weekly);
    final a = mk(mon, [(Act.drive, 60)]);
    final b = mk(a.end!.add(const Duration(hours: 10)), [(Act.drive, 60)]);
    expect(shiftIssues([a, b], b, b.end!).single, contains('mínimo 11h'));
    final c = mk(b.end!.add(const Duration(hours: 35)), [(Act.drive, 60)]);
    expect(computeStatus([a, b, c], c, c.end!).weeklyRestDeadline,
        c.start.add(const Duration(hours: 144)));
  });

  test('cada jornada guarda as suas regras', () {
    final parts = [(Act.drive, 300)];
    final eu = mk(mon, parts, br: false);
    final br = mk(mon.add(const Duration(days: 2)), parts);
    rulesNotifier.value = true;
    expect(shiftIssues([eu, br], eu, eu.end!), isNotEmpty);
    expect(shiftIssues([eu, br], br, br.end!), isEmpty);
    expect(Shift.fromJson(br.toJson()).br, true);
    expect(Shift.fromJson(eu.toJson()).br, false);
    expect(eu.toJson().containsKey('r'), false);
  });

  test('trocar a meio não perde a condução', () {
    final a = mk(mon, [(Act.drive, 60), (Act.pause, 20), (Act.drive, 60)]);
    expect(breakState(a, a.end!).breakNeeded, min(10));
    a.br = false;
    expect(breakState(a, a.end!).driven, min(120));
    expect(breakState(a, a.end!).breakNeeded, min(30));
  });

  test('a lei e as perguntas seguem o país escolhido', () {
    expect(lawTopics, same(kLaw));
    rulesNotifier.value = true;
    expect(lawTopics, same(kLawBr));
    expect(lawAsText(), isNot(contains('561/2006')));
    final seen = <String>{};
    for (final f in kFaqBr) {
      expect(seen.add(f.q), isTrue, reason: 'repetida: ${f.q}');
      expect(f.a, isNot(contains('4h30')), reason: f.q);
      expect(faqMatch(f.q), same(f), reason: f.q);
    }
    String? q(String s) => faqMatch(s)?.q;
    expect(q('posso dividir as 11 horas'),
        'Posso dividir as 11 horas de descanso?');
    expect(q('a fila de espera para carregar conta'),
        'A espera para carregar conta como jornada?');
    expect(q('quantas horas dirigir sem parar'),
        'Quanto tempo posso dirigir sem parar?');
  });
}
