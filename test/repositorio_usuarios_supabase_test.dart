import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/usuarios_supabase_repository.dart';
import 'package:pedidos_apartados_app/models/usuario.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lo que el repositorio le pidió a la base: método, ruta y cuerpo. Es lo que
/// estas pruebas miran, porque el requisito de SPEC 23 no es "que no se caiga"
/// sino "que los parámetros correctos llegan a cada RPC".
class _Peticion {
  _Peticion(this.metodo, this.url, this.cuerpo);

  final String metodo;
  final Uri url;
  final String cuerpo;

  Map<String, dynamic> get json => cuerpo.isEmpty
      ? const <String, dynamic>{}
      : jsonDecode(cuerpo) as Map<String, dynamic>;

  @override
  String toString() => '$metodo $url $cuerpo';
}

/// Cliente HTTP que no sale a la red: graba lo que le piden y devuelve siempre
/// [respuesta]. El cliente de `SupabaseClient` acepta un `http.Client` propio,
/// así que por debajo sigue pasando el PostgREST real.
class _HttpFalso extends http.BaseClient {
  _HttpFalso(this.respuesta);

  final String respuesta;
  final List<_Peticion> peticiones = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cuerpo = request is http.Request ? request.body : '';
    peticiones.add(_Peticion(request.method, request.url, cuerpo));

    return http.StreamedResponse(
      Stream.value(utf8.encode(respuesta)),
      200,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

void main() {
  group('repositorio de usuarios (Supabase)', () {
    UsuariosSupabaseRepository repoCon(_HttpFalso http) {
      final cliente = SupabaseClient(
        'https://proyecto.supabase.co',
        'llave-publica',
        httpClient: http,
      );
      // El `SupabaseClient` arranca un temporizador de Realtime al
      // construirse: sin liberarlo, la prueba falla con "A Timer is still
        // pending" aunque el repositorio esté perfecto.
      addTearDown(() async => cliente.dispose());
      return UsuariosSupabaseRepository(cliente: cliente);
    }

    test('listar_usuarios llama al RPC y mapea el resultado', () async {
      final http = _HttpFalso(
        jsonEncode([
          {
            'id': 'u1',
            'correo': 'ana@local',
            'nombre': 'Ana',
            'rol': 'admin',
            'activo': true,
          },
          {
            'id': 'u2',
            'correo': 'beto@local',
            'nombre': 'Beto',
            'rol': 'vendedor',
            'activo': false,
          },
        ]),
      );

      final lista = await repoCon(http).listarUsuarios();

      expect(lista, hasLength(2));
      expect(lista[0].id, 'u1');
      expect(lista[0].rol.label, 'Administrador');
      expect(lista[1].activo, isFalse);
      expect(lista[1].rol.label, 'Trabajador');

      final p = http.peticiones.single;
      expect(p.metodo, 'POST');
      expect(p.url.path, endsWith('/rpc/listar_usuarios'));
      // `listar_usuarios()` no recibe parámetros (SPEC 23 §3.1): un cuerpo con
      // `p_activo`/`p_rol`/`p_busqueda` haría que PostgREST no resolviera la
      // función y devolviera 404 PGRST202. Los filtros se aplican después, en
      // Dart.
      expect(p.json, isEmpty);
    });

    test('los filtros se aplican en el cliente, no en el RPC', () async {
      final http = _HttpFalso(
        jsonEncode([
          {'id': 'u1', 'correo': 'ana@local', 'nombre': 'Ana', 'rol': 'admin', 'activo': true},
          {'id': 'u2', 'correo': 'beto@local', 'nombre': 'Beto', 'rol': 'vendedor', 'activo': false},
          {'id': 'u3', 'correo': 'carla@local', 'nombre': 'Carla', 'rol': 'vendedor', 'activo': true},
        ]),
      );
      final repo = repoCon(http);

      final soloAdmins = await repo.listarUsuarios(rol: RolUsuario.admin);
      final activos = await repo.listarUsuarios(activo: true);
      final beto = await repo.listarUsuarios(busqueda: 'beto');

      expect(soloAdmins.map((c) => c.id), ['u1']);
      expect(activos.map((c) => c.id), ['u1', 'u3']);
      expect(beto.map((c) => c.id), ['u2']);
      // Ninguno de los tres llamó a la función con argumentos inventados.
      expect(http.peticiones, hasLength(3));
      expect(http.peticiones.every((p) => p.json.isEmpty), isTrue);
    });

    test('crear_usuario envía nombre, correo, rol y clave', () async {
      final http = _HttpFalso(jsonEncode({'ok': true}));

      await repoCon(http).crearUsuario(
        nombre: 'Carmen',
        correo: 'carmen@local',
        rol: 'vendedor',
        clave: 'secreta123',
      );

      final p = http.peticiones.single;
      expect(p.metodo, 'POST');
      expect(p.url.path, endsWith('/rpc/crear_usuario'));
      expect(p.json['p_nombre'], 'Carmen');
      expect(p.json['p_correo'], 'carmen@local');
      expect(p.json['p_rol'], 'vendedor');
      expect(p.json['p_clave'], 'secreta123');
    });

    test('actualizar_usuario envía id, nombre, rol y clave opcional', () async {
      final http = _HttpFalso(jsonEncode({'ok': true}));

      await repoCon(http).actualizarUsuario(
        id: 'u5',
        nombre: 'Diana',
        rol: 'admin',
        clave: null,
      );

      final p = http.peticiones.single;
      expect(p.metodo, 'POST');
      expect(p.url.path, endsWith('/rpc/actualizar_usuario'));
      expect(p.json['p_id'], 'u5');
      expect(p.json['p_nombre'], 'Diana');
      expect(p.json['p_rol'], 'admin');
      expect(p.json.containsKey('p_clave'), isTrue);
      expect(p.json['p_clave'], isNull);
    });

    test('cambiar_estado_usuario envía id y activo', () async {
      final http = _HttpFalso(jsonEncode({'ok': true}));

      await repoCon(http).cambiarEstadoUsuario(id: 'u9', activo: false);

      final p = http.peticiones.single;
      expect(p.metodo, 'POST');
      expect(p.url.path, endsWith('/rpc/cambiar_estado_usuario'));
      expect(p.json['p_id'], 'u9');
      expect(p.json['p_activo'], isFalse);
    });
  });
}
