// La anotación viene de `foundation` y no de `meta` a propósito: `meta` no es
// dependencia directa del proyecto y sumarla solo para esto sería la segunda
// dependencia nueva del spec, que tiene una sola.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/usuario.dart';
import 'supabase_client.dart';
import 'usuario_demo.dart';

/// SPEC 22 §4.2. Tres getters top-level, como `usuarioDemo` y `esRutaRemota`, y
/// por la misma razón: son valores de una sola fuente que todos leen, y pasarlos
/// por constructor tocaría tres constructores y los helpers de prueba que los
/// bombean para mover una cadena de texto.
///
/// **Por qué un getter y no un parámetro.** Los tres formularios de alta lo
/// consumen en un solo punto cada uno, al construir el modelo en su `_guardar`:
/// `nuevo_pedido_producto_screen.dart:164`,
/// `nuevo_pedido_manualidad_screen.dart:219` y `nuevo_apartado_screen.dart:208`.
/// Lo que cambia con la sesión es de dónde sale el valor, no cómo llega.

/// La sesión abierta, o `null` si no la hay.
///
/// Siempre pasa por el getter `clienteSupabase`, que ya devuelve `null` cuando la
/// build no trae credenciales. Nunca por `Supabase.instance.client` directo: ese
/// getter lleva un `assert(isInitialized)` adentro y en debug revienta si se
/// consulta antes de `Supabase.initialize`. En las pruebas no hay
/// `--dart-define`, así que `clienteSupabase` es `null` y esto cae a `null` —que
/// es el camino que ejercitan las 362 pruebas actuales, y es el correcto: sin
/// credenciales no hay sesión que exigir.
Usuario? usuarioActual() {
  final user = _usuarioDePrueba ?? clienteSupabase?.auth.currentUser;
  return user == null ? null : Usuario.desde(user);
}

/// El nombre con el que se reporta un alta: el de la sesión, o `usuarioDemo`
/// cuando no hay.
///
/// La cadena completa es `user_metadata['nombre']` → `app_metadata['nombre']` →
/// `correo` → `usuarioDemo`. Los tres primeros los resuelve `Usuario.desde`; el
/// cuarto es el que hace que las pruebas sigan verdes sin tocar un solo fixture:
/// sin sesión no hay de quién más registro.
String nombreUsuarioActual() {
  final usuario = usuarioActual();
  return usuario == null || usuario.nombre.isEmpty
      ? usuarioDemo
      : usuario.nombre;
}

/// El rol de la sesión. `vendedor` cuando no la hay, y también cuando la sesión
/// trae un rol que ningún `switch` contempla.
///
/// Nadie lo lee para autorizar nada en este spec: la columna queda lista y sin
/// interfaz, y las ocho políticas siguen diciendo `true` para cualquier
/// autenticado (3.3).
RolUsuario rolUsuarioActual() => usuarioActual()?.rol ?? RolUsuario.vendedor;

/// La sesión que [usuarioActual] ve, en vez de la de GoTrue.
///
/// Es una costura y solo existe porque los getters la necesitan: en las pruebas
/// no hay `--dart-define`, así que `clienteSupabase` es `null` y `usuarioActual()`
/// no tiene forma de ver una sesión. Recibe el `User` crudo, no un `Usuario`, a
/// propósito —así la prueba arma la sesión con `user_metadata` y `app_metadata` de
/// verdad y lo que se ejercita es el parseo de producción, no una copia.
User? _usuarioDePrueba;

/// Fija la sesión de mentira; `null` devuelve el comportamiento real, el de
/// [usuarioActual] leyendo Supabase.
///
/// Nunca la llama la app. Cada test que la usa la devuelve a `null` en su
/// `tearDown`, porque es estado global y el test siguiente heredaría la sesión.
@visibleForTesting
set usuarioDePrueba(User? user) => _usuarioDePrueba = user;
