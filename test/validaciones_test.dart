import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/mock_apartados.dart';
import 'package:pedidos_apartados_app/data/mock_manualidades.dart';
import 'package:pedidos_apartados_app/data/mock_pedidos_productos.dart';
import 'package:pedidos_apartados_app/data/reloj.dart';
import 'package:pedidos_apartados_app/data/sesion.dart';
import 'package:pedidos_apartados_app/data/usuario_demo.dart';
import 'package:pedidos_apartados_app/data/usuarios_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/historial.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:pedidos_apartados_app/screens/abono_pedido_screen.dart';
import 'package:pedidos_apartados_app/screens/apartado_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/apartado_historial_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/apartados_screen.dart';
import 'package:pedidos_apartados_app/screens/app_shell.dart';
import 'package:pedidos_apartados_app/screens/historial_apartados_screen.dart';
import 'package:pedidos_apartados_app/screens/historial_manualidades_screen.dart';
import 'package:pedidos_apartados_app/screens/historial_pedidos_screen.dart';
import 'package:pedidos_apartados_app/screens/home_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidad_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidad_historial_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidades_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_apartado_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_manualidad_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_producto_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_usuario_screen.dart';
import 'package:pedidos_apartados_app/screens/pedido_producto_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/pedido_producto_historial_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/pedidos_productos_screen.dart';
import 'package:pedidos_apartados_app/screens/producto_apartado_screen.dart';
import 'package:pedidos_apartados_app/screens/producto_manualidad_screen.dart';
import 'package:pedidos_apartados_app/screens/usuarios_screen.dart';
import 'package:pedidos_apartados_app/theme/app_colors.dart';
import 'package:pedidos_apartados_app/theme/app_theme.dart';
import 'package:pedidos_apartados_app/widgets/control_imagenes.dart';
import 'package:pedidos_apartados_app/widgets/estado_supabase.dart';
import 'package:pedidos_apartados_app/widgets/validacion_pedido.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final pedidoConSaldo = mockPedidosProductos.firstWhere(
  (p) => (p.topeAbono ?? 0) > 0,
);

Finder campo(String label) => find.widgetWithText(TextFormField, label);

PedidoProducto pedidoConFecha(DateTime fecha) => PedidoProducto(
  id: 'tmp-${fecha.microsecondsSinceEpoch}',
  cliente: 'Cliente de prueba',
  producto: 'Producto de prueba',
  fechaSolicitada: fecha,
  usuarioCreador: 'Test',
  estado: EstadoPedido.pendiente,
);

Apartado apartadoConProductos(
  List<ProductoApartado> productos, {
  List<Abono> abonos = const [],
  DateTime? vencimiento,
}) => Apartado(
  id: 'A-tmp',
  cliente: 'Cliente de prueba',
  creadoPor: 'Test',
  fechaCreacion: DateTime.now(),
  vencimiento: vencimiento ?? DateTime.now().add(const Duration(days: 30)),
  productos: productos,
  abonos: abonos,
);

Apartado apartadoAuditado() => Apartado(
  id: 'A-001',
  cliente: 'Ana',
  creadoPor: 'Vendedor',
  fechaCreacion: DateTime(2026, 9, 18),
  vencimiento: DateTime(2026, 11, 18),
  telefono: '555',
  productos: const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
  abonos: [Abono(fecha: DateTime(2026, 9, 20), monto: 400)],
);

Manualidad manualidadConFecha(DateTime fecha) => Manualidad(
  id: 'tmp-${fecha.microsecondsSinceEpoch}',
  cliente: 'Cliente de prueba',
  producto: 'Producto de prueba',
  fechaEntrega: fecha,
  estado: EstadoManualidad.pendiente,
  creadoPor: 'Test',
  createdAt: DateTime(2026),
);

Future<void> _abrirNuevo(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(home: const NuevoPedidoProductoScreen()));
  await tester.pumpAndSettle();
}

Future<void> _abrirDetalle(WidgetTester tester, PedidoProducto pedido) async {
  await tester.pumpWidget(
    MaterialApp(home: PedidoProductoDetalleScreen(pedido: pedido)),
  );
  await tester.pumpAndSettle();
}

Future<void> _llenarNuevo(WidgetTester tester) async {
  await tester.enterText(campo('Cliente'), 'Ana');
  await tester.enterText(campo('Teléfono'), '5512345678');
  await tester.enterText(campo('Producto'), 'Vaso');
  await tester.pumpAndSettle();
}

Future<void> _tappingGuardar(WidgetTester tester, String texto) async {
  await tester.ensureVisible(find.text(texto));
  await tester.pumpAndSettle();
  await tester.tap(find.text(texto));
  await tester.pumpAndSettle();
}

Future<void> _abrirManualidad(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: const NuevoPedidoManualidadScreen()),
  );
  await tester.pumpAndSettle();
}

Future<Manualidad?> _crearManualidad(
  WidgetTester tester,
  Future<void> Function(WidgetTester tester) llenar,
) async {
  Manualidad? resultado;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await Navigator.push<Manualidad>(
                context,
                MaterialPageRoute<Manualidad>(
                  builder: (context) => const NuevoPedidoManualidadScreen(),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  await llenar(tester);
  await _tappingGuardar(tester, 'Guardar');
  return resultado;
}

Future<void> _abrirApartado(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: NuevoApartadoScreen()));
  await tester.pumpAndSettle();
}

