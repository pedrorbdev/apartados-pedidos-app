import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_sqlite_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Espejo de `repositorio_supabase_test.dart`, pero contra una base SQLite en
/// memoria. El requisito de SPEC 26 no es "que no se caiga": es que el alta, la
/// edición y las fechas de solo día se comporten igual que en la red.
///
/// `flutter test` no tiene los plugins nativos de `sqflite`, así que se usa la
/// fábrica FFI de `sqflite_common_ffi` (solo dev) y una base `:memory:`.
final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('repositorio de pedidos en SQLite', () {
    // La hora del modelo no tiene que llegar a la base: lo que se guarda es el
    // día de calendario anclado a la zona del negocio (UTC-6).
    final hoy = DateTime(2026, 10, 4, 9);

    late Database db;
    late PedidosProductosSqliteRepository repositorio;

    setUp(() async {
      db = await abrirBaseDatos(ruta: inMemoryDatabasePath);
      repositorio = PedidosProductosSqliteRepository(baseDatos: db);
    });

    tearDown(() async {
      await db.close();
    });

    PedidoProducto modeloCon({
      String id = 'tmp-1',
      String cliente = 'Ana',
      List<Abono> abonos = const [],
    }) => PedidoProducto(
      id: id,
      cliente: cliente,
      producto: 'Vaso',
      telefono: '5512345678',
      fechaSolicitada: hoy,
      usuarioCreador: 'Susy Torres',
      estado: EstadoPedido.pendiente,
      costo: 2500,
      anticipo: 500,
      abonos: abonos,
    );

    test('el alta guarda el pedido y los abonos con un id UUID', () async {
      final pedido = modeloCon(
        abonos: [
          Abono(fecha: hoy, monto: 300),
          Abono(fecha: hoy, monto: 200),
        ],
      );

      final guardado = await repositorio.crear(pedido);

      // Al modelo que entra se le ignora el id: el alta local lo genera.
      expect(guardado.id, isNot('tmp-1'));
      expect(_uuidV4.hasMatch(guardado.id), isTrue, reason: 'es UUID v4');

      final fila = (await db.query('pedidos_productos')).single;
      expect(fila['id'], guardado.id);
      // El día de entrega viaja como la medianoche de la zona compartida,
      // igual que en Supabase, aunque el modelo cargue la hora de captura.
      expect(fila['fecha_solicitada'], '2026-10-04T06:00:00.000Z');
      expect(fila['fecha_cierre'], isNull);

      final abonos = await db.rawQuery(
        'SELECT fecha, monto, created_at FROM abonos_pedidos '
        'ORDER BY fecha ASC, created_at ASC',
      );
      expect(abonos.map((a) => a['monto']).toList(), [300.0, 200.0]);
      expect(
        abonos[0]['created_at'] as int,
        lessThan(abonos[1]['created_at'] as int),
        reason: 'el contador monotónico desempata dos abonos de la misma fecha',
      );

      final leido = await repositorio.obtener(guardado.id);
      expect(leido, isNotNull);
      expect(leido!.cliente, 'Ana');
      expect(leido.abonos.map((a) => a.monto).toList(), [300, 200]);
      expect(leido.saldo, 1500);
      // La fila trae `06:00Z`; en la zona del negocio es el mismo 4 de octubre.
      expect(leido.fechaSolicitada, DateTime(2026, 10, 4));
    });

    test('editar reemplaza los abonos que había', () async {
      final creado = await repositorio.crear(
        modeloCon(abonos: [Abono(fecha: hoy, monto: 999)]),
      );

      final editado = await repositorio.actualizar(
        creado.copyWith(abonos: [Abono(fecha: hoy, monto: 700)]),
      );

      final abonos = await db.query(
        'abonos_pedidos',
        where: 'pedido_id = ?',
        whereArgs: [creado.id],
      );
      expect(abonos, hasLength(1));
      expect(abonos.single['monto'], 700.0);
      expect(editado.abonos.map((a) => a.monto).toList(), [700]);
    });

    test('sin abonos no se inserta nada en la tabla hija', () async {
      final creado = await repositorio.crear(modeloCon());

      final abonos = await db.query(
        'abonos_pedidos',
        where: 'pedido_id = ?',
        whereArgs: [creado.id],
      );
      expect(abonos, isEmpty);
    });

    test('eliminar borra el pedido y sus abonos en cascada', () async {
      final creado = await repositorio.crear(
        modeloCon(abonos: [Abono(fecha: hoy, monto: 300)]),
      );

      await repositorio.eliminar(creado.id);

      expect(await db.query('pedidos_productos'), isEmpty);
      expect(await db.query('abonos_pedidos'), isEmpty);
    });

    test('listar deja fuera los cerrados salvo que se pidan', () async {
      final cerrado = await repositorio.crear(modeloCon());
      await repositorio.actualizar(
        cerrado.copyWith(estado: EstadoPedido.entregado),
      );
      final abierto = await repositorio.crear(modeloCon(cliente: 'Luis'));

      final lista = await repositorio.listar();
      expect(lista.map((p) => p.id).toList(), [abierto.id]);

      final historial = await repositorio.listar(incluirCerrados: true);
      expect(historial.map((p) => p.id).toList(), [cerrado.id, abierto.id]);
    });
  });
}
