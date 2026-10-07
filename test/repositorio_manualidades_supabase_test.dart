import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/manualidades_supabase_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/models/producto_manualidad.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Peticion {
  _Peticion(this.metodo, this.url, this.cuerpo);

  final String metodo;
  final Uri url;
  final String cuerpo;

  String get tabla => url.pathSegments.last;

  Map<String, dynamic>? get json =>
      cuerpo.isEmpty ? null : jsonDecode(cuerpo) as Map<String, dynamic>;

  List<dynamic>? get jsonLista =>
      cuerpo.isEmpty ? null : jsonDecode(cuerpo) as List<dynamic>;
}

class _HttpFalso extends http.BaseClient {
  _HttpFalso(this._respuestas);

  final List<String> _respuestas;
  final List<_Peticion> peticiones = <_Peticion>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cuerpo = await request.finalize().bytesToString();
    peticiones.add(_Peticion(request.method, request.url, cuerpo));

    if (_respuestas.isEmpty) {
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable([utf8.encode('[]')]),
        200,
        request: request,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }
    final respuesta = _respuestas.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([utf8.encode(respuesta)]),
      200,
      request: request,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

SupabaseClient _clienteCon(_HttpFalso http) =>
    SupabaseClient('https://test.supabase.co', 'anon', httpClient: http);

ManualidadesSupabaseRepository _repoCon(_HttpFalso http) {
  final cliente = _clienteCon(http);
  // El `SupabaseClient` arranca un temporizador de Realtime al construirse: sin
  // liberarlo, la prueba falla con "A Timer is still pending" aunque el
  // repositorio esté perfecto.
  addTearDown(() async => cliente.dispose());
  return ManualidadesSupabaseRepository(cliente: cliente);
}

// Las fechas de solo día de esta fila están al ancla de la zona compartida
// (UTC-6): `06:00Z` es la medianoche del día en el negocio, que es lo que
// escribe `diaAZonaBaseIso`.
Map<String, dynamic> _filaBase() => {
  'id': 'm-uuid-1',
  'cliente': 'Ana',
  'producto': 'Vaso decorado',
  'telefono': '5551234',
  'fecha_entrega': '2026-10-15T06:00:00.000Z',
  'estado': 'pendiente',
  'usuario_creador': 'test',
  'fecha_creacion': '2026-10-05T06:00:00.000Z',
  'fecha_cierre': null,
  'anticipo': 100.00,
  'pagado': false,
  'imagenes': null,
  'productos_manualidades': <Map<String, dynamic>>[],
  'abonos_manualidades': <Map<String, dynamic>>[],
};

void main() {
  group('repositorio manualidades supabase', () {
    test('alta envía productos y abonos del formulario', () async {
      final http = _HttpFalso([
        jsonEncode(_filaBase()), // POST manualidades select+single
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // INSERT productos
        '[]', // INSERT abonos
      ]);

      final manualidad = Manualidad(
        id: '',
        cliente: 'Ana',
        producto: 'Vaso decorado',
        telefono: '5551234',
        fechaEntrega: DateTime(2026, 10, 15),
        estado: EstadoManualidad.pendiente,
        creadoPor: 'test',
        createdAt: DateTime(2026, 10, 5),
        anticipo: 100.00,
        pagado: false,
        imagenes: const <String>[],
        productos: const <ProductoManualidad>[
          ProductoManualidad(
            nombre: 'Vaso',
            costo: 250.00,
            nota: 'Tinta negra',
          ),
        ],
        abonos: <Abono>[Abono(fecha: DateTime(2026, 10, 6), monto: 100.00)],
      );

      final guardado = await _repoCon(http).crear(manualidad);
      expect(http.peticiones.isNotEmpty, true);

      // El día que captura el formulario viaja como la medianoche de la zona
      // compartida (UTC-6), no como la del dispositivo que lo capturó: así
      // cualquier otro dispositivo lee el mismo día.
      final cuerpoDelAlta = http.peticiones[0].json!;
      expect(cuerpoDelAlta['fecha_entrega'], '2026-10-15T06:00:00.000Z');
      expect(cuerpoDelAlta['fecha_creacion'], '2026-10-05T06:00:00.000Z');
      expect(guardado.fechaEntrega, DateTime(2026, 10, 15));
      expect(guardado.createdAt, DateTime(2026, 10, 5));
    });

    test('edición reemplaza hijos (delete + insert)', () async {
      final http = _HttpFalso([
        jsonEncode({'imagenes': null}), // GET imagenes previas
        jsonEncode(_filaBase()), // PATCH/UPDATE manualidades select+single
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // INSERT productos
        '[]', // INSERT abonos
      ]);

      final manualidad = Manualidad(
        id: 'm-uuid-1',
        cliente: 'Ana',
        producto: 'Vaso',
        telefono: '',
        fechaEntrega: DateTime(2026, 10, 15),
        estado: EstadoManualidad.pendiente,
        creadoPor: 'test',
        createdAt: DateTime(2026, 10, 5),
        anticipo: 50.00,
        pagado: false,
        imagenes: const <String>[],
        productos: const <ProductoManualidad>[
          ProductoManualidad(nombre: 'Taza', costo: 150.00, nota: ''),
        ],
        abonos: <Abono>[Abono(fecha: DateTime(2026, 10, 7), monto: 50.00)],
      );

      await _repoCon(http).actualizar(manualidad);
      // SPEC 22 §6.4: la fila ya lleva las rutas de objeto, así que el `PATCH`
      // de después de subir desaparece y la edición son seis viajes, no siete.
      expect(http.peticiones.length, 6);
    });

    test(
      'sin productos ni abonos no inserta hijos pero sí borra anteriores',
      () async {
        final http = _HttpFalso([
          jsonEncode({'imagenes': null}), // GET
          jsonEncode(_filaBase()), // UPDATE select+single
          '[]', // DELETE productos
          '[]', // DELETE abonos
        ]);

        final manualidad = Manualidad(
          id: 'm-uuid-1',
          cliente: 'Ana',
          producto: 'Trabajo',
          telefono: '',
          fechaEntrega: DateTime(2026, 10, 15),
          estado: EstadoManualidad.pendiente,
          creadoPor: 'test',
          createdAt: DateTime(2026, 10, 5),
          anticipo: null,
          pagado: false,
          imagenes: const <String>[],
          productos: const <ProductoManualidad>[],
          abonos: const <Abono>[],
        );

        await _repoCon(http).actualizar(manualidad);
        expect(http.peticiones.length, 4);
      },
    );

    test('el alta guarda rutas de objeto, no URLs', () async {
      final http = _HttpFalso([
        jsonEncode(_filaBase()), // POST manualidades select+single
        '{"Key":"manualidades/ruta.jpg"}', // uploadBinary
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // INSERT productos
        '[]', // INSERT abonos
      ]);

      // Una foto recién tomada es una ruta de la caché del teléfono; tiene que
      // existir en disco porque `_subirImagenes` lee los bytes. El contenido no
      // importa: el `http.Client` falso no mira la subida, solo la registra, y
      // tiene que ser UTF-8 válido porque registra el cuerpo como texto.
      final foto = File.fromUri(
        Directory.systemTemp.uri.resolve('foto-a-subir.jpg'),
      )
        ..createSync(recursive: true)
        ..writeAsStringSync('foto');

      final manualidad = Manualidad(
        id: '',
        cliente: 'Ana',
        producto: 'Vaso decorado',
        telefono: '5551234',
        fechaEntrega: DateTime(2026, 10, 15),
        estado: EstadoManualidad.pendiente,
        creadoPor: 'test',
        createdAt: DateTime(2026, 10, 5),
        anticipo: 100.00,
        pagado: false,
        imagenes: [foto.path],
        productos: const <ProductoManualidad>[],
        abonos: const <Abono>[],
      );

      await _repoCon(http).crear(manualidad);

      // SPEC 22 §6.4: ninguna petición a la tabla puede llevar una URL que la
      // fila guarde después. Se mira el `cuerpo` entero, no solo la columna:
      // lo que no está acá no puede estar en la base.
      final aManualidades = http.peticiones
          .where((p) => p.url.path.startsWith('/rest/v1/manualidades'))
          .toList();
      expect(aManualidades, isNotEmpty);
      for (final peticion in aManualidades) {
        expect(peticion.cuerpo, isNot(contains('http')));
      }

      // y lo que sí viaja es la ruta de objeto recién generada, con el prefijo
      // del bucket.
      final insertada = aManualidades.singleWhere((p) => p.metodo == 'POST');
      final imagenes = insertada.json!['imagenes'] as List<dynamic>;
      expect(imagenes, hasLength(1));
      expect(imagenes.single, startsWith('manualidades/'));
    });

    test('quitar una foto y guardar borra el objeto del bucket', () async {
      final http = _HttpFalso([
        // GET imagenes previas
        jsonEncode({
          'imagenes': ['manualidades/vieja-foto.jpg'],
        }),
        jsonEncode(_filaBase()), // PATCH/UPDATE manualidades select+single
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // DELETE storage (remove)
      ]);

      final manualidad = Manualidad(
        id: 'm-uuid-1',
        cliente: 'Ana',
        producto: 'Vaso',
        telefono: '',
        fechaEntrega: DateTime(2026, 10, 15),
        estado: EstadoManualidad.pendiente,
        creadoPor: 'test',
        createdAt: DateTime(2026, 10, 5),
        anticipo: null,
        pagado: false,
        imagenes: const <String>[],
        productos: const <ProductoManualidad>[],
        abonos: const <Abono>[],
      );

      await _repoCon(http).actualizar(manualidad);

      final borrado = http.peticiones.singleWhere(
        (p) =>
            p.metodo == 'DELETE' &&
            p.url.path == '/storage/v1/object/manualidades',
      );
      final cuerpo = jsonDecode(borrado.cuerpo) as Map<String, dynamic>;
      expect(cuerpo['prefixes'], ['manualidades/vieja-foto.jpg']);
      // GET + PATCH + dos DELETEs + el DELETe del storage: cinco viajes.
      expect(http.peticiones.length, 5);
    });
  });
}
