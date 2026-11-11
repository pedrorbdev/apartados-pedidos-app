import 'dart:async';

import 'package:flutter/material.dart';

import 'data/apartados_local_first_repository.dart';
import 'data/apartados_repository.dart';
import 'data/apartados_sqlite_repository.dart';
import 'data/apartados_supabase_repository.dart';
import 'data/base_datos_sqlite.dart';
import 'data/cola_cambios.dart';
import 'data/detector_de_red_connectivity.dart';
import 'data/imagen_firmada.dart';
import 'data/manualidades_local_first_repository.dart';
import 'data/manualidades_repository.dart';
import 'data/manualidades_sqlite_repository.dart';
import 'data/manualidades_supabase_repository.dart';
import 'data/pedidos_productos_local_first_repository.dart';
import 'data/pedidos_productos_repository.dart';
import 'data/pedidos_productos_sqlite_repository.dart';
import 'data/pedidos_productos_supabase_repository.dart';
import 'data/sincronizador.dart';
import 'data/supabase_client.dart';
import 'data/usuarios_repository.dart';
import 'data/usuarios_supabase_repository.dart';
import 'screens/app_shell.dart';
import 'screens/principal.dart';
import 'services/notificaciones_locales_handler.dart';
import 'services/notificaciones_locales_service.dart';
import 'services/sincronizacion_automatica.dart';
import 'theme/app_theme.dart';

/// SPEC 18. Las credenciales llegan por `--dart-define` y son obligatorias: sin
/// ellas `main()` tira antes de `runApp`, porque la alternativa —caer a la
/// fuente en memoria— es indistinguible de un alta real para quien usa el
/// teléfono. `tool\run.ps1` las lee de `.env` y se encarga.
///
/// ```
/// flutter run \
///   --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
/// ```
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!supabaseConfigurado) {
    throw StateError(
      'La build no trae las credenciales de la base de datos. Levantala con '
      r'tool\run.ps1, o con flutter run y los dos --dart-define '
      '(SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY).',
    );
  }
  await inicializarSupabase();

  // SPEC 27 §3.8: SQLite es la fuente única de lectura y escritura. La base se
  // abre acá, antes del primer frame, porque los tres repositorios locales y la
  // cola de cambios la comparten y las pantallas no pueden construirse sin
  // ella. Abrir un archivo ya existente es barato; la primera vez crea el
  // esquema v2.
  final baseDatos = await abrirBaseDatos();
  final cola = ColaCambios(baseDatos: baseDatos);

  final pedidosLocales = PedidosProductosSqliteRepository(baseDatos: baseDatos);
  final apartadosLocales = ApartadosSqliteRepository(baseDatos: baseDatos);
  final manualidadesLocales = ManualidadesSqliteRepository(
    baseDatos: baseDatos,
  );

  // SPEC 22 §5.3: los repositorios se construyen una sola vez, antes del
  // `Principal`. Ahora los remotos son el destino del push: nadie los inyecta
  // en el shell, los usa el sincronizador.
  final cliente = clienteSupabase!;
  final pedidosRemotos = PedidosProductosSupabaseRepository(cliente: cliente);
  final apartadosRemotos = ApartadosSupabaseRepository(cliente: cliente);
  final manualidadesRemotos = ManualidadesSupabaseRepository(cliente: cliente);
  final usuariosRepo = UsuariosSupabaseRepository(cliente: cliente);

  final red = DetectorDeRedConnectivity();
  final sincronizador = Sincronizador(
    baseDatos: baseDatos,
    cola: cola,
    pedidosLocales: pedidosLocales,
    apartadosLocales: apartadosLocales,
    manualidadesLocales: manualidadesLocales,
    pedidosRemotos: pedidosRemotos,
    apartadosRemotos: apartadosRemotos,
    manualidadesRemotos: manualidadesRemotos,
    red: red,
  );

  // Las facades son lo que las pantallas ven: leen de SQLite y escriben local +
  // cola. Les pasamos el sincronizador como disparador, así cada alta, edición
  // o borrado pide un ciclo sin esperarlo (SPEC 27 §3.7).
  final pedidosRepo = PedidosProductosLocalFirstRepository(
    local: pedidosLocales,
    cola: cola,
    disparador: sincronizador,
  );
  final apartadosRepo = ApartadosLocalFirstRepository(
    local: apartadosLocales,
    cola: cola,
    disparador: sincronizador,
  );
  final manualidadesRepo = ManualidadesLocalFirstRepository(
    local: manualidadesLocales,
    cola: cola,
    disparador: sincronizador,
  );

  final shell = AppShell(
    pedidosProductos: pedidosRepo,
    apartados: apartadosRepo,
    manualidades: manualidadesRepo,
    usuarios: usuariosRepo,
    // SPEC 27 §3.9: el shell pinta "Sin conexión" y el contador de pendientes
    // escuchando al motor; el `ListenableBuilder` del aviso se repinta con cada
    // ciclo.
    estadoSincronizacion: sincronizador,
    // SPEC 22 §5.4: el diálogo de confirmación lo construye `HomeScreen` con
    // su propio contexto y se cierra antes de llegar acá; esto es solo el
    // efecto. No hay `Navigator`: el `Principal` cambia al `LoginScreen` solo
    // cuando GoTrue emite `signedOut`. Y las firmas de 6.2 se vacían porque
    // una app que cambió de usuario no debe pintar bytes que otro pidió.
    onCerrarSesion: () async {
      await cliente.auth.signOut();
      limpiarFirmas();
    },
  );

  final navigatorKey = GlobalKey<NavigatorState>();

  // SPEC 22 §5.3: este es el único camino de arranque con sesión, y por eso
  // construye su `MaterialApp` propio en vez de pasar por `MainApp`. La
  // asimetría es deliberada —`main()` con login, `MainApp` sin él— y es la
  // primera vez que los dos caminos de arranque divergen: `MainApp` queda
  // intacta para que las pruebas que la bombean no reciban un login que nadie
  // pidió.
  runApp(
    MaterialApp(
      theme: buildAppTheme(),
      navigatorKey: navigatorKey,
      home: Principal(cliente: cliente, hijo: shell),
    ),
  );

  // SPEC 27 §3.7: los disparadores del sincronizador arrancan después del
  // primer frame para no competir con el splash. `iniciar()` pide el primer
  // ciclo (arranque), se suscribe a la red y prende el temporizador de 60 s.
  // Las escrituras ya disparan por su cuenta a través de las facades.
  final sincronizacion = SincronizacionAutomatica(
    sincronizador: sincronizador,
    red: red,
  );
  sincronizacion.iniciar();

  // SPEC 24: la notificación diaria se programa **después** del primer frame,
  // no antes de `runApp`. Antes se hacía en el arranque y como programar
  // implica leer los pedidos (`listar()`), sin red la app se veía colgada en el
  // splash hasta que el socket vencía. Ahora lee la facade, que responde de
  // SQLite; `addPostFrameCallback` además deja el `Navigator` montado para la
  // navegación del cold start.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_programarNotificacionAlIniciar(pedidosRepo, navigatorKey));
  });
}

