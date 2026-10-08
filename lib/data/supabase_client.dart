import 'package:supabase_flutter/supabase_flutter.dart';

/// Credenciales del proyecto, compiladas con `--dart-define`:
///
/// ```
/// flutter run \
///   --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
/// ```
///
/// `.env` está en `.gitignore` y por lo tanto no viaja dentro del APK: por eso
/// se leen de defines y no de un archivo. El proyecto de desarrollo es
/// `qnwvlxiexmmahpfsxqtw` (ver `.env`).
const String _url = String.fromEnvironment('SUPABASE_URL');
const String _llave = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

/// `true` cuando la build trae las dos credenciales. Sin ellas `main()` revienta
/// antes de levantar la app: caer en la fuente en memoria es indistinguible de
/// la real para quien está usando el teléfono —el alta responde, la fila
/// aparece y la base sigue vacía— así que es mejor que no arranque.
bool get supabaseConfigurado => _url.isNotEmpty && _llave.isNotEmpty;

/// El cliente ya inicializado, o `null` si la build no trae credenciales. Vive
/// aquí para que `supabase_flutter` no se importe fuera de la capa de datos.
SupabaseClient? get clienteSupabase =>
    supabaseConfigurado ? Supabase.instance.client : null;

/// Prepara el cliente de Supabase una sola vez.
///
/// SPEC 22 §4.4. Las dos opciones de Auth que se encienden acá son las que
/// pueden encenderse sin escribirle nada a la app todavía:
///
/// - **`persistSession: true`** es lo que hace que la sesión sobreviva al cierre
///   de la app. Sin esto hay que escribir la contraseña en cada arranque, que es
///   una molestia diaria en una app que se usa en un mostrador. Es también lo que
///   mete `shared_preferences` como dependencia: es el almacenamiento que usa
///   `persistSession`, y por eso es la única dependencia que este spec suma.
/// - **`detectSessionInUri: true`** es lo que hace que un enlace de correo —un
///   `supabase://` o un enlace de la app— pueda abrir la sesión. Este spec **no
///   manda ningún correo** (no hay recuperación de contraseña), así que el deep
///   link hoy no llega a usarse. Se enciende igual porque es lo que deja el
///   camino abierto sin costo, y apagado es un segundo viaje de configuración la
///   próxima vez.
///
/// El `intent-filter` del callback **no** va en `AndroidManifest.xml`, y es a
/// propósito: sin recuperación ni verificación no hay ningún enlace que deba
/// volver a la app, y un intent-filter sin un esquema registrado abre la app
/// desde el navegador con parámetros que nadie maneja. Cuando entren la
/// recuperación de contraseña hay que agregarlo con el esquema que se registre en
/// Supabase; ahí `detectSessionInUri` ya está pagado.
///
/// No se consulta `Supabase.instance.isInitialized` para evitar repetir el
/// trabajo: ese getter tiene `assert(_instance._isInitialized)` adentro, así que
/// consultarlo antes de inicializar revienta con `AssertionError` en debug. La
/// idempotencia ya la trae `Supabase.initialize`.
Future<void> inicializarSupabase() async {
  if (!supabaseConfigurado) {
    return;
  }
  await Supabase.initialize(
    url: _url,
    publishableKey: _llave,
    authOptions: const FlutterAuthClientOptions(
      persistSession: true,
      detectSessionInUri: true,
    ),
  );
}
