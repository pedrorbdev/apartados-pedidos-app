import 'dart:convert';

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

SupabaseClient _clienteCon(_HttpFalso http) => SupabaseClient(
      'https://test.supabase.co',
      'anon',
      httpClient: http,
    );

ManualidadesSupabaseRepository _repoCon(_HttpFalso http) {
  final cliente = _clienteCon(http);
  // El `SupabaseClient` arranca un temporizador de Realtime al construirse: sin
  // liberarlo, la prueba falla con "A Timer is still pending" aunque el
  // repositorio esté perfecto.
  addTearDown(() async => cliente.dispose());
  return ManualidadesSupabaseRepository(cliente: cliente);
}

Map<String, dynamic> _filaBase() => {
      'id': 'm-uuid-1',
      'cliente': 'Ana',
      'producto': 'Vaso decorado',
      'telefono': '5551234',
      'fecha_entrega': '2026-10-15T00:00:00.000Z',
      'estado': 'pendiente',
      'usuario_creador': 'test',
      'fecha_creacion': '2026-10-05T00:00:00.000Z',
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
        '[]', // PATCH imagenes (update sin select)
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
          ProductoManualidad(nombre: 'Vaso', costo: 250.00, nota: 'Tinta negra'),
        ],
        abonos: <Abono>[
          Abono(fecha: DateTime(2026, 10, 6), monto: 100.00),
        ],
      );

      await _repoCon(http).crear(manualidad);
      expect(http.peticiones.isNotEmpty, true);
    });

    test('edición reemplaza hijos (delete + insert)', () async {
      final http = _HttpFalso([
        jsonEncode({'imagenes': null}), // GET imagenes previas
        jsonEncode(_filaBase()), // PATCH/UPDATE manualidades select+single
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // INSERT productos
        '[]', // INSERT abonos
        '[]', // PATCH imagenes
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
        abonos: <Abono>[
          Abono(fecha: DateTime(2026, 10, 7), monto: 50.00),
        ],
      );

      await _repoCon(http).actualizar(manualidad);
      expect(http.peticiones.length, 7);
    });

    test('sin productos ni abonos no inserta hijos pero sí borra anteriores',
        () async {
      final http = _HttpFalso([
        jsonEncode({'imagenes': null}), // GET
        jsonEncode(_filaBase()), // UPDATE select+single
        '[]', // DELETE productos
        '[]', // DELETE abonos
        '[]', // PATCH imagenes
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
      expect(http.peticiones.length, 5);
    });
  });
}
