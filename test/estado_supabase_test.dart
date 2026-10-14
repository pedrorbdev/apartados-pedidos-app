import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/apartados_repository.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_repository.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:pedidos_apartados_app/screens/apartados_screen.dart';
import 'package:pedidos_apartados_app/screens/pedidos_productos_screen.dart';
import 'package:pedidos_apartados_app/widgets/estado_supabase.dart';

/// SPEC 18 y 19. Los módulos 1 y 3 no tienen fuente en memoria, así que cada ida
/// a la base puede tardar o fallar y la pantalla tiene que decirlo. Con
/// `PedidosProductosMockRepository` o `ApartadosMockRepository` nada de eso
/// ocurre: todo resuelve en el acto y antes del primer frame, así que hace falta
/// una fuente que se pueda hacer esperar y tirar.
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

      expect(find.text('No se pudieron leer los pedidos'), findsOneWidget);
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

      expect(find.text('No se pudieron leer los pedidos'), findsOneWidget);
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
      expect(find.text('Guardando…'), findsOneWidget);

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

  group('estado de Supabase en apartados', () {
    /// Con saldo pendiente, que es lo único que el listado muestra: la lista
    /// aparta en Dart los que tienen el saldo cubierto, que son los del
    /// historial.
    Apartado apartadoDe(String id, {double saldo = 1000}) => Apartado(
      id: id,
      cliente: 'Ana',
      creadoPor: 'Test',
      fechaCreacion: DateTime(2026, 5, 4),
      vencimiento: DateTime(2026, 7, 4),
      telefono: '5512345678',
      productos: [ProductoApartado(nombre: 'Licuadora', costo: saldo, nota: '')],
    );

    /// El alta de un apartado exige al menos un producto, así que hay que entrar
    /// por la pantalla de producto: son dos "Guardar", uno por pantalla. El
    /// formulario no cabe en la superficie default de 800×600.
    ///
    /// Termina con un `pump()` a secas y no con `pumpAndSettle`: el segundo
    /// "Guardar" es el del apartado, que es el que pone el velo, y con el
    /// indicador girando `pumpAndSettle` no termina nunca.
    Future<void> llenarAltaApartado(WidgetTester tester) async {
      await tester.enterText(campo('Cliente'), 'Ana');
      await tester.enterText(campo('Teléfono'), '5512345678');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Agregar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar producto'));
      await tester.pumpAndSettle();
      await tester.enterText(campo('Nombre del producto'), 'Licuadora');
      await tester.enterText(campo('Costo'), '1000');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pump();
    }

    testWidgets('una lectura fallida deja de girar y ofrece reintentar', (
      tester,
    ) async {
      final esperaLectura = Completer<void>();
      final fuente = _FuenteApartados(datos: [apartadoDe('a001')])
        ..esperaAlListar = esperaLectura;

      await tester.pumpWidget(
        MaterialApp(home: ApartadosScreen(repositorio: fuente)),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Ana'), findsNothing);

      fuente.fallaAlListar = Exception('sin red');
      esperaLectura.complete();
      await tester.pumpAndSettle();

      // El texto sale del parámetro nuevo de `LecturaFallida`, no de una copia
      // por módulo.
      expect(find.text('No se pudieron leer los apartados'), findsOneWidget);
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
      final fuente = _FuenteApartados(datos: [apartadoDe('a001')])
        ..fallaAlListar = Exception('sin red');

      await tester.pumpWidget(
        MaterialApp(home: ApartadosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudieron leer los apartados'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('un alta en vuelo pone el velo y bloquea la pantalla', (
      tester,
    ) async {
      final espera = Completer<void>();
      final fuente = _FuenteApartados()..esperaAlGuardar = espera;

      // El formulario del alta es más alto que la superficie default.
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(home: ApartadosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await llenarAltaApartado(tester);

      // El pop y la escritura se avanzan a mano: con el velo puesto
      // `pumpAndSettle` no termina nunca porque el indicador gira para siempre.
      await avanzarHastaQueSeVayaElFormulario(tester);
      expect(find.byType(IndicadorGuardado), findsOneWidget);
      expect(find.text('Guardando…'), findsOneWidget);

      // El velo y el FAB deshabilitado: el Scaffold pinta el FAB encima del
      // `body`, así que el velo por sí solo no lo frenaría.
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
      expect(find.text('Apartado registrado para Ana'), findsOneWidget);
    });

    testWidgets('un alta que no entra avisa y no dice que se registró', (
      tester,
    ) async {
      final fuente = _FuenteApartados()..fallaAlGuardar = Exception('sin red');

      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(home: ApartadosScreen(repositorio: fuente)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await llenarAltaApartado(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('No se pudo guardar'), findsOneWidget);
      expect(find.textContaining('Apartado registrado'), findsNothing);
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

/// La misma fuente de mentira para Apartados (SPEC 19). Implementa la interfaz
/// completa del módulo, que son cuatro métodos: `listar` sin
/// `incluirCerrados`, porque el historial de apartados no lo usa —no hay chips
/// de estado, el saldo cubierto es el único criterio de cierre—.
class _FuenteApartados implements ApartadosRepository {
  _FuenteApartados({List<Apartado>? datos}) : _datos = [...?datos];

  final List<Apartado> _datos;

  Exception? fallaAlListar;
  Exception? fallaAlGuardar;

  Completer<void>? esperaAlGuardar;
  Completer<void>? esperaAlListar;

  int guardados = 0;

  @override
  Future<List<Apartado>> listar() async {
    await esperaAlListar?.future;
    final falla = fallaAlListar;
    if (falla != null) throw falla;
    return [..._datos];
  }

  @override
  Future<Apartado> crear(Apartado apartado) async {
    await esperaAlGuardar?.future;
    final falla = fallaAlGuardar;
    if (falla != null) throw falla;
    guardados++;
    _datos.add(apartado);
    return apartado;
  }

  @override
  Future<Apartado> actualizar(Apartado apartado) => crear(apartado);

  @override
  Future<void> eliminar(String id) async =>
      _datos.removeWhere((a) => a.id == id);
}
