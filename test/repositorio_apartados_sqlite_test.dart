import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/apartados_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Espejo de `repositorio_apartados_supabase_test.dart`, contra una base SQLite
/// en memoria. Mismo round-trip: alta con hijos, edición que los reemplaza, sin
/// hijos que no inserta y borrado en cascada.
final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('repositorio de apartados en SQLite', () {
    final hoy = DateTime(2026, 10, 4, 9);

    late Database db;
    late ApartadosSqliteRepository repositorio;

    setUp(() async {
      db = await abrirBaseDatos(ruta: inMemoryDatabasePath);
      repositorio = ApartadosSqliteRepository(baseDatos: db);
    });

    tearDown(() async {
      await db.close();
    });

    Apartado modeloCon({
      String id = '',
      List<ProductoApartado> productos = const [],
      List<Abono> abonos = const [],
    }) => Apartado(
      id: id,
      cliente: 'Ana',
      creadoPor: 'Susy Torres',
      fechaCreacion: hoy,
      vencimiento: DateTime(2026, 12, 4, 9),
      telefono: '5512345678',
      productos: productos,
      abonos: abonos,
    );

    test('el alta guarda productos y abonos con un id UUID y fechas canónicas', () async {
      final apartado = modeloCon(
        productos: const [
          ProductoApartado(nombre: 'Licuadora', costo: 2500, nota: 'Vidrio'),
          ProductoApartado(nombre: 'Vaso', costo: 1800, nota: ''),
        ],
        abonos: [
          Abono(fecha: hoy, monto: 300),
          Abono(fecha: hoy, monto: 200),
        ],
      );

      final guardado = await repositorio.crear(apartado);

      expect(guardado.id, isNotEmpty);
      expect(_uuidV4.hasMatch(guardado.id), isTrue, reason: 'es UUID v4');

      final fila = (await db.query('apartados')).single;
      expect(fila['id'], guardado.id);
      // Las dos fechas de solo día viajan ancladas en la zona compartida
      // (UTC-6): `06:00Z` es la medianoche del día en el negocio.
      expect(fila['fecha_creacion'], '2026-10-04T06:00:00.000Z');
      expect(fila['vencimiento'], '2026-12-04T06:00:00.000Z');

      // `posicion` es el índice en la lista del modelo.
      final productos = await db.rawQuery(
        'SELECT posicion, nombre, costo, apartado_id FROM productos_apartados '
        'ORDER BY posicion ASC',
      );
      expect(productos.map((p) => p['posicion']).toList(), [0, 1]);
      expect(productos.map((p) => p['nombre']).toList(), ['Licuadora', 'Vaso']);
      expect(productos.map((p) => p['costo']).toList(), [2500.0, 1800.0]);
      expect(productos.every((p) => p['apartado_id'] == guardado.id), isTrue);

      final abonos = await db.rawQuery(
        'SELECT monto, created_at FROM abonos_apartados '
        'ORDER BY fecha ASC, created_at ASC',
      );
      expect(abonos.map((a) => a['monto']).toList(), [300.0, 200.0]);
      expect(
        abonos[0]['created_at'] as int,
        lessThan(abonos[1]['created_at'] as int),
        reason: 'el contador monotónico desempata dos abonos de la misma fecha',
      );

      final leido = (await repositorio.listar()).single;
      expect(leido.productos.map((p) => p.nombre).toList(), [
        'Licuadora',
        'Vaso',
      ]);
      expect(leido.abonos.map((a) => a.monto).toList(), [300, 200]);
      // Derivados, nunca guardados: el esquema no tiene dónde.
      expect(leido.total, 4300);
      expect(leido.saldo, 3800);
      expect(leido.fechaCreacion, DateTime(2026, 10, 4));
      expect(leido.vencimiento, DateTime(2026, 12, 4));
    });

    test('editar reemplaza las dos tablas hijas', () async {
      final creado = await repositorio.crear(
        modeloCon(
          productos: const [
            ProductoApartado(nombre: 'Sartén', costo: 999, nota: ''),
          ],
          abonos: [Abono(fecha: hoy, monto: 999)],
        ),
      );

      final editado = await repositorio.actualizar(
        creado.copyWith(
          productos: const [
            ProductoApartado(nombre: 'Licuadora', costo: 700, nota: ''),
          ],
          abonos: [Abono(fecha: hoy, monto: 700)],
        ),
      );

      final productos = await db.query(
        'productos_apartados',
        where: 'apartado_id = ?',
        whereArgs: [creado.id],
      );
      final abonos = await db.query(
        'abonos_apartados',
        where: 'apartado_id = ?',
        whereArgs: [creado.id],
      );
      expect(productos, hasLength(1));
      expect(productos.single['nombre'], 'Licuadora');
      expect(productos.single['costo'], 700.0);
      expect(abonos, hasLength(1));
      expect(abonos.single['monto'], 700.0);

      expect(editado.productos.map((p) => p.nombre).toList(), ['Licuadora']);
      expect(editado.abonos.map((a) => a.monto).toList(), [700]);
    });

    test(
      'sin productos ni abonos no se inserta nada en las tablas hijas',
      () async {
        final creado = await repositorio.crear(modeloCon());

        expect(
          await db.query(
            'productos_apartados',
            where: 'apartado_id = ?',
            whereArgs: [creado.id],
          ),
          isEmpty,
        );
        expect(
          await db.query(
            'abonos_apartados',
            where: 'apartado_id = ?',
            whereArgs: [creado.id],
          ),
          isEmpty,
        );
      },
    );

    test('eliminar borra el apartado y sus hijos en cascada', () async {
      final creado = await repositorio.crear(
        modeloCon(
          productos: const [
            ProductoApartado(nombre: 'Licuadora', costo: 2500, nota: ''),
          ],
          abonos: [Abono(fecha: hoy, monto: 300)],
        ),
      );

      await repositorio.eliminar(creado.id);

      expect(await db.query('apartados'), isEmpty);
      expect(await db.query('productos_apartados'), isEmpty);
      expect(await db.query('abonos_apartados'), isEmpty);
    });
  });
}
