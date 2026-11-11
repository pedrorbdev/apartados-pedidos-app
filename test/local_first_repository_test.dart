import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/apartado_mapeo.dart';
import 'package:pedidos_apartados_app/data/apartados_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/apartados_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:pedidos_apartados_app/data/cola_cambios.dart';
import 'package:pedidos_apartados_app/data/disparador_sincronizacion.dart';
import 'package:pedidos_apartados_app/data/manualidad_mapeo.dart';
import 'package:pedidos_apartados_app/data/manualidades_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/manualidades_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/pedido_producto_mapeo.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_sqlite_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Lo que pide SPEC 27 a la capa local-first: leer de SQLite y, en cada
/// escritura, estampar `actualizado_en` y dejar —o reemplazar— la fila de la
/// cola en la misma transacción.
class _DisparadorFalso implements DisparadorDeSincronizacion {
  int llamadas = 0;

  @override
  void solicitar() => llamadas++;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late ColaCambios cola;
  late _DisparadorFalso disparador;

  setUp(() async {
    db = await abrirBaseDatos(ruta: inMemoryDatabasePath);
    cola = ColaCambios(baseDatos: db);
    disparador = _DisparadorFalso();
  });

  tearDown(() async {
    await db.close();
  });

  final hoy = DateTime(2026, 10, 4, 9);

  PedidoProducto pedido({List<Abono> abonos = const []}) => PedidoProducto(
    id: '',
    cliente: 'Ana',
    producto: 'Vaso',
    fechaSolicitada: hoy,
    usuarioCreador: 'Susy',
    estado: EstadoPedido.pendiente,
    costo: 500,
    abonos: abonos,
  );

  group('local-first de pedidos', () {
    late PedidosProductosLocalFirstRepository facade;

    setUp(() {
      facade = PedidosProductosLocalFirstRepository(
        local: PedidosProductosSqliteRepository(baseDatos: db),
        cola: cola,
        disparador: disparador,
      );
    });

    test('el alta estampa actualizado_en y deja el cambio en la cola',
        () async {
      final creado = await facade.crear(
        pedido(abonos: [Abono(fecha: hoy, monto: 100)]),
      );

      expect(creado.actualizadoEn, isNotNull);
      final fila = (await db.query('pedidos_productos')).single;
      expect(
        fila['actualizado_en'],
        creado.actualizadoEn!.toUtc().toIso8601String(),
      );

      final cambios = await cola.pendientes();
      expect(cambios, hasLength(1));
      expect(cambios.single.tipo, TipoCambio.pedido);
      expect(cambios.single.registroId, creado.id);
      expect(cambios.single.operacion, OperacionCambio.crear);
      expect(cambios.single.actualizadoEn, creado.actualizadoEn);
      expect(
        pedidoDesdePayload(cambios.single.payload!).abonos,
        hasLength(1),
        reason: 'el payload lleva el modelo completo, hijos incluidos',
      );
    });

    test('editar antes de subir conserva crear y una sola fila', () async {
      final creado = await facade.crear(pedido());
      final editado = await facade.actualizar(creado.copyWith(cliente: 'Bea'));

      final cambios = await cola.pendientes();
      expect(cambios, hasLength(1), reason: 'la cola se reemplaza, no se apila');
      expect(
        cambios.single.operacion,
        OperacionCambio.crear,
        reason:
            'si se degradara a actualizar, el push no tendría fila que '
            'actualizar y el pedido quedaría solo en el teléfono',
      );
      expect(pedidoDesdePayload(cambios.single.payload!).cliente, 'Bea');
      expect(editado.actualizadoEn, isNotNull);
    });

    test('el borrado deja un tombstone y lo oculta sin borrar la fila',
        () async {
      final creado = await facade.crear(pedido());

      await facade.eliminar(creado.id);

      expect(await facade.listar(), isEmpty);
      expect(await facade.obtener(creado.id), isNull);
      expect(
        await db.query('pedidos_productos'),
        hasLength(1),
        reason: 'el borrado físico espera a que el push confirme',
      );
      final cambio = (await cola.pendientes()).single;
      expect(cambio.operacion, OperacionCambio.eliminar);
      expect(cambio.payload, isNull);
    });

    test('cada escritura pide un ciclo al sincronizador', () async {
      final creado = await facade.crear(pedido());
      await facade.actualizar(creado.copyWith(cliente: 'Bea'));
      await facade.eliminar(creado.id);

      expect(disparador.llamadas, 3);
    });

    test('lo leído vuelve de SQLite con sus abonos en orden', () async {
      await facade.crear(
        pedido(
          abonos: [
            Abono(fecha: hoy, monto: 300),
            Abono(fecha: hoy, monto: 200),
          ],
        ),
      );

      final leido = (await facade.listar()).single;
      expect(leido.abonos.map((a) => a.monto).toList(), [300, 200]);
      expect(leido.actualizadoEn, isNotNull);
    });
  });

  group('local-first de apartados', () {
    test('el alta guarda hijos y sello, y encola el payload completo',
        () async {
      final facade = ApartadosLocalFirstRepository(
        local: ApartadosSqliteRepository(baseDatos: db),
        cola: cola,
      );

      final creado = await facade.crear(
        Apartado(
          id: '',
          cliente: 'Ana',
          creadoPor: 'Susy',
          fechaCreacion: hoy,
          vencimiento: DateTime(2026, 12, 4),
          productos: const [ProductoApartado(nombre: 'Licuadora', costo: 750)],
          abonos: [Abono(fecha: hoy, monto: 100)],
        ),
      );

      expect(creado.actualizadoEn, isNotNull);
      final cambio = (await cola.pendientes()).single;
      expect(cambio.tipo, TipoCambio.apartado);
      final vuelta = apartadoDesdePayload(cambio.payload!);
      expect(vuelta.id, creado.id);
      expect(vuelta.productos, hasLength(1));
      expect(vuelta.abonos, hasLength(1));
      expect((await facade.listar()).single.id, creado.id);
      expect(
        (await db.query('apartados')).single['actualizado_en'],
        creado.actualizadoEn!.toUtc().toIso8601String(),
      );
    });
  });

  group('local-first de manualidades', () {
    test('el alta encola imágenes y productos y vuelve al modelo', () async {
      final facade = ManualidadesLocalFirstRepository(
        local: ManualidadesSqliteRepository(baseDatos: db),
        cola: cola,
      );

      final creada = await facade.crear(
        Manualidad(
          id: '',
          cliente: 'Ana',
          producto: 'Bolso',
          telefono: '',
          fechaEntrega: hoy,
          estado: EstadoManualidad.pendiente,
          creadoPor: 'Susy',
          createdAt: hoy,
          imagenes: const ['manualidades/foto.jpg'],
          productos: const [ProductoManualidad(nombre: 'Bolso', costo: 300)],
          abonos: [Abono(fecha: hoy, monto: 50)],
        ),
      );

      expect(creada.actualizadoEn, isNotNull);
      final cambio = (await cola.pendientes()).single;
      expect(cambio.tipo, TipoCambio.manualidad);
      final vuelta = manualidadDesdePayload(cambio.payload!);
      expect(vuelta.id, creada.id);
      expect(vuelta.imagenes, ['manualidades/foto.jpg']);
      expect(vuelta.productos, hasLength(1));
      expect(vuelta.abonos, hasLength(1));
      expect((await facade.listar()).single.id, creada.id);
    });
  });
}