Future<Apartado?> _crearApartado(
  WidgetTester tester,
  Future<void> Function(WidgetTester tester) llenar,
) async {
  Apartado? resultado;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await Navigator.push<Apartado>(
                context,
                MaterialPageRoute<Apartado>(
                  builder: (context) => const NuevoApartadoScreen(),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  await llenar(tester);
  await _tappingGuardar(tester, 'Guardar');
  return resultado;
}

Future<void> _abrirProductoApartado(
  WidgetTester tester, {
  ProductoApartado? producto,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: ProductoApartadoScreen(producto: producto)),
  );
  await tester.pumpAndSettle();
}

Future<void> _tappingAgregarProductoApartado(
  WidgetTester tester, {
  String nombre = 'Licuadora',
  String? costo,
  String nota = '',
}) async {
  await tester.ensureVisible(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.enterText(campo('Nombre del producto'), nombre);
  if (costo != null) {
    await tester.enterText(campo('Costo'), costo);
  }
  if (nota.isNotEmpty) {
    await tester.enterText(campo('Nota (opcional)'), nota);
  }
  await tester.pumpAndSettle();
  await _tappingGuardar(tester, 'Guardar');
}

Future<void> _abrirProductoManualidad(
  WidgetTester tester, {
  ProductoManualidad? producto,
  bool costoObligatorio = false,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: ProductoManualidadScreen(
        producto: producto,
        costoObligatorio: costoObligatorio,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tappingAgregarProducto(
  WidgetTester tester, {
  String nombre = 'Vaso',
  String? costo,
  String nota = '',
  bool costoObligatorio = false,
}) async {
  await tester.ensureVisible(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.enterText(campo('Nombre del producto'), nombre);
  if (costo != null) {
    await tester.enterText(
      campo(costoObligatorio ? 'Costo' : 'Costo (opcional)'),
      costo,
    );
  }
  if (nota.isNotEmpty) {
    await tester.enterText(campo('Nota (opcional)'), nota);
  }
  await tester.pumpAndSettle();
  await _tappingGuardar(tester, 'Guardar');
}

Future<Manualidad? Function()> _abrirDetalleManualidad(
  WidgetTester tester,
  Manualidad manualidad,
) async {
  Manualidad? resultado;
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await Navigator.push<Manualidad>(
                context,
                MaterialPageRoute<Manualidad>(
                  builder: (context) =>
                      ManualidadDetalleScreen(manualidad: manualidad),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return () => resultado;
}

Future<Apartado? Function()> _abrirDetalleApartado(
  WidgetTester tester,
  Apartado apartado,
) async {
  Apartado? resultado;
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await Navigator.push<Apartado>(
                context,
                MaterialPageRoute<Apartado>(
                  builder: (context) =>
                      ApartadoDetalleScreen(apartado: apartado),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return () => resultado;
}

double _posicion(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder).dy;

/// Distancia vertical entre dos campos. En las pantallas con scroll no sirve
/// la posición absoluta: enfocar un campo lo trae a la vista y mueve todo.
double _separacion(WidgetTester tester, Finder arriba, Finder abajo) =>
    _posicion(tester, abajo) - _posicion(tester, arriba);

/// El badge de estado del detalle. El switch manual del manualidad también se
/// titula "Pagado", así que hay que buscarlo dentro del AppBar para no revolverlo
/// con el control.
Finder _badge(WidgetTester tester, String label) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(label));

/// Cuántas veces se reconstruyó cada widget mientras corría una acción
/// (SPEC 17, grupo `fluidez`).
///
/// El hook `debugOnRebuildDirtyWidget` entrega el `Element` y su `builtOnce`,
/// así que el mismo conteo sirve para el total y para afirmar sobre una sección
/// concreta; contar las líneas de `debugPrint` no lo daría.
///
/// El flag `debugPrintRebuildDirtyWidgets` tiene que estar activo desde el
/// primer `pumpWidget`, no solo mientras se mide: es el único código que pone
/// `_debugBuiltOnce` en `true` (framework.dart, `Element.rebuild`), así que con
/// el flag apagado durante la construcción inicial el primer rebuild de cada
/// widget llega con `builtOnce == false` y el conteo sale corto en uno. Por eso
/// el `setUp` del grupo lo activa y silencia el `debugPrint` que lo acompaña.
class _Conteo {
  const _Conteo(this.total, this.porNombre, this.claves);

  /// Reconstrucciones: elementos que ya se habían construido una vez. El
  /// primer build de un widget nuevo no cuenta.
  final int total;

  /// Cuántas veces se reconstruyó cada widget, por nombre de clase.
  final Map<String, int> porNombre;

  /// Las claves de los widgets con `key` que se reconstruyeron.
  final Set<String> claves;

  int de(String nombre) => porNombre[nombre] ?? 0;

  /// Si el widget de ese nombre se reconstruyó.
  bool toco(String nombre) => de(nombre) > 0;

  /// Si el widget con esa `Key` se reconstruyó.
  bool tocoClave(Key clave) => claves.contains('$clave');
}

Future<_Conteo> _midir(WidgetTester tester, Future<void> Function() accion) async {
  var total = 0;
  final porNombre = <String, int>{};
  final claves = <String>{};
  final hookOriginal = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    if (!builtOnce) {
      return;
    }
    total++;
    final widget = element.widget;
    porNombre.update(
      widget.runtimeType.toString(),
      (valor) => valor + 1,
      ifAbsent: () => 1,
    );
    final clave = widget.key;
    if (clave != null) {
      claves.add('$clave');
    }
  };
  try {
    await accion();
  } finally {
    debugOnRebuildDirtyWidget = hookOriginal;
  }
  final top = porNombre.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final frecuentes =
      top.where((e) => e.value >= 5).map((e) => '${e.key}=${e.value}').join(' ');
  final nombresClave = top
      .map((e) => '${e.key}=${e.value}')
      .where((s) => s.contains('Card') || s.contains('Resumen') || s.contains('Abono') || s.contains('Producto') || s.contains('Screen'))
      .join(' ');
  // ignore: avoid_print
  print('MEDIDA total=$total $frecuentes | $nombresClave');
  return _Conteo(total, porNombre, claves);
}

void main() {
  group('modelo', () {
    test('el saldo se redondea y no queda negativo por residuos', () {
      final pedido = PedidoProducto(
        id: 'p1',
        cliente: 'Ana',
        producto: 'Vaso',
        fechaSolicitada: DateTime(2026),
        usuarioCreador: 'Test',
        estado: EstadoPedido.pendiente,
        costo: 0.3,
        anticipo: 0.1,
        abonos: [Abono(fecha: DateTime(2026), monto: 0.2)],
      );
      expect(pedido.saldo, 0);
      expect(pedido.saldoNegativo, isFalse);
      expect(pedido.topeAbono, 0);
    });

    test('el tope de abono es 0 si el saldo ya es negativo', () {
      final pedido = pedidoConFecha(DateTime(2026))
          .copyWith(costo: 100.0, anticipo: 150.0);
      expect(pedido.saldo, -50);
      expect(pedido.saldoNegativo, isTrue);
      expect(pedido.topeAbono, 0);
    });

    test('sin costo definido no hay tope de abono', () {
      final pedido = pedidoConFecha(DateTime(2026)).copyWith(anticipo: 50.0);
      expect(pedido.saldo, isNull);
      expect(pedido.saldoNegativo, isFalse);
      expect(pedido.topeAbono, isNull);
    });

    test('copyWith limpia los campos opcionales vacíos', () {
      final pedido = pedidoConFecha(DateTime(2026))
          .copyWith(costo: 100.0, nota: 'nota', telefono: '555');
      final limpio = pedido.copyWith(costo: null, nota: null, telefono: null);
      expect(limpio.costo, isNull);
      expect(limpio.nota, isNull);
      expect(limpio.telefono, isNull);
    });

    test('el saldo cubierto deja el pedido en estado pagado', () {
      final pedido = pedidoConFecha(DateTime(2030)).copyWith(
        costo: 100.0,
        anticipo: 60.0,
        abonos: [Abono(fecha: DateTime(2026, 3, 10), monto: 40.0)],
      );
      expect(pedido.saldo, 0);
      expect(pedido.estaPagado, isTrue);
      expect(pedido.estadoEfectivo, EstadoPedido.pagado);
      expect(
        pedido.estado,
        EstadoPedido.pendiente,
        reason: 'el pagado es derivado, no se guarda en el registro',
      );
    });

    test('un saldo a favor del cliente también cuenta como pagado', () {
      final pedido = pedidoConFecha(DateTime(2030))
          .copyWith(costo: 100.0, anticipo: 150.0);
      expect(pedido.estaPagado, isTrue);
      expect(pedido.estadoEfectivo, EstadoPedido.pagado);
    });

    test('el pagado le gana al retraso por fecha', () {
      final pedido = pedidoConFecha(DateTime(2014, 6, 1))
          .copyWith(costo: 100.0, anticipo: 100.0);
      expect(pedido.esPendienteVencido, isTrue);
      expect(pedido.estadoEfectivo, EstadoPedido.pagado);
    });

    test('entregado y cancelado ganan sobre el pagado', () {
      final liquidado = pedidoConFecha(DateTime(2030))
          .copyWith(costo: 100.0, anticipo: 100.0);
      expect(
        liquidado.copyWith(estado: EstadoPedido.entregado).estadoEfectivo,
        EstadoPedido.entregado,
      );
      expect(
        liquidado.copyWith(estado: EstadoPedido.cancelado).estadoEfectivo,
        EstadoPedido.cancelado,
      );
    });

    test('sin costo definido nunca queda pagado', () {
      final pedido = pedidoConFecha(DateTime(2030)).copyWith(anticipo: 50.0);
      expect(pedido.estaPagado, isFalse);
      expect(pedido.estadoEfectivo, EstadoPedido.pendiente);
    });

    test('el total de productos suma los costos sin residuos', () {
      final total = Manualidad.totalProductos(const [
        ProductoManualidad(nombre: 'Vaso', costo: 0.1),
        ProductoManualidad(nombre: 'Abanico', costo: 0.2),
      ]);
      expect(total, 0.3);
    });

    test('sin costos definidos el total de productos es nulo', () {
      expect(Manualidad.totalProductos(const []), isNull);
      expect(
        Manualidad.totalProductos(const [
          ProductoManualidad(nombre: 'Vaso'),
          ProductoManualidad(nombre: 'Abanico'),
        ]),
        isNull,
      );
    });

    test('el resumen nombra el producto y cuenta el resto', () {
      expect(Manualidad.resumenProductos(const []), isEmpty);
      expect(
        Manualidad.resumenProductos(const [ProductoManualidad(nombre: 'Vaso')]),
        'Vaso',
      );
      expect(
        Manualidad.resumenProductos(const [
          ProductoManualidad(nombre: 'Vaso'),
          ProductoManualidad(nombre: 'Abanico'),
          ProductoManualidad(nombre: 'Llavero'),
        ]),
        'Vaso y 2 más',
      );
    });

    test('el costo de la manualidad se deriva de los productos', () {
      final manualidad = manualidadConFecha(DateTime(2026)).copyWith(
        productos: const [
          ProductoManualidad(nombre: 'Vaso', costo: 300),
          ProductoManualidad(nombre: 'Abanico', costo: 150),
        ],
      );

      expect(manualidad.costoCalculado, 450);
      expect(manualidad.copyWith(productos: const []).costoCalculado, isNull);
    });

    test('el saldo de la manualidad descuenta anticipo y abonos', () {
      final manualidad = manualidadConFecha(DateTime(2026)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 150.0,
        abonos: [Abono(fecha: DateTime(2026), monto: 100)],
      );

      expect(manualidad.totalAbonado, 100);
      expect(manualidad.totalPagado, 250);
      expect(manualidad.saldo, 200);
      expect(manualidad.topeAbono, 200);
    });

    test('el tope de abono de la manualidad depende de pagado y del costo', () {
      final pagada = manualidadConFecha(DateTime(2026)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        pagado: true,
      );
      expect(pagada.topeAbono, 0);

      final sinCosto = manualidadConFecha(DateTime(2026))
          .copyWith(productos: const [ProductoManualidad(nombre: 'Vaso')]);
      expect(sinCosto.saldo, isNull);
      expect(sinCosto.topeAbono, isNull);
    });

    test('el saldo de un trabajo pagado es cero aunque no registre dinero', () {
      final pagada = manualidadConFecha(DateTime(2026)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        pagado: true,
      );

      expect(pagada.totalPagado, 0);
      expect(pagada.saldo, 0);

      final sinCosto = pagada.copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso')],
      );
      expect(sinCosto.saldo, isNull);
    });

    test('un pendiente vencido se resuelve a Retrasado sin guardarse', () {
      final vencido = manualidadConFecha(
        DateTime.now().subtract(const Duration(days: 2)),
      );

      expect(vencido.estado, EstadoManualidad.pendiente);
      expect(vencido.esPendienteVencido, isTrue);
      expect(vencido.estadoEfectivo, EstadoManualidad.retrasado);
    });

    test('un trabajo completado no se vuelve Retrasado por su fecha', () {
      final completado = manualidadConFecha(
        DateTime.now().subtract(const Duration(days: 2)),
      ).copyWith(estado: EstadoManualidad.completado);

      expect(completado.esPendienteVencido, isFalse);
      expect(completado.estadoEfectivo, EstadoManualidad.completado);
    });

    test('el saldo cubierto no cambia el estado del trabajo', () {
      final manualidad = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 150.0,
        abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 300)],
      );

      expect(manualidad.saldo, 0);
      expect(manualidad.estaPagado, isTrue);
      expect(manualidad.estadoEfectivo, EstadoManualidad.pendiente);
      expect(
        manualidad.estado,
        EstadoManualidad.pendiente,
        reason: 'el pagado no es un estado del listado ni se guarda',
      );
    });

    test('un saldo a favor del cliente también cuenta como saldo cubierto', () {
      final manualidad = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 500.0,
      );

      expect(manualidad.estaPagado, isTrue);
      expect(manualidad.estadoEfectivo, EstadoManualidad.pendiente);
    });

    test('el retraso por fecha gana sobre el saldo cubierto', () {
      final manualidad = manualidadConFecha(DateTime(2014, 6, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 450.0,
      );

      expect(manualidad.esPendienteVencido, isTrue);
      expect(manualidad.estaPagado, isTrue);
      expect(manualidad.estadoEfectivo, EstadoManualidad.retrasado);
    });

    test('entregado y cancelado ganan sobre el saldo cubierto', () {
      final liquidado = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 450.0,
      );

      expect(liquidado.estaPagado, isTrue);
      expect(
        liquidado.copyWith(estado: EstadoManualidad.entregado).estadoEfectivo,
        EstadoManualidad.entregado,
      );
      expect(
        liquidado.copyWith(estado: EstadoManualidad.cancelado).estadoEfectivo,
        EstadoManualidad.cancelado,
      );
    });

    test('completado gana sobre el saldo cubierto', () {
      // Igual que con el retraso, si la producción terminó el dinero deja de
      // decidir el estado: el badge solo tiene un lugar para una cosa.
      final completado = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 450.0,
        estado: EstadoManualidad.completado,
      );

      expect(completado.estaPagado, isTrue);
      expect(completado.estadoEfectivo, EstadoManualidad.completado);
    });

    test('un trabajo sin costo definido nunca queda pagado', () {
      final manualidad = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso')],
        anticipo: 50.0,
      );

      expect(manualidad.estaPagado, isFalse);
      expect(manualidad.estadoEfectivo, EstadoManualidad.pendiente);
    });

    test('el switch manual de pagado cubre el saldo sin cambiar el estado', () {
      final pagada = manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        pagado: true,
      );

      expect(pagada.estaPagado, isTrue);
      expect(pagada.estadoEfectivo, EstadoManualidad.pendiente);
    });

    test('un trabajo pagado nunca queda con saldo pendiente', () {
      final pagada = manualidadConFecha(DateTime(2026)).copyWith(
        productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        anticipo: 150.0,
        abonos: [Abono(fecha: DateTime(2026), monto: 100)],
        pagado: true,
      );

      // El anticipo no aplica cuando el trabajo va pagado, así que el saldo
      // pendiente del modelo no puede cuelgar de los abonos.
      expect(pagada.saldo, 0);
    });

    test('el total del apartado se deriva de los productos', () {
      final apartado = apartadoConProductos(const [
        ProductoApartado(nombre: 'Licuadora', costo: 750),
        ProductoApartado(nombre: 'Vaso', costo: 250.5),
        ProductoApartado(nombre: 'Cubiertos', costo: 200),
      ]);

      expect(apartado.total, 1200.5);
      expect(apartadoConProductos(const []).total, 0);
    });

    test('el saldo del apartado descuenta los abonos', () {
      final apartado = apartadoConProductos(
        const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
        abonos: [
          Abono(fecha: DateTime(2026, 9, 18), monto: 400),
          Abono(fecha: DateTime(2026, 10, 2), monto: 100.25),
        ],
      );

      expect(apartado.totalAbonado, 500.25);
      expect(apartado.saldo, 699.75);
    });

    test('el saldo del apartado nunca queda negativo', () {
      final iguala = apartadoConProductos(
        const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
        abonos: [Abono(fecha: DateTime(2026), monto: 1200)],
      );
      expect(iguala.saldo, 0);
      expect(iguala.esCerrado, isTrue);

      final supera = apartadoConProductos(
        const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
        abonos: [Abono(fecha: DateTime(2026), monto: 1500)],
      );
      expect(supera.saldo, 0);
    });

    test('el estado del apartado sale del vencimiento, no del saldo', () {
      final productos = const [
        ProductoApartado(nombre: 'Licuadora', costo: 1200),
      ];
      final abonos = [Abono(fecha: DateTime(2026), monto: 400)];

      final activo = apartadoConProductos(
        productos,
        abonos: abonos,
        vencimiento: DateTime.now().add(const Duration(days: 30)),
      );
      expect(activo.estado, ApartadoEstado.activo);
      expect(activo.esCerrado, isFalse);

      final retrasado = apartadoConProductos(
        productos,
        abonos: abonos,
        vencimiento: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(retrasado.estado, ApartadoEstado.retrasado);
      expect(retrasado.esCerrado, isFalse);

      // Con el saldo cubierto el apartado cierra, pero el badge sigue leyendo
      // el vencimiento: no hay un estado visible de saldo cubierto.
      final saldadoYVencido = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026), monto: 1200)],
        vencimiento: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(saldadoYVencido.estado, ApartadoEstado.retrasado);
      expect(saldadoYVencido.esCerrado, isTrue);

      final saldadoAlDia = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026), monto: 1200)],
        vencimiento: DateTime.now().add(const Duration(days: 30)),
      );
      expect(saldadoAlDia.estado, ApartadoEstado.activo);
      expect(saldadoAlDia.esCerrado, isTrue);
    });

    test('el historial rotula Liquidado aunque el vencimiento no llegue', () {
      final productos = const [
        ProductoApartado(nombre: 'Licuadora', costo: 1200),
      ];

      final saldadoAlDia = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026), monto: 1200)],
        vencimiento: DateTime.now().add(const Duration(days: 30)),
      );
      expect(saldadoAlDia.estado.label, 'Activo');
      expect(saldadoAlDia.etiquetaHistorial, 'Liquidado');
      expect(saldadoAlDia.colorHistorial, AppColors.primary);

      final saldadoYVencido = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026), monto: 1200)],
        vencimiento: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(saldadoYVencido.estado.label, 'Retrasado');
      expect(saldadoYVencido.etiquetaHistorial, 'Liquidado');
      expect(saldadoYVencido.colorHistorial, AppColors.primary);

      // Fuera del historial el rótulo sigue siendo el del vencimiento.
      final conSaldo = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026), monto: 400)],
        vencimiento: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(conSaldo.etiquetaHistorial, conSaldo.estado.label);
      expect(conSaldo.colorHistorial, conSaldo.estado.color);
    });

    test('solo Entregado y Cancelado son terminales', () {
      // Los listados principales esconden sus chips porque un terminal vive en
      // el historial; el historial los ofrece a mano.
      expect(
        EstadoPedido.values.where((e) => e.esTerminal),
        [EstadoPedido.entregado, EstadoPedido.cancelado],
      );
      expect(
        EstadoManualidad.values.where((e) => e.esTerminal),
        [EstadoManualidad.entregado, EstadoManualidad.cancelado],
      );
    });

    test('el vencimiento por defecto suma dos meses', () {
      expect(
        Apartado.vencimientoPorDefecto(DateTime(2026, 12, 31)),
        DateTime(2027, 2, 28),
      );
      expect(
        Apartado.vencimientoPorDefecto(DateTime(2026, 10, 15)),
        DateTime(2026, 12, 15),
      );
      expect(
        Apartado.vencimientoPorDefecto(DateTime(2026, 11, 30)),
        DateTime(2027, 1, 30),
      );
      expect(
        Apartado.vencimientoPorDefecto(DateTime(2028, 1, 31)),
        DateTime(2028, 3, 31),
      );
    });

    test('el resumen del apartado nombra el producto y cuenta el resto', () {
      expect(apartadoConProductos(const []).resumenProductos, isEmpty);
      expect(
        apartadoConProductos(const [
          ProductoApartado(nombre: 'Vaso', costo: 250),
        ]).resumenProductos,
        'Vaso',
      );
      expect(
        apartadoConProductos(const [
          ProductoApartado(nombre: 'Vaso', costo: 250),
          ProductoApartado(nombre: 'Abanico', costo: 400),
          ProductoApartado(nombre: 'Llavero', costo: 100),
        ]).resumenProductos,
        'Vaso y 2 más',
      );
    });

    test('el copyWith del apartado solo cambia lo que recibe', () {
      final original = apartadoAuditado();

      final copia = original.copyWith(cliente: 'Ana Ruiz');

      expect(copia.cliente, 'Ana Ruiz');
      expect(copia.telefono, original.telefono);
      expect(copia.vencimiento, original.vencimiento);
      expect(copia.productos, original.productos);
      expect(copia.abonos, original.abonos);
    });

    test('el copyWith del apartado conserva id y auditoría', () {
      final copia = apartadoAuditado().copyWith(
        cliente: 'Ana Ruiz',
        telefono: '666',
        vencimiento: DateTime(2027, 1, 18),
        productos: const [ProductoApartado(nombre: 'Licuadora', costo: 900)],
        abonos: [Abono(fecha: DateTime(2026, 10, 1), monto: 900)],
      );

      expect(copia.id, 'A-001');
      expect(copia.creadoPor, 'Vendedor');
      expect(copia.fechaCreacion, DateTime(2026, 9, 18));
    });

    test('el copyWith sella la fecha de cierre y la conserva', () {
      final pedido = pedidoConFecha(DateTime(2026));

      final sellado = pedido.copyWith(fechaCierre: DateTime(2026, 9, 28));
      expect(sellado.fechaCierre, DateTime(2026, 9, 28));

      final editado = sellado.copyWith(cliente: 'Ana Ruiz');
      expect(editado.fechaCierre, DateTime(2026, 9, 28));
    });

    test('el copyWith limpia la fecha de cierre', () {
      final sellado = pedidoConFecha(DateTime(2026))
          .copyWith(fechaCierre: DateTime(2026, 9, 28));

      expect(sellado.copyWith(fechaCierre: null).fechaCierre, isNull);
    });

    test(
      'el copyWith de la manualidad sella la fecha de cierre y la conserva',
      () {
        final manualidad = manualidadConFecha(DateTime(2026));

        final sellado = manualidad.copyWith(fechaCierre: DateTime(2026, 9, 28));
        expect(sellado.fechaCierre, DateTime(2026, 9, 28));

        final editado = sellado.copyWith(cliente: 'Ana Ruiz');
        expect(editado.fechaCierre, DateTime(2026, 9, 28));
      },
    );

    test('el copyWith de la manualidad limpia la fecha de cierre', () {
      final sellado = manualidadConFecha(DateTime(2026))
          .copyWith(fechaCierre: DateTime(2026, 9, 28));

      expect(sellado.copyWith(fechaCierre: null).fechaCierre, isNull);
    });

    test('el copyWith del apartado sella la fecha de cierre y la conserva', () {
      final apartado = apartadoConProductos(const [
        ProductoApartado(nombre: 'Licuadora', costo: 1200),
      ]);

      final sellado = apartado.copyWith(fechaCierre: DateTime(2026, 9, 28));
      expect(sellado.fechaCierre, DateTime(2026, 9, 28));

      final editado = sellado.copyWith(cliente: 'Ana Ruiz');
      expect(editado.fechaCierre, DateTime(2026, 9, 28));
    });

    test('el copyWith del apartado limpia la fecha de cierre', () {
      final apartado = apartadoConProductos(const [
        ProductoApartado(nombre: 'Licuadora', costo: 1200),
      ]).copyWith(fechaCierre: DateTime(2026, 9, 28));

      expect(apartado.copyWith(fechaCierre: null).fechaCierre, isNull);
    });

    test('el apartado solo queda cerrado cuando el saldo llega a cero', () {
      const productos = [ProductoApartado(nombre: 'Licuadora', costo: 1200)];
      final conSaldo = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026, 9, 18), monto: 400)],
        vencimiento: DateTime.now().add(const Duration(days: 30)),
      );
      expect(conSaldo.estado, ApartadoEstado.activo);
      expect(conSaldo.esCerrado, isFalse);

      final vencido = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026, 9, 18), monto: 400)],
        vencimiento: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(vencido.estado, ApartadoEstado.retrasado);
      expect(vencido.esCerrado, isFalse);

      final saldado = apartadoConProductos(
        productos,
        abonos: [Abono(fecha: DateTime(2026, 9, 18), monto: 1200)],
        vencimiento: DateTime.now().add(const Duration(days: 30)),
      );
      expect(saldado.estado, ApartadoEstado.activo);
      expect(saldado.esCerrado, isTrue);
    });

    test('la purga también opera sobre manualidades', () {
      final lista = [
        manualidadConFecha(DateTime(2026)).copyWith(
          estado: EstadoManualidad.cancelado,
          fechaCierre: DateTime(2026, 1, 1),
        ),
        manualidadConFecha(DateTime(2026)).copyWith(
          estado: EstadoManualidad.entregado,
          fechaCierre: DateTime(2026, 2, 1),
        ),
      ];

      depurarHistorial(
        lista,
        (m) => m.fechaCierre,
        ahora: DateTime(2026, 2, 10),
      );

      expect(lista, hasLength(1));
      expect(lista.single.estado, EstadoManualidad.entregado);
    });

    test('la purga borra lo cerrado hace más de 21 días', () {
      final lista = [
        pedidoConFecha(DateTime(2026)).copyWith(
          estado: EstadoPedido.entregado,
          fechaCierre: DateTime(2026, 1, 1),
        ),
      ];

      depurarHistorial(
        lista,
        (p) => p.fechaCierre,
        ahora: DateTime(2026, 1, 23),
      );

      expect(lista, isEmpty);
    });

    test('la purga conserva exactamente el día 21', () {
      final cierre = DateTime(2026, 1, 1);
      final lista = [
        pedidoConFecha(DateTime(2026))
            .copyWith(estado: EstadoPedido.entregado, fechaCierre: cierre),
      ];

      depurarHistorial(
        lista,
        (p) => p.fechaCierre,
        ahora: cierre.add(const Duration(days: diasEnHistorial)),
      );

      expect(lista, hasLength(1));
    });

    test('la purga conserva lo cerrado hace poco', () {
      final lista = [
        pedidoConFecha(DateTime(2026)).copyWith(
          estado: EstadoPedido.cancelado,
          fechaCierre: DateTime(2026, 2, 1),
        ),
      ];

      depurarHistorial(
        lista,
        (p) => p.fechaCierre,
        ahora: DateTime(2026, 2, 10),
      );

      expect(lista, hasLength(1));
    });

    test('la purga deja intactos los pedidos abiertos', () {
      final lista = [pedidoConFecha(DateTime(2020))];

      depurarHistorial(
        lista,
        (p) => p.fechaCierre,
        ahora: DateTime(2026, 1, 23),
      );

      expect(lista, hasLength(1));
    });

    test('un cerrado sin fecha de cierre nunca se purga', () {
      final lista = [
        pedidoConFecha(DateTime(2026)).copyWith(estado: EstadoPedido.entregado),
      ];

      expect(
        vencidoEnHistorial(lista.single.fechaCierre, DateTime(2030)),
        isFalse,
      );

      depurarHistorial(lista, (p) => p.fechaCierre, ahora: DateTime(2030));

      expect(lista, hasLength(1));
    });

    test('la purga solo se lleva los vencidos', () {
      final lista = [
        pedidoConFecha(DateTime(2026))
            .copyWith(fechaCierre: DateTime(2026, 1, 1)),
        pedidoConFecha(DateTime(2026))
            .copyWith(fechaCierre: DateTime(2026, 9, 1)),
        pedidoConFecha(DateTime(2026)),
      ];

      depurarHistorial(
        lista,
        (p) => p.fechaCierre,
        ahora: DateTime(2026, 9, 20),
      );

      expect(lista, hasLength(2));
      expect(lista.every((p) => p.fechaCierre != null), isFalse);
    });

    test('un abono no puede fecharse antes de hoy', () {
      expect(
        validarAbonoFechaNoPasada(
          DateTime(2021, 5, 4),
          ahora: DateTime(2026, 11, 20, 18, 30),
        ),
        'La fecha del abono no puede ser anterior a hoy',
      );
      expect(
        validarAbonoFechaNoPasada(
          DateTime(2026, 11, 19),
          ahora: DateTime(2026, 11, 20, 18, 30),
        ),
        'La fecha del abono no puede ser anterior a hoy',
      );
    });

    test('un abono de hoy vale aunque la hora ya haya pasado', () {
      // `showDatePicker` devuelve la fecha a medianoche, así que comparar contra
      // el instante actual rechazaría el abono de hoy después de las 00:00.
      final ahora = DateTime(2026, 11, 20, 18, 30);

      expect(validarAbonoFechaNoPasada(DateTime(2026, 11, 20), ahora: ahora),
          isNull);
      expect(validarAbonoFechaNoPasada(DateTime(2026, 12, 1), ahora: ahora),
          isNull);
    });

    test('sin `ahora` la regla usa el día de hoy', () {
      final ahora = DateTime.now();
      final hoy = DateTime(ahora.year, ahora.month, ahora.day);
      final ayer = hoy.subtract(const Duration(days: 1));

      expect(validarAbonoFechaNoPasada(ahora), isNull);
      expect(validarAbonoFechaNoPasada(hoy), isNull);
      expect(
        validarAbonoFechaNoPasada(ayer),
        'La fecha del abono no puede ser anterior a hoy',
      );
    });
  });

  // El criterio de Retrasado: el día pedido entero sigue vigente y el atraso
  // empieza al día siguiente, siempre por el reloj de la zona compartida y no
  // por el del dispositivo (ver `lib/data/reloj.dart`). Antes se comparaba el
  // instante contra la medianoche del día, así que todo el día vencido salía
  // Retrasado desde las 00:00:01, y un apartado se atrasaba el mismo día en
  // que vencía.
  group('día de vencimiento', () {
    DateTime hoyEnZonaBase() {
      final hoy = ahoraEnZonaBase();
      return DateTime(hoy.year, hoy.month, hoy.day);
    }

    test('un pedido para hoy sigue Pendiente durante todo hoy', () {
      final pedido = pedidoConFecha(hoyEnZonaBase());
      expect(pedido.esPendienteVencido, isFalse);
      expect(pedido.estadoEfectivo, EstadoPedido.pendiente);
    });

    test('un pedido para ayer ya es Retrasado', () {
      final ayer = hoyEnZonaBase().subtract(const Duration(days: 1));
      final pedido = pedidoConFecha(ayer);
      expect(pedido.esPendienteVencido, isTrue);
      expect(pedido.estadoEfectivo, EstadoPedido.retrasado);
    });

    test('un pedido para mañana sigue Pendiente', () {
      final manana = hoyEnZonaBase().add(const Duration(days: 1));
      expect(pedidoConFecha(manana).estadoEfectivo, EstadoPedido.pendiente);
    });

    test('un trabajo para hoy sigue Pendiente y para ayer pasa a Retrasado', () {
      final hoy = hoyEnZonaBase();
      expect(
        manualidadConFecha(hoy).estadoEfectivo,
        EstadoManualidad.pendiente,
      );
      expect(
        manualidadConFecha(
          hoy.subtract(const Duration(days: 1)),
        ).estadoEfectivo,
        EstadoManualidad.retrasado,
      );
    });

    test('un apartado vence hoy y se atrasa recién al día siguiente', () {
      const productos = [ProductoApartado(nombre: 'Licuadora', costo: 1200)];
      final abonos = [Abono(fecha: DateTime(2026, 9, 18), monto: 400)];
      final hoy = hoyEnZonaBase();

      Apartado conVencimiento(DateTime dia) =>
          apartadoConProductos(productos, abonos: abonos, vencimiento: dia);

      expect(conVencimiento(hoy).estado, ApartadoEstado.activo);
      expect(
        conVencimiento(hoy.add(const Duration(days: 1))).estado,
        ApartadoEstado.activo,
      );
      expect(
        conVencimiento(hoy.subtract(const Duration(days: 1))).estado,
        ApartadoEstado.retrasado,
      );
    });

    test('la zona compartida escribe y lee el mismo día en cualquier reloj', () {
      // La medianoche del 7 de octubre en la zona del negocio es las 06:00Z:
      // ese es el instante que viaja a la base para el día 7.
      expect(diaAZonaBaseIso(DateTime(2026, 10, 7)), '2026-10-07T06:00:00.000Z');
      // Un instante que en otra zona ya es del día 8 sigue siendo el día 7
      // aquí: el que manda es el calendario del negocio.
      expect(diaDeZonaBase('2026-10-08T00:00:00.000Z'), DateTime(2026, 10, 7));
      // Y la vuelta es exacta: lo que se escribe se lee igual.
      expect(
        diaDeZonaBase(diaAZonaBaseIso(DateTime(2026, 10, 7))),
        DateTime(2026, 10, 7),
      );
      // El "ahora" también sale del reloj compartido: 12:00Z son las 06:00
      // del negocio, con el mismo día.
      expect(
        ahoraEnZonaBase(DateTime.utc(2026, 10, 7, 12)),
        DateTime(2026, 10, 7, 6),
      );
    });

    test('esDiaAnterior compara días y no instantes', () {
      final hoy = DateTime(2026, 10, 7);
      expect(esDiaAnterior(DateTime(2026, 10, 6, 23, 59), hoy), isTrue);
      // El día vencido a medianoche en punto no está vencido: lo está al día
      // siguiente, aunque sea a las 00:00:00.
      expect(esDiaAnterior(DateTime(2026, 10, 7, 0, 0), hoy), isFalse);
      expect(esDiaAnterior(DateTime(2026, 10, 7, 23, 59), hoy), isFalse);
      expect(esDiaAnterior(DateTime(2026, 10, 8), hoy), isFalse);
    });
  });

  group('teléfono', () {
    test('el vacío sigue siendo obligatorio', () {
      expect(validarTelefono(null), 'Este campo es obligatorio');
      expect(validarTelefono(''), 'Este campo es obligatorio');
      expect(validarTelefono('   '), 'Este campo es obligatorio');
    });

    test('acepta dígitos, el más inicial y separadores comunes', () {
      expect(validarTelefono('5512345678'), isNull);
      expect(validarTelefono('55 1234 5678'), isNull);
      expect(validarTelefono('55-1234-5678'), isNull);
      expect(validarTelefono('(55) 1234 5678'), isNull);
      expect(validarTelefono('55.1234.5678'), isNull);
      expect(validarTelefono('+52 55 1234 5678'), isNull);
    });

    test('exige al menos 10 dígitos', () {
      expect(
        validarTelefono('555'),
        'El teléfono debe tener al menos 10 dígitos',
      );
      expect(
        validarTelefono('123456789'),
        'El teléfono debe tener al menos 10 dígitos',
      );
      expect(
        validarTelefono('55 1234'),
        'El teléfono debe tener al menos 10 dígitos',
      );
      expect(validarTelefono('(55) 1234-5678'), isNull);
    });

    test('rechaza letras y símbolos', () {
      expect(validarTelefono('abc'), isNotNull);
      expect(validarTelefono('55!1234'), isNotNull);
      expect(validarTelefono('55*12'), isNotNull);
      expect(validarTelefono('55,12'), isNotNull);
      expect(validarTelefono('55#12'), isNotNull);
      expect(validarTelefono('55?12'), isNotNull);
    });

    test('el más solo es válido al inicio', () {
      expect(validarTelefono('55+1234'), isNotNull);
      expect(validarTelefono('++55'), isNotNull);
      expect(validarTelefono('+52 55 1234 5678'), isNull);
    });

    test('exige al menos un dígito', () {
      expect(validarTelefono('+'), isNotNull);
      expect(validarTelefono('()'), isNotNull);
      expect(validarTelefono('- -'), isNotNull);
    });
  });

  group('alta de pedido', () {
    testWidgets('el anticipo se pide antes que el costo', (tester) async {
      await _abrirNuevo(tester);

      expect(
        tester.getTopLeft(campo('Anticipo (opcional)')).dy,
        lessThan(tester.getTopLeft(campo('Costo (opcional)')).dy),
      );
    });

    testWidgets('bloquea un anticipo mayor al costo', (tester) async {
      await _abrirNuevo(tester);
      await _llenarNuevo(tester);
      await tester.enterText(campo('Costo (opcional)'), '100');
      await tester.enterText(campo('Anticipo (opcional)'), '500');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El anticipo no puede superar el costo (\$100.00)'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Pedido'), findsOneWidget);
    });

    testWidgets('avisa en el costo cuando queda menor a lo pagado', (
      tester,
    ) async {
      await _abrirNuevo(tester);
      await _llenarNuevo(tester);
      await tester.enterText(campo('Anticipo (opcional)'), '500');
      await tester.enterText(campo('Costo (opcional)'), '100');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$500.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(find.text('Nuevo Pedido'), findsOneWidget);
      expect(
        find.text('Revisa los campos marcados antes de guardar'),
        findsOneWidget,
      );
    });

    testWidgets('acepta el anticipo igual al costo', (tester) async {
      PedidoProducto? resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push<PedidoProducto>(
                    context,
                    MaterialPageRoute<PedidoProducto>(
                      builder: (context) => const NuevoPedidoProductoScreen(),
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await _llenarNuevo(tester);
      await tester.enterText(campo('Costo (opcional)'), '500');
      await tester.enterText(campo('Anticipo (opcional)'), '500');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(resultado?.saldo, 0);
    });

    testWidgets('los errores no mueven los campos de abajo', (tester) async {
      await _abrirNuevo(tester);
      await tester.enterText(campo('Cliente'), 'a');
      await tester.pumpAndSettle();
      final telefonoAntes = _separacion(
        tester,
        campo('Cliente'),
        campo('Teléfono'),
      );
      final botonAntes = _separacion(
        tester,
        campo('Cliente'),
        find.byType(FilledButton),
      );

      await tester.enterText(campo('Cliente'), '');
      await tester.enterText(campo('Costo (opcional)'), 'abc');
      await tester.pumpAndSettle();

      expect(find.text('Este campo es obligatorio'), findsNWidgets(3));
      expect(
        find.text('Ingresa un número válido, por ejemplo 1500.50'),
        findsOneWidget,
      );
      expect(
        _separacion(tester, campo('Cliente'), campo('Teléfono')),
        moreOrLessEquals(telefonoAntes),
      );
      expect(
        _separacion(tester, campo('Cliente'), find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
      final error = find.text('Este campo es obligatorio').first;
      expect(
        DefaultTextStyle.of(tester.element(error)).style.color,
        Theme.of(tester.element(error)).colorScheme.error,
      );
    });

    testWidgets('rechaza un teléfono con letras y avisa el formato', (
      tester,
    ) async {
      await _abrirNuevo(tester);
      await tester.enterText(campo('Cliente'), 'Ana');
      await tester.enterText(campo('Teléfono'), 'abc');
      await tester.enterText(campo('Producto'), 'Vaso');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('Usa solo números, +, espacios, guiones, puntos o paréntesis'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Pedido'), findsOneWidget);
    });
  });

  group('alta de manualidad', () {
    testWidgets('el switch de pagado no explica su significado', (
      tester,
    ) async {
      await _abrirManualidad(tester);

      expect(find.text('Pagado'), findsOneWidget);
      expect(find.text('El trabajo ya está liquidado'), findsNothing);
    });

    testWidgets('activar Pagado retira el anticipo y desliza el formulario', (
      tester,
    ) async {
      await _abrirManualidad(tester);
      final switchAntes = _posicion(tester, find.byType(SwitchListTile));
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      expect(campo('Anticipo (opcional)'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final botonMitad = _posicion(tester, find.byType(FilledButton));
      await tester.pumpAndSettle();
      final botonDespues = _posicion(tester, find.byType(FilledButton));

      expect(
        find.text(
          'Puedes agregar varios productos, cada uno con su costo y su nota.',
        ),
        findsOneWidget,
      );
      expect(campo('Anticipo (opcional)'), findsNothing);
      expect(botonDespues, lessThan(botonAntes));
      expect(
        _posicion(tester, find.byType(SwitchListTile)),
        lessThan(switchAntes),
      );
      expect(botonMitad, lessThan(botonAntes));
      expect(botonMitad, greaterThan(botonDespues));

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Puedes agregar varios productos, cada uno con su costo y su nota.',
        ),
        findsOneWidget,
      );
      expect(campo('Anticipo (opcional)'), findsOneWidget);
      expect(
        _posicion(tester, find.byType(SwitchListTile)),
        moreOrLessEquals(switchAntes),
      );
      expect(
        _posicion(tester, find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
    });

    testWidgets(
      'el costo total se muestra antes del anticipo y sin especificaciones',
      (tester) async {
        await _abrirManualidad(tester);

        expect(
          tester.getTopLeft(find.text('Costo total')).dy,
          lessThan(tester.getTopLeft(campo('Anticipo (opcional)')).dy),
        );
        expect(find.text('Sin costo definido'), findsOneWidget);
        expect(find.text('Especificaciones (opcional)'), findsNothing);
      },
    );

    testWidgets('bloquea un anticipo mayor a la suma de los productos', (
      tester,
    ) async {
      await _abrirManualidad(tester);
      await _tappingAgregarProducto(tester, nombre: 'Vaso', costo: '500');
      await _tappingAgregarProducto(tester, nombre: 'Abanico', costo: '200');
      await tester.ensureVisible(campo('Anticipo (opcional)'));
      await tester.enterText(campo('Anticipo (opcional)'), '800');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El anticipo no puede superar el costo (\$700.00)'),
        findsOneWidget,
      );
    });

    testWidgets('un producto más barato revalida el anticipo', (tester) async {
      await _abrirManualidad(tester);
      await _tappingAgregarProducto(tester, costo: '500');
      await tester.ensureVisible(campo('Anticipo (opcional)'));
      await tester.enterText(campo('Anticipo (opcional)'), '800');
      await tester.pumpAndSettle();

      expect(
        find.text('El anticipo no puede superar el costo (\$500.00)'),
        findsOneWidget,
      );

      await _tappingAgregarProducto(tester, nombre: 'Abanico', costo: '200');

      expect(
        find.text('El anticipo no puede superar el costo (\$700.00)'),
        findsOneWidget,
      );
      expect(
        find.text('El anticipo no puede superar el costo (\$500.00)'),
        findsNothing,
      );
    });

    testWidgets('suma los costos de todos los productos', (tester) async {
      await _abrirManualidad(tester);
      await _tappingAgregarProducto(tester, nombre: 'Vaso', costo: '500');
      await _tappingAgregarProducto(tester, nombre: 'Abanico', costo: '200');

      expect(find.text('\$700.00'), findsOneWidget);
    });

    testWidgets('un producto sin costo deja el total sin definir', (
      tester,
    ) async {
      await _abrirManualidad(tester);
      await _tappingAgregarProducto(tester, nombre: 'Vaso', nota: 'Sin precio');

      expect(find.text('Sin costo definido'), findsOneWidget);
      expect(find.text('Sin costo'), findsOneWidget);
      expect(find.text('Sin precio'), findsOneWidget);
    });

    testWidgets('quitar un producto recalcula el costo total', (tester) async {
      await _abrirManualidad(tester);
      await _tappingAgregarProducto(tester, nombre: 'Vaso', costo: '500');
      await _tappingAgregarProducto(tester, nombre: 'Abanico', costo: '200');

      await tester.ensureVisible(find.byTooltip('Quitar producto').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto').first);
      await tester.pumpAndSettle();

      expect(find.text('\$200.00'), findsNWidgets(2));
      expect(find.text('Abanico'), findsOneWidget);
      expect(find.text('Vaso'), findsNothing);
    });

    testWidgets('exige costo de un producto cuando el trabajo va pagado', (
      tester,
    ) async {
      final resultado = await _crearManualidad(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await tester.ensureVisible(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await _tappingAgregarProducto(
          tester,
          costo: '500',
          costoObligatorio: true,
        );
      });

      expect(resultado?.pagado, isTrue);
      expect(resultado?.costoCalculado, 500);
    });

    testWidgets('un trabajo pagado sin costo no se guarda', (tester) async {
      await _abrirManualidad(tester);
      await tester.ensureVisible(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('Ingresa el costo de al menos un producto'),
        findsOneWidget,
      );
      expect(
        find.text('Agrega al menos un producto al pedido'),
        findsOneWidget,
      );
    });

    testWidgets('guarda el anticipo capturado en el alta', (tester) async {
      final resultado = await _crearManualidad(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProducto(
          tester,
          nombre: 'Vaso',
          costo: '500',
          nota: 'Plata 925',
        );
        await tester.ensureVisible(campo('Anticipo (opcional)'));
        await tester.enterText(campo('Anticipo (opcional)'), '200');
        await tester.pumpAndSettle();
      });

      expect(resultado?.costoCalculado, 500);
      expect(resultado?.anticipo, 200);
      expect(resultado?.pagado, isFalse);
      expect(resultado?.productos, hasLength(1));
      expect(resultado?.productos?.first.nombre, 'Vaso');
      expect(resultado?.productos?.first.costo, 500);
      expect(resultado?.productos?.first.nota, 'Plata 925');
      expect(resultado?.producto, 'Vaso');
    });

    testWidgets('guarda varios productos y resume el pedido', (tester) async {
      final resultado = await _crearManualidad(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProducto(tester, nombre: 'Vaso', costo: '500');
        await _tappingAgregarProducto(tester, nombre: 'Abanico', costo: '200');
        await _tappingAgregarProducto(tester, nombre: 'Llavero');
      });

      expect(resultado?.costoCalculado, 700);
      expect(resultado?.productos, hasLength(3));
      expect(resultado?.producto, 'Vaso y 2 más');
    });

    testWidgets('no guarda anticipo en un trabajo marcado como pagado', (
      tester,
    ) async {
      final resultado = await _crearManualidad(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProducto(tester, costo: '500');
        await tester.ensureVisible(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
      });

      expect(resultado?.costoCalculado, 500);
      expect(resultado?.pagado, isTrue);
      expect(resultado?.anticipo, isNull);
    });

    testWidgets('rechaza un teléfono corto y permanece en el alta', (
      tester,
    ) async {
      final resultado = await _crearManualidad(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '123');
        await _tappingAgregarProducto(tester, nombre: 'Vaso', costo: '500');
      });

      expect(
        find.text('El teléfono debe tener al menos 10 dígitos'),
        findsOneWidget,
      );
      expect(resultado, isNull);
      expect(find.text('Nuevo Pedido'), findsOneWidget);
    });

    testWidgets('marcar los campos vacíos no mueve el formulario', (
      tester,
    ) async {
      await _abrirManualidad(tester);
      final switchAntes = _posicion(tester, find.byType(SwitchListTile));
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Este campo es obligatorio'), findsNWidgets(2));
      expect(
        find.text('Agrega al menos un producto al pedido'),
        findsOneWidget,
      );
      expect(
        _posicion(tester, find.byType(SwitchListTile)),
        moreOrLessEquals(switchAntes),
      );
      expect(
        _posicion(tester, find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
    });
  });

  group('producto de manualidad', () {
    testWidgets('exige el nombre del producto', (tester) async {
      await _abrirProductoManualidad(tester);

      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Este campo es obligatorio'), findsOneWidget);
    });

    testWidgets('guarda nombre, costo y nota', (tester) async {
      ProductoManualidad? resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push<ProductoManualidad>(
                    context,
                    MaterialPageRoute<ProductoManualidad>(
                      builder: (context) => const ProductoManualidadScreen(),
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(campo('Nombre del producto'), 'Pulsera de plata');
      await tester.enterText(campo('Costo (opcional)'), '1500.50');
      await tester.enterText(campo('Nota (opcional)'), 'Grabado al revés');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(resultado?.nombre, 'Pulsera de plata');
      expect(resultado?.costo, 1500.5);
      expect(resultado?.nota, 'Grabado al revés');
    });

    testWidgets('exige el costo cuando el trabajo va pagado', (tester) async {
      await _abrirProductoManualidad(tester, costoObligatorio: true);

      await tester.enterText(campo('Nombre del producto'), 'Pulsera');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Ingresa el costo del producto'), findsOneWidget);
      expect(find.text('Nuevo Producto'), findsOneWidget);
    });

    testWidgets('escribir un monto inválido no mueve el formulario', (
      tester,
    ) async {
      await _abrirProductoManualidad(tester);
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      await tester.enterText(campo('Costo (opcional)'), 'abc');
      await tester.pumpAndSettle();

      expect(
        find.text('Ingresa un número válido, por ejemplo 1500.50'),
        findsOneWidget,
      );
      expect(
        _posicion(tester, find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
    });

    testWidgets('precarga el producto al editar', (tester) async {
      await _abrirProductoManualidad(
        tester,
        producto: const ProductoManualidad(
          nombre: 'Vaso',
          costo: 120,
          nota: 'Vidrio',
        ),
      );

      expect(find.text('Editar Producto'), findsOneWidget);
      expect(find.text('Vidrio'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(campo('Nombre del producto'))
            .controller
            ?.text,
        'Vaso',
      );
    });
  });

  group('alta de apartado', () {
    // El id del alta se deriva del tamaño del mock, así que cada test
    // arranca y termina con los doce registros de siempre.
    var originales = <Apartado>[];
    setUp(() => originales = List<Apartado>.from(mockApartados));
    tearDown(() {
      mockApartados
        ..clear()
        ..addAll(originales);
    });

    testWidgets('exige cliente y teléfono', (tester) async {
      await _abrirApartado(tester);

      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Este campo es obligatorio'), findsNWidgets(2));
      expect(find.text('Nuevo Apartado'), findsOneWidget);
    });

    testWidgets('un producto sin costo no se guarda', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(tester, nombre: 'Licuadora');

      expect(find.text('Ingresa el costo del producto'), findsOneWidget);
      expect(find.text('Nuevo Producto'), findsOneWidget);
    });

    testWidgets('un producto con costo cero no se guarda', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Licuadora',
        costo: '0',
      );

      expect(find.text('Ingresa el costo del producto'), findsOneWidget);
      expect(find.text('Nuevo Producto'), findsOneWidget);
    });

    testWidgets('guardar sin productos no cierra ni mueve el bloque de abajo', (
      tester,
    ) async {
      await _abrirApartado(tester);
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('Agrega al menos un producto al apartado'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Apartado'), findsOneWidget);
      expect(
        _posicion(tester, find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
    });

    testWidgets('precarga el vencimiento a dos meses desde hoy', (
      tester,
    ) async {
      await _abrirApartado(tester);

      final esperado = Apartado.vencimientoPorDefecto(DateTime.now());
      expect(
        tester.widget<TextFormField>(campo('Vencimiento')).controller?.text,
        formatearFecha(esperado),
      );
    });

    testWidgets('el date picker no ofrece fechas anteriores a hoy', (
      tester,
    ) async {
      await _abrirApartado(tester);
      final hoy = DateTime.now();

      await tester.tap(campo('Vencimiento'));
      await tester.pumpAndSettle();

      final dialogo = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(
        DateUtils.isSameDay(dialogo.firstDate, hoy),
        isTrue,
        reason: 'el primer día seleccionable debe ser hoy',
      );
    });

    testWidgets('el vencimiento se puede corregir tocando el campo', (
      tester,
    ) async {
      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(tester, costo: '500');
        await tester.ensureVisible(campo('Vencimiento'));
        await tester.pumpAndSettle();
        await tester.tap(campo('Vencimiento'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      });

      final porDefecto = Apartado.vencimientoPorDefecto(DateTime.now());
      expect(DateUtils.isSameDay(resultado!.vencimiento, porDefecto), isTrue);
    });

    testWidgets('suma los costos de todos los productos', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Licuadora',
        costo: '500',
      );
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );

      expect(find.text('\$700.00'), findsOneWidget);
    });

    testWidgets('quitar un producto recalcula el total', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Licuadora',
        costo: '500',
      );
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );

      await tester.ensureVisible(find.byTooltip('Quitar producto').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto').first);
      await tester.pumpAndSettle();

      expect(find.text('\$200.00'), findsNWidgets(2));
      expect(find.text('Sartén'), findsOneWidget);
      expect(find.text('Licuadora'), findsNothing);
    });

    testWidgets('editar un producto recalcula el total', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(tester, costo: '500');
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );

      expect(find.text('\$700.00'), findsOneWidget);

      await tester.ensureVisible(find.text('Licuadora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Licuadora'));
      await tester.pumpAndSettle();

      expect(find.text('Editar Producto'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(campo('Costo')).controller?.text,
        '500.00',
      );

      await tester.enterText(campo('Costo'), '300');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('\$700.00'), findsNothing);
      expect(find.text('\$500.00'), findsOneWidget);
      expect(find.text('\$300.00'), findsOneWidget);
    });

    testWidgets('bloquea un abono mayor al total de los productos', (
      tester,
    ) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(tester, costo: '500');
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );
      await tester.ensureVisible(campo('Abono inicial (opcional)'));
      await tester.enterText(campo('Abono inicial (opcional)'), '800');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$700.00)'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Apartado'), findsOneWidget);
    });

    testWidgets('un abono sin productos explica que faltan los costos', (
      tester,
    ) async {
      await _abrirApartado(tester);
      await tester.ensureVisible(campo('Abono inicial (opcional)'));
      await tester.enterText(campo('Abono inicial (opcional)'), '200');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('Agrega un producto con su costo antes de capturar el abono'),
        findsOneWidget,
      );
    });

    testWidgets('un producto más barato revalida el abono', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(tester, costo: '500');
      await tester.ensureVisible(campo('Abono inicial (opcional)'));
      await tester.enterText(campo('Abono inicial (opcional)'), '800');
      await tester.pumpAndSettle();

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$500.00)'),
        findsOneWidget,
      );

      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$700.00)'),
        findsOneWidget,
      );
      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$500.00)'),
        findsNothing,
      );
    });

    testWidgets('guarda el abono inicial y el total', (tester) async {
      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(
          tester,
          nombre: 'Licuadora',
          costo: '500',
          nota: 'Vidrio',
        );
        await tester.ensureVisible(campo('Abono inicial (opcional)'));
        await tester.enterText(campo('Abono inicial (opcional)'), '200');
        await tester.pumpAndSettle();
      });

      expect(resultado?.cliente, 'Ana');
      expect(resultado?.telefono, '5512345678');
      expect(resultado?.creadoPor, usuarioDemo);
      expect(resultado?.total, 500);
      expect(resultado?.saldo, 300);
      expect(resultado?.abonos, hasLength(1));
      expect(resultado?.abonos.first.monto, 200);
      expect(resultado?.productos, hasLength(1));
      expect(resultado?.productos.first.nombre, 'Licuadora');
      expect(resultado?.productos.first.costo, 500);
      expect(resultado?.productos.first.nota, 'Vidrio');
      expect(resultado?.fechaCreacion.isAfter(DateTime(2020)), isTrue);
    });

    testWidgets('el alta registra el nombre de la sesión, no la constante', (
      tester,
    ) async {
      usuarioDePrueba = User.fromJson({
        'id': 'u-1',
        'email': 'nadia@pedidos.local',
        'user_metadata': {'nombre': 'Nadia Cruz'},
      });
      addTearDown(() => usuarioDePrueba = null);

      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(tester, costo: '500');
        await tester.pumpAndSettle();
      });

      // SPEC 22 §9.5: con sesión, el alta reporta a la persona real (el
      // `user_metadata['nombre']` de la sesión), no a `usuarioDemo`.
      expect(resultado?.creadoPor, 'Nadia Cruz');
    });

    testWidgets('rechaza un teléfono corto y permanece en el alta', (
      tester,
    ) async {
      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '123');
        await _tappingAgregarProductoApartado(tester, costo: '500');
      });

      expect(
        find.text('El teléfono debe tener al menos 10 dígitos'),
        findsOneWidget,
      );
      expect(resultado, isNull);
      expect(find.text('Nuevo Apartado'), findsOneWidget);
    });

    testWidgets('guarda varios productos y resume el apartado', (tester) async {
      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(tester, costo: '500');
        await _tappingAgregarProductoApartado(
          tester,
          nombre: 'Sartén',
          costo: '200',
        );
        await _tappingAgregarProductoApartado(
          tester,
          nombre: 'Vaso',
          costo: '100',
        );
      });

      expect(resultado?.total, 800);
      expect(resultado?.productos, hasLength(3));
      expect(resultado?.resumenProductos, 'Licuadora y 2 más');
    });

    testWidgets('un abono igual al total deja el apartado saldado', (
      tester,
    ) async {
      final resultado = await _crearApartado(tester, (tester) async {
        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(tester, costo: '500');
        await tester.ensureVisible(campo('Abono inicial (opcional)'));
        await tester.enterText(campo('Abono inicial (opcional)'), '500');
        await tester.pumpAndSettle();
      });

      expect(resultado?.total, 500);
      expect(resultado?.totalAbonado, 500);
      expect(resultado?.saldo, 0);
      expect(resultado?.esCerrado, isTrue);
    });

    testWidgets('quitar el producto caro revalida el abono', (tester) async {
      await _abrirApartado(tester);
      await _tappingAgregarProductoApartado(tester, costo: '500');
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Sartén',
        costo: '200',
      );
      await tester.ensureVisible(campo('Abono inicial (opcional)'));
      await tester.enterText(campo('Abono inicial (opcional)'), '600');
      await tester.pumpAndSettle();

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$700.00)'),
        findsNothing,
      );

      await tester.ensureVisible(find.byTooltip('Quitar producto').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto').last);
      await tester.pumpAndSettle();

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$500.00)'),
        findsOneWidget,
      );
    });
  });

  group('producto de apartado', () {
    testWidgets('exige el nombre del producto', (tester) async {
      await _abrirProductoApartado(tester);

      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Este campo es obligatorio'), findsOneWidget);
    });

    testWidgets('exige el costo siempre, sin bandera de pagado', (
      tester,
    ) async {
      await _abrirProductoApartado(tester);

      await tester.enterText(campo('Nombre del producto'), 'Licuadora');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Ingresa el costo del producto'), findsOneWidget);
      expect(find.text('Nuevo Producto'), findsOneWidget);
      expect(find.text('Costo'), findsOneWidget);
      expect(find.text('Costo (opcional)'), findsNothing);
    });

    testWidgets('guarda nombre, costo y nota', (tester) async {
      ProductoApartado? resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push<ProductoApartado>(
                    context,
                    MaterialPageRoute<ProductoApartado>(
                      builder: (context) => const ProductoApartadoScreen(),
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(campo('Nombre del producto'), 'Licuadora');
      await tester.enterText(campo('Costo'), '1500.50');
      await tester.enterText(campo('Nota (opcional)'), 'Vaso de cristal');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar');

      expect(resultado?.nombre, 'Licuadora');
      expect(resultado?.costo, 1500.5);
      expect(resultado?.nota, 'Vaso de cristal');
    });

    testWidgets('un costo inválido no mueve el formulario', (tester) async {
      await _abrirProductoApartado(tester);
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      await tester.enterText(campo('Costo'), 'abc');
      await tester.pumpAndSettle();

      expect(find.text('Ingresa el costo del producto'), findsOneWidget);
      expect(
        _posicion(tester, find.byType(FilledButton)),
        moreOrLessEquals(botonAntes),
      );
    });

    testWidgets('precarga el producto al editar', (tester) async {
      await _abrirProductoApartado(
        tester,
        producto: const ProductoApartado(
          nombre: 'Licuadora',
          costo: 750,
          nota: 'Vaso de cristal',
        ),
      );

      expect(find.text('Editar Producto'), findsOneWidget);
      expect(find.text('Vaso de cristal'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(campo('Nombre del producto'))
            .controller
            ?.text,
        'Licuadora',
      );
      expect(
        tester.widget<TextFormField>(campo('Costo')).controller?.text,
        '750.00',
      );
    });
  });

  group('lista de apartados', () {
    var originales = <Apartado>[];
    setUp(() => originales = List<Apartado>.from(mockApartados));
    tearDown(() {
      mockApartados
        ..clear()
        ..addAll(originales);
    });

    testWidgets('muestra resumen, total y saldo en la tarjeta', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      // A-001: 750 + 250 + 200 = 1200, abonado 400.
      expect(find.text('Licuadora y 2 más'), findsWidgets);
      expect(find.text('Total: \$1200.00'), findsOneWidget);
      expect(find.text('Saldo: \$800.00'), findsOneWidget);
      // Total y saldo comparten la línea.
      expect(
        _posicion(tester, find.text('Total: \$1200.00')),
        closeTo(_posicion(tester, find.text('Saldo: \$800.00')), 1),
      );
    });

    testWidgets('un abono deja el saldo de la tarjeta reducido', (
      tester,
    ) async {
      mockApartados.insert(
        0,
        apartadoConProductos(
          const [ProductoApartado(nombre: 'Licuadora', costo: 500)],
          abonos: [Abono(fecha: DateTime(2026, 9, 20), monto: 200)],
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Total: \$500.00'), findsOneWidget);
      expect(find.text('Saldo: \$300.00'), findsOneWidget);
    });

    testWidgets('los doce del mock conservan total y saldo', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      const esperado = <String, (double, double)>{
        'A-001': (1200, 800),
        'A-002': (900, 500),
        'A-003': (1500, 0),
        'A-004': (2500, 1500),
        'A-005': (700, 300),
        'A-006': (1800, 1800),
        'A-007': (3200, 0),
        'A-008': (1100, 950),
        'A-009': (2000, 1200),
        'A-010': (600, 200),
        'A-011': (950, 0),
        'A-012': (1400, 1000),
      };
      expect(mockApartados, hasLength(12));
      for (final apartado in mockApartados) {
        final fila = esperado[apartado.id];
        expect(
          fila,
          isNotNull,
          reason: 'sin fila esperada para ${apartado.id}',
        );
        expect(apartado.total, fila!.$1, reason: 'total de ${apartado.id}');
        expect(apartado.saldo, fila.$2, reason: 'saldo de ${apartado.id}');
      }

      // El estado depende del reloj, así que solo se fija el cierre por saldo.
      for (final id in const ['A-003', 'A-007', 'A-011']) {
        final apartado = mockApartados.firstWhere((a) => a.id == id);
        expect(apartado.esCerrado, isTrue, reason: id);
      }
    });

    testWidgets(
      'el FAB abre el alta y la tarjeta nueva avisa que se registró',
      (tester) async {
        tester.view.physicalSize = const Size(900, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Agregar registro: próximamente'), findsNothing);
        expect(mockApartados, hasLength(12));

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        expect(find.text('Nuevo Apartado'), findsOneWidget);

        await tester.enterText(campo('Cliente'), 'Ana');
        await tester.enterText(campo('Teléfono'), '5512345678');
        await _tappingAgregarProductoApartado(tester, costo: '1234');
        await _tappingGuardar(tester, 'Guardar');
        await tester.pumpAndSettle();

        expect(mockApartados, hasLength(13));
        expect(mockApartados.last.id, 'A-013');
        expect(mockApartados.last.cliente, 'Ana');
        expect(find.text('Apartado registrado para Ana'), findsOneWidget);
        expect(find.text('Ana'), findsOneWidget);
        expect(find.text('Total: \$1234.00'), findsOneWidget);
        expect(find.text('Saldo: \$1234.00'), findsOneWidget);
      },
    );

    testWidgets('salir del alta sin tocar nada no registra nada', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(mockApartados, hasLength(12));
      expect(find.text('Apartados'), findsOneWidget);
    });

    testWidgets('la búsqueda por cliente sigue filtrando', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Valeria',
      );
      await tester.pumpAndSettle();

      expect(find.text('Valeria Ríos'), findsOneWidget);
      expect(find.text('Rosa Méndez'), findsNothing);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin resultados'), findsOneWidget);
    });

    testWidgets('ya no hay chip de Liquidado y los chips siguen filtrando', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      // El saldo cubierto ya no es un estado visible, así que el chip
      // desaparece: los saldados viven en el historial.
      expect(find.widgetWithText(FilterChip, 'Liquidado'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Activo'));
      await tester.pumpAndSettle();

      expect(find.text('Rosa Méndez'), findsOneWidget);
      expect(find.text('Carlos Ruiz'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Activo'));
      await tester.pumpAndSettle();

      expect(find.text('Rosa Méndez'), findsOneWidget);
      expect(find.text('Carlos Ruiz'), findsOneWidget);
    });

    testWidgets('el filtro por rango de fechas sigue funcionando', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      final botonFiltro = find.byTooltip('Filtrar por fechas');
      await tester.ensureVisible(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining(' - '), findsOneWidget);
    });
  });

  group('detalle del pedido', () {
    testWidgets('bloquea un costo menor a lo ya pagado con abonos', (
      tester,
    ) async {
      await _abrirDetalle(tester, pedidoConSaldo);
      await tester.enterText(campo('Costo (opcional)'), '1000');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$1200.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
      expect(
        find.text('Revisa los campos marcados antes de guardar'),
        findsOneWidget,
      );
    });

    testWidgets('rechaza un teléfono con símbolos', (tester) async {
      final pedido = pedidoConFecha(DateTime(2026)).copyWith(telefono: '555');
      await _abrirDetalle(tester, pedido);
      await tester.enterText(campo('Teléfono'), '555!1234');
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text('Usa solo números, +, espacios, guiones, puntos o paréntesis'),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
    });

    testWidgets('avisa en el anticipo cuando supera el costo', (tester) async {
      await _abrirDetalle(tester, pedidoConSaldo);
      await tester.enterText(campo('Anticipo (opcional)'), '2000');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'El anticipo y los abonos no pueden superar el costo (\$1800.00)',
        ),
        findsOneWidget,
      );
    });

    testWidgets('rechaza un abono mayor al saldo pendiente', (tester) async {
      await _abrirDetalle(tester, pedidoConSaldo);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();

      await tester.enterText(campo('Monto'), '10000');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$600.00)'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Abono'), findsOneWidget);
    });

    testWidgets('el selector del abono no ofrece días pasados', (tester) async {
      await _abrirDetalle(tester, pedidoConSaldo);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();

      await tester.tap(campo('Fecha del abono'));
      await tester.pumpAndSettle();

      // Se lee el diálogo y no se toca un día: con la vista de 800x600 el
      // calendario cabe en un mes, pero el aserto del piso no depende de cómo
      // se repartan los meses en pantalla.
      final ahora = DateTime.now();
      final dialogo = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(
        dialogo.firstDate,
        DateTime(ahora.year, ahora.month, ahora.day),
      );
      expect(dialogo.lastDate, DateTime(2030));
    });

    testWidgets('un pedido con el saldo cubierto no ofrece agregar abono', (
      tester,
    ) async {
      await _abrirDetalle(tester, mockPedidosProductos.first);

      expect(find.text('Pagado'), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.text('El pedido está pagado por completo.'), findsOneWidget);
      expect(
        validarAbonoContrahSaldo(valorMonto: '50', saldoDisponible: 0),
        'Este pedido ya no admite abonos, su saldo está cubierto',
      );
    });

    testWidgets('el abono que completa el saldo deja el pedido pagado', (
      tester,
    ) async {
      // Pedido propio y no `pedidoConSaldo`: el mock pide su producto para
      // 30/09/2026, y en cuanto esa fecha es "hoy" `esPendienteVencido` lo
      // vuelve retrasado y el badge deja de decir "Pendiente". La fecha del
      // test va en 2030 para que no dependa del día en que se corre.
      final conSaldo = pedidoConFecha(DateTime(2030)).copyWith(costo: 600.0);
      await _abrirDetalle(tester, conSaldo);
      expect(find.text('Pendiente'), findsOneWidget);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();

      await tester.enterText(campo('Monto'), '600');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text(
          'Abono de \$600.00 registrado. '
          'El pedido quedó pagado por completo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Pagado'), findsOneWidget);
      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
    });

    testWidgets('eliminar el abono que completó el pago vuelve al estado', (
      tester,
    ) async {
      final pagado = pedidoConFecha(DateTime(2030)).copyWith(
        costo: 500.0,
        anticipo: 100.0,
        abonos: [Abono(fecha: DateTime(2026, 3, 10), monto: 400.0)],
      );
      await _abrirDetalle(tester, pagado);

      expect(find.text('Pagado'), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);

      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Pendiente'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('Agregar abono'), findsOneWidget);
    });

    testWidgets('explica el saldo a favor del cliente', (tester) async {
      final sobrepagado = pedidoConFecha(DateTime(2026))
          .copyWith(costo: 100.0, anticipo: 250.0);
      await _abrirDetalle(tester, sobrepagado);

      expect(find.text('Saldo a favor del cliente'), findsOneWidget);
      expect(find.text('\$150.00'), findsWidgets);
      expect(
        find.textContaining('Hay más dinero pagado que el costo del pedido'),
        findsOneWidget,
      );
    });

    testWidgets('confirma el pedido liquidado sin marcarlo en rojo', (
      tester,
    ) async {
      final liquidado = pedidoConFecha(DateTime(2026))
          .copyWith(costo: 100.0, anticipo: 100.0);
      await _abrirDetalle(tester, liquidado);

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('El pedido está pagado por completo.'), findsOneWidget);
    });

    testWidgets('los errores no mueven los botones de abajo', (tester) async {
      await _abrirDetalle(tester, pedidoConSaldo);
      final clienteAntes = _separacion(
        tester,
        campo('Cliente'),
        campo('Costo (opcional)'),
      );
      final botonAntes = _separacion(
        tester,
        campo('Costo (opcional)'),
        find.byType(FilledButton),
      );

      await tester.enterText(campo('Costo (opcional)'), '10');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$1200.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(
        _separacion(tester, campo('Cliente'), campo('Costo (opcional)')),
        moreOrLessEquals(clienteAntes),
      );
      expect(
        _separacion(
          tester,
          campo('Costo (opcional)'),
          find.byType(FilledButton),
        ),
        moreOrLessEquals(botonAntes),
      );
    });
  });

  group('detalle de manualidad', () {
    Manualidad conSaldo() => manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
      telefono: '5512345678',
      anticipo: 150.0,
      productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
    );

    Manualidad sinCosto() => manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
      telefono: '5512345678',
      productos: const [ProductoManualidad(nombre: 'Vaso')],
    );

    testWidgets('la card del listado abre el detalle', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Ana Torres'), findsOneWidget);

      await tester.tap(find.text('Ana Torres'));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del pedido'), findsOneWidget);
      expect(find.text('Registrado por: María López'), findsOneWidget);
    });

    testWidgets('rechaza un teléfono corto y permanece en el detalle', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(telefono: '123'),
      );

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text('El teléfono debe tener al menos 10 dígitos'),
        findsOneWidget,
      );
      expect(salida(), isNull);
      expect(find.text('Detalle del pedido'), findsOneWidget);
    });

    testWidgets('el saldo baja exactamente por el monto de cada abono', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());

      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('\$450.00'), findsWidgets);
      expect(find.text('\$150.00'), findsOneWidget);
      expect(find.text('\$0.00'), findsOneWidget);

      await _tappingGuardar(tester, 'Agregar abono');
      await tester.enterText(campo('Monto'), '100');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Abonos (1)'), findsOneWidget);
      expect(find.text(formatearFecha(DateTime.now())), findsOneWidget);
      expect(find.text('\$100.00'), findsWidgets);
      expect(find.text('\$200.00'), findsOneWidget);
    });

    testWidgets('explica el saldo a favor del cliente', (tester) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(
          productos: const [ProductoManualidad(nombre: 'Vaso', costo: 100)],
        ),
      );

      expect(find.text('Saldo a favor del cliente'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(
        find.textContaining('Hay más dinero pagado que el costo del pedido'),
        findsOneWidget,
      );
    });

    testWidgets('confirma el trabajo liquidado sin marcarlo en rojo', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(anticipo: 450.0),
      );

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('El trabajo está pagado por completo.'), findsOneWidget);
    });

    testWidgets('el abono que completa el saldo no cambia el estado', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());
      expect(_badge(tester, 'Pendiente'), findsOneWidget);

      await _tappingGuardar(tester, 'Agregar abono');
      await tester.enterText(campo('Monto'), '300');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text(
          'Abono de \$300.00 registrado. El trabajo quedó pagado por completo.',
        ),
        findsOneWidget,
      );
      expect(_badge(tester, 'Pendiente'), findsOneWidget);
      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
      // Borrar ese abono es lo único que devuelve el trabajo a su estado, así
      // que el ícono sobrevive al saldo cubierto.
      expect(find.byTooltip('Eliminar abono'), findsOneWidget);
    });

    testWidgets('eliminar el abono que completó el pago devuelve el saldo', (
      tester,
    ) async {
      final liquidado = conSaldo().copyWith(
        abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 300)],
      );
      await _abrirDetalleManualidad(tester, liquidado);

      expect(_badge(tester, 'Pendiente'), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);

      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(_badge(tester, 'Pendiente'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('Agregar abono'), findsOneWidget);
    });

    testWidgets('distingue un trabajo marcado como pagado', (tester) async {
      await _abrirDetalleManualidad(tester, conSaldo().copyWith(pagado: true));

      expect(find.text('Marcaste este trabajo como pagado.'), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNothing);
    });

    testWidgets('un trabajo marcado como pagado no arrastra saldo pendiente', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(
          pagado: true,
          anticipo: 150.0,
          abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 100)],
        ),
      );

      expect(find.text('Saldo pendiente'), findsNothing);
      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('Marcaste este trabajo como pagado.'), findsOneWidget);
      // El aviso de "pagado por completo" es para cuando el saldo lo cubrió el
      // dinero; acá el trabajo se liquidó con el switch.
      expect(find.text('El trabajo está pagado por completo.'), findsNothing);
    });

    testWidgets('encender Pagado retira el anticipo y apagado lo restituye', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(anticipo: 150.0),
      );

      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$150.00'), findsOneWidget);

      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text('Sin anticipo'), findsOneWidget);
      expect(find.text('\$150.00'), findsNothing);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$150.00'), findsOneWidget);

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.anticipo, 150.0);
    });

    testWidgets('guardar con Pagado encendido entrega el anticipo como nulo', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(anticipo: 150.0),
      );

      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.pagado, isTrue);
      expect(salida()?.anticipo, isNull);
    });

    testWidgets('un trabajo sin costo definido muestra el total abonado', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        sinCosto().copyWith(
          abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 120)],
        ),
      );

      expect(find.text('Sin costo definido'), findsWidgets);
      expect(find.text('Saldo pendiente'), findsNothing);
      expect(find.text('\$120.00'), findsWidgets);
      expect(
        find.text(
          'El trabajo no tiene costo definido, los abonos solo se acumulan.',
        ),
        findsOneWidget,
      );
      expect(find.text('Agregar abono'), findsOneWidget);
    });

    testWidgets('un trabajo sin abonos avisa que no hay ninguno', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());

      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
    });

    testWidgets('agregar abono abre el formulario con el saldo pendiente', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());
      await _tappingGuardar(tester, 'Agregar abono');

      expect(find.text('Nuevo Abono'), findsOneWidget);
      expect(find.text('Saldo pendiente: \$300.00'), findsOneWidget);

      final fecha = tester.widget<TextField>(
        find.descendant(
          of: campo('Fecha del abono'),
          matching: find.byType(TextField),
        ),
      );
      expect(fecha.controller?.text, formatearFecha(DateTime.now()));
    });

    testWidgets('rechaza un abono mayor al saldo pendiente', (tester) async {
      await _abrirDetalleManualidad(tester, conSaldo());
      await _tappingGuardar(tester, 'Agregar abono');

      await tester.enterText(campo('Monto'), '10000');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$300.00)'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Abono'), findsOneWidget);
    });

    testWidgets('un trabajo sin costo admite un abono de cualquier monto', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, sinCosto());
      await _tappingGuardar(tester, 'Agregar abono');

      expect(
        find.text(
          'Este pedido no tiene costo definido, los abonos se acumulan.',
        ),
        findsOneWidget,
      );

      await tester.enterText(campo('Monto'), '10000');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Abonos (1)'), findsOneWidget);
      expect(find.text('\$10000.00'), findsWidgets);
    });

    testWidgets('ordena los abonos de la más reciente a la más antigua', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(
          abonos: [
            Abono(fecha: DateTime(2026, 3, 10), monto: 100),
            Abono(fecha: DateTime(2026, 8, 5), monto: 50),
          ],
        ),
      );

      expect(
        _posicion(tester, find.text('05/08/2026')),
        lessThan(_posicion(tester, find.text('10/03/2026'))),
      );
    });

    testWidgets('eliminar un abono pide confirmación y devuelve el saldo', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(
          abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 100)],
        ),
      );

      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar este abono?'), findsOneWidget);
      expect(
        find.text('Se eliminará el abono de \$100.00 del 05/08/2026.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('\$300.00'), findsOneWidget);
    });

    testWidgets('un trabajo entregado no ofrece cambiar el estado ni cobrar', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(estado: EstadoManualidad.entregado),
      );

      expect(find.text('Marcar como completado'), findsNothing);
      expect(find.text('Marcar como entregado'), findsNothing);
      expect(find.text('Marcar como cancelado'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNothing);
    });

    testWidgets('un trabajo cancelado tampoco ofrece cambiar el estado', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(estado: EstadoManualidad.cancelado),
      );

      expect(find.text('Marcar como completado'), findsNothing);
      expect(find.text('Marcar como entregado'), findsNothing);
      expect(find.text('Marcar como cancelado'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Cancelado'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('un trabajo vencido se muestra como retrasado sin guardarlo', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(
        tester,
        manualidadConFecha(DateTime(2026)).copyWith(
          telefono: '5512345678',
          productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        ),
      );

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Retrasado'),
        ),
        findsOneWidget,
      );

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.estado, EstadoManualidad.pendiente);
      expect(salida()?.estadoEfectivo, EstadoManualidad.retrasado);
    });

    testWidgets('ampliar la fecha de un trabajo vencido lo deja pendiente', (
      tester,
    ) async {
      final vencido = DateTime.now().subtract(const Duration(days: 2));
      final salida = await _abrirDetalleManualidad(
        tester,
        manualidadConFecha(vencido).copyWith(
          telefono: '5512345678',
          productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        ),
      );

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Retrasado'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text(formatearFecha(vencido)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Pendiente'),
        ),
        findsOneWidget,
      );

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.estado, EstadoManualidad.pendiente);
    });

    testWidgets('editar un producto recalcula el costo total al momento', (
      tester,
    ) async {
      await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(
          abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 100)],
        ),
      );
      final tarjeta = find.byKey(const ValueKey('producto-0-Vaso'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();

      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(campo('Costo (opcional)'), '100');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('\$100.00'), findsWidgets);
      expect(find.text('Saldo a favor del cliente'), findsOneWidget);

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('El costo no cubre lo ya pagado'), findsOneWidget);
      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$250.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
    });

    testWidgets('quitar el último producto impide guardar', (tester) async {
      final salida = await _abrirDetalleManualidad(tester, conSaldo());

      await tester.ensureVisible(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Puedes agregar varios productos, cada uno con su costo y su nota.',
        ),
        findsOneWidget,
      );

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text('Agrega al menos un producto al pedido'),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('encender Pagado sin costo bloquea el guardado', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester, sinCosto());

      await tester.ensureVisible(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text('Ingresa el costo de al menos un producto'),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('guardar con el cliente y el teléfono vacíos no cierra', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester, conSaldo());

      await tester.enterText(campo('Cliente'), '');
      await tester.enterText(campo('Teléfono'), '');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Este campo es obligatorio'), findsNWidgets(2));
      expect(
        find.text('Revisa los campos marcados antes de guardar'),
        findsOneWidget,
      );
      expect(find.text('Detalle del pedido'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('marcar como completado pide confirmación y cambia el badge', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());
      await _tappingGuardar(tester, 'Marcar como completado');

      expect(find.text('¿Marcar como completado?'), findsOneWidget);
      expect(
        find.text('El trabajo de Cliente de prueba quedará como completado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();

      expect(find.text('¿Marcar como completado?'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Completado'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('marcar como entregado y cancelado piden confirmación', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());

      await _tappingGuardar(tester, 'Marcar como entregado');

      expect(find.text('¿Marcar como entregado?'), findsOneWidget);
      expect(
        find.text('El trabajo de Cliente de prueba quedará como entregado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('¿Marcar como entregado?'), findsNothing);

      await _tappingGuardar(tester, 'Marcar como cancelado');

      expect(find.text('¿Cancelar este trabajo?'), findsOneWidget);
      expect(
        find.text('El trabajo de Cliente de prueba quedará como cancelado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Cancelado'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('guardar devuelve el trabajo actualizado sin preguntar', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(
        tester,
        manualidadConFecha(DateTime(2027, 12, 1)).copyWith(
          telefono: '5512345678',
          anticipo: 150.0,
          productos: const [
            ProductoManualidad(nombre: 'Vaso', costo: 450),
            ProductoManualidad(nombre: 'Abanico', costo: 300),
          ],
        ),
      );

      await tester.enterText(campo('Cliente'), 'Ana Actualizada');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Marcar como completado');
      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();

      final tarjeta = find.byKey(const ValueKey('producto-0-Vaso'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(campo('Nombre del producto'), 'Maceta');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(salida()?.cliente, 'Ana Actualizada');
      expect(salida()?.telefono, '5512345678');
      expect(salida()?.estado, EstadoManualidad.completado);
      expect(salida()?.anticipo, 150);
      expect(salida()?.producto, 'Maceta y 1 más');
      expect(salida()?.costoCalculado, 750);
    });

    testWidgets('bajar el costo por debajo de lo pagado no deja guardar', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester, conSaldo());

      final tarjeta = find.byKey(const ValueKey('producto-0-Vaso'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(campo('Costo (opcional)'), '100');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('El costo no cubre lo ya pagado'), findsOneWidget);
      expect(find.text('Detalle del pedido'), findsOneWidget);
    });

    testWidgets('el guardado se refleja en el listado', (tester) async {
      final original = List<Manualidad>.of(mockManualidades);
      addTearDown(
        () => mockManualidades
          ..clear()
          ..addAll(original),
      );
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Torres'));
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Marcar como completado');
      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();
      await _tappingAgregarProducto(tester, nombre: 'Maceta');
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Ana Torres'), findsOneWidget);
      expect(find.text('Bolso tejido a crochet y 2 más'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Ana Torres'),
            matching: find.byType(Card),
          ),
          matching: find.text('Completado'),
        ),
        findsOneWidget,
      );
      expect(
        mockManualidades.firstWhere((m) => m.id == 'm001').producto,
        'Bolso tejido a crochet y 2 más',
      );
    });

    testWidgets('el listado muestra solo los registros abiertos', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(Card), findsNWidgets(5));
      expect(find.byType(FilterChip), findsNWidgets(5));
      for (final cliente in const [
        'Ana Torres',
        'Carlos Mendoza',
        'Lucía Fernández',
        'Elena Castro',
        'Rosa Delgado',
      ]) {
        expect(find.text(cliente), findsOneWidget);
      }
      for (final cerrado in const [
        'Pedro Gutiérrez',
        'Ricardo Salas',
        'Héctor Nieto',
      ]) {
        expect(find.text(cerrado), findsNothing);
      }
    });

    testWidgets('marcar como entregado sella la fecha de cierre', (
      tester,
    ) async {
      final antes = DateTime.now();
      final salida = await _abrirDetalleManualidad(tester, conSaldo());

      await _tappingGuardar(tester, 'Marcar como entregado');
      await tester.tap(find.text('Sí, entregado'));
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      final cierre = salida()?.fechaCierre;
      expect(cierre, isNotNull);
      expect(cierre!.isBefore(antes), isFalse);
      expect(cierre.isAfter(DateTime.now()), isFalse);
    });

    testWidgets('marcar como cancelado sella la fecha de cierre', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester, conSaldo());

      await _tappingGuardar(tester, 'Marcar como cancelado');
      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.fechaCierre, isNotNull);
    });

    testWidgets('marcar como completado no sella la fecha de cierre', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester, conSaldo());

      await _tappingGuardar(tester, 'Marcar como completado');
      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.estado, EstadoManualidad.completado);
      expect(salida()?.fechaCierre, isNull);
    });

    testWidgets('un sello previo sobrevive a marcar como completado', (
      tester,
    ) async {
      final sello = DateTime(2026, 8, 3);
      final salida = await _abrirDetalleManualidad(
        tester,
        conSaldo().copyWith(fechaCierre: sello),
      );

      await _tappingGuardar(tester, 'Marcar como completado');
      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.fechaCierre, sello);
    });

    testWidgets('marcar el estado y salir sin guardar descarta el cierre', (
      tester,
    ) async {
      final original = List<Manualidad>.of(mockManualidades);
      addTearDown(
        () => mockManualidades
          ..clear()
          ..addAll(original),
      );
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Torres'));
      await tester.pumpAndSettle();

      await _tappingGuardar(tester, 'Marcar como entregado');
      await tester.tap(find.text('Sí, entregado'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();

      expect(
        mockManualidades.firstWhere((m) => m.id == 'm001').fechaCierre,
        isNull,
      );
      expect(
        mockManualidades.firstWhere((m) => m.id == 'm001').estado,
        EstadoManualidad.pendiente,
      );
    });
  });

  group('detalle de apartado', () {
    var originales = <Apartado>[];
    setUp(() => originales = List<Apartado>.from(mockApartados));
    tearDown(() {
      mockApartados
        ..clear()
        ..addAll(originales);
    });

    DateTime hoy() {
      final ahora = DateTime.now();
      return DateTime(ahora.year, ahora.month, ahora.day);
    }

    // 1000 + 200 = 1200, abonado 400, saldo 800.
    Apartado conSaldo() => Apartado(
      id: 'A-900',
      cliente: 'Cliente de prueba',
      creadoPor: 'Vendedor',
      fechaCreacion: DateTime(2026, 1, 15),
      vencimiento: DateTime(2027, 3, 15),
      telefono: '+52 55 0000 0000',
      productos: const [
        ProductoApartado(nombre: 'Licuadora', costo: 1000),
        ProductoApartado(nombre: 'Vaso', costo: 200, nota: 'Con tapa'),
      ],
      abonos: [Abono(fecha: DateTime(2026, 2, 10), monto: 400)],
    );

    Apartado conUnProducto() => conSaldo().copyWith(
      productos: const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
      abonos: const [],
    );

    Finder chip(String estado) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(estado));

    testWidgets('la card del listado abre el detalle con su información', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Rosa Méndez'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rosa Méndez'));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del apartado'), findsOneWidget);
      expect(find.text('Licuadora y 2 más'), findsOneWidget);
      expect(find.text('Registrado por: María López'), findsOneWidget);
      expect(find.text('A-001 · Creado el 18/09/2026'), findsOneWidget);

      final cabecera = find.ancestor(
        of: find.text('Registrado por: María López'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: cabecera, matching: find.text('+52 55 1122 3344')),
        findsOneWidget,
      );
    });

    testWidgets('rechaza un teléfono corto y permanece en el detalle', (
      tester,
    ) async {
      final salida = await _abrirDetalleApartado(
        tester,
        conSaldo().copyWith(telefono: '123'),
      );

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(
        find.text('El teléfono debe tener al menos 10 dígitos'),
        findsOneWidget,
      );
      expect(salida(), isNull);
      expect(find.text('Detalle del apartado'), findsOneWidget);
    });

    testWidgets('el resumen financiero muestra total, abonado y saldo', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('\$1200.00'), findsWidgets);
      expect(find.text('\$400.00'), findsWidgets);
      expect(find.text('\$800.00'), findsOneWidget);
      expect(chip('Activo'), findsOneWidget);

      final cabecera = find.ancestor(
        of: find.text('Registrado por: Vendedor'),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: cabecera, matching: find.text('Cliente de prueba')),
        findsOneWidget,
      );
      expect(find.text('Licuadora y 1 más'), findsOneWidget);
      expect(find.text('Con tapa'), findsOneWidget);
    });

    testWidgets('un apartado activo no muestra aviso de estado', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      expect(chip('Activo'), findsOneWidget);
      expect(find.text('El apartado quedó saldado.'), findsNothing);
      expect(find.textContaining('Venció el'), findsNothing);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    });

    testWidgets('un apartado retrasado nombra la fecha de vencimiento', (
      tester,
    ) async {
      await _abrirDetalleApartado(
        tester,
        conSaldo().copyWith(vencimiento: DateTime(2026, 1, 15)),
      );

      const aviso = 'Venció el 15/01/2026 y todavía tiene saldo pendiente.';
      expect(chip('Retrasado'), findsOneWidget);
      expect(find.text(aviso), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(aviso)).style?.color,
        AppColors.alert,
      );
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('un apartado saldado avisa y ya no admite abonos', (
      tester,
    ) async {
      await _abrirDetalleApartado(
        tester,
        conSaldo().copyWith(
          abonos: [Abono(fecha: DateTime(2026, 2, 10), monto: 1200)],
        ),
      );

      // El saldo cubierto ya no es un estado visible: el badge lee el
      // vencimiento (futuro), así que el apartado se ve Activo.
      expect(chip('Activo'), findsOneWidget);
      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsNothing);
      expect(find.text('\$0.00'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.text('El apartado quedó saldado.'))
            .style
            ?.color,
        AppColors.primary,
      );
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsOneWidget);
    });

    testWidgets('un apartado sin abonos avisa que no hay ninguno', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conUnProducto());

      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('Agregar abono'), findsOneWidget);
    });

    testWidgets('el saldo baja exactamente por el monto de cada abono', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      expect(find.text('\$1200.00'), findsWidgets);
      expect(find.text('\$400.00'), findsWidgets);
      expect(find.text('\$800.00'), findsOneWidget);

      await _tappingGuardar(tester, 'Agregar abono');
      await tester.enterText(campo('Monto'), '100');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('Abonos (2)'), findsOneWidget);
      expect(find.text(formatearFecha(DateTime.now())), findsOneWidget);
      expect(find.text('\$100.00'), findsWidgets);
      expect(find.text('\$700.00'), findsOneWidget);
    });

    testWidgets('agregar abono abre el formulario con el saldo pendiente', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());
      await _tappingGuardar(tester, 'Agregar abono');

      expect(find.text('Nuevo Abono'), findsOneWidget);
      expect(find.text('Saldo pendiente: \$800.00'), findsOneWidget);

      final fecha = tester.widget<TextField>(
        find.descendant(
          of: campo('Fecha del abono'),
          matching: find.byType(TextField),
        ),
      );
      expect(fecha.controller?.text, formatearFecha(DateTime.now()));
    });

    testWidgets('rechaza un abono mayor al saldo pendiente', (tester) async {
      await _abrirDetalleApartado(tester, conSaldo());
      await _tappingGuardar(tester, 'Agregar abono');

      await tester.enterText(campo('Monto'), '10000');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('El abono no puede ser mayor al saldo pendiente (\$800.00)'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Abono'), findsOneWidget);
    });

    testWidgets('ordena los abonos de la más reciente a la más antigua', (
      tester,
    ) async {
      await _abrirDetalleApartado(
        tester,
        conSaldo().copyWith(
          abonos: [
            Abono(fecha: DateTime(2026, 3, 10), monto: 100),
            Abono(fecha: DateTime(2026, 8, 5), monto: 50),
          ],
        ),
      );

      expect(
        _posicion(tester, find.text('05/08/2026')),
        lessThan(_posicion(tester, find.text('10/03/2026'))),
      );
    });

    testWidgets('eliminar un abono pide confirmación y devuelve el saldo', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar este abono?'), findsOneWidget);
      expect(
        find.text('Se eliminará el abono de \$400.00 del 10/02/2026.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('\$1200.00'), findsWidgets);
      expect(find.text('\$0.00'), findsOneWidget);
      expect(chip('Activo'), findsOneWidget);
    });

    testWidgets('el aviso de saldo cubierto aparece y desaparece con el abono', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      await _tappingGuardar(tester, 'Agregar abono');
      await tester.enterText(campo('Monto'), '800');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      // El badge no cambia: el saldo cubierto no es un estado. Lo que cambia
      // es el aviso financiero y la disponibilidad de agregar abonos.
      expect(chip('Activo'), findsOneWidget);
      expect(find.text('El apartado quedó saldado.'), findsOneWidget);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNWidgets(2));

      await tester.ensureVisible(find.byTooltip('Eliminar abono').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Se eliminará el abono de \$800.00 '
          'del ${formatearFecha(DateTime.now())}.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(chip('Activo'), findsOneWidget);
      expect(find.text('El apartado quedó saldado.'), findsNothing);
      expect(find.text('Agregar abono'), findsOneWidget);
    });

    testWidgets('agregar un producto recalcula el resumen y el total', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Maceta',
        costo: '300',
      );

      expect(find.text('Licuadora y 2 más'), findsOneWidget);
      expect(find.text('\$1500.00'), findsWidgets);
      expect(find.text('\$1100.00'), findsOneWidget);
    });

    testWidgets('editar un producto recalcula la barra de total al momento', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester, conSaldo());

      final tarjeta = find.byKey(const ValueKey('producto-0-Licuadora'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(campo('Costo'), '1500');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(find.text('\$1700.00'), findsWidgets);
      expect(find.text('\$1300.00'), findsOneWidget);
      expect(find.text('Licuadora y 1 más'), findsOneWidget);
    });

    testWidgets(
      'quitar el último producto impide guardar sin mover el bloque',
      (tester) async {
        final salida = await _abrirDetalleApartado(tester, conUnProducto());

        await tester.ensureVisible(find.byTooltip('Quitar producto'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Quitar producto'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Puedes agregar varios productos, cada uno con su costo y su nota.',
          ),
          findsOneWidget,
        );

        final botonAntes = _posicion(tester, find.byType(FilledButton));
        await _tappingGuardar(tester, 'Guardar cambios');

        expect(
          find.text('Agrega al menos un producto al apartado'),
          findsOneWidget,
        );
        expect(find.text('Detalle del apartado'), findsOneWidget);
        expect(salida(), isNull);
        expect(
          _posicion(tester, find.byType(FilledButton)),
          moreOrLessEquals(botonAntes),
        );
      },
    );

    testWidgets('bajar el total por debajo de lo abonado no deja guardar', (
      tester,
    ) async {
      final salida = await _abrirDetalleApartado(tester, conSaldo());

      final tarjeta = find.byKey(const ValueKey('producto-0-Licuadora'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(campo('Costo'), '100');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('El costo no cubre lo ya pagado'), findsOneWidget);
      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$400.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(find.text('Detalle del apartado'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('guardar con el cliente y el teléfono vacíos no cierra', (
      tester,
    ) async {
      final salida = await _abrirDetalleApartado(tester, conSaldo());

      await tester.enterText(campo('Cliente'), '');
      await tester.enterText(campo('Teléfono'), '');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Este campo es obligatorio'), findsNWidgets(2));
      expect(
        find.text('Revisa los campos marcados antes de guardar'),
        findsOneWidget,
      );
      expect(find.text('Detalle del apartado'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('el date picker no ofrece fechas anteriores a la creación', (
      tester,
    ) async {
      final nuevo = hoy().add(const Duration(days: 2));
      await _abrirDetalleApartado(
        tester,
        conUnProducto().copyWith(vencimiento: nuevo),
      );

      await tester.tap(find.text(formatearFecha(nuevo)));
      await tester.pumpAndSettle();

      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, DateTime(2026, 1, 15));
      expect(picker.lastDate, DateTime(2030));
    });

    testWidgets('corregir el vencimiento recalcula el estado en la pantalla', (
      tester,
    ) async {
      final vencido = hoy().subtract(const Duration(days: 2));
      final mesSiguiente = DateTime(hoy().year, hoy().month + 1, 1);
      final salida = await _abrirDetalleApartado(
        tester,
        conUnProducto().copyWith(vencimiento: vencido),
      );

      expect(chip('Retrasado'), findsOneWidget);
      expect(
        find.text(
          'Venció el ${formatearFecha(vencido)} y todavía tiene saldo pendiente.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text(formatearFecha(vencido)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(chip('Activo'), findsOneWidget);
      expect(find.textContaining('Venció el'), findsNothing);
      expect(find.text(formatearFecha(mesSiguiente)), findsOneWidget);

      await _tappingGuardar(tester, 'Guardar cambios');

      expect(salida()?.vencimiento, mesSiguiente);
      expect(salida()?.estado, ApartadoEstado.activo);
    });

    testWidgets('un registro inconsistente no rompe el date picker', (
      tester,
    ) async {
      await _abrirDetalleApartado(
        tester,
        Apartado(
          id: 'A-901',
          cliente: 'Cliente de prueba',
          creadoPor: 'Vendedor',
          fechaCreacion: DateTime(2026, 5, 1),
          vencimiento: DateTime(2026, 3, 1),
          telefono: '555',
          productos: const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
        ),
      );

      await tester.tap(find.text('01/03/2026'));
      await tester.pumpAndSettle();

      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, DateTime(2026, 3, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('guardar devuelve el apartado actualizado sin preguntar', (
      tester,
    ) async {
      final salida = await _abrirDetalleApartado(tester, conSaldo());

      await tester.enterText(campo('Cliente'), 'Ana Actualizada');
      await tester.pumpAndSettle();
      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Maceta',
        costo: '100',
      );
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del apartado'), findsNothing);
      expect(salida()?.cliente, 'Ana Actualizada');
      expect(salida()?.telefono, '+52 55 0000 0000');
      expect(salida()?.resumenProductos, 'Licuadora y 2 más');
      expect(salida()?.total, 1300);
      expect(salida()?.saldo, 900);
      expect(salida()?.id, 'A-900');
      expect(salida()?.creadoPor, 'Vendedor');
      expect(salida()?.fechaCreacion, DateTime(2026, 1, 15));
    });

    testWidgets('el guardado se refleja en el listado', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sofía Herrera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sofía Herrera'));
      await tester.pumpAndSettle();

      await _tappingAgregarProductoApartado(
        tester,
        nombre: 'Maceta',
        costo: '100',
      );
      await _tappingGuardar(tester, 'Guardar cambios');

      expect(find.text('Sartén y 2 más'), findsOneWidget);
      expect(find.text('Total: \$800.00'), findsOneWidget);
      expect(find.text('Saldo: \$400.00'), findsOneWidget);
      expect(mockApartados.firstWhere((a) => a.id == 'A-005').total, 800);
    });
  });

  group('abono sin costo definido', () {
    testWidgets('acepta cualquier monto porque no hay tope', (tester) async {
      Abono? resultado;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push<Abono>(
                    context,
                    MaterialPageRoute<Abono>(
                      builder: (context) =>
                          const AbonoPedidoScreen(saldoDisponible: null),
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Este pedido no tiene costo definido, los abonos se acumulan.',
        ),
        findsOneWidget,
      );

      await tester.enterText(campo('Monto'), '10000');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(resultado?.monto, 10000);
    });
  });

  group('lista de pedidos', () {
    tearDown(
      () => mockPedidosProductos.removeWhere((p) => p.id.startsWith('tmp-')),
    );

    double altoFiltros(WidgetTester tester) => tester
        .getSize(find.byType(ConstraintsTransformBox, skipOffstage: false))
        .height;

    testWidgets('incluye pedidos del último día del rango', (tester) async {
      final ahora = DateTime.now();
      final inicio = DateTime(ahora.year, ahora.month, 1);
      final fin = DateTime(ahora.year, ahora.month + 1, 1);
      mockPedidosProductos.insert(
        0,
        pedidoConFecha(DateTime(fin.year, fin.month, fin.day, 18)),
      );
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      final botonFiltro = find.byTooltip('Filtrar por fechas');
      final chips = Scrollable.of(tester.element(botonFiltro));
      chips.position.jumpTo(chips.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('${formatearFecha(inicio)} — ${formatearFecha(fin)}'),
        findsOneWidget,
      );
      expect(find.text('Cliente de prueba'), findsOneWidget);
    });

    testWidgets('el chip Retrasado incluye los pedidos vencidos', (
      tester,
    ) async {
      mockPedidosProductos.insert(0, pedidoConFecha(DateTime(2014, 6, 1)));
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Retrasado'));
      await tester.pumpAndSettle();

      expect(find.text('Cliente de prueba'), findsOneWidget);
      expect(find.text('Retrasado'), findsWidgets);
    });

    testWidgets('el chip Pendiente excluye los vencidos', (tester) async {
      mockPedidosProductos.insert(0, pedidoConFecha(DateTime(2014, 6, 1)));
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Pendiente'));
      await tester.pumpAndSettle();

      expect(find.text('Cliente de prueba'), findsNothing);
    });

    testWidgets('no ofrece chips de Entregado ni Cancelado', (tester) async {
      // Esos dos estados ya están en el historial: en la lista devolverían
      // siempre una lista vacía, así que sus chips viven solo allí.
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Todos'), findsOneWidget);
      for (final abierto in const ['Pendiente', 'Pagado', 'Retrasado']) {
        expect(find.widgetWithText(ChoiceChip, abierto), findsOneWidget);
      }
      expect(find.widgetWithText(ChoiceChip, 'Entregado'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Cancelado'), findsNothing);
    });

    testWidgets('ofrece quitar filtros cuando nada coincide', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ningún pedido coincide con los filtros'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();

      expect(find.text('Quitar filtros'), findsNothing);
      expect(find.text('Carlos Ramírez'), findsOneWidget);
    });

    testWidgets('muestra el saldo en la tarjeta', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saldo pendiente: \$600.00'), findsOneWidget);
      expect(find.text('Pagado por completo'), findsOneWidget);
    });

    testWidgets('el chip Pagado filtra los pedidos con el saldo cubierto', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      final chip = find.widgetWithText(ChoiceChip, 'Pagado');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();

      expect(find.text('Carlos Ramírez'), findsOneWidget);
      expect(find.text('Ricardo Salas'), findsOneWidget);
      expect(find.text('Laura Gómez'), findsNothing);
    });

    testWidgets(
      'al bajar se ocultan los filtros y al subir vuelven sin llegar arriba',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: PedidosProductosScreen()),
        );
        await tester.pumpAndSettle();

        final buscador = find.widgetWithIcon(TextField, Icons.search);
        final chips = find.widgetWithText(ChoiceChip, 'Todos');
        expect(altoFiltros(tester), greaterThan(100));
        expect(buscador, findsOneWidget);
        expect(chips, findsOneWidget);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pumpAndSettle();

        expect(altoFiltros(tester), moreOrLessEquals(0));
        expect(buscador, findsNothing);
        expect(chips, findsNothing);
        expect(find.byType(AppBar), findsOneWidget);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
        await tester.pumpAndSettle();

        final controller = tester
            .widget<CustomScrollView>(find.byType(CustomScrollView))
            .controller!;
        expect(controller.offset, greaterThan(200));
        expect(altoFiltros(tester), greaterThan(100));
        expect(buscador, findsOneWidget);
        expect(chips, findsOneWidget);
      },
    );

    testWidgets('el buscador conserva lo escrito al ocultarse y volver', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'and',
      );
      await tester.pumpAndSettle();

      expect(find.text('Andrés Torres'), findsOneWidget);
      expect(find.text('Carlos Ramírez'), findsNothing);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(altoFiltros(tester), moreOrLessEquals(0));
      expect(find.byType(TextField, skipOffstage: false), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 500));
      await tester.pumpAndSettle();

      expect(find.text('and'), findsOneWidget);
      expect(find.text('Andrés Torres'), findsOneWidget);
      expect(find.text('Carlos Ramírez'), findsNothing);
    });
  });

  group('lista de manualidades', () {
    tearDown(
      () => mockManualidades.removeWhere((m) => m.id.startsWith('tmp-')),
    );

    Future<void> abrirLista(WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();
    }

    Future<void> tappingChip(WidgetTester tester, String estado) async {
      final chip = find.widgetWithText(FilterChip, estado);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    testWidgets('el chip Retrasado incluye los trabajos vencidos', (
      tester,
    ) async {
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(2014, 6, 1))
            .copyWith(cliente: 'Cliente de prueba'),
      );
      await abrirLista(tester);

      await tappingChip(tester, 'Retrasado');

      expect(find.text('Cliente de prueba'), findsOneWidget);
      expect(find.text('Retrasado'), findsWidgets);
    });

    testWidgets('el chip Pendiente excluye los trabajos vencidos', (
      tester,
    ) async {
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(2014, 6, 1))
            .copyWith(cliente: 'Cliente de prueba'),
      );
      await abrirLista(tester);

      await tappingChip(tester, 'Pendiente');

      expect(find.text('Cliente de prueba'), findsNothing);
    });

    testWidgets('no ofrece chips de Entregado ni Cancelado', (tester) async {
      // El filtro por los dos terminales vive en el historial, donde sí hay
      // registros con esos estados.
      await abrirLista(tester);

      expect(find.widgetWithText(FilterChip, 'Todos'), findsOneWidget);
      for (final abierto in const [
        'Pendiente',
        'Completado',
        'Retrasado',
        'Pagado',
      ]) {
        expect(find.widgetWithText(FilterChip, abierto), findsOneWidget);
      }
      expect(find.widgetWithText(FilterChip, 'Entregado'), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Cancelado'), findsNothing);
    });

    testWidgets('el badge de la tarjeta se recalcula con la fecha vencida', (
      tester,
    ) async {
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(2014, 6, 1))
            .copyWith(cliente: 'Cliente de prueba'),
      );
      await abrirLista(tester);

      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Cliente de prueba'),
            matching: find.byType(Card),
          ),
          matching: find.text('Retrasado'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('el filtro Pagado se puede activar y desactivar', (
      tester,
    ) async {
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(2030, 1, 1)).copyWith(
          cliente: 'Cliente sin chip',
          anticipo: 450.0,
          productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
        ),
      );
      await abrirLista(tester);

      final chipPagado = find.widgetWithText(FilterChip, 'Pagado');
      expect(chipPagado, findsOneWidget);
      expect(tester.widget<FilterChip>(chipPagado).selected, isFalse);

      await tappingChip(tester, 'Pagado');
      expect(tester.widget<FilterChip>(chipPagado).selected, isTrue);

      await tappingChip(tester, 'Pagado');
      expect(tester.widget<FilterChip>(chipPagado).selected, isFalse);

      // Con el saldo cubierto el trabajo sigue mostrando su estado real: sin
      // fecha vencida y sin producción terminada, es Pendiente.
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Cliente sin chip'),
            matching: find.byType(Card),
          ),
          matching: find.text('Pendiente'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Pagado solo incluye pendiente o retrasado con saldo cero', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Manualidad registro(
        String id,
        String cliente,
        DateTime fecha, {
        EstadoManualidad estado = EstadoManualidad.pendiente,
        bool pagado = false,
        List<Abono> abonos = const [],
      }) => Manualidad(
        id: 'tmp-spec25-$id',
        cliente: cliente,
        producto: 'Producto',
        fechaEntrega: fecha,
        estado: estado,
        creadoPor: 'Test',
        createdAt: DateTime(2026),
        pagado: pagado,
        abonos: abonos,
        productos: const [ProductoManualidad(nombre: 'Producto', costo: 100)],
      );

      mockManualidades.insertAll(0, [
        registro('pendiente', 'Pagada pendiente', DateTime(2030), pagado: true),
        registro(
          'retrasada',
          'Pagada retrasada',
          DateTime(2014),
          abonos: [Abono(fecha: DateTime(2014), monto: 100)],
        ),
        registro(
          'parcial',
          'Parcial retrasada',
          DateTime(2013),
          abonos: [Abono(fecha: DateTime(2013), monto: 40)],
        ),
        registro('sin-abonos', 'Sin abonos retrasada', DateTime(2012)),
        registro(
          'saldo-negativo',
          'Saldo negativo retrasada',
          DateTime(2011),
          abonos: [Abono(fecha: DateTime(2011), monto: 101)],
        ),
        registro(
          'entregada',
          'Entregada pagada',
          DateTime(2030),
          estado: EstadoManualidad.entregado,
          pagado: true,
        ),
      ]);
      await abrirLista(tester);

      await tappingChip(tester, 'Pagado');

      expect(find.text('Pagada pendiente'), findsOneWidget);
      expect(find.text('Pagada retrasada'), findsOneWidget);
      expect(find.text('Parcial retrasada'), findsNothing);
      expect(find.text('Sin abonos retrasada'), findsNothing);
      expect(find.text('Saldo negativo retrasada'), findsNothing);
      expect(find.text('Entregada pagada'), findsNothing);
    });

    testWidgets('un Entregado pagado queda en el historial, no en la lista', (
      tester,
    ) async {
      final entregada = Manualidad(
        id: 'tmp-spec25-entregado-historial',
        cliente: 'Entregada pagada historial',
        producto: 'Producto',
        fechaEntrega: DateTime(2030),
        estado: EstadoManualidad.entregado,
        creadoPor: 'Test',
        createdAt: DateTime(2026),
        pagado: true,
        productos: const [ProductoManualidad(nombre: 'Producto', costo: 100)],
        fechaCierre: DateTime.now(),
      );
      mockManualidades.insert(0, entregada);
      await abrirLista(tester);

      await tappingChip(tester, 'Pagado');
      expect(find.text('Entregada pagada historial'), findsNothing);

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de manualidades'), findsOneWidget);
      expect(find.text('Entregada pagada historial'), findsOneWidget);
    });

    testWidgets('Pagado se combina con la búsqueda y la conserva', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Manualidad registro(String id, String cliente) => Manualidad(
        id: 'tmp-spec25-$id',
        cliente: cliente,
        producto: 'Producto',
        fechaEntrega: DateTime(2030),
        estado: EstadoManualidad.pendiente,
        creadoPor: 'Test',
        createdAt: DateTime(2026),
        pagado: true,
        productos: const [ProductoManualidad(nombre: 'Producto', costo: 100)],
      );

      mockManualidades.insertAll(0, [
        registro('busqueda-ana', 'Ana filtro'),
        registro('busqueda-beto', 'Beto filtro'),
      ]);
      await abrirLista(tester);

      final buscador = find.byType(TextField);
      await tester.enterText(buscador, 'Ana filtro');
      await tester.pumpAndSettle();
      await tappingChip(tester, 'Pagado');

      expect(find.text('Ana filtro'), findsNWidgets(2));
      expect(find.text('Beto filtro'), findsNothing);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Ana filtro',
      );
    });

    testWidgets('el chip Completado no absorbe los trabajos vencidos', (
      tester,
    ) async {
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(2014, 6, 1))
            .copyWith(cliente: 'Cliente de prueba'),
      );
      await abrirLista(tester);

      await tappingChip(tester, 'Completado');

      expect(find.text('Cliente de prueba'), findsNothing);
      expect(find.text('Lucía Fernández'), findsOneWidget);
    });

    testWidgets('la búsqueda por cliente filtra la lista', (tester) async {
      await abrirLista(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'carlos',
      );
      await tester.pumpAndSettle();

      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Ana Torres'), findsNothing);
    });

    testWidgets('incluye trabajos del último día del rango', (tester) async {
      final ahora = DateTime.now();
      final fin = DateTime(ahora.year, ahora.month + 1, 1);
      mockManualidades.insert(
        0,
        manualidadConFecha(DateTime(fin.year, fin.month, fin.day, 18)).copyWith(
          cliente: 'Cliente de prueba',
          estado: EstadoManualidad.completado,
        ),
      );
      await abrirLista(tester);

      await tester.ensureVisible(find.byTooltip('Filtrar por fechas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filtrar por fechas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Cliente de prueba'), findsOneWidget);
    });

    testWidgets('muestra Sin resultados cuando nada coincide', (tester) async {
      await abrirLista(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin resultados'), findsOneWidget);
    });
  });

  group('diálogos de confirmación', () {
    PedidoProducto pedidoConAbono() => pedidoConFecha(DateTime(2026)).copyWith(
      costo: 500.0,
      anticipo: 100.0,
      abonos: [Abono(monto: 150, fecha: DateTime(2026, 3, 10))],
    );

    testWidgets('eliminar abono muestra el abono a eliminar', (tester) async {
      final pedido = pedidoConAbono();
      await _abrirDetalle(tester, pedido);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar este abono?'), findsOneWidget);
      expect(
        find.text('Se eliminará el abono de \$150.00 del 10/03/2026.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('\$400.00'), findsOneWidget);
    });

    testWidgets('cancelar la eliminación conserva el abono', (tester) async {
      final pedido = pedidoConAbono();
      await _abrirDetalle(tester, pedido);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar este abono?'), findsNothing);
      expect(find.text('Abonos (1)'), findsOneWidget);
      expect(find.text('\$150.00'), findsWidgets);
    });

    testWidgets('marcar como entregado anuncia el estado final', (
      tester,
    ) async {
      await _abrirDetalle(tester, pedidoConAbono());
      await tester.ensureVisible(find.text('Marcar como entregado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar como entregado'));
      await tester.pumpAndSettle();

      expect(find.text('¿Marcar como entregado?'), findsOneWidget);
      expect(
        find.text('El pedido de Cliente de prueba quedará como entregado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, entregado'));
      await tester.pumpAndSettle();

      expect(find.text('¿Marcar como entregado?'), findsNothing);
      expect(find.text('Entregado'), findsOneWidget);
    });

    testWidgets('cancelar el pedido anuncia el estado final', (tester) async {
      await _abrirDetalle(tester, pedidoConAbono());
      await tester.ensureVisible(find.text('Marcar como cancelado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar como cancelado'));
      await tester.pumpAndSettle();

      expect(find.text('¿Cancelar este pedido?'), findsOneWidget);
      expect(
        find.text('El pedido de Cliente de prueba quedará como cancelado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('¿Cancelar este pedido?'), findsNothing);
      expect(find.text('Cancelado'), findsOneWidget);
    });
  });

  group('lista de historial', () {
    tearDown(
      () => mockPedidosProductos.removeWhere((p) => p.id.startsWith('tmp-')),
    );

    PedidoProducto cerradoTmp(
      String sufijo, {
      String cliente = 'Cliente de prueba',
      String producto = 'Producto de prueba',
      DateTime? solicitud,
      DateTime? cierre,
      EstadoPedido estado = EstadoPedido.entregado,
    }) => PedidoProducto(
      id: 'tmp-h$sufijo',
      cliente: cliente,
      producto: producto,
      fechaSolicitada: solicitud ?? DateTime.now(),
      usuarioCreador: 'Test',
      estado: estado,
      fechaCierre: cierre,
    );

    void vistaAlta(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> abrirHistorial(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      final boton = find.byTooltip('Historial');
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    Future<void> aplicarRango(WidgetTester tester) async {
      final botonFiltro = find.byTooltip('Filtrar por fechas');
      await tester.ensureVisible(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('el botón del AppBar abre el historial', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Historial'), findsOneWidget);

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de pedidos'), findsOneWidget);
      expect(find.byType(HistorialPedidosScreen), findsOneWidget);
    });

    testWidgets('lista los cerrados y deja fuera los abiertos', (tester) async {
      await abrirHistorial(tester);

      expect(find.text('Fernanda Castillo'), findsOneWidget);
      expect(find.text('Carlos Ramírez'), findsNothing);
      expect(find.text('Laura Gómez'), findsNothing);
      expect(find.text('Pendiente'), findsNothing);
      expect(find.text('Retrasado'), findsNothing);
    });

    testWidgets('la purga borra lo cerrado hace más de 21 días', (
      tester,
    ) async {
      final viejo = cerradoTmp(
        'viejo',
        cliente: 'Cerrado hace mucho',
        cierre: DateTime.now().subtract(const Duration(days: 30)),
      );
      final reciente = cerradoTmp(
        'reciente',
        cliente: 'Cerrado hace poco',
        cierre: DateTime.now().subtract(const Duration(days: 5)),
      );
      mockPedidosProductos.addAll([viejo, reciente]);

      await abrirHistorial(tester);

      expect(find.text('Cerrado hace mucho'), findsNothing);
      expect(find.text('Cerrado hace poco'), findsOneWidget);
      expect(mockPedidosProductos, isNot(contains(viejo)));
      expect(mockPedidosProductos, contains(reciente));
    });

    testWidgets('ordena por fecha de cierre descendente y deja los nulos al '
        'final', (tester) async {
      vistaAlta(tester);
      final ahora = DateTime.now();
      mockPedidosProductos.addAll([
        cerradoTmp(
          'reciente',
          cliente: 'Cierre reciente',
          cierre: ahora.subtract(const Duration(days: 2)),
        ),
        cerradoTmp(
          'medio',
          cliente: 'Cierre medio',
          cierre: ahora.subtract(const Duration(days: 10)),
        ),
        cerradoTmp('nulo', cliente: 'Cierre sin fecha'),
      ]);

      await abrirHistorial(tester);

      final yReciente = tester.getTopLeft(find.text('Cierre reciente')).dy;
      final yMedio = tester.getTopLeft(find.text('Cierre medio')).dy;
      final yNulo = tester.getTopLeft(find.text('Cierre sin fecha')).dy;
      expect(yReciente, lessThan(yMedio));
      expect(yMedio, lessThan(yNulo));
    });

    testWidgets('la tarjeta muestra la fecha de cierre y su copy sin fecha', (
      tester,
    ) async {
      vistaAlta(tester);
      final cierre = DateTime.now();
      mockPedidosProductos.add(
        cerradoTmp('cierre', cliente: 'Cliente con cierre', cierre: cierre),
      );

      await abrirHistorial(tester);

      expect(find.text('Cerrado el ${formatearFecha(cierre)}'), findsOneWidget);
      expect(find.text('Sin fecha de cierre'), findsOneWidget);
    });

    testWidgets('el buscador filtra por cliente y por producto', (
      tester,
    ) async {
      mockPedidosProductos.add(
        cerradoTmp(
          'busqueda',
          cliente: 'Cliente buscado',
          producto: 'Producto buscado',
          cierre: DateTime.now(),
        ),
      );

      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
      expect(find.text('Fernanda Castillo'), findsNothing);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Producto buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
    });

    testWidgets('los chips son Todos, Entregado y Cancelado, y filtran', (
      tester,
    ) async {
      mockPedidosProductos.add(
        cerradoTmp('entregado', cliente: 'Cliente entregado'),
      );

      await abrirHistorial(tester);

      expect(find.widgetWithText(ChoiceChip, 'Todos'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Entregado'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Cancelado'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Pendiente'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Retrasado'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Pagado'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cancelado'));
      await tester.pumpAndSettle();
      expect(find.text('Fernanda Castillo'), findsOneWidget);
      expect(find.text('Cliente entregado'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Entregado'));
      await tester.pumpAndSettle();
      expect(find.text('Cliente entregado'), findsOneWidget);
      expect(find.text('Fernanda Castillo'), findsNothing);
    });

    testWidgets('el rango incluye un cierre cuya solicitud cae fuera', (
      tester,
    ) async {
      final ahora = DateTime.now();
      mockPedidosProductos.add(
        cerradoTmp(
          'rango',
          cliente: 'Cliente del rango',
          solicitud: DateTime(2014, 6, 1),
          cierre: ahora,
        ),
      );

      await abrirHistorial(tester);
      await aplicarRango(tester);

      expect(
        find.text(
          '${formatearFecha(DateTime(ahora.year, ahora.month, 1))} — '
          '${formatearFecha(DateTime(ahora.year, ahora.month + 1, 1))}',
        ),
        findsOneWidget,
      );
      expect(find.text('Cliente del rango'), findsOneWidget);
    });

    testWidgets('el rango excluye los cierres nulos', (tester) async {
      await abrirHistorial(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cancelado'));
      await tester.pumpAndSettle();
      expect(find.text('Fernanda Castillo'), findsOneWidget);

      await aplicarRango(tester);

      expect(find.text('Fernanda Castillo'), findsNothing);
      expect(
        find.text('Ningún pedido coincide con los filtros'),
        findsOneWidget,
      );
    });

    testWidgets('ofrece quitar filtros cuando nada coincide', (tester) async {
      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ningún pedido coincide con los filtros'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();

      expect(find.text('Quitar filtros'), findsNothing);
      expect(find.text('Fernanda Castillo'), findsOneWidget);
    });

    testWidgets('un historial sin registros muestra su copy', (tester) async {
      final guardados = List<PedidoProducto>.from(mockPedidosProductos);
      addTearDown(() {
        mockPedidosProductos
          ..clear()
          ..addAll(guardados);
      });
      mockPedidosProductos.clear();

      await abrirHistorial(tester);

      expect(
        find.text('Todavía no hay pedidos en el historial'),
        findsOneWidget,
      );
      expect(
        find.text('Usa este espacio para revisar los pedidos cerrados'),
        findsOneWidget,
      );
      expect(find.text('Quitar filtros'), findsNothing);
    });

    testWidgets('tocar una card abre el detalle de solo lectura', (
      tester,
    ) async {
      await abrirHistorial(tester);

      await tester.tap(find.text('Fernanda Castillo'));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin abonos registrados'), findsOneWidget);
    });
  });

  group('detalle del historial', () {
    PedidoProducto cerrado(
      String sufijo, {
      DateTime? cierre,
      double? costo,
      double? anticipo,
      List<Abono> abonos = const [],
    }) => PedidoProducto(
      id: 'tmp-d$sufijo',
      cliente: 'Cliente del historial',
      producto: 'Vestido de noche',
      fechaSolicitada: DateTime(2026, 9, 1),
      usuarioCreador: 'Ana Gómez',
      estado: EstadoPedido.entregado,
      costo: costo,
      anticipo: anticipo,
      fechaCierre: cierre ?? DateTime(2026, 9, 20),
      abonos: abonos,
    );

    Future<void> abrirDetalle(
      WidgetTester tester,
      PedidoProducto pedido,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          PedidoProductoHistorialDetalleScreen(pedido: pedido),
                    ),
                  ),
                  child: const Text('Abrir historial'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir historial'));
      await tester.pumpAndSettle();
    }

    testWidgets('muestra cabecera, resumen y abonos', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '1',
          costo: 1000,
          anticipo: 200,
          abonos: [
            Abono(fecha: DateTime(2026, 9, 5), monto: 150),
            Abono(fecha: DateTime(2026, 9, 15), monto: 300),
          ],
        ),
      );

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.text('Cliente del historial'), findsOneWidget);
      expect(find.text('Vestido de noche'), findsOneWidget);
      expect(find.text('Sin teléfono'), findsOneWidget);
      expect(find.text('Registrado por: Ana Gómez'), findsOneWidget);
      expect(find.text('tmp-d1 · Cerrado el 20/09/2026'), findsOneWidget);
      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Costo'), findsOneWidget);
      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$1000.00'), findsOneWidget);
      expect(find.text('\$200.00'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('\$450.00'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('\$350.00'), findsOneWidget);
      expect(find.text('Abonos (2)'), findsOneWidget);
      expect(find.text('\$150.00'), findsOneWidget);
      expect(find.text('\$300.00'), findsOneWidget);

      final yReciente = tester.getTopLeft(find.text('15/09/2026')).dy;
      final yAntiguo = tester.getTopLeft(find.text('05/09/2026')).dy;
      expect(yReciente, lessThan(yAntiguo));
    });

    testWidgets('un cierre nulo se anuncia como tal', (tester) async {
      final pedido = pedidoConFecha(DateTime(2026))
          .copyWith(estado: EstadoPedido.cancelado);
      await tester.pumpWidget(
        MaterialApp(home: PedidoProductoHistorialDetalleScreen(pedido: pedido)),
      );
      await tester.pumpAndSettle();

      expect(find.text('${pedido.id} · Sin fecha de cierre'), findsOneWidget);
      expect(find.text('Cancelado'), findsOneWidget);
    });

    testWidgets('avisa el saldo a favor del cliente', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '2',
          costo: 150,
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 200)],
        ),
      );

      expect(find.text('Saldo a favor del cliente'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(
        find.text(
          'Hay más dinero pagado que el costo del pedido. Ajusta el costo, '
          'el anticipo o elimina abonos para cuadrarlo.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('avisa que el pedido está pagado por completo', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '3',
          costo: 100,
          anticipo: 40,
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 60)],
        ),
      );

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('\$0.00'), findsOneWidget);
      expect(find.text('El pedido está pagado por completo.'), findsOneWidget);
    });

    testWidgets('avisa que no hay costo definido', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '4',
          anticipo: 80,
          abonos: [
            Abono(fecha: DateTime(2026, 9, 3), monto: 30),
            Abono(fecha: DateTime(2026, 9, 8), monto: 20),
          ],
        ),
      );

      expect(find.text('Sin costo definido'), findsOneWidget);
      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$80.00'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(
        find.text(
          'El pedido no tiene costo definido, los abonos solo se acumulan.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no ofrece controles ni pide confirmar al salir', (
      tester,
    ) async {
      await abrirDetalle(tester, cerrado('5', costo: 500));

      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Guardar cambios'), findsNothing);
      expect(find.text('Marcar como entregado'), findsNothing);
      expect(find.text('Marcar como cancelado'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsNothing);
      expect(
        find.text('Hay cambios sin guardar. Si sales ahora se perderán.'),
        findsNothing,
      );
      expect(find.byType(PedidoProductoHistorialDetalleScreen), findsNothing);
    });
  });

  group('historial de manualidades', () {
    // El historial purga la lista global desde `initState`, así que el grupo
    // guarda y restaura `mockManualidades` completo: no solo los `tmp-`, que un
    // `removeWhere` dejaría en el mismo estado, sino también los registros del
    // mock que la purga pudo borrar.
    late List<Manualidad> guardados;

    setUp(() => guardados = List<Manualidad>.from(mockManualidades));
    tearDown(
      () => mockManualidades
        ..clear()
        ..addAll(guardados),
    );

    Manualidad cerradoTmp(
      String sufijo, {
      String cliente = 'Cliente de prueba',
      String producto = 'Producto de prueba',
      DateTime? entrega,
      DateTime? cierre,
      EstadoManualidad estado = EstadoManualidad.entregado,
    }) => Manualidad(
      id: 'tmp-h$sufijo',
      cliente: cliente,
      producto: producto,
      fechaEntrega: entrega ?? DateTime.now(),
      estado: estado,
      creadoPor: 'Test',
      createdAt: DateTime(2026),
      fechaCierre: cierre,
    );

    Future<void> abrirListado(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ManualidadesScreen()));
      await tester.pumpAndSettle();
    }

    Future<void> abrirHistorial(WidgetTester tester) async {
      await abrirListado(tester);

      final boton = find.byTooltip('Historial');
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    Future<void> aplicarRango(WidgetTester tester, DateTime mesActual) async {
      final botonFiltro = find.byTooltip('Filtrar por fechas');
      await tester.ensureVisible(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(botonFiltro);
      await tester.pumpAndSettle();

      // El calendario del `showDateRangePicker` cambia de layout con el tamaño de
      // la vista (a 900x2400 lo muestra a pantalla completa, con cuatro meses
      // apilados), así que los días se buscan por su etiqueta de semántica y
      // no por posición: el 1 del mes actual abre el rango y el del mes
      // siguiente lo cierra.
      final l10n = MaterialLocalizations.of(
        tester.element(find.byType(Dialog).first),
      );
      for (final mes in [
        DateTime(mesActual.year, mesActual.month, 1),
        DateTime(mesActual.year, mesActual.month + 1, 1),
      ]) {
        final dia = find.bySemanticsLabel(
          RegExp('${RegExp.escape(l10n.formatFullDate(mes))}\$'),
        );
        await tester.ensureVisible(dia);
        await tester.pumpAndSettle();
        await tester.tap(dia);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    String bandaRango(DateTime mesActual) =>
        '${formatearFecha(DateTime(mesActual.year, mesActual.month, 1))} — '
        '${formatearFecha(DateTime(mesActual.year, mesActual.month + 1, 1))}';

    testWidgets('el botón del AppBar abre el historial', (tester) async {
      await abrirListado(tester);

      expect(find.byTooltip('Historial'), findsOneWidget);

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de manualidades'), findsOneWidget);
      expect(find.byType(HistorialManualidadesScreen), findsOneWidget);
    });

    testWidgets('el listado principal ya no muestra los cerrados', (
      tester,
    ) async {
      await abrirListado(tester);

      expect(find.text('Pedro Gutiérrez'), findsNothing);
      expect(find.text('Ricardo Salas'), findsNothing);
      expect(find.text('Héctor Nieto'), findsNothing);
    });

    testWidgets('un Completado sigue en el listado principal', (tester) async {
      await abrirListado(tester);

      expect(find.text('Lucía Fernández'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Lucía Fernández'),
            matching: find.byType(Card),
          ),
          matching: find.text('Completado'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Lucía Fernández'), findsNothing);
    });

    testWidgets('lista los cerrados y deja fuera los abiertos', (tester) async {
      await abrirHistorial(tester);

      expect(find.text('Ricardo Salas'), findsOneWidget);
      expect(find.text('Ana Torres'), findsNothing);
      expect(find.text('Carlos Mendoza'), findsNothing);
      expect(find.text('Lucía Fernández'), findsNothing);
      expect(find.text('Pendiente'), findsNothing);
      expect(find.text('Completado'), findsNothing);
    });

    testWidgets('la purga borra lo cerrado hace más de 21 días', (
      tester,
    ) async {
      final viejo = cerradoTmp(
        'viejo',
        cliente: 'Cerrado hace mucho',
        cierre: DateTime.now().subtract(const Duration(days: 30)),
      );
      final reciente = cerradoTmp(
        'reciente',
        cliente: 'Cerrado hace poco',
        cierre: DateTime.now().subtract(const Duration(days: 5)),
      );
      mockManualidades.addAll([viejo, reciente]);

      await abrirHistorial(tester);

      expect(find.text('Cerrado hace mucho'), findsNothing);
      expect(find.text('Cerrado hace poco'), findsOneWidget);
      expect(mockManualidades, isNot(contains(viejo)));
      expect(mockManualidades, contains(reciente));
    });

    testWidgets('ordena por fecha de cierre descendente y deja los nulos al '
        'final', (tester) async {
      final ahora = DateTime.now();
      mockManualidades.addAll([
        cerradoTmp(
          'reciente',
          cliente: 'Cierre reciente',
          cierre: ahora.subtract(const Duration(days: 2)),
        ),
        cerradoTmp(
          'medio',
          cliente: 'Cierre medio',
          cierre: ahora.subtract(const Duration(days: 10)),
        ),
      ]);

      await abrirHistorial(tester);

      final yReciente = tester.getTopLeft(find.text('Cierre reciente')).dy;
      final yMedio = tester.getTopLeft(find.text('Cierre medio')).dy;
      // `m006` es el único cerrado sin fecha del mock: nunca se purga.
      final yNulo = tester.getTopLeft(find.text('Ricardo Salas')).dy;
      expect(yReciente, lessThan(yMedio));
      expect(yMedio, lessThan(yNulo));
    });

    testWidgets('la tarjeta muestra la fecha de cierre y su copy sin fecha', (
      tester,
    ) async {
      final cierre = DateTime.now();
      final entrega = cierre.subtract(const Duration(days: 40));
      mockManualidades.add(
        cerradoTmp(
          'cierre',
          cliente: 'Cliente con cierre',
          entrega: entrega,
          cierre: cierre,
        ),
      );

      await abrirHistorial(tester);

      expect(find.text('Cerrado el ${formatearFecha(cierre)}'), findsOneWidget);
      expect(find.text('Entrega: ${formatearFecha(entrega)}'), findsOneWidget);
      // `m006` es el único cerrado sin fecha del mock: nunca se purga.
      expect(find.text('Sin fecha de cierre'), findsOneWidget);
    });

    testWidgets('el buscador filtra por cliente y por producto', (
      tester,
    ) async {
      mockManualidades.add(
        cerradoTmp(
          'busqueda',
          cliente: 'Cliente buscado',
          producto: 'Producto buscado',
          cierre: DateTime.now(),
        ),
      );

      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
      expect(find.text('Ricardo Salas'), findsNothing);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Producto buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
      expect(find.text('Ricardo Salas'), findsNothing);
    });

    testWidgets('los chips son Todos, Entregado y Cancelado, y filtran', (
      tester,
    ) async {
      mockManualidades.add(
        cerradoTmp('entregado', cliente: 'Cliente entregado'),
      );

      await abrirHistorial(tester);

      expect(find.widgetWithText(ChoiceChip, 'Todos'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Entregado'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Cancelado'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Pendiente'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Completado'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Pagado'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Retrasado'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cancelado'));
      await tester.pumpAndSettle();
      expect(find.text('Ricardo Salas'), findsOneWidget);
      expect(find.text('Cliente entregado'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Entregado'));
      await tester.pumpAndSettle();
      expect(find.text('Cliente entregado'), findsOneWidget);
      expect(find.text('Ricardo Salas'), findsNothing);
    });

    testWidgets('el rango incluye un cierre cuya entrega cae fuera', (
      tester,
    ) async {
      final ahora = DateTime.now();
      mockManualidades
        ..clear()
        ..add(
          cerradoTmp(
            'rango',
            cliente: 'Cliente del rango',
            entrega: DateTime(2014, 6, 1),
            cierre: ahora,
          ),
        );

      await abrirHistorial(tester);
      await aplicarRango(tester, ahora);

      expect(find.text(bandaRango(ahora)), findsOneWidget);
      expect(find.text('Cliente del rango'), findsOneWidget);
    });

    testWidgets('el rango excluye los cierres nulos', (tester) async {
      mockManualidades
        ..clear()
        ..add(
          cerradoTmp(
            'nulo',
            cliente: 'Cierre sin fecha',
            estado: EstadoManualidad.cancelado,
          ),
        );

      await abrirHistorial(tester);
      await aplicarRango(tester, DateTime.now());

      expect(find.text('Cierre sin fecha'), findsNothing);
      expect(
        find.text('Ningún trabajo coincide con los filtros'),
        findsOneWidget,
      );
    });

    testWidgets('ofrece quitar filtros cuando nada coincide', (tester) async {
      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ningún trabajo coincide con los filtros'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();

      expect(find.text('Quitar filtros'), findsNothing);
      expect(find.text('Ricardo Salas'), findsOneWidget);
    });

    testWidgets('un historial sin registros muestra su copy', (tester) async {
      mockManualidades.clear();

      await abrirHistorial(tester);

      expect(
        find.text('Todavía no hay trabajos en el historial'),
        findsOneWidget,
      );
      expect(
        find.text('Usa este espacio para revisar los trabajos cerrados'),
        findsOneWidget,
      );
      expect(find.text('Quitar filtros'), findsNothing);
    });

    testWidgets('tocar una card abre el detalle de solo lectura', (
      tester,
    ) async {
      await abrirHistorial(tester);

      await tester.tap(find.text('Ricardo Salas'));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Abonos (1)'), findsOneWidget);
      expect(find.text('Productos (1)'), findsOneWidget);
    });
  });

  group('detalle del historial de manualidades', () {
    late List<Manualidad> guardados;

    setUp(() => guardados = List<Manualidad>.from(mockManualidades));
    tearDown(
      () => mockManualidades
        ..clear()
        ..addAll(guardados),
    );

    Manualidad cerrado(
      String sufijo, {
      DateTime? cierre,
      String? telefono = '555',
      double? anticipo,
      bool? pagado,
      List<Abono> abonos = const [],
      List<ProductoManualidad> productos = const [
        ProductoManualidad(nombre: 'Vaso', costo: 100),
      ],
      EstadoManualidad estado = EstadoManualidad.entregado,
    }) => Manualidad(
      id: 'tmp-d$sufijo',
      cliente: 'Cliente del historial',
      producto: 'Producto del historial',
      fechaEntrega: DateTime(2026, 9, 10),
      estado: estado,
      creadoPor: 'Ana Gómez',
      createdAt: DateTime(2026, 9, 1),
      telefono: telefono,
      anticipo: anticipo,
      pagado: pagado,
      fechaCierre: cierre ?? DateTime(2026, 9, 20),
      abonos: abonos,
      productos: productos,
    );

    Future<void> abrirDetalle(
      WidgetTester tester,
      Manualidad manualidad,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ManualidadHistorialDetalleScreen(
                        manualidad: manualidad,
                      ),
                    ),
                  ),
                  child: const Text('Abrir historial'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir historial'));
      await tester.pumpAndSettle();
    }

    testWidgets('muestra cabecera, resumen, abonos y productos', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '1',
          anticipo: 20,
          abonos: [
            Abono(fecha: DateTime(2026, 9, 5), monto: 33),
            Abono(fecha: DateTime(2026, 9, 15), monto: 57),
          ],
          productos: const [
            ProductoManualidad(nombre: 'Vaso', costo: 100),
            ProductoManualidad(
              nombre: 'Forro de algodón',
              costo: 50,
              nota: 'Forro a juego, color beige',
            ),
          ],
        ),
      );

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.text('Cliente del historial'), findsOneWidget);
      expect(find.text('Vaso y 1 más'), findsOneWidget);
      expect(find.text('555'), findsOneWidget);
      expect(find.text('Registrado por: Ana Gómez'), findsOneWidget);
      expect(find.text('tmp-d1 · Cerrado el 20/09/2026'), findsOneWidget);
      expect(find.text('Entregado'), findsOneWidget);

      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Costo'), findsOneWidget);
      expect(find.text('\$150.00'), findsOneWidget);
      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$20.00'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('\$90.00'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('\$40.00'), findsOneWidget);

      expect(find.text('Abonos (2)'), findsOneWidget);
      expect(find.text('\$33.00'), findsOneWidget);
      expect(find.text('\$57.00'), findsOneWidget);
      final yAbonoReciente = tester.getTopLeft(find.text('15/09/2026')).dy;
      final yAbonoAntiguo = tester.getTopLeft(find.text('05/09/2026')).dy;
      expect(yAbonoReciente, lessThan(yAbonoAntiguo));

      expect(find.text('Productos (2)'), findsOneWidget);
      expect(find.text('Forro de algodón'), findsOneWidget);
      expect(find.text('Forro a juego, color beige'), findsOneWidget);
      expect(find.text('\$100.00'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
    });

    testWidgets('un producto sin costo lo dice en su fila', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '2',
          productos: const [
            ProductoManualidad(
              nombre: 'Arcoíris de macramé',
              nota: 'El precio se define cuando se mide la pared',
            ),
            ProductoManualidad(nombre: 'Llavero de hilos'),
          ],
        ),
      );

      expect(find.text('Arcoíris de macramé y 1 más'), findsOneWidget);
      expect(
        find.text('El precio se define cuando se mide la pared'),
        findsOneWidget,
      );
      expect(find.text('Sin costo'), findsNWidgets(2));
      expect(find.text('Sin costo definido'), findsOneWidget);
    });

    testWidgets('una lista vacía se anuncia en ambas cards', (tester) async {
      await abrirDetalle(tester, cerrado('3', productos: const []));

      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin productos registrados'), findsOneWidget);
      expect(find.text('Productos (0)'), findsOneWidget);
    });

    testWidgets('un cierre y un teléfono nulos se anuncian como tales', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '4',
          estado: EstadoManualidad.cancelado,
          telefono: null,
        ).copyWith(fechaCierre: null),
      );

      expect(find.text('tmp-d4 · Sin fecha de cierre'), findsOneWidget);
      expect(find.text('Sin teléfono'), findsOneWidget);
      expect(find.text('Cancelado'), findsOneWidget);
    });

    testWidgets('avisa el saldo a favor del cliente', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '5',
          productos: const [ProductoManualidad(nombre: 'Vaso', costo: 150)],
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 200)],
        ),
      );

      expect(find.text('Saldo a favor del cliente'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(
        find.text(
          'Hay más dinero pagado que el costo del pedido. Ajusta el costo, '
          'el anticipo o elimina abonos para cuadrarlo.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('avisa que el trabajo está pagado por completo', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '6',
          anticipo: 40,
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 60)],
        ),
      );

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('\$0.00'), findsOneWidget);
      expect(find.text('El trabajo está pagado por completo.'), findsOneWidget);
    });

    testWidgets('avisa que no hay costo definido', (tester) async {
      await abrirDetalle(
        tester,
        cerrado(
          '7',
          anticipo: 80,
          productos: const [ProductoManualidad(nombre: 'Vaso')],
          abonos: [
            Abono(fecha: DateTime(2026, 9, 3), monto: 30),
            Abono(fecha: DateTime(2026, 9, 8), monto: 20),
          ],
        ),
      );

      expect(find.text('Sin costo definido'), findsOneWidget);
      expect(find.text('Anticipo'), findsOneWidget);
      expect(find.text('\$80.00'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(
        find.text(
          'El trabajo no tiene costo definido, los abonos solo se acumulan.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('avisa que marcaste el trabajo como pagado', (tester) async {
      await abrirDetalle(tester, cerrado('8', pagado: true));

      expect(find.text('Marcaste este trabajo como pagado.'), findsOneWidget);
      // El switch manual y el saldo cubierto son dos caminos al mismo estado, y
      // el aviso los distingue: aquí solo habla el switch.
      expect(find.text('El trabajo está pagado por completo.'), findsNothing);
    });

    testWidgets('no ofrece controles ni pide confirmar al salir', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '9',
          anticipo: 100,
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 100)],
        ),
      );

      expect(find.byType(Form), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Guardar cambios'), findsNothing);
      expect(find.text('Marcar como completado'), findsNothing);
      expect(find.text('Marcar como entregado'), findsNothing);
      expect(find.text('Marcar como cancelado'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNothing);
      expect(find.text('Agregar producto'), findsNothing);
      expect(find.byTooltip('Quitar producto'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsNothing);
      expect(
        find.text('Hay cambios sin guardar. Si sales ahora se perderán.'),
        findsNothing,
      );
      expect(find.byType(ManualidadHistorialDetalleScreen), findsNothing);
    });
  });

  group('historial de apartados', () {
    // El historial purga la lista global desde `initState`, así que el grupo
    // guarda y restaura `mockApartados` completo: no solo los `tmp-`, que un
    // `removeWhere` dejaría en el mismo estado, sino también los registros del
    // mock que la purga pudo borrar.
    late List<Apartado> guardados;

    setUp(() => guardados = List<Apartado>.from(mockApartados));
    tearDown(
      () => mockApartados
        ..clear()
        ..addAll(guardados),
    );

    // Vencido hace tiempo y con el saldo cubierto por el abono fijo de 150:
    // entra al historial por el saldo, no por la fecha.
    Apartado cerradoTmp(
      String sufijo, {
      String cliente = 'Cliente de prueba',
      DateTime? cierre,
      DateTime? vencimiento,
      List<ProductoApartado> productos = const [
        ProductoApartado(nombre: 'Vaso', costo: 100),
        ProductoApartado(nombre: 'Llavero', costo: 50),
      ],
    }) => Apartado(
      id: 'tmp-h$sufijo',
      cliente: cliente,
      creadoPor: 'Test',
      fechaCreacion: DateTime.now().subtract(const Duration(days: 60)),
      vencimiento:
          vencimiento ?? DateTime.now().subtract(const Duration(days: 30)),
      telefono: '555',
      productos: productos,
      abonos: [Abono(fecha: DateTime(2026, 9, 10), monto: 150)],
      fechaCierre: cierre,
    );

    Future<void> abrirListado(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();
    }

    Future<void> abrirHistorial(WidgetTester tester) async {
      await abrirListado(tester);

      final boton = find.byTooltip('Historial');
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    Future<void> aplicarRango(WidgetTester tester, DateTime mesActual) async {
      final botonFiltro = find.byTooltip('Filtrar por fechas');
      await tester.ensureVisible(botonFiltro);
      await tester.pumpAndSettle();
      await tester.tap(botonFiltro);
      await tester.pumpAndSettle();

      // El calendario del `showDateRangePicker` cambia de layout con el tamaño de
      // la vista (a 900x2400 lo muestra a pantalla completa, con cuatro meses
      // apilados), así que los días se buscan por su etiqueta de semántica y
      // no por posición: el 1 del mes actual abre el rango y el del mes
      // siguiente lo cierra.
      final l10n = MaterialLocalizations.of(
        tester.element(find.byType(Dialog).first),
      );
      for (final mes in [
        DateTime(mesActual.year, mesActual.month, 1),
        DateTime(mesActual.year, mesActual.month + 1, 1),
      ]) {
        final dia = find.bySemanticsLabel(
          RegExp('${RegExp.escape(l10n.formatFullDate(mes))}\$'),
        );
        await tester.ensureVisible(dia);
        await tester.pumpAndSettle();
        await tester.tap(dia);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    String bandaRango(DateTime mesActual) =>
        '${formatearFecha(DateTime(mesActual.year, mesActual.month, 1))} — '
        '${formatearFecha(DateTime(mesActual.year, mesActual.month + 1, 1))}';

    testWidgets('el botón del AppBar abre el historial', (tester) async {
      await abrirListado(tester);

      expect(find.byTooltip('Historial'), findsOneWidget);

      await tester.tap(find.byTooltip('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de apartados'), findsOneWidget);
      expect(find.byType(HistorialApartadosScreen), findsOneWidget);
    });

    testWidgets('el listado principal ya no muestra los saldados', (
      tester,
    ) async {
      await abrirListado(tester);

      expect(find.text('Lucía Fernández'), findsNothing);
      expect(find.text('Elena Vargas'), findsNothing);
      expect(find.text('Carla Jiménez'), findsNothing);
      expect(find.text('Rosa Méndez'), findsOneWidget);
    });

    testWidgets('lista los saldados y deja fuera los abiertos', (
      tester,
    ) async {
      await abrirHistorial(tester);

      expect(find.text('Elena Vargas'), findsOneWidget);
      expect(find.text('Carla Jiménez'), findsOneWidget);
      expect(find.text('Rosa Méndez'), findsNothing);
      expect(find.text('Miguel Torres'), findsNothing);
      expect(find.text('Valeria Ríos'), findsNothing);
    });

    testWidgets('un vencido con saldo pendiente no entra al historial', (
      tester,
    ) async {
      mockApartados.add(
        Apartado(
          id: 'tmp-saldo',
          cliente: 'Vencido con saldo',
          creadoPor: 'Test',
          fechaCreacion: DateTime(2026, 1, 1),
          vencimiento: DateTime(2026, 3, 1),
          telefono: '555',
          productos: const [ProductoApartado(nombre: 'Vaso', costo: 100)],
          abonos: [Abono(fecha: DateTime(2026, 2, 1), monto: 50)],
        ),
      );

      await abrirHistorial(tester);

      expect(find.text('Vencido con saldo'), findsNothing);
    });

    testWidgets('la purga borra lo cerrado hace más de 21 días', (
      tester,
    ) async {
      final viejo = cerradoTmp(
        'viejo',
        cliente: 'Cerrado hace mucho',
        cierre: DateTime.now().subtract(const Duration(days: 30)),
      );
      final reciente = cerradoTmp(
        'reciente',
        cliente: 'Cerrado hace poco',
        cierre: DateTime.now().subtract(const Duration(days: 5)),
      );
      mockApartados.addAll([viejo, reciente]);

      await abrirHistorial(tester);

      expect(find.text('Cerrado hace mucho'), findsNothing);
      expect(find.text('Cerrado hace poco'), findsOneWidget);
      expect(mockApartados, isNot(contains(viejo)));
      expect(mockApartados, contains(reciente));
    });

    testWidgets('ordena por fecha de cierre descendente y deja los nulos al '
        'final', (tester) async {
      final ahora = DateTime.now();
      mockApartados
        ..clear()
        ..addAll([
          cerradoTmp(
            'reciente',
            cliente: 'Cierre reciente',
            cierre: ahora.subtract(const Duration(days: 2)),
          ),
          cerradoTmp(
            'medio',
            cliente: 'Cierre medio',
            cierre: ahora.subtract(const Duration(days: 10)),
          ),
          cerradoTmp('nulo', cliente: 'Cierre sin fecha'),
        ]);

      await abrirHistorial(tester);

      final yReciente = tester.getTopLeft(find.text('Cierre reciente')).dy;
      final yMedio = tester.getTopLeft(find.text('Cierre medio')).dy;
      final yNulo = tester.getTopLeft(find.text('Cierre sin fecha')).dy;
      expect(yReciente, lessThan(yMedio));
      expect(yMedio, lessThan(yNulo));
    });

    testWidgets('la tarjeta muestra la fecha de cierre y su copy sin fecha', (
      tester,
    ) async {
      final cierre = DateTime.now();
      mockApartados
        ..clear()
        ..addAll([
          cerradoTmp('cierre', cliente: 'Cliente con cierre', cierre: cierre),
          cerradoTmp('nulo', cliente: 'Cliente sin cierre'),
        ]);

      await abrirHistorial(tester);

      expect(find.text('Cerrado el ${formatearFecha(cierre)}'), findsOneWidget);
      expect(find.text('Sin fecha de cierre'), findsOneWidget);
      expect(find.text('Total: \$150.00'), findsNWidgets(2));
      expect(find.text('Saldo: \$0.00'), findsNWidgets(2));
    });

    testWidgets('el buscador filtra por cliente y por producto', (
      tester,
    ) async {
      mockApartados.add(
        cerradoTmp(
          'busqueda',
          cliente: 'Cliente buscado',
          productos: const [
            ProductoApartado(nombre: 'Producto buscado', costo: 150),
          ],
          cierre: DateTime.now(),
        ),
      );

      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
      expect(find.text('Elena Vargas'), findsNothing);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Producto buscado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cliente buscado'), findsOneWidget);
      expect(find.text('Elena Vargas'), findsNothing);
    });

    testWidgets('el historial no tiene chips de estado de filtro', (
      tester,
    ) async {
      await abrirHistorial(tester);

      expect(find.byType(FilterChip), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      // El rótulo de la card sí dice Liquidado; lo que no existe es el filtro.
      expect(find.text('Liquidado'), findsWidgets);
    });

    testWidgets('las cards dicen Liquidado, no Activo ni Retrasado', (
      tester,
    ) async {
      final ahora = DateTime.now();
      mockApartados
        ..clear()
        ..addAll([
          cerradoTmp(
            'al-dia',
            cliente: 'Pagado antes de vencer',
            vencimiento: ahora.add(const Duration(days: 30)),
            cierre: ahora,
          ),
          cerradoTmp(
            'tarde',
            cliente: 'Pagado con atraso',
            vencimiento: ahora.subtract(const Duration(days: 30)),
            cierre: ahora,
          ),
        ]);

      await abrirHistorial(tester);

      expect(find.text('Liquidado'), findsNWidgets(2));
      expect(find.text('Activo'), findsNothing);
      expect(find.text('Retrasado'), findsNothing);
    });

    testWidgets('el rango lee la fecha de cierre y no el vencimiento', (
      tester,
    ) async {
      final ahora = DateTime.now();
      mockApartados
        ..clear()
        ..add(cerradoTmp('rango', cliente: 'Cliente del rango', cierre: ahora));

      await abrirHistorial(tester);
      await aplicarRango(tester, ahora);

      expect(find.text(bandaRango(ahora)), findsOneWidget);
      expect(find.text('Cliente del rango'), findsOneWidget);
    });

    testWidgets('el rango excluye los cierres nulos', (tester) async {
      mockApartados
        ..clear()
        ..add(cerradoTmp('nulo', cliente: 'Cierre sin fecha'));

      await abrirHistorial(tester);
      await aplicarRango(tester, DateTime.now());

      expect(find.text('Cierre sin fecha'), findsNothing);
      expect(
        find.text('Ningún apartado coincide con los filtros'),
        findsOneWidget,
      );
    });

    testWidgets('ofrece quitar filtros cuando nada coincide', (tester) async {
      await abrirHistorial(tester);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'no existe este cliente',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ningún apartado coincide con los filtros'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();

      expect(find.text('Quitar filtros'), findsNothing);
      expect(find.text('Elena Vargas'), findsOneWidget);
    });

    testWidgets('un historial sin registros muestra su copy', (tester) async {
      mockApartados.clear();

      await abrirHistorial(tester);

      expect(
        find.text('Todavía no hay apartados en el historial'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Usa este espacio para revisar los apartados con el saldo cubierto',
        ),
        findsOneWidget,
      );
      expect(find.text('Quitar filtros'), findsNothing);
    });

    testWidgets('tocar una card abre el detalle de solo lectura', (
      tester,
    ) async {
      await abrirHistorial(tester);

      await tester.tap(find.text('Elena Vargas'));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.byType(ApartadoHistorialDetalleScreen), findsOneWidget);
      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Abonos (2)'), findsOneWidget);
      expect(find.text('Productos (2)'), findsOneWidget);
    });
  });

  group('detalle del historial de apartados', () {
    late List<Apartado> guardados;

    setUp(() => guardados = List<Apartado>.from(mockApartados));
    tearDown(
      () => mockApartados
        ..clear()
        ..addAll(guardados),
    );

    Apartado cerrado(
      String sufijo, {
      DateTime? cierre,
      String telefono = '555',
      List<Abono> abonos = const [],
      List<ProductoApartado> productos = const [
        ProductoApartado(nombre: 'Vaso', costo: 100),
      ],
    }) => Apartado(
      id: 'tmp-d$sufijo',
      cliente: 'Cliente del historial',
      creadoPor: 'Ana Gómez',
      fechaCreacion: DateTime(2026, 9, 1),
      vencimiento: DateTime(2026, 11, 1),
      telefono: telefono,
      productos: productos,
      abonos: abonos,
      fechaCierre: cierre ?? DateTime(2026, 9, 20),
    );

    Future<void> abrirDetalle(WidgetTester tester, Apartado apartado) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          ApartadoHistorialDetalleScreen(apartado: apartado),
                    ),
                  ),
                  child: const Text('Abrir historial'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir historial'));
      await tester.pumpAndSettle();
    }

    testWidgets('muestra cabecera, resumen, abonos y productos', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '1',
          abonos: [
            Abono(fecha: DateTime(2026, 9, 5), monto: 30),
            Abono(fecha: DateTime(2026, 9, 15), monto: 120),
          ],
          productos: const [
            ProductoApartado(nombre: 'Vaso', costo: 100),
            ProductoApartado(
              nombre: 'Forro de algodón',
              costo: 50,
              nota: 'Forro a juego, color beige',
            ),
          ],
        ),
      );

      expect(find.text('Detalle del historial'), findsOneWidget);
      expect(find.text('Cliente del historial'), findsOneWidget);
      expect(find.text('Vaso y 1 más'), findsOneWidget);
      expect(find.text('555'), findsOneWidget);
      expect(find.text('Vencimiento: 01/11/2026'), findsOneWidget);
      expect(find.text('Registrado por: Ana Gómez'), findsOneWidget);
      expect(find.text('tmp-d1 · Creado el 01/09/2026'), findsOneWidget);
      expect(find.text('Cerrado el 20/09/2026'), findsOneWidget);
      expect(find.text('Liquidado'), findsOneWidget);

      expect(find.text('Resumen financiero'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Total abonado'), findsOneWidget);
      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('\$0.00'), findsOneWidget);
      // Total y Total abonado comparten la cifra: el abono cubre los 150.
      expect(find.text('\$150.00'), findsNWidgets(2));

      expect(find.text('Abonos (2)'), findsOneWidget);
      expect(find.text('\$30.00'), findsOneWidget);
      expect(find.text('\$120.00'), findsOneWidget);
      final yAbonoReciente = tester.getTopLeft(find.text('15/09/2026')).dy;
      final yAbonoAntiguo = tester.getTopLeft(find.text('05/09/2026')).dy;
      expect(yAbonoReciente, lessThan(yAbonoAntiguo));

      expect(find.text('Productos (2)'), findsOneWidget);
      expect(find.text('Forro de algodón'), findsOneWidget);
      expect(find.text('Forro a juego, color beige'), findsOneWidget);
      expect(find.text('\$100.00'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
    });

    testWidgets('una lista vacía se anuncia en ambas cards', (tester) async {
      await abrirDetalle(
        tester,
        cerrado('2', abonos: const [], productos: const []),
      );

      expect(find.text('Sin abonos registrados'), findsOneWidget);
      expect(find.text('Abonos (0)'), findsOneWidget);
      expect(find.text('Sin productos registrados'), findsOneWidget);
      expect(find.text('Productos (0)'), findsOneWidget);
    });

    testWidgets('un cierre y un teléfono nulos se anuncian como tales', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado(
          '3',
          telefono: '',
          abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 100)],
        ).copyWith(fechaCierre: null),
      );

      expect(find.text('tmp-d3 · Creado el 01/09/2026'), findsOneWidget);
      expect(find.text('Sin fecha de cierre'), findsOneWidget);
      expect(find.text('Sin teléfono'), findsOneWidget);
      expect(find.text('Liquidado'), findsOneWidget);
    });

    testWidgets('muestra el aviso de saldo cubierto y no el de vencido', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado('4', abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 100)]),
      );

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('\$0.00'), findsOneWidget);
      expect(find.text('El apartado quedó saldado.'), findsOneWidget);
      expect(find.textContaining('Venció'), findsNothing);
    });

    testWidgets('no ofrece controles ni pide confirmar al salir', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        cerrado('5', abonos: [Abono(fecha: DateTime(2026, 9, 3), monto: 100)]),
      );

      expect(find.byType(Form), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Guardar cambios'), findsNothing);
      expect(find.text('Total del apartado'), findsNothing);
      expect(find.text('Agregar abono'), findsNothing);
      expect(find.byTooltip('Eliminar abono'), findsNothing);
      expect(find.text('Agregar producto'), findsNothing);
      expect(find.byTooltip('Quitar producto'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsNothing);
      expect(
        find.text('Hay cambios sin guardar. Si sales ahora se perderán.'),
        findsNothing,
      );
      expect(find.byType(ApartadoHistorialDetalleScreen), findsNothing);
    });
  });

  // SPEC 23 §5. Seis pruebas: el formulario de alta valida como los otros y
  // la tarjeta de Inicio solo existe para administrador —ocultarla no es la
  // seguridad (eso lo hace la base), es no prometerle a un vendedor algo que
  // su rol no le deja usar—, además de que esa tarjeta llega a su pantalla.
  group('alta de usuario', () {
    Future<void> abrirAlta(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: NuevoUsuarioScreen(repositorio: UsuariosMockRepository()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> guardar(WidgetTester tester) async {
      // El botón vive al fondo del `ListView`: sin bajar hasta él el tap cae
      // en el vacío y la prueba pasaría sin validar nada.
      final boton = find.widgetWithText(FilledButton, 'Guardar');
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    testWidgets('rechaza el nombre vacío y permanece en el alta', (
      tester,
    ) async {
      await abrirAlta(tester);
      await guardar(tester);

      expect(find.text('El nombre es obligatorio'), findsOneWidget);
      expect(find.byType(NuevoUsuarioScreen), findsOneWidget);
    });

    testWidgets('rechaza un correo sin formato', (tester) async {
      await abrirAlta(tester);
      await tester.enterText(campo('Nombre'), 'Ana');
      await tester.enterText(campo('Correo'), 'no-escorreo');
      await tester.pumpAndSettle();
      await guardar(tester);

      expect(find.text('El correo no tiene un formato válido'), findsOneWidget);
      expect(find.byType(NuevoUsuarioScreen), findsOneWidget);
    });

    testWidgets('rechaza una contraseña de menos de 6 caracteres', (
      tester,
    ) async {
      await abrirAlta(tester);
      await tester.enterText(campo('Nombre'), 'Ana');
      await tester.enterText(campo('Correo'), 'ana@ejemplo.com');
      await tester.enterText(campo('Contraseña'), '1234');
      await tester.pumpAndSettle();
      await guardar(tester);

      expect(
        find.text('La contraseña debe tener al menos 6 caracteres'),
        findsOneWidget,
      );
      expect(find.byType(NuevoUsuarioScreen), findsOneWidget);
      // Ninguna de las tres validaciones llega a escribir en el repositorio.
      expect(find.byType(IndicadorGuardado), findsNothing);
    });
  });

  group('gestion de usuarios', () {
    /// Fija la sesión de mentira que `rolUsuarioActual()` lee; cada prueba la
    /// devuelve a `null` en su `tearDown` para no dejar sesión colgada.
    void sesionDe({required String rol}) {
      usuarioDePrueba = User.fromJson({
        'id': 'u-$rol',
        'email': '$rol@pedidos.local',
        'user_metadata': {'nombre': 'Nadia Cruz'},
        'app_metadata': {'rol': rol},
      });
      addTearDown(() => usuarioDePrueba = null);
    }

    testWidgets('la tarjeta de Usuarios se ve con administrador', (
      tester,
    ) async {
      sesionDe(rol: 'admin');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: HomeScreen(onIrAModulo: (_) {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Usuarios'), findsOneWidget);
      expect(find.text('Crear y administrar cuentas'), findsOneWidget);
    });

    testWidgets('no se ve con vendedor', (tester) async {
      sesionDe(rol: 'vendedor');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: HomeScreen(onIrAModulo: (_) {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Usuarios'), findsNothing);
      expect(find.text('Crear y administrar cuentas'), findsNothing);
      // Las tres de siempre siguen ahí.
      expect(find.text('Pedidos de Productos'), findsOneWidget);
      expect(find.text('Pedidos de Manualidades'), findsOneWidget);
      expect(find.text('Apartados'), findsOneWidget);
    });

    // SPEC 23 §4. Usuarios no está en la barra: la tarjeta empuja su
    // pantalla. Sin este paso el módulo era inalcanzable —el tap se quedaba
    // en nada—, que es justo lo que se reportó.
    testWidgets('la tarjeta de Usuarios abre su pantalla desde el shell', (
      tester,
    ) async {
      sesionDe(rol: 'admin');

      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AppShell()),
      );
      await tester.pumpAndSettle();

      final tarjeta = find.text('Crear y administrar cuentas');
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();

      expect(find.byType(UsuariosScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Usuarios'), findsOneWidget);
      expect(find.text('Nuevo usuario'), findsOneWidget);

      // La barra sigue con sus cuatro ítems: Usuarios entró por una ruta,
      // no por un quinto tab. `skipOffstage: false` porque la ruta anterior
      // queda debajo de la nueva; con Usuarios encima hay dos barra en el
      // árbol —la del shell, que va primero en el recorrido porque su ruta
      // está abajo, y la que el Scaffold de UsuariosScreen lleva para poder
      // saltar a otro módulo—. Ninguna de las dos agrega un quinto ítem, y
      // las dos siguen marcando Inicio.
      final barras = tester.widgetList<BottomNavigationBar>(
        find.byType(BottomNavigationBar, skipOffstage: false),
      );
      expect(barras, hasLength(2));
      expect(barras.first.items, hasLength(4));
      expect(barras.first.currentIndex, 0);
      expect(barras.last.items, hasLength(4));
      expect(barras.last.currentIndex, 0);

      // Atrás cierra la pantalla y deja el shell donde estaba.
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byType(UsuariosScreen), findsNothing);
      expect(find.text('Ventas con fecha de entrega'), findsOneWidget);
    });
  });

  group('barra de navegación inferior', () {
    tearDown(
      () => mockPedidosProductos.removeWhere((p) => p.id.startsWith('tmp-')),
    );

    Future<void> abrirShell(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const AppShell()),
      );
      await tester.pumpAndSettle();
    }

    BottomNavigationBar barra(WidgetTester tester) =>
        tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar));

    /// La etiqueta de la barra, no la de una tarjeta: en Inicio las dos están en
    /// pantalla y `find.text` no las separa.
    Finder tab(String label) => find.descendant(
      of: find.byType(BottomNavigationBar),
      matching: find.text(label),
    );

    testWidgets('los cuatro destinos están en el orden de la spec', (
      tester,
    ) async {
      await abrirShell(tester);

      final items = barra(tester).items;

      expect(items.map((i) => i.label), [
        'Inicio',
        'Productos',
        'Apartados',
        'Manualidades',
      ]);
      expect(items.map((i) => (i.icon as Icon).icon), [
        Icons.home,
        Icons.shopping_bag,
        Icons.shopping_cart_checkout,
        Icons.checkroom,
      ]);
      expect(barra(tester).type, BottomNavigationBarType.fixed);
    });

    testWidgets(
      'la barra va pegada al fondo, en púrpura y con los ítems blancos',
      (tester) async {
        await abrirShell(tester);

        final bar = barra(tester);

        expect(bar.backgroundColor, AppColors.primary);
        expect(bar.selectedItemColor, Colors.white);
        expect(bar.unselectedItemColor, Colors.white);
        expect(bar.elevation, 0);
        expect(bar.selectedLabelStyle?.color, Colors.white);
        expect(bar.selectedLabelStyle?.fontWeight, FontWeight.w700);
        expect(bar.unselectedLabelStyle?.color, Colors.white);
        expect(tester.getBottomRight(find.byType(BottomNavigationBar)).dy, 600);
      },
    );

    testWidgets('la app abre en Inicio, con las tres tarjetas del Home', (
      tester,
    ) async {
      await abrirShell(tester);

      expect(barra(tester).currentIndex, 0);
      expect(
        find.widgetWithText(AppBar, 'Pedidos y Apartados'),
        findsOneWidget,
      );
      expect(find.text('Ventas con fecha de entrega'), findsOneWidget);
      expect(find.text('Trabajos personalizados'), findsOneWidget);
      expect(find.text('Pagos parciales con vencimiento'), findsOneWidget);
    });

    testWidgets('tocar un ítem cambia de módulo y deja la barra visible', (
      tester,
    ) async {
      await abrirShell(tester);

      await tester.tap(tab('Apartados'));
      await tester.pumpAndSettle();

      expect(barra(tester).currentIndex, 2);
      expect(find.widgetWithText(AppBar, 'Apartados'), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsOneWidget);

      await tester.tap(tab('Manualidades'));
      await tester.pumpAndSettle();

      expect(barra(tester).currentIndex, 3);
      expect(
        find.widgetWithText(AppBar, 'Pedidos de Manualidades'),
        findsOneWidget,
      );
      expect(find.byType(BottomNavigationBar), findsOneWidget);
    });

    testWidgets('una tarjeta del Home cambia de tab sin empujar ruta', (
      tester,
    ) async {
      await abrirShell(tester);

      await tester.tap(find.text('Pedidos de Manualidades'));
      await tester.pumpAndSettle();

      expect(barra(tester).currentIndex, 3);
      expect(
        find.widgetWithText(AppBar, 'Pedidos de Manualidades'),
        findsOneWidget,
      );
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isFalse,
      );
    });

    /// El `IndexedStack` deja los cuatro módulos vivos a la vez, así que al
    /// empujar una ruta el `HeroController` recorre el subárbol entero de la
    /// ruta anterior y encuentra los `Hero` de los tres FAB. Con el tag por
    /// defecto los tres colisionan y empuja cualquier detalle o alta revienta
    /// con "There are multiple heroes that share the same tag".
    testWidgets('entrar a un detalle desde un módulo no rompe la ruta', (
      tester,
    ) async {
      await abrirShell(tester);
      await tester.tap(tab('Productos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Carlos Ramírez'));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(AppBar, 'Detalle del pedido'),
        findsOneWidget,
      );
    });

    testWidgets('entrar a un alta desde un módulo no rompe la ruta', (
      tester,
    ) async {
      await abrirShell(tester);
      await tester.tap(tab('Productos'));
      await tester.pumpAndSettle();

      // `hitTestable`: el árbol tiene los tres FAB de los módulos vivos, pero
      // solo el del tab visible recibe el toque.
      await tester.tap(find.byType(FloatingActionButton).hitTestable());
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Nuevo Pedido'), findsOneWidget);
    });

    testWidgets('el filtro de un módulo sobrevive al viaje por otro tab', (
      tester,
    ) async {
      mockPedidosProductos.insert(0, pedidoConFecha(DateTime(2026, 10, 5)));
      await abrirShell(tester);

      await tester.tap(tab('Productos'));
      await tester.pumpAndSettle();
      expect(find.text('Carlos Ramírez'), findsOneWidget);

      await tester.enterText(
        find.widgetWithIcon(TextField, Icons.search),
        'Cliente de prueba',
      );
      await tester.pumpAndSettle();
      // `findsWidgets` y no `findsOneWidget`: el texto que se acaba de escribir
      // también es un `Text` (el del `EditableText` del buscador).
      expect(find.text('Cliente de prueba'), findsWidgets);
      expect(find.text('Carlos Ramírez'), findsNothing);

      await tester.tap(tab('Apartados'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Productos'));
      await tester.pumpAndSettle();

      expect(find.text('Cliente de prueba'), findsWidgets);
      expect(find.text('Carlos Ramírez'), findsNothing);
    });

    testWidgets('atrás desde un módulo vuelve a Inicio, y en Inicio sale', (
      tester,
    ) async {
      await abrirShell(tester);

      await tester.tap(tab('Apartados'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(barra(tester).currentIndex, 0);
      expect(
        find.widgetWithText(AppBar, 'Pedidos y Apartados'),
        findsOneWidget,
      );

      // Ya en Inicio el shell no retiene el pop: la ruta raíz hace bubble y es
      // el sistema el que cierra la app, igual que antes de la barra.
      expect(await tester.binding.handlePopRoute(), isFalse);
      expect(barra(tester).currentIndex, 0);
      expect(
        find.widgetWithText(AppBar, 'Pedidos y Apartados'),
        findsOneWidget,
      );
    });
  });

  group('fluidez', () {
    // SPEC 17. Mide cuántas veces se reconstruye el árbol por pulsación de
    // teclado, que es lo que hace que la app se sienta lenta en Android.
    //
    // Las bases se midieron con Flutter 3.47.5 antes de optimizar y están
    // anotadas junto a cada caso. El objetivo de la spec es llegar a la mitad
    // o menos de cada base.
    //
    // Los dos tests de `lista de pedidos` que fallan en HEAD no cuentan como
    // regresión: dependen de una barra de filtros colapsable que nunca existió
    // en el código (ver `Out of scope` de la SPEC 17).

    late List<PedidoProducto> guardados;
    late void Function(String?, {int? wrapWidth}) printOriginal;
    setUp(() {
      guardados = List<PedidoProducto>.from(mockPedidosProductos);
      printOriginal = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      debugPrintRebuildDirtyWidgets = true;
    });
    tearDown(() {
      mockPedidosProductos
        ..clear()
        ..addAll(guardados);
      debugPrint = printOriginal;
      debugPrintRebuildDirtyWidgets = false;
    });

    /// Escribe [texto] carácter por carácter, como hace el teclado de verdad:
    /// una reconstrucción por pulsación, no una al terminar.
    Future<void> teclear(
      WidgetTester tester,
      Finder destino,
      String texto,
    ) async {
      var escrito = '';
      for (final caracter in texto.split('')) {
        escrito += caracter;
        await tester.enterText(destino, escrito);
        await tester.pump();
      }
    }

    PedidoProducto pedidoConAbonos() => pedidoConFecha(
      DateTime(2026, 9, 10),
    ).copyWith(
      costo: 500.0,
      anticipo: 100.0,
      abonos: [
        Abono(fecha: DateTime(2026, 9, 5), monto: 50),
        Abono(fecha: DateTime(2026, 9, 12), monto: 25),
      ],
    );

    Future<void> abrirManualidadConProductos(WidgetTester tester) async {
      await _abrirManualidad(tester);
      for (var i = 0; i < 8; i++) {
        await _tappingAgregarProducto(
          tester,
          nombre: 'Producto $i',
          costo: '100',
        );
      }
      await tester.pumpAndSettle();
    }

    testWidgets('el detalle: escribir en la nota no toca el resumen ni los abonos', (
      tester,
    ) async {
      // BASE: 220 reconstrucciones al escribir 10 caracteres en "Nota".
      await _abrirDetalle(tester, pedidoConAbonos());

      final conteo = await _midir(
        tester,
        () => teclear(tester, campo('Nota (opcional)'), 'abcdefghij'),
      );

      expect(find.text('abcdefghij'), findsWidgets);
      expect(conteo.total, lessThanOrEqualTo(3200));
      expect(conteo.toco('_ResumenFinancieroCard'), isFalse);
      expect(conteo.toco('_AbonosCard'), isFalse);
    });

    testWidgets('el detalle: escribir en el costo mantiene la validación cruzada', (
      tester,
    ) async {
      // BASE: 170 reconstrucciones al escribir 3 caracteres en "Costo".
      await _abrirDetalle(tester, pedidoConAbonos());

      final conteo = await _midir(
        tester,
        () => teclear(tester, campo('Costo (opcional)'), '150'),
      );

      // La validación cruzada sigue viva: \$100 de anticipo más \$75 de abonos
      // ya no caben en un costo de \$150, y el campo del anticipo lo dice sin
      // que nadie lo haya tocado.
      expect(
        find.text(
          'El anticipo y los abonos no pueden superar el costo (\$150.00)',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'El costo no puede ser menor a lo ya pagado (\$175.00), '
          'el saldo quedaría negativo',
        ),
        findsOneWidget,
      );
      expect(conteo.total, lessThanOrEqualTo(3200));
    });

    testWidgets('el alta de manualidad: escribir en el cliente con 8 productos', (
      tester,
    ) async {
      // BASE: 700 reconstrucciones al escribir 10 caracteres en "Cliente".
      await abrirManualidadConProductos(tester);

      final conteo = await _midir(
        tester,
        () => teclear(tester, campo('Cliente'), 'abcdefghij'),
      );

      expect(find.text('abcdefghij'), findsWidgets);
      expect(conteo.total, lessThanOrEqualTo(2200));
    });

    testWidgets('el alta de manualidad: el switch de Pagado sigue colapsando', (
      tester,
    ) async {
      // BASE: 60 reconstrucciones al alternar el switch con 8 productos.
      await abrirManualidadConProductos(tester);
      final botonAntes = _posicion(tester, find.byType(FilledButton));

      final conteo = await _midir(tester, () async {
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
      });

      // El colapso es una decisión de producto verificada por el grupo
      // `alta de manualidad`: el anticipo se va y lo de abajo sube.
      expect(campo('Anticipo (opcional)'), findsNothing);
      expect(
        _posicion(tester, find.byType(FilledButton)),
        lessThan(botonAntes),
      );
      expect(conteo.total, lessThanOrEqualTo(3200));
    });

    testWidgets('el buscador de la lista no reconstruye las tarjetas', (
      tester,
    ) async {
      // BASE: 150 reconstrucciones al escribir 10 caracteres en el buscador.
      // Cinco pedidos que comparten producto, para que la búsqueda no cambie el
      // resultado: así lo que se mide es el costo de redibujar la lista, no el
      // de cambiarla. La vista se alarga para que las cinco tarjetas estén
      // construidas y las cinco cuenten.
      mockPedidosProductos
        ..clear()
        ..addAll(
          List.generate(
            5,
            (i) => pedidoConFecha(DateTime(2026, 9, 10 + i)).copyWith(
              cliente: 'Cliente $i',
              producto: 'Producto fluidez 00',
            ),
          ),
        );
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: PedidosProductosScreen()),
      );
      await tester.pumpAndSettle();

      final conteo = await _midir(
        tester,
        () => teclear(
          tester,
          find.widgetWithIcon(TextField, Icons.search),
          'fluidez 00',
        ),
      );

      expect(find.text('Cliente 0'), findsOneWidget);
      expect(find.text('Cliente 4'), findsOneWidget);
      expect(conteo.total, lessThanOrEqualTo(3200));
      expect(conteo.toco('_PedidoCard'), isFalse);
    });
  });

  group('visor de imágenes', () {
    late Directory tempDir;
    late List<String> rutas;

    // PNG 1×1 transparente. `Image.file` lee de verdad, así que hace falta un
    // archivo en disco: con una ruta inventada el visor siempre caería en el
    // marcador de "no se pudo cargar la imagen".
    const png1x1Base64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('visor_imagenes');
      rutas = <String>[];
      for (var i = 0; i < 2; i++) {
        final archivo = File(
          '${tempDir.path}${Platform.pathSeparator}img_$i.png',
        );
        await archivo.writeAsBytes(base64Decode(png1x1Base64));
        rutas.add(archivo.path);
      }
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// El visor se avanza a mano y no con `pumpAndSettle`: dentro lleva un
    /// `InteractiveViewer`, y esperar a que no quede nada por animar ata la
    /// prueba a animaciones que no son suyas. Lo que hay que agotar aquí es solo
    /// la entrada y la salida del diálogo.
    Future<void> pumpDialogo(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> abrirTira(
      WidgetTester tester, {
      ValueChanged<List<String>>? onChanged,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ControlImagenes(
              imagenes: List<String>.unmodifiable(rutas),
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> abrirVisor(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Ampliar imagen 1 de 2'));
      await pumpDialogo(tester);
    }

    double escala(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value
        .getMaxScaleOnAxis();

    Future<void> dobleToque(WidgetTester tester) async {
      final centro = tester.getCenter(find.byType(InteractiveViewer));
      await tester.tapAt(centro);
      // Entre `kDoubleTapMinTime` (40 ms) y `kDoubleTapTimeout` (300 ms).
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(centro);
      await tester.pump();
      // Cada toque arma una cuenta atrás de multitap de 40 ms, y si queda viva
      // cuando la prueba acaba, el binding falla con "A Timer is still pending".
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('tocar la miniatura abre el visor y la X lo cierra', (
      tester,
    ) async {
      await abrirTira(tester);
      expect(find.text('Imagen 1 de 2'), findsNothing);

      await abrirVisor(tester);

      expect(find.text('Imagen 1 de 2'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byTooltip('Cerrar'), findsOneWidget);

      await tester.tap(find.byTooltip('Cerrar'));
      await pumpDialogo(tester);

      expect(find.text('Imagen 1 de 2'), findsNothing);
      expect(find.byType(ControlImagenes), findsOneWidget);
    });

    testWidgets('la tira del visor cambia de imagen', (tester) async {
      await abrirTira(tester);
      await abrirVisor(tester);
      expect(find.text('Imagen 1 de 2'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Ver imagen 2'));
      await tester.pump();

      expect(find.text('Imagen 2 de 2'), findsOneWidget);
      expect(escala(tester), 1);
    });

    testWidgets('el doble toque acerca la imagen y el segundo la suelta', (
      tester,
    ) async {
      await abrirTira(tester);
      await abrirVisor(tester);
      expect(escala(tester), 1);

      await dobleToque(tester);
      expect(escala(tester), greaterThan(1));

      await dobleToque(tester);
      expect(escala(tester), 1);
    });

    testWidgets('la X de quitar sigue funcionando y no abre el visor', (
      tester,
    ) async {
      List<String>? cambiadas;
      await abrirTira(tester, onChanged: (valor) => cambiadas = valor);

      await tester.tap(find.byTooltip('Quitar imagen').first);
      await tester.pump();

      expect(find.text('Imagen 1 de 2'), findsNothing);
      expect(cambiadas, [rutas[1]]);
    });

    testWidgets('el detalle de manualidad abre el visor de sus imágenes', (
      tester,
    ) async {
      // El detalle es más alto que la superficie de prueba.
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: ManualidadDetalleScreen(
            manualidad: Manualidad(
              id: 'm-test',
              cliente: 'Ana',
              producto: 'Bolso',
              fechaEntrega: DateTime(2026, 12, 1),
              estado: EstadoManualidad.pendiente,
              creadoPor: 'Test',
              createdAt: DateTime(2026),
              imagenes: List<String>.unmodifiable(rutas),
            ),
          ),
        ),
      );
      await tester.pump();

      await abrirVisor(tester);

      expect(find.text('Imagen 1 de 2'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });
}
