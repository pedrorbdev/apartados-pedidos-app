import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/imagen_firmada.dart';
import 'package:pedidos_apartados_app/widgets/imagen_miniatura_io.dart';
import 'package:pedidos_apartados_app/widgets/ruta_imagen.dart';

/// SPEC 22 §9.3. La firma sin Supabase: la costura de
/// [configurarFirmasDePrueba] reemplaza al cliente (que no existe sin
/// `--dart-define`) y a `DateTime.now` —que bajo el reloj falso de las pruebas
/// no corre—, y con eso se puede afirmar cuántas veces se pide una firma.
///
/// La caché es global, así que cada prueba la vacía y restaura el
/// comportamiento real en su `tearDown`, o la siguiente heredaría firmas y
/// reloj.
void main() {
  tearDown(() {
    limpiarFirmas();
    configurarFirmasDePrueba();
  });

  group('imágenes firmadas', () {
    test('esRutaDeObjeto y esRutaLocal distinguen las tres formas de la tabla '
        'de 6.1', () {
      // Ruta de objeto: la que guarda la columna con el bucket privado.
      expect(esRutaDeObjeto('manualidades/1.jpg'), isTrue);
      expect(esRutaLocal('manualidades/1.jpg'), isFalse);

      // Ruta local: la que devuelve `image_picker`.
      final local = '/data/user/0/com.example.pedidos/cache/foto.jpg';
      expect(esRutaLocal(local), isTrue);
      expect(esRutaDeObjeto(local), isFalse);

      // URL heredada pública: sale como local, a propósito (6.1), para que la
      // ventana entre la app nueva y la migración de la columna sea un trabajo
      // sin foto y no una foto que no carga.
      final heredada =
          'https://proyecto.supabase.co/storage/v1/object/public/'
          'manualidades/1.jpg';
      expect(esRutaLocal(heredada), isTrue);
      expect(esRutaDeObjeto(heredada), isFalse);
    });

    test('la caché no pide una segunda firma mientras la anterior está '
        'vigente', () async {
      final t0 = DateTime(2026, 10, 6, 12, 0);
      var llamadas = 0;
      configurarFirmasDePrueba(
        firmador: (ruta) async {
          llamadas++;
          return 'https://firma/$ruta';
        },
        reloj: () => t0,
      );

      final url1 = await urlFirmada('manualidades/1.jpg');
      final url2 = await urlFirmada('manualidades/1.jpg');

      expect(url1, 'https://firma/manualidades/1.jpg');
      expect(url2, url1);
      expect(llamadas, 1);
    });

    test('la caché sí pide otra cuando venció, con un minuto de margen', () async {
      var ahora = DateTime(2026, 10, 6, 12, 0);
      var llamadas = 0;
      configurarFirmasDePrueba(
        firmador: (ruta) async {
          llamadas++;
          return 'https://firma/$ruta';
        },
        reloj: () => ahora,
      );

      await urlFirmada('manualidades/2.jpg');
      expect(llamadas, 1);

      // A los 58 minutos la firma sigue vigente: no se repide.
      ahora = ahora.add(const Duration(minutes: 58));
      await urlFirmada('manualidades/2.jpg');
      expect(llamadas, 1);

      // A los 59 minutos —la hora menos el minuto de margen— caducó y se
      // repide.
      ahora = ahora.add(const Duration(minutes: 1));
      await urlFirmada('manualidades/2.jpg');
      expect(llamadas, 2);
    });

    testWidgets('dos widgets con la misma ruta comparten un solo viaje', (
      tester,
    ) async {
      final puerta = Completer<String?>();
      var llamadas = 0;
      configurarFirmasDePrueba(
        firmador: (ruta) {
          llamadas++;
          return puerta.future;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              spacing: 4,
              children: [
                ImagenMiniatura(ruta: 'manualidades/1.jpg', alQuitar: () {}),
                ImagenMiniatura(ruta: 'manualidades/1.jpg', alQuitar: () {}),
              ],
            ),
          ),
        ),
      );

      // La firma sigue en camino y las dos miniaturas ya se engancharon a la
      // misma: un solo viaje.
      expect(llamadas, 1);

      puerta.complete(null);
      await tester.pumpAndSettle();

      // Y al llegar, tampoco pide la segunda: la compartida era la misma.
      expect(llamadas, 1);
    });
  });
}