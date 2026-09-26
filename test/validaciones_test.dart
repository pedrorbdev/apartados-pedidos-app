import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/mock_pedidos_productos.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/screens/abono_pedido_screen.dart';
import 'package:pedidos_apartados_app/screens/nuevo_pedido_producto_screen.dart';
import 'package:pedidos_apartados_app/screens/pedido_producto_detalle_screen.dart';
import 'package:pedidos_apartados_app/screens/pedidos_productos_screen.dart';
import 'package:pedidos_apartados_app/widgets/validacion_pedido.dart';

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

Future<void> _abrirNuevo(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: const NuevoPedidoProductoScreen(),
    ),
  );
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
  await tester.enterText(campo('Teléfono'), '555');
  await tester.enterText(campo('Producto'), 'Vaso');
  await tester.pumpAndSettle();
}

Future<void> _tappingGuardar(WidgetTester tester, String texto) async {
  await tester.ensureVisible(find.text(texto));
  await tester.pumpAndSettle();
  await tester.tap(find.text(texto));
  await tester.pumpAndSettle();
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
      final pedido = pedidoConFecha(DateTime(2026)).copyWith(
        costo: 100.0,
        anticipo: 150.0,
      );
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
      final pedido = pedidoConFecha(DateTime(2026)).copyWith(
        costo: 100.0,
        nota: 'nota',
        telefono: '555',
      );
      final limpio = pedido.copyWith(costo: null, nota: null, telefono: null);
      expect(limpio.costo, isNull);
      expect(limpio.nota, isNull);
      expect(limpio.telefono, isNull);
    });
  });

  group('alta de pedido', () {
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

    testWidgets('un pedido liquidado no admite más abonos', (tester) async {
      await _abrirDetalle(
        tester,
        mockPedidosProductos.first,
      );
      await tester.ensureVisible(find.text('Agregar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar abono'));
      await tester.pumpAndSettle();

      expect(
        find.text('El pedido ya está liquidado, no admite más abonos.'),
        findsOneWidget,
      );

      await tester.enterText(campo('Monto'), '50');
      await tester.pumpAndSettle();
      await _tappingGuardar(tester, 'Guardar');

      expect(
        find.text('Este pedido ya no admite abonos, su saldo está cubierto'),
        findsOneWidget,
      );
      expect(find.text('Nuevo Abono'), findsOneWidget);
    });

    testWidgets('explica el saldo a favor del cliente', (tester) async {
      final sobrepagado = pedidoConFecha(DateTime(2026)).copyWith(
        costo: 100.0,
        anticipo: 250.0,
      );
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
      final liquidado = pedidoConFecha(DateTime(2026)).copyWith(
        costo: 100.0,
        anticipo: 100.0,
      );
      await _abrirDetalle(tester, liquidado);

      expect(find.text('Estado de cuenta'), findsOneWidget);
      expect(find.text('El pedido está pagado por completo.'), findsOneWidget);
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
  });

  group('diálogos de confirmación', () {
    PedidoProducto pedidoConAbono() => pedidoConFecha(DateTime(2026)).copyWith(
      costo: 500.0,
      anticipo: 100.0,
      abonos: [Abono(monto: 150, fecha: DateTime(2026, 3, 10))],
    );

    testWidgets('eliminar abono anuncia el saldo resultante', (tester) async {
      final pedido = pedidoConAbono();
      await _abrirDetalle(tester, pedido);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar este abono?'), findsOneWidget);
      expect(
        find.text(
          'Se eliminará el abono de \$150.00 del 10/03/2026.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'El saldo pendiente pasará de \$250.00 a \$400.00. '
          'Esta acción no se puede deshacer.',
        ),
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

    testWidgets('eliminar abono avisa cuando el pedido no tiene costo', (
      tester,
    ) async {
      final pedido = pedidoConAbono().copyWith(costo: null, anticipo: null);
      await _abrirDetalle(tester, pedido);
      await tester.ensureVisible(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar abono'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'El pedido no tiene costo definido, así que el saldo no cambia.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('marcar como entregado explica que ya admite abonos', (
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
      expect(
        find.text(
          'Dejará de admitir abonos y no se puede volver a un estado pendiente.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, entregado'));
      await tester.pumpAndSettle();

      expect(find.text('¿Marcar como entregado?'), findsNothing);
      expect(find.text('Entregado'), findsOneWidget);
    });

    testWidgets('cancelar el pedido indica que conserva el historial', (
      tester,
    ) async {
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
      expect(
        find.text('Dejará de admitir abonos, pero conserva todo su historial.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('¿Cancelar este pedido?'), findsNothing);
      expect(find.text('Cancelado'), findsOneWidget);
    });
  });
}
