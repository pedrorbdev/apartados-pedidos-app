import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// SPEC 27 §3.3: el esquema v2 suma `actualizado_en` a los tres padres y crea la
/// cola de cambios. Lo que se fija acá es lo que no se ve desde los
/// repositorios: que una base que ya existía suba sin perder filas y que la cola
/// no admita dos cambios del mismo registro.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory carpeta;

  setUp(() {
    carpeta = Directory.systemTemp.createTempSync('spec27_esquema');
  });

  tearDown(() {
    if (carpeta.existsSync()) carpeta.deleteSync(recursive: true);
  });

  String rutaDe(String nombre) => p.join(carpeta.path, nombre);

  Future<List<String>> columnas(Database db, String tabla) async {
    final filas = await db.rawQuery('PRAGMA table_info($tabla)');
    return [for (final fila in filas) fila['name'] as String];
  }

  group('esquema SQLite v2', () {
    test('una base nueva ya trae actualizado_en y la cola', () async {
      final db = await abrirBaseDatos(ruta: rutaDe('nueva.db'));
      addTearDown(db.close);

      expect(await db.getVersion(), 2);
      for (final tabla in [
        'pedidos_productos',
        'apartados',
        'manualidades',
      ]) {
        expect(
          await columnas(db, tabla),
          contains('actualizado_en'),
          reason: '$tabla tiene que guardar la versión de la fila',
        );
      }
      expect(await columnas(db, tablaCambiosPendientes), [
        'id',
        'tipo',
        'registro_id',
        'operacion',
        'payload',
        'actualizado_en',
      ]);
    });

    test('una base v1 sube a v2 sin perder las filas que tenía', () async {
      final ruta = rutaDe('vieja.db');
      final vieja = await openDatabase(
        ruta,
        version: 1,
        onCreate: crearEsquemaV1,
      );
      await vieja.insert('pedidos_productos', {
        'id': 'p1',
        'cliente': 'Ana',
        'producto': 'Vaso',
        'fecha_solicitada': '2026-10-04T06:00:00.000Z',
        'usuario_creador': 'Susy',
        'estado': 'pendiente',
      });
      await vieja.close();

      final db = await abrirBaseDatos(ruta: ruta);
      addTearDown(db.close);

      expect(await db.getVersion(), 2);
      final fila = (await db.query('pedidos_productos')).single;
      expect(fila['id'], 'p1');
      expect(fila['cliente'], 'Ana');
      expect(
        fila['actualizado_en'],
        isNull,
        reason: 'la columna nueva nace nula en las filas viejas',
      );

      await db.insert('cambios_pendientes', {
        'tipo': 'pedido',
        'registro_id': 'p1',
        'operacion': 'actualizar',
        'payload': '{"id":"p1"}',
        'actualizado_en': '2026-10-04T06:00:00.000Z',
      });
      expect(await db.query('cambios_pendientes'), hasLength(1));
    });

    test('la cola no admite dos filas del mismo registro', () async {
      final db = await abrirBaseDatos(ruta: rutaDe('unico.db'));
      addTearDown(db.close);

      Future<void> insertar(String operacion) => db.insert(
        tablaCambiosPendientes,
        {
          'tipo': 'pedido',
          'registro_id': 'p1',
          'operacion': operacion,
          'payload': '{}',
          'actualizado_en': '2026-10-04T06:00:00.000Z',
        },
      );

      await insertar('crear');
      await expectLater(
        insertar('actualizar'),
        throwsA(isA<DatabaseException>()),
        reason: 'una fila por registro: la cola se reemplaza, no se apila',
      );
    });

    test('la cola rechaza tipos y operaciones fuera del contrato', () async {
      final db = await abrirBaseDatos(ruta: rutaDe('checks.db'));
      addTearDown(db.close);

      await expectLater(
        db.insert(tablaCambiosPendientes, {
          'tipo': 'usuario',
          'registro_id': 'u1',
          'operacion': 'crear',
          'payload': '{}',
          'actualizado_en': '2026-10-04T06:00:00.000Z',
        }),
        throwsA(isA<DatabaseException>()),
      );

      await expectLater(
        db.insert(tablaCambiosPendientes, {
          'tipo': 'pedido',
          'registro_id': 'p1',
          'operacion': 'mezclar',
          'payload': '{}',
          'actualizado_en': '2026-10-04T06:00:00.000Z',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });
  });
}
