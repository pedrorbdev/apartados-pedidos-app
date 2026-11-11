import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:pedidos_apartados_app/data/manualidades_sqlite_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Espejo de `repositorio_manualidades_supabase_test.dart`, contra una base
/// SQLite en memoria. Además del round-trip de hijos, fija las dos columnas que
/// SQLite no tiene igual que Postgres: `imagenes` (JSON en `TEXT`) y `pagado`
/// (0/1 en `INTEGER`).
final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('repositorio de manualidades en SQLite', () {
    late Database db;
    late ManualidadesSqliteRepository repositorio;

    setUp(() async {
      db = await abrirBaseDatos(ruta: inMemoryDatabasePath);
      repositorio = ManualidadesSqliteRepository(baseDatos: db);
    });

    tearDown(() async {
      await db.close();
    });

    Manualidad modeloCon({
      String id = '',
      List<ProductoManualidad>? productos,
      List<Abono> abonos = const [],
      List<String>? imagenes,
      bool? pagado,
    }) => Manualidad(
      id: id,
      cliente: 'Ana',
      producto: 'Vaso decorado',
      telefono: '5551234',
      fechaEntrega: DateTime(2026, 10, 15, 9),
      estado: EstadoManualidad.pendiente,
      creadoPor: 'test',
      createdAt: DateTime(2026, 10, 5, 9),
      anticipo: 100,
      pagado: pagado,
      imagenes: imagenes,
      productos: productos,
      abonos: abonos,
    );

    test(
      'el alta guarda productos, abonos y fechas canónicas con id UUID',
      () async {
        final manualidad = modeloCon(
          productos: const [
            ProductoManualidad(nombre: 'Vaso', costo: 250, nota: 'Tinta negra'),
            // `costo` nulo es un estado real: el precio aún no se define.
            ProductoManualidad(nombre: 'Taza', costo: null, nota: ''),
          ],
          abonos: [
            Abono(fecha: DateTime(2026, 10, 6), monto: 100),
            Abono(fecha: DateTime(2026, 10, 6), monto: 50),
          ],
        );

        final guardado = await repositorio.crear(manualidad);

        expect(guardado.id, isNotEmpty);
        expect(_uuidV4.hasMatch(guardado.id), isTrue, reason: 'es UUID v4');

        final fila = (await db.query('manualidades')).single;
        expect(fila['id'], guardado.id);
        expect(fila['fecha_entrega'], '2026-10-15T06:00:00.000Z');
        expect(fila['fecha_creacion'], '2026-10-05T06:00:00.000Z');
        expect(fila['imagenes'], isNull);
        expect(fila['pagado'], 0);

        final productos = await db.rawQuery(
          'SELECT posicion, nombre, costo, manualidad_id FROM productos_manualidades '
          'ORDER BY posicion ASC',
        );
        expect(productos.map((p) => p['posicion']).toList(), [0, 1]);
        expect(productos.map((p) => p['nombre']).toList(), ['Vaso', 'Taza']);
        expect(productos.map((p) => p['costo']).toList(), [250.0, null]);
        expect(
          productos.every((p) => p['manualidad_id'] == guardado.id),
          isTrue,
        );

        final abonos = await db.rawQuery(
          'SELECT monto, created_at FROM abonos_manualidades '
          'ORDER BY fecha ASC, created_at ASC',
        );
        expect(abonos.map((a) => a['monto']).toList(), [100.0, 50.0]);
        expect(
          abonos[0]['created_at'] as int,
          lessThan(abonos[1]['created_at'] as int),
          reason:
              'el contador monotónico desempata dos abonos de la misma fecha',
        );

        final leido = (await repositorio.listar()).single;
        expect(leido.fechaEntrega, DateTime(2026, 10, 15));
        expect(leido.createdAt, DateTime(2026, 10, 5));
        expect(leido.productos!.map((p) => p.nombre).toList(), [
          'Vaso',
          'Taza',
        ]);
        expect(leido.productos![1].costo, isNull);
        expect(leido.abonos.map((a) => a.monto).toList(), [100, 50]);
        expect(leido.pagado, isFalse);
      },
    );

    test('imagenes se guarda como JSON y vuelve tal cual', () async {
      final creado = await repositorio.crear(
        modeloCon(
          imagenes: ['manualidades/a.jpg', 'manualidades/b.jpg'],
          productos: const [],
        ),
      );

      final fila = (await db.query('manualidades')).single;
      expect(jsonDecode(fila['imagenes'] as String), [
        'manualidades/a.jpg',
        'manualidades/b.jpg',
      ]);

      final leido = (await repositorio.listar()).single;
      expect(leido.imagenes, ['manualidades/a.jpg', 'manualidades/b.jpg']);

      // Quitar todas las fotos guarda NULL, no `[]`, igual que la columna
      // `text[]` anulable de Supabase.
      await repositorio.actualizar(creado.copyWith(imagenes: []));
      expect((await db.query('manualidades')).single['imagenes'], isNull);
      expect((await repositorio.listar()).single.imagenes, isNull);
    });

    test('pagado viaja como 0/1 y vuelve como bool', () async {
      final creado = await repositorio.crear(modeloCon(pagado: true));

      expect((await db.query('manualidades')).single['pagado'], 1);
      expect((await repositorio.listar()).single.pagado, isTrue);

      await repositorio.actualizar(creado.copyWith(pagado: false));

      expect((await db.query('manualidades')).single['pagado'], 0);
      expect((await repositorio.listar()).single.pagado, isFalse);
    });

    test('editar reemplaza las dos tablas hijas', () async {
      final creado = await repositorio.crear(
        modeloCon(
          productos: const [
            ProductoManualidad(nombre: 'Vaso', costo: 250, nota: ''),
          ],
          abonos: [Abono(fecha: DateTime(2026, 10, 6), monto: 999)],
        ),
      );

      final editado = await repositorio.actualizar(
        creado.copyWith(
          productos: const [
            ProductoManualidad(nombre: 'Taza', costo: 150, nota: ''),
          ],
          abonos: [Abono(fecha: DateTime(2026, 10, 7), monto: 50)],
        ),
      );

      final productos = await db.query(
        'productos_manualidades',
        where: 'manualidad_id = ?',
        whereArgs: [creado.id],
      );
      final abonos = await db.query(
        'abonos_manualidades',
        where: 'manualidad_id = ?',
        whereArgs: [creado.id],
      );
      expect(productos, hasLength(1));
      expect(productos.single['nombre'], 'Taza');
      expect(productos.single['costo'], 150.0);
      expect(abonos, hasLength(1));
      expect(abonos.single['monto'], 50.0);

      expect(editado.productos!.map((p) => p.nombre).toList(), ['Taza']);
      expect(editado.abonos.map((a) => a.monto).toList(), [50]);
    });

    test(
      'sin productos ni abonos no se inserta nada en las tablas hijas',
      () async {
        final creado = await repositorio.crear(
          modeloCon(productos: const [], abonos: const []),
        );

        expect(
          await db.query(
            'productos_manualidades',
            where: 'manualidad_id = ?',
            whereArgs: [creado.id],
          ),
          isEmpty,
        );
        expect(
          await db.query(
            'abonos_manualidades',
            where: 'manualidad_id = ?',
            whereArgs: [creado.id],
          ),
          isEmpty,
        );
      },
    );

    test('eliminar borra el trabajo y sus hijos en cascada', () async {
      final creado = await repositorio.crear(
        modeloCon(
          productos: const [
            ProductoManualidad(nombre: 'Vaso', costo: 250, nota: ''),
          ],
          abonos: [Abono(fecha: DateTime(2026, 10, 6), monto: 100)],
        ),
      );

      await repositorio.eliminar(creado.id);

      expect(await db.query('manualidades'), isEmpty);
      expect(await db.query('productos_manualidades'), isEmpty);
      expect(await db.query('abonos_manualidades'), isEmpty);
    });
  });
}
