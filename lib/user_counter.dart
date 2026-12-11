import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1.15.0: contador de usuários (fim dos Ajustes).
///
/// Cada aparelho tem um ID aleatório e anônimo (32 letras/números). Uma vez
/// por dia o app grava no Firestore só: o ID, a versão do app, o idioma e a
/// data do último uso. Nada de nome, matrícula, jornadas ou localização.
///
/// O número mostrado é contado no servidor (consulta de contagem do
/// Firestore): total de aparelhos e ativos nos últimos 30 dias.
///
/// Projeto e chave vêm dos segredos FIREBASE_PROJECT e FIREBASE_KEY do
/// GitHub (--dart-define na compilação). Sem eles o contador fica desligado.
class UserCounter {
  static const _project = String.fromEnvironment('FIREBASE_PROJECT');
  static const _key = String.fromEnvironment('FIREBASE_KEY');
  static const _col = 'users';

  static bool get enabled => _project.isNotEmpty && _key.isNotEmpty;

  static String get _base =>
      'https://firestore.googleapis.com/v1/projects/$_project/databases/(default)/documents';

  static Future<String> _id(SharedPreferences p) async {
    var id = p.getString('uc_id') ?? '';
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await p.setString('uc_id', id);
    }
    return id;
  }

  /// Avisa o servidor que este aparelho usou o app hoje (no máx. 1x por dia).
  static Future<void> ping({String lang = ''}) async {
    if (!enabled) return;
    try {
      final p = await SharedPreferences.getInstance();
      final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
      if (p.getString('uc_day') == today) return;
      final id = await _id(p);
      final ver = (await PackageInfo.fromPlatform()).version;
      final uri = Uri.parse('$_base/$_col/$id').replace(queryParameters: {
        'key': _key,
        'updateMask.fieldPaths': ['lastSeen', 'version', 'lang'],
      });
      final r = await http
          .patch(uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'fields': {
                  'lastSeen': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
                  'version': {'stringValue': ver},
                  'lang': {'stringValue': lang},
                }
              }))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) await p.setString('uc_day', today);
    } catch (_) {}
  }

  static Future<int?> _count({DateTime? since}) async {
    final q = <String, dynamic>{
      'from': [
        {'collectionId': _col}
      ],
    };
    if (since != null) {
      q['where'] = {
        'fieldFilter': {
          'field': {'fieldPath': 'lastSeen'},
          'op': 'GREATER_THAN_OR_EQUAL',
          'value': {'timestampValue': since.toUtc().toIso8601String()},
        }
      };
    }
    final r = await http
        .post(Uri.parse('$_base:runAggregationQuery?key=$_key'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'structuredAggregationQuery': {
                'structuredQuery': q,
                'aggregations': [
                  {'alias': 'n', 'count': {}}
                ],
              }
            }))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final list = jsonDecode(r.body) as List;
    for (final e in list) {
      final v = e?['result']?['aggregateFields']?['n']?['integerValue'];
      if (v != null) return int.tryParse('$v');
    }
    return null;
  }

  /// (total, ativos 30 dias, fromCache). Sem internet devolve o último valor.
  static Future<(int?, int?, bool)> counts() async {
    final p = await SharedPreferences.getInstance();
    if (enabled) {
      try {
        final total = await _count();
        final active = await _count(
            since: DateTime.now().subtract(const Duration(days: 30)));
        if (total != null) {
          await p.setInt('uc_total', total);
          if (active != null) await p.setInt('uc_active', active);
          return (total, active, false);
        }
      } catch (_) {}
    }
    return (p.getInt('uc_total'), p.getInt('uc_active'), true);
  }
}
