import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'models.dart';
import 'rules.dart';
import 'theme.dart';

/// Tamanho do pop-up, em dp.
const double kPopW = 330, kPopH = 250;

/// O que cada resposta quer dizer (linha pequena embaixo do nome).
String stopHint(Act a) {
  switch (a) {
    case Act.pause:
      return brRules
          ? tr('conta para a pausa de 30 min')
          : tr('conta para a pausa de 45 min');
    case Act.work:
      return tr('outros trabalhos');
    case Act.load:
      return tr('conta como trabalho');
    default:
      return '';
  }
}

/// Os três botões da pergunta "o que é esta parada?".
/// [compact]: lado a lado, para o pop-up por cima dos outros apps, que
/// tem tamanho fixo. Sem ele: um embaixo do outro, grandes, com a
/// explicação de cada um.
class StopChoices extends StatelessWidget {
  final void Function(Act) onPick;
  final bool compact;
  const StopChoices({super.key, required this.onPick, this.compact = false});

  Widget _tile(Act a) {
    final c = TG.act(a);
    if (compact) {
      // 1.7.6: no pop-up por cima dos outros apps, responde logo no toque
      // (onTapDown). Com o caminhão a vibrar, o dedo mexe e o toque normal
      // (que espera soltar sem arrastar) às vezes não era aceito.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onPick(a),
        child: Container(
          height: 96,
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ActIcon(a, color: c, size: 32),
              const SizedBox(height: 8),
              Text(
                a == Act.load ? tr('Carga/\nDescarga') : actLabel(a),
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: c,
                    fontSize: 13,
                    height: 1.1,
                    fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      );
    }
    return Material(
      color: c.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onPick(a),
        child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  ActIcon(a, color: c, size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(actLabel(a),
                            style: TextStyle(
                                color: c,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        Text(stopHint(a),
                            style: TextStyle(
                                color: TG.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ]),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const acts = [Act.pause, Act.work, Act.load];
    if (compact) {
      return Row(children: [
        for (final a in acts)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _tile(a),
            ),
          ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in acts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _tile(a),
          ),
      ],
    );
  }
}

/// Abre e fecha o pop-up por cima dos outros apps (Google Maps etc.).
class StopPopup {
  static bool shown = false;

  static Future<bool> hasPermission() async {
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestPermission() async {
    try {
      await FlutterOverlayWindow.requestPermission();
    } catch (_) {}
  }

  static Future<void> show(Segment seg, double screenWidthDp) async {
    try {
      if (!await hasPermission()) return;
      final p = await SharedPreferences.getInstance();
      await p.setString('popup_since', fmtTime(seg.start));
      await p.setBool('popup_auto', seg.act == Act.work);
      await p.remove('popup_answer');
      await p.setString('popup_mode', 'stop');
      await p.setInt('popup_nonce', DateTime.now().millisecondsSinceEpoch);
      if (shown || SpeedPopup.shown) await SpeedPopup.close();
      if (shown) await close();
      final dpr = WidgetsBinding
          .instance.platformDispatcher.views.first.devicePixelRatio;
      await FlutterOverlayWindow.showOverlay(
        height: (kPopH * dpr).round(),
        width: (kPopW * dpr).round(),
        alignment: OverlayAlignment.topLeft,
        // 1.7.6: sem arrastar. Com arrastar ligado, o toque nos botões
        // podia ser tomado como arrasto e a escolha não era aceita.
        enableDrag: false,
        positionGravity: PositionGravity.none,
        startPosition: OverlayPosition((screenWidthDp - kPopW) / 2, 80),
        overlayTitle: 'TacoGuard',
        overlayContent: tr('Parado há 15 min: é pausa?'),
      );
      shown = true;
    } catch (_) {}
  }

  static Future<void> close() async {
    if (!shown) return;
    shown = false;
    try {
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }
}

/// 1.9.3: aviso de velocidade por cima dos outros apps (WhatsApp, YouTube,
/// Google Maps…), com o app minimizado: cartão vermelho a piscar com a
/// velocidade e a contagem dos 60 s. Não recebe toques (o toque passa para o
/// app de baixo).
const double kSpeedW = 330, kSpeedH = 176;

class SpeedPopup {
  static bool shown = false;
  static int _gen = 0;

  /// 1.14.31: enquanto o teste de Ajustes corre, o relógio do app não fecha
  /// o aviso (fechava logo, porque não há excesso).
  static DateTime? testUntil;
  static bool get testing =>
      testUntil != null && DateTime.now().isBefore(testUntil!);

  /// 1.14.23: porque o último aviso não apareceu (para o teste em Ajustes).
  static String? lastError;

  static Future<void> show({
    required int limit,
    required DateTime since,
    required double screenWidthDp,
  }) async {
    try {
      // 1.14.19: o aviso pode ter-se fechado sozinho.
      if (shown && !await FlutterOverlayWindow.isActive()) shown = false;
      if (StopPopup.shown && !await FlutterOverlayWindow.isActive()) {
        StopPopup.shown = false; // ficou marcado sem estar no ecrã
      }
      if (shown || StopPopup.shown) {
        lastError = 'já há um aviso aberto';
        return;
      }
      final g = ++_gen;
      if (!await StopPopup.hasPermission()) {
        lastError = 'sem permissão';
        return;
      }
      // 1.14.31: janela antiga ainda "ativa" mas invisível (o app acha que
      // não há aviso nenhum): fecha-a antes de abrir de novo, senão o
      // sistema não mostra nada.
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
        await Future.delayed(const Duration(milliseconds: 400));
      }
      final p = await SharedPreferences.getInstance();
      await p.setString('popup_mode', 'speed');
      await p.setInt('popup_nonce', DateTime.now().millisecondsSinceEpoch);
      await p.setInt('speed_limit', limit);
      await p.setInt('speed_since', since.millisecondsSinceEpoch);
      await p.remove('speed_kmh');
      await p.remove('speed_left');
      await p.remove('speed_left_at');
      final dpr = WidgetsBinding
          .instance.platformDispatcher.views.first.devicePixelRatio;
      await FlutterOverlayWindow.showOverlay(
        height: (kSpeedH * dpr).round(),
        width: (kSpeedW * dpr).round(),
        alignment: OverlayAlignment.topLeft,
        enableDrag: false,
        flag: OverlayFlag.clickThrough,
        positionGravity: PositionGravity.none,
        startPosition: OverlayPosition((screenWidthDp - kSpeedW) / 2, 60),
        overlayTitle: 'TacoGuard',
        overlayContent: tr('Acima de {0} km/h', [limit]),
      );
      // 1.14.19: mandaram fechar enquanto abria: fecha já.
      if (g != _gen) {
        await FlutterOverlayWindow.closeOverlay();
        lastError = 'fechado enquanto abria';
        return;
      }
      shown = true;
      lastError = null;
      await Future.delayed(const Duration(milliseconds: 500));
      if (!await FlutterOverlayWindow.isActive()) {
        shown = false;
        lastError = 'o sistema não abriu a janela';
      }
    } catch (e) {
      lastError = '$e';
    }
  }

  /// Velocidade atual para o cartão (a cada leitura do GPS).
  /// 1.9.4: manda também os segundos que faltam (a contagem não dependia
  /// mais só das preferências, que o pop-up às vezes não lia: ficava em 60).
  static void speed(double kmh, int? left, {DateTime? since}) {
    if (!shown) return;
    try {
      FlutterOverlayWindow.shareData(
          jsonEncode({'kmh': kmh.round(), 'left': left ?? 0}));
    } catch (_) {}
    // 1.14.24: também pelas preferências (a mensagem direta não chega à
    // janela reaproveitada; o aviso ficava com "--" e "!").
    _savePrefs(kmh, left, since);
  }

  static Future<void> _savePrefs(double kmh, int? left, DateTime? since) async {
    try {
      final p = await SharedPreferences.getInstance();
      // 1.14.25: a hora do início do excesso vai sempre junto (a contagem
      // do aviso caía no "!" com uma hora antiga).
      if (since != null) {
        await p.setInt('speed_since', since.millisecondsSinceEpoch);
      }
      await p.setInt('speed_kmh', kmh.round());
      await p.setInt('speed_left', left ?? 0);
      await p.setInt('speed_left_at', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  static Future<void> close() async {
    _gen++;
    final was = shown;
    shown = false;
    try {
      // 1.14.19: fecha mesmo que o app ache que não está aberto (ficava
      // preso no ecrã), desde que seja o aviso de velocidade.
      if (!was) {
        if (StopPopup.shown) return;
        final p = await SharedPreferences.getInstance();
        if (p.getString('popup_mode') != 'speed') return;
        if (!await FlutterOverlayWindow.isActive()) return;
      }
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }
}

/// Raiz da janela por cima dos outros apps: mostra o pop-up da parada ou o
/// aviso de velocidade, conforme o que o app pediu.
class OverlayRoot extends StatefulWidget {
  const OverlayRoot({super.key});
  @override
  State<OverlayRoot> createState() => _OverlayRootState();
}

class _OverlayRootState extends State<OverlayRoot> {
  String _mode = ''; // vazio = janela fechada, nada desenhado
  int _nonce = 0;
  bool _reading = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _read();
    // A janela pode ser reaproveitada de uma vez para outra: confere o modo.
    _timer = Timer.periodic(
        const Duration(milliseconds: 250), (_) => _read());
  }

  void _set(String mode, int nonce) {
    if (!mounted || (mode == _mode && nonce == _nonce)) return;
    setState(() {
      _mode = mode;
      _nonce = nonce;
    });
    SchedulerBinding.instance.scheduleForcedFrame();
  }

  /// 1.16.2: a janela é reaproveitada e às vezes reabria com o desenho
  /// parado: o aviso de velocidade mostrava o cartão antigo do martelo
  /// ("Registado ✓") em vez da contagem dos 60 s. Agora, fechada, fica
  /// vazia; aberta, garante que o desenho está ligado.
  Future<void> _read() async {
    if (_reading) return;
    _reading = true;
    try {
      var open = true;
      try {
        open = await FlutterOverlayWindow.isActive();
      } catch (_) {}
      if (!open) {
        _set('', _nonce);
        return;
      }
      if (!SchedulerBinding.instance.framesEnabled) {
        // ignore: invalid_use_of_protected_member
        SchedulerBinding.instance
            // ignore: invalid_use_of_protected_member
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final m = p.getString('popup_mode') ?? 'stop';
      final n = p.getInt('popup_nonce') ?? 0;
      _set(m, n);
    } catch (_) {
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mode.isEmpty) return const SizedBox.shrink();
    return _mode == 'speed'
        ? SpeedPopupWindow(key: ValueKey('s$_nonce'))
        : StopPopupWindow(key: ValueKey('p$_nonce'));
  }
}

class SpeedPopupWindow extends StatefulWidget {
  const SpeedPopupWindow({super.key});
  @override
  State<SpeedPopupWindow> createState() => _SpeedPopupWindowState();
}

class _SpeedPopupWindowState extends State<SpeedPopupWindow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450))
    ..repeat(reverse: true);
  int _limit = 90;
  DateTime? _since;
  int? _kmh;
  int? _left; // segundos que faltam, vindos do app
  DateTime _leftAt = DateTime.now();
  Timer? _tick;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      // 1.14.21: sem fecho automático aqui (a janela do aviso é
      // reaproveitada e, na 2.ª vez, fechava-se logo ao abrir). Quem
      // fecha é o app.
      // 1.14.24: relê tudo das preferências (janela reaproveitada).
      _load();
    });
    try {
      _sub = FlutterOverlayWindow.overlayListener.listen((e) {
        try {
          final m = jsonDecode(e.toString()) as Map;
          final v = m['kmh'];
          final l = m['left'];
          if (!mounted) return;
          setState(() {
            if (v is num) _kmh = v.round();
            if (l is num) {
              _left = l.round();
              _leftAt = DateTime.now();
            }
          });
        } catch (_) {}
      });
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final s = p.getInt('speed_since');
      final k = p.getInt('speed_kmh');
      final l = p.getInt('speed_left');
      final la = p.getInt('speed_left_at');
      if (mounted) {
        setState(() {
          _limit = p.getInt('speed_limit') ?? 90;
          _since = s == null ? null : DateTime.fromMillisecondsSinceEpoch(s);
          if (k != null) _kmh = k;
          if (l != null && la != null) {
            final at = DateTime.fromMillisecondsSinceEpoch(la);
            if (at.isAfter(_leftAt) || _left == null) {
              _left = l;
              _leftAt = at;
            }
          } else if (k == null) {
            _kmh = null; // aviso novo: ainda sem leitura
            _left = null;
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _blink.dispose();
    _tick?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Contagem: o valor que o app manda (a cada leitura do GPS), descontando
    // o tempo desde a última mensagem; sem mensagem ainda, pela hora salva.
    // 1.14.25: primeiro pela hora do início do excesso (a mesma conta do
    // app); só sem ela usa os segundos mandados.
    final secs = _since != null
        ? 60 - DateTime.now().difference(_since!).inSeconds
        : _left != null
            ? _left! - DateTime.now().difference(_leftAt).inSeconds
            : 60;
    final left = secs < 0 ? 0 : secs;
    // 1.15.2: já abaixo do limite (os 3 s antes de o aviso fechar): o
    // cartão deixa de estar vermelho e diz que voltou ao limite.
    final below = _kmh != null && _kmh! <= _limit;
    final text = below
        ? tr('Velocidade a voltar ao limite. Mantenha até {0} km/h.', [_limit])
        : left > 0
        ? tr('Acima de {0} km/h. Reduza em {1} s, senão vira infração.',
            [_limit, left])
        : tr('Excesso de velocidade a ser registado. Reduza para {0} km/h.',
            [_limit]);
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Cartão da velocidade, vermelho a piscar (igual ao da tela Hoje).
          AnimatedBuilder(
            animation: _blink,
            builder: (context, _) => Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: below
                    ? const Color(0xE6065F46)
                    : Color.lerp(const Color(0xCC7F1D1D),
                        const Color(0xFFDC2626), _blink.value),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: below
                        ? const Color(0xFF34D399)
                        : const Color(0xFFEF4444),
                    width: 2),
              ),
              child: Row(children: [
                const Icon(Icons.speed_rounded, color: Colors.white, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      below
                          ? tr('Até {0} km/h', [_limit])
                          : tr('Acima de {0} km/h', [_limit]),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_kmh == null ? '--' : '$_kmh',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          height: 1,
                          fontWeight: FontWeight.w900)),
                  const Text('km/h',
                      style: TextStyle(color: Colors.white70, fontSize: 11)),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          // Faixa com a contagem regressiva.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: TG.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: below ? TG.ok : TG.danger, width: 1.5),
            ),
            child: Row(children: [
              Text(below ? '✓' : (left > 0 ? '$left s' : '!'),
                  style: TextStyle(
                      color: below ? TG.ok : TG.danger,
                      fontSize: 22,
                      fontWeight: FontWeight.w900)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: TG.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Janela do pop-up (roda separada do app, por cima dos outros apps).
class StopPopupWindow extends StatefulWidget {
  const StopPopupWindow({super.key});
  @override
  State<StopPopupWindow> createState() => _StopPopupWindowState();
}

class _StopPopupWindowState extends State<StopPopupWindow> {
  String _since = '';
  bool _auto = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      if (mounted) {
        setState(() {
          _since = p.getString('popup_since') ?? '';
          _auto = p.getBool('popup_auto') ?? false;
        });
      }
    } catch (_) {}
  }

  Future<void> _pick(String name) async {
    if (_busy) return;
    setState(() => _busy = true);
    // 1.7.6: grava a resposta também nas preferências. O app lê a cada 5 s,
    // mesmo que a mensagem direta (shareData) não chegue.
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('popup_answer', name);
    } catch (_) {}
    try {
      await FlutterOverlayWindow.shareData(jsonEncode({'stop': name}))
          .timeout(const Duration(seconds: 1));
    } catch (_) {}
    // Dá tempo de a resposta chegar ao app antes de fechar a janela.
    await Future.delayed(const Duration(milliseconds: 250));
    try {
      await FlutterOverlayWindow.closeOverlay()
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: TG.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: TG.accent, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.pause_circle_filled_rounded,
                    color: TG.accent, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _since.isEmpty
                            ? tr('Parada detectada')
                            : _auto
                                ? tr('Martelo desde {0}', [_since])
                                : tr('Parado desde {0}', [_since]),
                        style: TextStyle(
                            color: TG.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w800),
                      ),
                      Text(
                          _busy
                              ? tr('Registado ✓')
                              : _auto
                                  ? tr('Parado há 15 min. É pausa?')
                                  : tr('O que é esta parada?'),
                          style: TextStyle(
                              color: TG.muted, fontSize: 13)),
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _pick('later'),
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.close_rounded,
                        color: TG.muted, size: 28),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            StopChoices(compact: true, onPick: (a) => _pick(a.name)),
            const SizedBox(height: 8),
            Text(
                _auto
                    ? tr('Sem resposta, continua martelo (como o tacógrafo).')
                    : tr('Sem resposta, fica "a classificar".'),
                style: TextStyle(color: TG.muted, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
