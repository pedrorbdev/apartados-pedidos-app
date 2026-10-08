import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/mock_apartados.dart';
import 'package:pedidos_apartados_app/data/mock_manualidades.dart';
import 'package:pedidos_apartados_app/data/mock_pedidos_productos.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:pedidos_apartados_app/data/usuarios_repository.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:pedidos_apartados_app/screens/apartado_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/apartados_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidad_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidades_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_apartado_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_manualidad_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_producto_screen.dart';
import 'package:pedidos_apartados_app/screens/pedido_producto_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/producto_manualidad_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_usuario_screen.dart';
import 'package:pedidos_apartados_app/screens/usuario_detalle_screen.dart';

final pedidoConSaldo = mockPedidosProductos.firstWhere(
  (p) => (p.topeAbono ?? 0) > 0,
);

final manualidadConSaldo = Manualidad(
  id: 'tmp-manualidad',
  cliente: 'Cliente de prueba',
  producto: 'Vaso',
  fechaEntrega: DateTime(2027, 12, 1),
  estado: EstadoManualidad.pendiente,
  creadoPor: 'Test',
  createdAt: DateTime(2026),
  telefono: '5512345678',
  anticipo: 150,
  pagado: false,
  productos: const [ProductoManualidad(nombre: 'Vaso', costo: 450)],
);

final manualidadConAbono = manualidadConSaldo.copyWith(
  abonos: [Abono(fecha: DateTime(2026, 8, 5), monto: 100)],
);

final apartadoConSaldo = Apartado(
  id: 'tmp-apartado',
  cliente: 'Cliente de prueba',
  creadoPor: 'Test',
  fechaCreacion: DateTime(2026, 1, 15),
  vencimiento: DateTime(2027, 3, 1),
  telefono: '5512345678',
  productos: const [ProductoApartado(nombre: 'Licuadora', costo: 1200)],
);

final apartadoConAbono = apartadoConSaldo.copyWith(
  abonos: [Abono(fecha: DateTime(2026, 2, 10), monto: 400)],
);

