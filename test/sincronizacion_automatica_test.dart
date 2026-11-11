import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/detector_de_red.dart';
import 'package:pedidos_apartados_app/data/disparador_sincronizacion.dart';
import 'package:pedidos_apartados_app/services/sincronizacion_automatica.dart';

class _RedFalsa implements DetectorDeRed {
  bool hay = true;
  final _cambios = StreamController<bool>.broadcast();

  void emitir(bool valor) {
    hay = valor;
    _cambios.add(valor);
  }

  @override
  Future<bool> hayRed() async => hay;

  @override
  Stream<bool> get cambios => _cambios.stream;
}

class _DisparadorFalso implements DisparadorDeSincronizacion {
  int llamadas = 0;

  @override
  void solicitar() => llamadas++;
}

/// Estos tests no usan `testWidgets` a propósito: el doble de `testWidgets`
/// (fake async propio) más un `StreamController` abierto dejaban el teardown
/// colgado. Con [fakeAsync] el reloj y las microtareas se manejan a mano y el
/// test termina limpio.
void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  late _RedFalsa red;
  late _DisparadorFalso disparador;
  late SincronizacionAutomatica automatica;

  setUp(() {
    red = _RedFalsa();
    disparador = _DisparadorFalso();
    automatica = SincronizacionAutomatica(
      sincronizador: disparador,
      red: red,
      periodo: const Duration(seconds: 5),
    );
  });

  tearDown(() async {
    await automatica.detener();
    await red._cambios.close();
  });

  void correr(void Function(FakeAsync async) cuerpo) {
    fakeAsync((async) {
      automatica.iniciar();
      cuerpo(async);
      async.flushMicrotasks();
    });
  }

  group('sincronización automática', () {
    test('al arrancar pide un ciclo', () {
      fakeAsync((async) {
        automatica.iniciar();
        expect(disparador.llamadas, 1);
        async.flushMicrotasks();
      });
    });

    test('el temporizador corre cada período', () {
      correr((async) {
        async.elapse(const Duration(seconds: 5));
        expect(disparador.llamadas, 2);
        async.elapse(const Duration(seconds: 10));
        expect(disparador.llamadas, 4);
      });
    });

    test('recuperar la red dispara y perderla no', () {
      correr((async) {
        red.emitir(false);
        async.flushMicrotasks();
        expect(disparador.llamadas, 1, reason: 'perder red no sincroniza');

        red.emitir(true);
        async.flushMicrotasks();
        expect(disparador.llamadas, 2, reason: 'recuperarla sí');
      });
    });

    test('en segundo plano el temporizador se apaga y al volver se reanuda', () {
      correr((async) {
        automatica.didChangeAppLifecycleState(AppLifecycleState.paused);
        async.elapse(const Duration(seconds: 20));
        expect(disparador.llamadas, 1, reason: 'en pausa no corre');

        automatica.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(disparador.llamadas, 2, reason: 'volver pide un ciclo ya');

        async.elapse(const Duration(seconds: 5));
        expect(disparador.llamadas, 3, reason: 'y el temporizador vuelve');
      });
    });

    test('detener apaga el temporizador y la escucha', () {
      correr((async) {
        automatica.detener();
        async.elapse(const Duration(seconds: 20));
        red.emitir(true);
        async.flushMicrotasks();
        expect(disparador.llamadas, 1, reason: 'solo el del arranque');
      });
    });

    test('iniciar dos veces no duplica nada', () {
      correr((async) {
        automatica.iniciar();
        async.elapse(const Duration(seconds: 5));
        expect(disparador.llamadas, 2, reason: '1 arranque + 1 temporizador');
      });
    });
  });
}
