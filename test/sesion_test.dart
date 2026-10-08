import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/sesion.dart';
import 'package:pedidos_apartados_app/data/usuario_demo.dart';
import 'package:pedidos_apartados_app/models/usuario.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// SPEC 22 §9.1. Sin `--dart-define` no hay `clienteSupabase` —el getter ya
/// devuelve `null`— así que la fuente de verdad de estos cuatro es la costura
/// de prueba de `sesion.dart`. Lo que se ejercita no es el `User` de GoTrue,
/// sino el aplanado a `Usuario` y los valores que salen de las fuentes en
/// orden: sesión primero, `usuarioDemo` como último escalón.
void main() {
  // Es estado global y el test siguiente heredaría la sesión: cada uno la
  // devuelve a `null`.
  tearDown(() => usuarioDePrueba = null);

  group('sesión', () {
    test('nombreUsuarioActual() sin sesión devuelve usuarioDemo', () {
      expect(nombreUsuarioActual(), usuarioDemo);
    });

    test(
      'nombreUsuarioActual() con sesión devuelve user_metadata y cae al correo',
      () {
        usuarioDePrueba = User.fromJson({
          'id': 'u-1',
          'email': 'nadia@pedidos.local',
          'user_metadata': {'nombre': 'Nadia Cruz'},
        });
        expect(nombreUsuarioActual(), 'Nadia Cruz');

        usuarioDePrueba = User.fromJson({
          'id': 'u-2',
          'email': 'sin-nombre@pedidos.local',
        });
        expect(nombreUsuarioActual(), 'sin-nombre@pedidos.local');
      },
    );

    test(
      'rolUsuarioActual() sin app_metadata o con rol raro devuelve vendedor',
      () {
        usuarioDePrueba = User.fromJson({'id': 'u-1'});
        expect(rolUsuarioActual(), RolUsuario.vendedor);

        usuarioDePrueba = User.fromJson({
          'id': 'u-2',
          'app_metadata': {'rol': 'cualquier cosa'},
        });
        expect(rolUsuarioActual(), RolUsuario.vendedor);
      },
    );

    test('el case de RolUsuario cubre admin y vendedor y nadie más', () {
      expect(RolUsuario.values, hasLength(2));
      expect(RolUsuario.desde('admin'), RolUsuario.admin);
      expect(RolUsuario.desde('vendedor'), RolUsuario.vendedor);
      expect(RolUsuario.desde('otro'), RolUsuario.vendedor);
      expect(RolUsuario.desde(null), RolUsuario.vendedor);
    });
  });
}