Future<void> _abrirNuevo(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<PedidoProducto>(
                builder: (context) => const NuevoPedidoProductoScreen(),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<void> _abrirDetalle(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<PedidoProducto>(
                builder: (context) =>
                    PedidoProductoDetalleScreen(pedido: pedidoConSaldo),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<void> _abrirNuevaManualidad(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<Manualidad>(
                builder: (context) => const NuevoPedidoManualidadScreen(),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<Manualidad? Function()> _abrirDetalleManualidad(
  WidgetTester tester, {
  Manualidad? manualidad,
}) async {
  final registro = manualidad ?? manualidadConSaldo;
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
                      ManualidadDetalleScreen(manualidad: registro),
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

Future<void> _agregarProducto(
  WidgetTester tester, {
  String nombre = 'Vaso',
}) async {
  await tester.ensureVisible(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre del producto'),
    nombre,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Guardar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Guardar'));
  await tester.pumpAndSettle();
}

Future<Apartado? Function()> _abrirNuevoApartado(WidgetTester tester) async {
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
  return () => resultado;
}

Future<void> _agregarProductoApartado(
  WidgetTester tester, {
  String nombre = 'Licuadora',
  String costo = '500',
}) async {
  await tester.ensureVisible(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre del producto'),
    nombre,
  );
  await tester.enterText(find.widgetWithText(TextFormField, 'Costo'), costo);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Guardar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Guardar'));
  await tester.pumpAndSettle();
}

Future<Apartado? Function()> _abrirDetalleApartado(
  WidgetTester tester, {
  Apartado? apartado,
}) async {
  final registro = apartado ?? apartadoConSaldo;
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
                      ApartadoDetalleScreen(apartado: registro),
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

void main() {
  group('nuevo pedido', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirNuevo(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('con cambios, el back muestra el diálogo y cancelar conserva', (
      tester,
    ) async {
      await _abrirNuevo(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Ana');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
      expect(
        find.text('Hay cambios sin guardar. Si sales ahora se perderán.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Pedido'), findsOneWidget);
    });

    testWidgets('con cambios, confirmar el descarte cierra', (tester) async {
      await _abrirNuevo(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Ana');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('cambiar la fecha marca cambios pendientes', (tester) async {
      await _abrirNuevo(tester);
      await tester.ensureVisible(find.byType(TextFormField).at(3));
      await tester.tap(find.byType(TextFormField).at(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('guardar cierra con el modelo y sin diálogo', (tester) async {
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
      await tester.enterText(find.byType(TextFormField).at(0), 'Ana');
      await tester.enterText(find.byType(TextFormField).at(1), '5512345678');
      await tester.enterText(find.byType(TextFormField).at(2), 'Vaso');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(resultado?.cliente, 'Ana');
    });
  });

  group('detalle del pedido', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirDetalle(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
    });

    testWidgets('editar un campo marca cambios pendientes', (tester) async {
      await _abrirDetalle(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Otro cliente');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('agregar un abono marca cambios pendientes', (tester) async {
      await _abrirDetalle(tester);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, '50');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Abono'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('marcar como entregado marca cambios pendientes', (
      tester,
    ) async {
      await _abrirDetalle(tester);
      await tester.ensureVisible(find.text('Marcar como entregado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar como entregado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, entregado'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('guardar cambios cierra con el pedido y sin diálogo', (
      tester,
    ) async {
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
                      builder: (context) =>
                          PedidoProductoDetalleScreen(pedido: pedidoConSaldo),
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
      await tester.enterText(find.byType(TextFormField).first, 'Otro cliente');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(resultado?.cliente, 'Otro cliente');
    });
  });

  group('nuevo pedido de manualidad', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirNuevaManualidad(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('agregar un producto marca cambios pendientes', (tester) async {
      await _abrirNuevaManualidad(tester);
      await _agregarProducto(tester);
      expect(find.text('Nuevo Producto'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('quitar el producto devuelve el formulario a limpio', (
      tester,
    ) async {
      await _abrirNuevaManualidad(tester);
      await _agregarProducto(tester);
      await tester.ensureVisible(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('editar un producto marca cambios pendientes', (tester) async {
      await _abrirNuevaManualidad(tester);
      await _agregarProducto(tester);
      await tester.ensureVisible(find.text('Vaso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vaso'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nota (opcional)'),
        'Plata 925',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });
  });

  group('nuevo apartado', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirNuevoApartado(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Apartado'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('escribir en un campo marca cambios pendientes', (
      tester,
    ) async {
      await _abrirNuevoApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Ana',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
      expect(
        find.text('Hay cambios sin guardar. Si sales ahora se perderán.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Apartado'), findsOneWidget);
    });

    testWidgets('agregar un producto marca cambios pendientes', (tester) async {
      await _abrirNuevoApartado(tester);
      await _agregarProductoApartado(tester);
      expect(find.text('Nuevo Apartado'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('quitar el producto devuelve el formulario a limpio', (
      tester,
    ) async {
      await _abrirNuevoApartado(tester);
      await _agregarProductoApartado(tester);
      await tester.ensureVisible(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('corregir el vencimiento marca cambios pendientes', (
      tester,
    ) async {
      await _abrirNuevoApartado(tester);
      final vencimiento = find.widgetWithText(TextFormField, 'Vencimiento');
      await tester.ensureVisible(vencimiento);
      await tester.pumpAndSettle();
      await tester.tap(vencimiento);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('15'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets(
      'abrir el picker y aceptar sin mover la fecha no marca cambios',
      (tester) async {
        await _abrirNuevoApartado(tester);
        final vencimiento = find.widgetWithText(TextFormField, 'Vencimiento');
        await tester.ensureVisible(vencimiento);
        await tester.pumpAndSettle();
        await tester.tap(vencimiento);
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Descartar cambios'), findsNothing);
        expect(find.text('abrir'), findsOneWidget);
      },
    );

    testWidgets('descartar los cambios no devuelve nada', (tester) async {
      final salida = await _abrirNuevoApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Ana',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Apartado'), findsNothing);
      expect(salida(), isNull);
    });

    testWidgets('guardar cierra con el modelo y sin diálogo', (tester) async {
      final salida = await _abrirNuevoApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Ana',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Teléfono'),
        '5512345678',
      );
      await _agregarProductoApartado(tester);
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Apartado'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(salida()?.cliente, 'Ana');
      expect(salida()?.telefono, '5512345678');
      expect(salida()?.total, 500);
    });
  });

  group('detalle de manualidad', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirDetalleManualidad(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('editar el cliente marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('cambiar la fecha de entrega marca cambios pendientes', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester);
      final fecha = find.widgetWithText(TextFormField, 'Fecha de entrega');
      await tester.ensureVisible(fecha);
      await tester.tap(fecha);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('15'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('encender Pagado marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester);
      await tester.ensureVisible(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('agregar un abono marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Monto'), '50');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Abono'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('eliminar un abono marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester, manualidad: manualidadConAbono);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Abonos (0)'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('agregar un producto marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester);
      await _agregarProducto(tester, nombre: 'Maceta');
      expect(find.text('Nuevo Producto'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('quitar un producto marca cambios pendientes', (tester) async {
      await _abrirDetalleManualidad(tester);
      await tester.ensureVisible(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('abrir un producto sin tocarlo no marca cambios', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester);
      final tarjeta = find.byKey(const ValueKey('producto-0-Vaso'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Producto'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('marcar como completado marca cambios pendientes', (
      tester,
    ) async {
      await _abrirDetalleManualidad(tester);
      await tester.ensureVisible(find.text('Marcar como completado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar como completado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, completado'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('descartar los cambios no devuelve nada al listado', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(salida(), isNull);
    });

    testWidgets('volver atrás sin guardar deja el listado intacto', (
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

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Cliente descartado',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Ana Torres'), findsOneWidget);
      expect(find.text('Cliente descartado'), findsNothing);
      expect(
        mockManualidades.firstWhere((m) => m.id == 'm001').cliente,
        'Ana Torres',
      );
    });

    testWidgets('guardar cambios cierra con la manualidad y sin diálogo', (
      tester,
    ) async {
      final salida = await _abrirDetalleManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del pedido'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(salida()?.cliente, 'Otro cliente');
    });
  });

  group('producto de manualidad', () {
    Future<ProductoManualidad? Function()> abrirProductoManualidad(
      WidgetTester tester, {
      ProductoManualidad? producto,
    }) async {
      ProductoManualidad? resultado;
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push<ProductoManualidad>(
                    context,
                    MaterialPageRoute<ProductoManualidad>(
                      builder: (context) =>
                          ProductoManualidadScreen(producto: producto),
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

    final productoGuardado = ProductoManualidad(
      nombre: 'Vaso',
      costo: 450.0,
      nota: 'Cristal',
    );

    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await abrirProductoManualidad(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Nuevo Producto'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('abrir un producto guardado sin tocarlo no marca cambios', (
      tester,
    ) async {
      await abrirProductoManualidad(tester, producto: productoGuardado);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('escribir el nombre marca cambios pendientes', (tester) async {
      await abrirProductoManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
        'Maceta',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('cambiar el costo marca cambios pendientes', (tester) async {
      await abrirProductoManualidad(tester, producto: productoGuardado);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Costo (opcional)'),
        '500',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('cambiar la nota marca cambios pendientes', (tester) async {
      await abrirProductoManualidad(tester, producto: productoGuardado);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nota (opcional)'),
        'Vidrio',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('volver a los valores originales ya no marca cambios', (
      tester,
    ) async {
      await abrirProductoManualidad(tester, producto: productoGuardado);
      final nombre = find.widgetWithText(TextFormField, 'Nombre del producto');
      await tester.enterText(nombre, 'Maceta');
      await tester.pumpAndSettle();
      await tester.enterText(nombre, 'Vaso');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('descartar los cambios no devuelve nada', (tester) async {
      final salida = await abrirProductoManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
        'Maceta',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(salida(), isNull);
    });

    testWidgets('guardar cierra con el producto y sin diálogo', (tester) async {
      final salida = await abrirProductoManualidad(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
        'Maceta',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Costo (opcional)'),
        '300',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(salida()?.nombre, 'Maceta');
      expect(salida()?.costo, 300.0);
    });
  });

  group('detalle de apartado', () {
    testWidgets('sin cambios, el back cierra sin diálogo', (tester) async {
      await _abrirDetalleApartado(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del apartado'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('editar el cliente marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('corregir el vencimiento marca cambios pendientes', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester);
      final vencimiento = find.widgetWithText(TextFormField, 'Vencimiento');
      await tester.ensureVisible(vencimiento);
      await tester.tap(vencimiento);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('15'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets(
      'abrir el picker y aceptar sin mover la fecha no marca cambios',
      (tester) async {
        await _abrirDetalleApartado(tester);
        final vencimiento = find.widgetWithText(TextFormField, 'Vencimiento');
        await tester.ensureVisible(vencimiento);
        await tester.tap(vencimiento);
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Descartar cambios'), findsNothing);
        expect(find.text('abrir'), findsOneWidget);
      },
    );

    testWidgets('agregar un abono marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester);
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Monto'), '50');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Abono'), findsNothing);
      expect(find.text('Abonos (1)'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('eliminar un abono marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester, apartado: apartadoConAbono);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Abonos (0)'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('agregar un producto marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester);
      await _agregarProductoApartado(tester, nombre: 'Maceta');
      expect(find.text('Maceta'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('editar un producto marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester);
      final tarjeta = find.byKey(const ValueKey('producto-0-Licuadora'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nota (opcional)'),
        'Con tapa',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Con tapa'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('quitar un producto marca cambios pendientes', (tester) async {
      await _abrirDetalleApartado(tester);
      await tester.ensureVisible(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar producto'));
      await tester.pumpAndSettle();
      expect(find.text('Licuadora'), findsNothing);
      expect(
        find.text(
          'Puedes agregar varios productos, cada uno con su costo y su nota.',
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
    });

    testWidgets('abrir un producto sin tocarlo no marca cambios', (
      tester,
    ) async {
      await _abrirDetalleApartado(tester);
      final tarjeta = find.byKey(const ValueKey('producto-0-Licuadora'));
      await tester.ensureVisible(tarjeta);
      await tester.pumpAndSettle();
      await tester.tap(tarjeta);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo Producto'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del apartado'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('descartar los cambios no devuelve nada', (tester) async {
      final salida = await _abrirDetalleApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del apartado'), findsNothing);
      expect(salida(), isNull);
    });

    testWidgets('volver atrás sin guardar deja el listado intacto', (
      tester,
    ) async {
      final original = List<Apartado>.of(mockApartados);
      addTearDown(
        () => mockApartados
          ..clear()
          ..addAll(original),
      );
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: ApartadosScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Rosa Méndez'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rosa Méndez'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Cliente descartado',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Rosa Méndez'), findsOneWidget);
      expect(find.text('Cliente descartado'), findsNothing);
      expect(
        mockApartados.firstWhere((a) => a.id == 'A-001').cliente,
        'Rosa Méndez',
      );
    });

    testWidgets('guardar cambios cierra con el apartado y sin diálogo', (
      tester,
    ) async {
      final salida = await _abrirDetalleApartado(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cliente'),
        'Otro cliente',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Detalle del apartado'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(salida()?.cliente, 'Otro cliente');
    });
  });

  group('usuarios', () {
    testWidgets('nuevo usuario pregunta ConfirmarSalida al salir con cambios', (
      tester,
    ) async {
      final repo = UsuariosMockRepository();
      await tester.pumpWidget(
        MaterialApp(home: NuevoUsuarioScreen(repositorio: repo)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre').first,
        'Ana',
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsOneWidget);

      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();

      expect(find.byType(NuevoUsuarioScreen), findsNothing);
      expect(await repo.listarUsuarios(), isEmpty);
    });

    testWidgets('detalle de usuario pregunta ConfirmarSalida al salir con cambios', (
      tester,
    ) async {
      final repo = UsuariosMockRepository();
      await repo.crearUsuario(
        nombre: 'Ana',
        correo: 'ana@ejemplo.com',
        rol: 'vendedor',
        clave: '123456',
      );
      final cuenta = (await repo.listarUsuarios()).first;

      await tester.pumpWidget(
        MaterialApp(home: UsuarioDetalleScreen(repositorio: repo, cuenta: cuenta)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre').first,
        'Ana Modificada',
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsOneWidget);

      await tester.tap(find.text('Salir sin guardar'));
      await tester.pumpAndSettle();

      expect(find.byType(UsuarioDetalleScreen), findsNothing);
      // El detalle vive sobre el modelo que le pasaron: sin un guardar que
      // escriba en el repositorio, el nombre vuelve a ser el original.
      expect((await repo.listarUsuarios()).first.nombre, 'Ana');
    });
  });
}
