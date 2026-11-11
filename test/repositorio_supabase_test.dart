import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/pedidos_productos_supabase_repository.dart';
import 'package:pedidos_apartados_app/models/abono.dart';
import 'package:pedidos_apartados_app/models/pedido_producto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lo que el repositorio le **pidió** a la base: método, ruta y cuerpo. Es lo
/// que estas pruebas miran, porque el requisito de SPEC 18 no es "que no se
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
/// que hay en [respuestas], en orden. El cliente de `SupabaseClient` acepta un
/// `http.Client` propio, así que por debajo sigue pasando el PostgREST real
/// (filtros, `select` embebido y `Prefer: return=representation`) — lo único
/// falso es el socket.
class _HttpFalso extends http.BaseClient {
  _HttpFalso(this.filaDelPedido);

  final Map<String, dynamic> filaDelPedido;
  final List<_Peticion> peticiones = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cuerpo = request is http.Request ? request.body : '';
    peticiones.add(_Peticion(request.method, request.url, cuerpo));

    // `.single()` pide `application/vnd.pgrst.object+json`, así que de vuelta
    // viene un objeto suelto y no una lista: es lo que lee `pedidoDesdeFila`.
    final esEscrituraDePedido =
        request.url.path == '/rest/v1/pedidos_productos' &&
        (request.method == 'POST' || request.method == 'PATCH');

