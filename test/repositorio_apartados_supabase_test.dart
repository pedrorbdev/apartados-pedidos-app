import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/apartados_supabase_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/apartado.dart';
import 'package:pedidos_apartados_app/models/producto_apartado.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lo que el repositorio le **pidió** a la base: método, ruta y cuerpo. Es lo
/// que estas pruebas miran, porque el requisito de SPEC 19 no es "que no se
/// caiga" sino "que lo que escribió el formulario llegue a la tabla".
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

  @override
  String toString() => '$metodo $url $cuerpo';
}

/// Cliente HTTP que no sale a la red: graba lo que le piden y responde con lo
/// que hay en [filaDelApartado], en el viaje que corresponda. El cliente de
/// `SupabaseClient` acepta un `http.Client` propio, así que por debajo sigue
/// pasando el PostgREST real (filtros, `select` embebido y
/// `Prefer: return=representation`) — lo único falso es el socket.
class _HttpFalso extends http.BaseClient {
  _HttpFalso(this.filaDelApartado);

  final Map<String, dynamic> filaDelApartado;
  final List<_Peticion> peticiones = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cuerpo = request is http.Request ? request.body : '';
    peticiones.add(_Peticion(request.method, request.url, cuerpo));

    // `.single()` pide `application/vnd.pgrst.object+json`, así que de vuelta
    // viene un objeto suelto y no una lista: es lo que lee `apartadoDesdeFila`.
    final esEscrituraDeApartado =
        request.url.path == '/rest/v1/apartados' &&
        (request.method == 'POST' || request.method == 'PATCH');

