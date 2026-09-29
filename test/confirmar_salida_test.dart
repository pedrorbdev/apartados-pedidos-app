import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/mock_pedidos_productos.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_manualidad_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_producto_screen.dart';
import 'package:pedidos_apartados_app/screens/pedido_producto_detalle_screen.dart';

final pedidoConSaldo = mockPedidosProductos.firstWhere(
  (p) => (p.topeAbono ?? 0) > 0,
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
                builder: (context) => PedidoProductoDetalleScreen(
                  pedido: pedidoConSaldo,
                ),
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

Future<void> _agregarProducto(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agregar producto'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre del producto'),
    'Vaso',
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Guardar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Guardar'));
  await tester.pumpAndSettle();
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
      await tester.enterText(find.byType(TextFormField).at(1), '555');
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
}
