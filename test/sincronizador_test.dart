import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/apartados_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/apartados_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/apartados_supabase_repository.dart';
import 'package:pedidos_apartados_app/data/base_datos_sqlite.dart';
import 'package:pedidos_apartados_app/data/cola_cambios.dart';
import 'package:pedidos_apartados_app/data/detector_de_red.dart';
import 'package:pedidos_apartados_app/data/manualidades_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/manualidades_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/manualidades_supabase_repository.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_local_first_repository.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_sqlite_repository.dart';
import 'package:pedidos_apartados_app/data/pedidos_productos_supabase_repository.dart';
import 'package:pedidos_apartados_app/data/sincronizador.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RedFalsa implements DetectorDeRed {
  bool hay = true;

  @override
  Future<bool> hayRed() async => hay;

  @override
  Stream<bool> get cambios => const Stream<bool>.empty();
}

/// PostgREST falso con estado (SPEC 27 §3.10).
///
/// Guarda las filas de los tres padres y sus hijos, y los devuelve embebidos
/// como lo haría el `select` real. No interpreta filtros de estado ni de orden:
/// lo que se fija en estas pruebas es la conversación —qué se sube, qué se
/// baja, quién gana—, no el SQL.
class _PostgrestFalso extends http.BaseClient {
  final Map<String, Map<String, Map<String, dynamic>>> tablas = {
    'pedidos_productos': {},
    'apartados': {},
    'manualidades': {},
  };
  final Map<String, List<Map<String, dynamic>>> hijos = {
    'abonos_pedidos': [],
    'productos_apartados': [],
    'abonos_apartados': [],
    'productos_manualidades': [],
    'abonos_manualidades': [],
  };
  final List<String> llamadas = [];

  /// Se dispara cuando el pull pide la lista de pedidos. Sirve para simular una
  /// escritura del usuario **mientras** el pull está en vuelo.
  Future<void> Function()? alListarPedidos;

  int get lecturas => llamadas.where((l) => l.startsWith('GET')).length;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cuerpo = request is http.Request ? request.body : '';
    final tabla = request.url.pathSegments.last;
    final consulta = request.url.queryParameters;
    final id = consulta['id']?.replaceFirst('eq.', '');
    llamadas.add('${request.method} $tabla');

    if (hijos.containsKey(tabla)) {
      return _responder(_escribirHijo(tabla, consulta, cuerpo), request);
    }

    final filas = tablas[tabla];
    if (filas == null) return _responder('', request);