    return http.StreamedResponse(
      Stream.value(
        utf8.encode(esEscrituraDePedido ? jsonEncode(filaDelPedido) : ''),
      ),
      200,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

void main() {
  group('repositorio de pedidos en Supabase', () {
    // El id de un alta ya puede venir del modelo (SPEC 27): el registro nace en
    // SQLite y el remoto tiene que compartir el id. El formulario, que todavía
    // arma el borrador con `id: ''`, sigue dejando que lo ponga la base.
    const idEnLaBase = '11111111-2222-3333-4444-555555555555';
    final hoy = DateTime(2026, 10, 4, 9);

    Map<String, dynamic> filaDelPedido({List<Map<String, dynamic>>? abonos}) =>
        {
          'id': idEnLaBase,
          'cliente': 'Ana',
          'producto': 'Vaso',
          'telefono': '5512345678',
          'costo': 2500,
          'anticipo': 500,
          'nota': null,
          'usuario_creador': 'Susy Torres',
          'estado': 'pendiente',
          'fecha_solicitada': '2026-10-04T15:00:00+00:00',
          'fecha_cierre': null,
          'abonos_pedidos': abonos ?? const [],
        };

    PedidoProducto modeloCon({
      String id = idEnLaBase,
      List<Abono> abonos = const [],
    }) => PedidoProducto(
      id: id,
      cliente: 'Ana',
      producto: 'Vaso',
      telefono: '5512345678',
      fechaSolicitada: hoy,
      usuarioCreador: 'Susy Torres',
      estado: EstadoPedido.pendiente,
      costo: 2500,
      anticipo: 500,
      abonos: abonos,
    );

    PedidosProductosSupabaseRepository repositorioCon(_HttpFalso http) {
      final cliente = SupabaseClient(
        'https://proyecto.supabase.co',
        'llave-publica',
        httpClient: http,
      );
      addTearDown(() async => cliente.dispose());
      return PedidosProductosSupabaseRepository(cliente: cliente);
    }

    test(
      'el alta manda el pedido y los abonos del modelo, no los de la fila',
      () async {
        final http = _HttpFalso(filaDelPedido());
        final pedido = modeloCon(
          abonos: [
            Abono(fecha: hoy, monto: 300),
            Abono(fecha: hoy, monto: 200),
          ],
        );

        final guardado = await repositorioCon(http).crear(pedido);

        // Tres viajes: insertar el pedido, borrar los abonos de ese id e
        // insertar los que trae el formulario. El `id` es el mismo en el alta y
        // en las dos escrituras de hijos.
        expect(http.peticiones.map((p) => '${p.metodo} ${p.tabla}'), [
          'POST pedidos_productos',
          'DELETE abonos_pedidos',
          'POST abonos_pedidos',
        ]);
        expect(
          http.peticiones[1].url.query,
          'pedido_id=eq.$idEnLaBase',
          reason:
              'el borrado tiene que ser el de la fila que se acaba de crear',
        );

        final cuerpoDelAlta = http.peticiones[0].json!;
        expect(
          cuerpoDelAlta['id'],
          idEnLaBase,
          reason:
              'SPEC 27: el id local viaja en el alta para que local y remoto '
              'compartan el mismo id',
        );
        expect(cuerpoDelAlta['estado'], 'pendiente');
        expect(cuerpoDelAlta['fecha_cierre'], isNull);
        // El día de entrega es día de calendario: viaja como la medianoche de
        // la zona compartida (UTC-6), aunque el modelo cargue la hora en que
        // se capturó. Antes iba la medianoche local, que en un dispositivo
        // mal configurado caía al día vecino.
        expect(cuerpoDelAlta['fecha_solicitada'], '2026-10-04T06:00:00.000Z');

        final hijos = http.peticiones[2].jsonLista!;
        expect(hijos, hasLength(2));
        expect(hijos.map((fila) => fila['monto']).toList(), [
          300.0,
          200.0,
        ], reason: 'los abonos van en el orden del modelo');
        expect(hijos.every((fila) => fila['pedido_id'] == idEnLaBase), isTrue);
        expect(
          hijos.every((fila) => !fila.containsKey('created_at')),
          isTrue,
          reason:
              'created_at lo pone el default de la columna (clock_timestamp)',
        );

        expect(guardado.id, idEnLaBase);
        expect(guardado.abonos.map((a) => a.monto).toList(), [300, 200]);
        expect(guardado.saldo, 1500);
        // La fila trae `2026-10-04T15:00:00+00:00`: en la zona del negocio
        // eso es el 4 de octubre a las 09:00, y el modelo se queda con el
        // día, que es lo único que usan los estados.
        expect(guardado.fechaSolicitada, DateTime(2026, 10, 4));
      },
    );

    test('editar borra los abonos que había y pone los nuevos', () async {
      // La fila que devuelve el PATCH todavía trae los abonos viejos, porque la
      // lectura corre antes del borrado: si el repositorio se apoyara en ellos,
      // la base se quedaría con los viejos y la pantalla con los nuevos.
      final http = _HttpFalso(
        filaDelPedido(
          abonos: [
            {
              'fecha': '2026-10-01T15:00:00+00:00',
              'monto': 999,
              'created_at': '2026-10-01T15:00:01+00:00',
            },
          ],
        ),
      );
      final pedido = modeloCon(
        id: idEnLaBase,
        abonos: [Abono(fecha: hoy, monto: 700)],
      );

      final guardado = await repositorioCon(http).actualizar(pedido);

      expect(http.peticiones.first.metodo, 'PATCH');
      expect(http.peticiones.first.url.query, contains('id=eq.$idEnLaBase'));
      expect(http.peticiones[1].url.query, 'pedido_id=eq.$idEnLaBase');

      final hijos = http.peticiones[2].jsonLista!;
      expect(hijos, hasLength(1));
      expect(hijos.single['monto'], 700.0);
      expect(guardado.abonos.map((a) => a.monto).toList(), [700]);
    });

    test('sin abonos no se inserta nada en la tabla hija', () async {
      final http = _HttpFalso(filaDelPedido());

      await repositorioCon(http).crear(modeloCon());

      expect(
        http.peticiones.map((p) => '${p.metodo} ${p.tabla}'),
        // El borrado va siempre —es lo que deja limpia la tabla si el pedido
        // venía con hijos—, lo que se omite es la inserción.
        ['POST pedidos_productos', 'DELETE abonos_pedidos'],
      );
    });
  });
}