/// SPEC 24 §8: reprograma el recordatorio diario sin bloquear la interfaz.
///
/// Se llama desde [main] tras el primer frame, así que
/// [NotificacionesLocalesHandler.verificarLanzamiento] ya encuentra el
/// `Navigator`. Cualquier fallo —permisos denegados, red caída, plugin— se
/// traga a propósito: la app funciona igual, solo sin recordatorio. El
/// `timeout` evita que un `listar()` que nunca contesta deje el `Future`
/// pendiente para siempre.
Future<void> _programarNotificacionAlIniciar(
  PedidosProductosRepository repositorio,
  GlobalKey<NavigatorState> navigatorKey,
) async {
  try {
    final handler = NotificacionesLocalesHandler(
      service: NotificacionesLocalesService.porDefecto(
        repositorio: repositorio,
      ),
      navigatorKey: navigatorKey,
    );
    await handler.inicializar();
    await handler.verificarLanzamiento();
    await handler.reprogramar().timeout(const Duration(seconds: 20));
  } catch (_) {
    // Sin recordatorio si algo falla; no afecta al uso normal de la app.
  }
}

/// La app **sin** sesión: los tres repositorios opcionales con default en
/// memoria y el `AppShell` derecho como `home`.
///
/// SPEC 22 §5.3: `MainApp` no cambia respecto de SPEC 20. El corte de sesión
/// vive en `Principal`, que solo construye `main()`; acá no hay `SupabaseClient`
/// que inyectar, porque `null` en un parámetro de sesión significaría dos cosas
/// distintas ("sin probar" y "probando que no hay sesión").
class MainApp extends StatelessWidget {
  const MainApp({
    super.key,
    this.repositorio,
    this.apartados,
    this.manualidades,
    this.usuarios,
    this.navegadorKey,
  });

  final PedidosProductosRepository? repositorio;
  final ApartadosRepository? apartados;
  final ManualidadesRepository? manualidades;
  final UsuariosRepository? usuarios;
  final GlobalKey<NavigatorState>? navegadorKey;

  @override
  Widget build(BuildContext context) {
    final pedidosRepo =
        repositorio ?? const PedidosProductosMockRepository();
    return MaterialApp(
      theme: buildAppTheme(),
      navigatorKey: navegadorKey,
      home: AppShell(
        pedidosProductos: pedidosRepo,
        apartados: apartados ?? const ApartadosMockRepository(),
        manualidades: manualidades ?? const ManualidadesMockRepository(),
        usuarios: usuarios ?? UsuariosMockRepository(),
      ),
    );
  }
}
