import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/detector_de_red.dart';
import '../data/disparador_sincronizacion.dart';

/// Los disparadores automáticos del sincronizador (SPEC 27).
///
/// Son cuatro, y el candado del [Sincronizador] es lo que permite que se pisen
/// sin duplicar viajes:
///
/// 1. **Arranque:** [iniciar] pide un ciclo en cuanto la app abre.
/// 2. **Tras cada escritura:** lo hacen las facades, que reciben el
///    sincronizador como `DisparadorDeSincronizacion`.
/// 3. **Al recuperar la red:** escucha [DetectorDeRed.cambios].
/// 4. **Periódico:** un `Timer.periodic` de [periodo] que **solo corre en
///    primer plano**; al pasar a segundo plano se cancela y al volver se
///    reinicia (y se pide un ciclo inmediato, porque el teléfono pudo estar
///    horas fuera).
///
/// El intervalo es inyectable para que las pruebas no esperen un minuto real;
/// el valor de producción es [periodoPorDefecto].
class SincronizacionAutomatica with WidgetsBindingObserver {
  SincronizacionAutomatica({
    required this.sincronizador,
    required this.red,
    this.periodo = periodoPorDefecto,
  });

  /// 60 s: el ciclo que el spec pide para que un dispositivo en primer plano y
  /// en línea vea los cambios de otro sin que nadie toque la app.
  static const Duration periodoPorDefecto = Duration(seconds: 60);

  final DisparadorDeSincronizacion sincronizador;
  final DetectorDeRed red;
  final Duration periodo;

  StreamSubscription<bool>? _suscripcion;
  Timer? _temporizador;
  bool _activo = false;
  bool _enPrimerPlano = true;

  bool get activo => _activo;

  /// Arranca los disparadores. Idempotente: dos llamadas no registran dos
  /// observadores ni dos temporizadores.
  void iniciar() {
    if (_activo) return;
    _activo = true;
    WidgetsBinding.instance.addObserver(this);
    _enPrimerPlano =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

    _suscripcion = red.cambios.listen((hayRed) {
      // Un `true` puede repetirse (wifi → mobile) y no pasa nada: el candado
      // del sincronizador descarta el ciclo si ya hay uno en curso.
      if (hayRed) sincronizador.solicitar();
    });

    sincronizador.solicitar();
    _reiniciarTemporizador();
  }

  /// Apaga todo. La app no lo llama en su ciclo normal —el motor vive tanto
  /// como el proceso—, pero las pruebas y un futuro logout lo necesitan.
  Future<void> detener() async {
    if (!_activo) return;
    _activo = false;
    WidgetsBinding.instance.removeObserver(this);
    // El temporizador se cancela antes del primer `await`: si no, un ciclo
    // podría dispararse mientras se espera a que la suscripción termine de
    // cerrarse.
    _temporizador?.cancel();
    _temporizador = null;
    await _suscripcion?.cancel();
    _suscripcion = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enPrimerPlano = state == AppLifecycleState.resumed;
    if (enPrimerPlano == _enPrimerPlano) return;
    _enPrimerPlano = enPrimerPlano;

    if (!enPrimerPlano) {
      _temporizador?.cancel();
      _temporizador = null;
      return;
    }

    _reiniciarTemporizador();
    // Volver de segundo plano es tan bueno como recuperar la red: el otro
    // dispositivo pudo escribir mientras esta app dormía.
    sincronizador.solicitar();
  }

  void _reiniciarTemporizador() {
    _temporizador?.cancel();
    _temporizador = null;
    if (!_enPrimerPlano) return;
    _temporizador = Timer.periodic(periodo, (_) => sincronizador.solicitar());
  }
}
