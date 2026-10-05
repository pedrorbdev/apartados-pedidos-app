import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_repository.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/screens/pedidos_productos_screen.dart';
import 'package:pedidos_apartados_app/widgets/estado_supabase.dart';

/// SPEC 18. El módulo 1 no tiene fuente en memoria, así que cada ida a la base
/// puede tardar o fallar y la pantalla tiene que decirlo. Con
/// `PedidosProductosMockRepository` nada de eso ocurre: todo resuelve en el acto
/// y antes del primer frame, así que hace falta una fuente que se pueda hacer
/// esperar y tirar.
void main() {
  Finder campo(String label) => find.widgetWithText(TextFormField, label);

  final ana = PedidoProducto(
    id: 'p001',
    cliente: 'Ana',
    producto: 'Vaso',
    fechaSolicitada: DateTime(2026, 5, 4),
    usuarioCreador: 'Test',
    estado: EstadoPedido.pendiente,
    costo: 1000,
  );

  Future<void> llenarAlta(WidgetTester tester) async {
    await tester.enterText(campo('Cliente'), 'Ana');
    // El teléfono también es obligatorio: `validarTelefono` dice que sí aunque
    // el campo no lo parezca.
    await tester.enterText(campo('Teléfono'), '5512345678');
    await tester.enterText(campo('Producto'), 'Vaso');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  /// Con el velo puesto `pumpAndSettle` no termina nunca, porque el indicador gira
  /// para siempre. Esto avanza el reloj a mano hasta que la ruta que sale se va
  /// del árbol.
  Future<void> avanzarHastaQueSeVayaElFormulario(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      if (find.byType(TextFormField).evaluate().isEmpty) return;
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('estado de Supabase', () {
    testWidgets('una lectura fallida deja de girar y ofrece reintentar', (
      tester,
    ) async {
      final esperaLectura = Completer<void>();
      final fuente = _FuenteControlada(datos: [ana])
        ..esperaAlListar = esperaLectura;

      await tester.pumpWidget(
        MaterialApp(home: PedidosProductosScreen(repositorio: fuente)),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Ana'), findsNothing);

      fuente.fallaAlListar = Exception('sin red');
      esperaLectura.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudieron leer los pedidos de Supabase'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      fuente.fallaAlListar = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('el historial muestra lo mismo cuando no puede leer', (
      tester,
    ) async {
      final fuente = _FuenteControlada(datos: [ana])
        ..fallaAlListar = Exception('sin red');

      await tester.pumpWidget(
        MaterialApp(home: PedidosProductosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudieron leer los pedidos de Supabase'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('un alta en vuelo pone el velo y bloquea la pantalla', (
      tester,
    ) async {
      final espera = Completer<void>();
      final fuente = _FuenteControlada()..esperaAlGuardar = espera;

      await tester.pumpWidget(
        MaterialApp(home: PedidosProductosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await llenarAlta(tester);
      await tester.tap(find.text('Guardar'));

      // Con el velo puesto `pumpAndSettle` no termina nunca, porque el
      // indicador gira para siempre: el pop y la escritura se avanzan a mano.
      await avanzarHastaQueSeVayaElFormulario(tester);

      expect(find.byType(IndicadorGuardado), findsOneWidget);
      expect(find.text('Guardando en Supabase…'), findsOneWidget);

      // El velo y el FAB deshabilitado: tocar + no abre otro alta encima. El
      // Scaffold pinta el FAB encima del `body`, así que el velo por sí solo no
      // lo frenaría.
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byType(FloatingActionButton), warnIfMissed: false);
      await avanzarHastaQueSeVayaElFormulario(tester);

      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(IndicadorGuardado), findsOneWidget);

      espera.complete();
      await tester.pumpAndSettle();

      expect(find.byType(IndicadorGuardado), findsNothing);
      expect(fuente.guardados, 1);
      expect(find.text('Pedido registrado para Ana'), findsOneWidget);
    });

    testWidgets('un alta que no entra avisa y no dice que se registró', (
      tester,
    ) async {
      final fuente = _FuenteControlada()..fallaAlGuardar = Exception('sin red');

      await tester.pumpWidget(
        MaterialApp(home: PedidosProductosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await llenarAlta(tester);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No se pudo guardar'),
        findsOneWidget,
      );
      expect(find.textContaining('Pedido registrado'), findsNothing);
      expect(fuente.guardados, 0);
    });
  });
}

/// Fuente de mentira con las dos palancas que hacen falta para probar la red: la
/// lectura falla y la escritura tarda lo que el test quiera.
class _FuenteControlada implements PedidosProductosRepository {
  _FuenteControlada({List<PedidoProducto>? datos}) : _datos = [...?datos];

  final List<PedidoProducto> _datos;

  Exception? fallaAlListar;
  Exception? fallaAlGuardar;

  /// Si está puesta, `crear` no termina hasta que el test la completa: es lo
  /// único que deja ver el velo.
  Completer<void>? esperaAlGuardar;

  /// Lo mismo para `listar`. Con la fuente en memoria la lectura se resuelve en
  /// el acto y el indicador de carga del primer frame no llega a existir.
  Completer<void>? esperaAlListar;

  int guardados = 0;

  @override
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false}) async {
    await esperaAlListar?.future;
    final falla = fallaAlListar;
    if (falla != null) throw falla;
    return [..._datos];
  }

  @override
  Future<PedidoProducto> crear(PedidoProducto pedido) async {
    await esperaAlGuardar?.future;
    final falla = fallaAlGuardar;
    if (falla != null) throw falla;
    guardados++;
    _datos.add(pedido);
    return pedido;
  }

  @override
  Future<PedidoProducto> actualizar(PedidoProducto pedido) => crear(pedido);

  @override
  Future<void> eliminar(String id) async =>
      _datos.removeWhere((p) => p.id == id);

  @override
  Future<PedidoProducto?> obtener(String id) async {
    for (final pedido in _datos) {
      if (pedido.id == id) return pedido;
    }
    return null;
  }

  @override
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false}) =>
      Stream.value([..._datos]);
}