    return http.StreamedResponse(
      Stream.value(
        utf8.encode(esEscrituraDeApartado ? jsonEncode(filaDelApartado) : ''),
      ),
      200,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

void main() {
  group('repositorio de apartados en Supabase', () {
    // El id lo pone la base: el modelo del formulario viene con `id: ''`, que
    // no puede viajar a una columna uuid.
    const idEnLaBase = '11111111-2222-3333-4444-555555555555';
    final hoy = DateTime(2026, 10, 4, 9);

    Map<String, dynamic> filaDelApartado({
      List<Map<String, dynamic>>? productos,
      List<Map<String, dynamic>>? abonos,
    }) => {
      'id': idEnLaBase,
      'cliente': 'Ana',
      'usuario_creador': 'Susy Torres',
      'fecha_creacion': '2026-10-04T15:00:00+00:00',
      'vencimiento': '2026-12-04T15:00:00+00:00',
      'telefono': '5512345678',
      'fecha_cierre': null,
      'productos_apartados': productos ?? const [],
      'abonos_apartados': abonos ?? const [],
    };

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

    ApartadosSupabaseRepository repositorioCon(_HttpFalso http) {
      final cliente = SupabaseClient(
        'https://proyecto.supabase.co',
        'llave-publica',
        httpClient: http,
      );
      addTearDown(() async => cliente.dispose());
      return ApartadosSupabaseRepository(cliente: cliente);
    }

    test(
      'el alta manda los productos y los abonos del modelo, no los de la fila',
      () async {
        final http = _HttpFalso(
          filaDelApartado(
            // La fila que devuelve el POST llega sin hijos: el `select` corre
            // antes de que se escriban, así que si el repositorio se apoyara en
            // ella el alta se guardaría vacía.
            productos: const [],
            abonos: const [],
          ),
        );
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

        final guardado = await repositorioCon(http).crear(apartado);

        // Cinco viajes: insertar el apartado, borrar y reinsertar las dos tablas
        // hijas. El `id` que se usa es el que devolvió la base, nunca el vacío
        // del formulario.
        expect(http.peticiones.map((p) => '${p.metodo} ${p.tabla}'), [
          'POST apartados',
          'DELETE productos_apartados',
          'DELETE abonos_apartados',
          'POST productos_apartados',
          'POST abonos_apartados',
        ]);
        expect(http.peticiones[1].url.query, 'apartado_id=eq.$idEnLaBase');
        expect(http.peticiones[2].url.query, 'apartado_id=eq.$idEnLaBase');

        final cuerpoDelAlta = http.peticiones[0].json!;
        expect(
          cuerpoDelAlta.containsKey('id'),
          isFalse,
          reason: 'lo pone la base con gen_random_uuid()',
        );
        expect(
          cuerpoDelAlta.containsKey('fecha_creacion'),
          isTrue,
          reason: 'es NOT NULL sin default: si no fuera, el alta fallaría',
        );
        expect(cuerpoDelAlta['fecha_cierre'], isNull);
        // Las dos fechas de solo día viajan ancladas en la zona compartida
        // (UTC-6): `06:00Z` es la medianoche del día en el negocio, así que
        // el día que se capturó es el día que lee cualquier dispositivo.
        expect(cuerpoDelAlta['fecha_creacion'], '2026-10-04T06:00:00.000Z');
        expect(cuerpoDelAlta['vencimiento'], '2026-12-04T06:00:00.000Z');

        // `posicion` es el índice en la lista del modelo: el orden de los
        // productos es un dato, no un accidente del recorrido.
        final productos = http.peticiones[3].jsonLista!;
        expect(productos.map((fila) => fila['posicion']).toList(), [0, 1]);
        expect(productos.map((fila) => fila['nombre']).toList(), [
          'Licuadora',
          'Vaso',
        ]);
        expect(productos.map((fila) => fila['costo']).toList(), [2500.0, 1800.0]);
        expect(productos.every((fila) => fila['apartado_id'] == idEnLaBase), isTrue);
        expect(
          productos.every((fila) => !fila.containsKey('created_at')),
          isTrue,
          reason: 'created_at lo pone el default de la columna',
        );

        final abonos = http.peticiones[4].jsonLista!;
        expect(abonos, hasLength(2));
        expect(abonos.map((fila) => fila['monto']).toList(), [300.0, 200.0]);
        expect(abonos.every((fila) => fila['apartado_id'] == idEnLaBase), isTrue);
        expect(
          abonos.every((fila) => !fila.containsKey('created_at')),
          isTrue,
          reason:
              'created_at lo pone el default de la columna (clock_timestamp), '
              'que es lo que desempata dos abonos de la misma fecha',
        );

        expect(guardado.id, idEnLaBase);
        expect(guardado.productos.map((p) => p.nombre).toList(), [
          'Licuadora',
          'Vaso',
        ]);
        expect(guardado.abonos.map((a) => a.monto).toList(), [300, 200]);
        // Derivados, nunca leídos de la base: el esquema no tiene dónde
        // guardarlos.
        expect(guardado.total, 4300);
        expect(guardado.saldo, 3800);
        // La fila trae esas fechas a las 15:00Z; en la zona del negocio caen
        // el mismo día, y el modelo se queda con el día.
        expect(guardado.fechaCreacion, DateTime(2026, 10, 4));
        expect(guardado.vencimiento, DateTime(2026, 12, 4));
      },
    );

    test('editar borra las dos tablas hijas y pone las nuevas', () async {
      // La fila que devuelve el PATCH todavía trae los hijos viejos, porque la
      // lectura corre antes del borrado: si el repositorio se apoyara en ellos,
      // la base se quedaría con los viejos y la pantalla con los nuevos.
      final http = _HttpFalso(
        filaDelApartado(
          productos: const [
            {
              'posicion': 0,
              'nombre': 'Sartén',
              'costo': 999,
              'nota': '',
              'created_at': '2026-10-01T15:00:01+00:00',
            },
          ],
          abonos: const [
            {
              'fecha': '2026-10-01T15:00:00+00:00',
              'monto': 999,
              'created_at': '2026-10-01T15:00:01+00:00',
            },
          ],
        ),
      );
      final apartado = modeloCon(
        id: idEnLaBase,
        productos: const [
          ProductoApartado(nombre: 'Licuadora', costo: 700, nota: ''),
        ],
        abonos: [Abono(fecha: hoy, monto: 700)],
      );

      final guardado = await repositorioCon(http).actualizar(apartado);

      expect(http.peticiones.first.metodo, 'PATCH');
      expect(http.peticiones.first.url.query, contains('id=eq.$idEnLaBase'));
      expect(http.peticiones[1].url.query, 'apartado_id=eq.$idEnLaBase');
      expect(http.peticiones[2].url.query, 'apartado_id=eq.$idEnLaBase');

      expect(http.peticiones[3].jsonLista!.single['costo'], 700.0);
      expect(http.peticiones[4].jsonLista!.single['monto'], 700.0);

      // Lo que se devuelve es lo del modelo, no el 999 que venía en la fila.
      expect(guardado.productos.map((p) => p.nombre).toList(), ['Licuadora']);
      expect(guardado.abonos.map((a) => a.monto).toList(), [700]);
    });

    test('sin productos ni abonos no se inserta nada en las tablas hijas', () async {
      final http = _HttpFalso(filaDelApartado());

      await repositorioCon(http).crear(modeloCon());

      expect(
        http.peticiones.map((p) => '${p.metodo} ${p.tabla}'),
        // Los borrados van siempre —es lo que deja limpias las tablas si el
        // apartado venía con hijos—, lo que se omite son las inserciones.
        [
          'POST apartados',
          'DELETE productos_apartados',
          'DELETE abonos_apartados',
        ],
      );
    });
  });
}