    switch (request.method) {
      case 'GET':
        if (tabla == 'pedidos_productos') await alListarPedidos?.call();
        if (id != null) {
          final fila = filas[id];
          return _responder(
            jsonEncode(fila == null ? <dynamic>[] : [_conHijos(tabla, fila)]),
            request,
          );
        }
        return _responder(
          jsonEncode([
            for (final fila in filas.values) _conHijos(tabla, fila),
          ]),
          request,
        );
      case 'POST':
        final fila = Map<String, dynamic>.from(jsonDecode(cuerpo) as Map);
        filas[fila['id'] as String] = fila;
        return _responder(jsonEncode(_conHijos(tabla, fila)), request);
      case 'PATCH':
        final fila = filas[id];
        if (fila == null) return _responder('null', request);
        fila.addAll(Map<String, dynamic>.from(jsonDecode(cuerpo) as Map));
        return _responder(jsonEncode(_conHijos(tabla, fila)), request);
      case 'DELETE':
        filas.remove(id);
        for (final lista in hijos.values) {
          lista.removeWhere((hijo) => hijo.values.contains(id));
        }
        return _responder('', request);
    }
    return _responder('', request);
  }

  String _escribirHijo(
    String tabla,
    Map<String, String> consulta,
    String cuerpo,
  ) {
    if (consulta.isNotEmpty) {
      final clave = consulta.keys.first;
      final valor = consulta[clave]!.replaceFirst('eq.', '');
      hijos[tabla]!.removeWhere((fila) => fila[clave] == valor);
      return '';
    }
    if (cuerpo.isEmpty) return '';
    final decodificado = jsonDecode(cuerpo);
    final nuevas = decodificado is List ? decodificado : [decodificado];
    hijos[tabla]!.addAll(nuevas.cast<Map<String, dynamic>>());
    return '';
  }

  Map<String, dynamic> _conHijos(String tabla, Map<String, dynamic> fila) {
    final id = fila['id'];
    List<Map<String, dynamic>> de(String hija, String clave) => [
      for (final hijo in hijos[hija]!)
        if (hijo[clave] == id) hijo,
    ];

    return switch (tabla) {
      'pedidos_productos' => {
        ...fila,
        'abonos_pedidos': de('abonos_pedidos', 'pedido_id'),
      },
      'apartados' => {
        ...fila,
        'productos_apartados': de('productos_apartados', 'apartado_id'),
        'abonos_apartados': de('abonos_apartados', 'apartado_id'),
      },
      'manualidades' => {
        ...fila,
        'productos_manualidades': de('productos_manualidades', 'manualidad_id'),
        'abonos_manualidades': de('abonos_manualidades', 'manualidad_id'),
      },
      _ => fila,
    };
  }

  http.StreamedResponse _responder(String texto, http.BaseRequest request) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(texto)),
        200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  Map<String, dynamic> filaDePedido(
    String id,
    DateTime sello, {
    String cliente = 'Ana',
    int costo = 500,
  }) => {
    'id': id,
    'cliente': cliente,
    'producto': 'Vaso',
    'telefono': null,
    'costo': costo,
    'anticipo': null,
    'nota': null,
    'usuario_creador': 'Susy',
    'estado': 'pendiente',
    'fecha_solicitada': '2026-10-04T06:00:00.000Z',
    'fecha_cierre': null,
    'actualizado_en': sello.toUtc().toIso8601String(),
  };
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late _PostgrestFalso servidor;
  late _RedFalsa red;
  late Sincronizador sync;
  late ColaCambios cola;
  late PedidosProductosLocalFirstRepository pedidos;
  late ApartadosLocalFirstRepository apartados;
  late ManualidadesLocalFirstRepository manualidades;
  late PedidosProductosSqliteRepository pedidosLocales;

  final hoy = DateTime(2026, 10, 4, 9);

  setUp(() async {
    db = await abrirBaseDatos(ruta: inMemoryDatabasePath);
    servidor = _PostgrestFalso();
    red = _RedFalsa();
    cola = ColaCambios(baseDatos: db);
    pedidosLocales = PedidosProductosSqliteRepository(baseDatos: db);

    final cliente = SupabaseClient(
      'https://proyecto.supabase.co',
      'llave-publica',
      httpClient: servidor,
    );
    addTearDown(() async {
      await cliente.dispose();
      await db.close();
    });

    final apartadosLocales = ApartadosSqliteRepository(baseDatos: db);
    final manualidadesLocales = ManualidadesSqliteRepository(baseDatos: db);
    final pedidosRemotos = PedidosProductosSupabaseRepository(cliente: cliente);
    final apartadosRemotos = ApartadosSupabaseRepository(cliente: cliente);
    final manualidadesRemotos = ManualidadesSupabaseRepository(cliente: cliente);

    pedidos = PedidosProductosLocalFirstRepository(local: pedidosLocales, cola: cola);
    apartados = ApartadosLocalFirstRepository(
      local: apartadosLocales,
      cola: cola,
    );
    manualidades = ManualidadesLocalFirstRepository(
      local: manualidadesLocales,
      cola: cola,
    );

    sync = Sincronizador(
      baseDatos: db,
      cola: cola,
      pedidosLocales: pedidosLocales,
      apartadosLocales: apartadosLocales,
      manualidadesLocales: manualidadesLocales,
      pedidosRemotos: pedidosRemotos,
      apartadosRemotos: apartadosRemotos,
      manualidadesRemotos: manualidadesRemotos,
      red: red,
    );
  });

  PedidoProducto modelo({List<Abono> abonos = const []}) => PedidoProducto(
    id: '',
    cliente: 'Ana',
    producto: 'Vaso',
    fechaSolicitada: hoy,
    usuarioCreador: 'Susy',
    estado: EstadoPedido.pendiente,
    costo: 500,
    abonos: abonos,
  );

  group('sincronizador · push', () {
    test('sube en orden, con el id local, y vacía la cola', () async {
      final primero = await pedidos.crear(modelo());
      final segundo = await pedidos.crear(modelo());

      await sync.sincronizar();

      expect(servidor.tablas['pedidos_productos']!.keys, [
        primero.id,
        segundo.id,
      ], reason: 'el orden de la cola es el de subida');
      expect(await cola.contarPendientes(), 0);
      expect(sync.pendientes, 0);
      expect(sync.sinConexion, isFalse);
      expect(sync.ultimaSincronizacion, isNotNull);
    });

    test('una edición posterior sube como PATCH y conserva el sello', () async {
      final creado = await pedidos.crear(modelo());
      await sync.sincronizar();

      final editado = await pedidos.actualizar(
        creado.copyWith(cliente: 'Bea'),
      );
      await sync.sincronizar();

      final remoto = servidor.tablas['pedidos_productos']![creado.id]!;
      expect(remoto['cliente'], 'Bea');
      expect(
        remoto['actualizado_en'],
        editado.actualizadoEn!.toUtc().toIso8601String(),
      );
      expect(await cola.contarPendientes(), 0);
    });

    test('si el remoto es más nuevo, el push pierde y se aplica el remoto',
        () async {
      final creado = await pedidos.crear(modelo());
      servidor.tablas['pedidos_productos']![creado.id] = servidor.filaDePedido(
        creado.id,
        creado.actualizadoEn!.add(const Duration(minutes: 5)),
        cliente: 'RemotaNueva',
      );

      await sync.sincronizar();

      expect((await pedidosLocales.obtener(creado.id))!.cliente, 'RemotaNueva');
      expect(await cola.contarPendientes(), 0);
      expect(sync.revision, 1);
    });

    test('un borrado confirmado borra en remoto y en local', () async {
      final creado = await pedidos.crear(modelo());
      await sync.sincronizar();

      await pedidos.eliminar(creado.id);
      await sync.sincronizar();

      expect(servidor.tablas['pedidos_productos'], isEmpty);
      expect(await pedidosLocales.obtener(creado.id), isNull);
      expect(await cola.contarPendientes(), 0);
    });

    test('un borrado que pierde ante un remoto más nuevo se descarta', () async {
      final creado = await pedidos.crear(modelo());
      await sync.sincronizar();
      servidor.tablas['pedidos_productos']![creado.id] = servidor.filaDePedido(
        creado.id,
        DateTime.now().add(const Duration(hours: 1)),
        cliente: 'EditadoAfuera',
      );

      await pedidos.eliminar(creado.id);
      await sync.sincronizar();

      expect((await pedidosLocales.obtener(creado.id))!.cliente, 'EditadoAfuera');
      expect(await cola.contarPendientes(), 0);
      expect(servidor.tablas['pedidos_productos'], hasLength(1));
    });

    test('un apartado y una manualidad suben con sus hijos y no se pierden',
        () async {
      final apartado = await apartados.crear(
        Apartado(
          id: '',
          cliente: 'Ana',
          creadoPor: 'Susy',
          fechaCreacion: hoy,
          vencimiento: DateTime(2026, 12, 4),
          productos: const [ProductoApartado(nombre: 'Licuadora', costo: 750)],
        ),
      );
      final manualidad = await manualidades.crear(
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
        ),
      );

      await sync.sincronizar();

      expect(servidor.tablas['apartados']!.keys, [apartado.id]);
      expect(servidor.tablas['manualidades']!.keys, [manualidad.id]);
      expect(await cola.contarPendientes(), 0);
      expect(
        (await apartados.listar()).single.productos,
        hasLength(1),
        reason: 'el pull no puede dejar el registro sin sus hijos',
      );
      final local = (await manualidades.listar()).single;
      expect(local.productos, hasLength(1));
      expect(local.imagenes, ['manualidades/foto.jpg']);
    });
  });

  group('sincronizador · pull', () {
    test('trae lo de otro dispositivo y sube revision una sola vez', () async {
      servidor.tablas['pedidos_productos']!['p-remoto'] = servidor.filaDePedido(
        'p-remoto',
        DateTime.utc(2026, 11, 10, 12),
        cliente: 'Remota',
      );

      await sync.sincronizar();

      expect((await pedidos.listar()).single.cliente, 'Remota');
      expect(sync.revision, 1);

      await sync.sincronizar();
      expect(sync.revision, 1, reason: 'sin cambios no sube el contador');
    });

    test('un registro borrado en otro dispositivo desaparece en local',
        () async {
      await pedidos.crear(modelo());
      await sync.sincronizar();

      servidor.tablas['pedidos_productos']!.clear();
      await sync.sincronizar();

      expect(await pedidos.listar(), isEmpty);
      expect(sync.revision, 1);
    });

    test('no pisa un cambio que se encoló mientras la lista viajaba', () async {
      final creado = await pedidos.crear(modelo());
      await sync.sincronizar();

      servidor.tablas['pedidos_productos']![creado.id] = servidor.filaDePedido(
        creado.id,
        DateTime.now().add(const Duration(hours: 1)),
        cliente: 'RemotoDuranteElPull',
      );

      var encolado = false;
      servidor.alListarPedidos = () async {
        if (encolado) return;
        encolado = true;
        await pedidos.actualizar(creado.copyWith(cliente: 'LocalDuranteElPull'));
      };

      await sync.sincronizar();

      expect(encolado, isTrue);
      expect(
        (await pedidosLocales.obtener(creado.id))!.cliente,
        'LocalDuranteElPull',
        reason: 'la copia local pendiente manda sobre la remota',
      );
      expect(await cola.contarPendientes(), 1);
      expect(sync.revision, 0);
    });
  });

  group('sincronizador · red y candado', () {
    test('sin red no viaja nada y deja el cambio pendiente', () async {
      red.hay = false;
      await pedidos.crear(modelo());

      await sync.sincronizar();

      expect(sync.sinConexion, isTrue);
      expect(sync.pendientes, 1);
      expect(servidor.llamadas, isEmpty);
    });

    test('dos llamadas a la vez no solapan el ciclo', () async {
      final primero = sync.sincronizar();
      final segundo = sync.sincronizar();
      await Future.wait([primero, segundo]);

      expect(
        servidor.lecturas,
        3,
        reason: 'un ciclo son tres listas: pedidos, apartados y manualidades',
      );
    });
  });
}
