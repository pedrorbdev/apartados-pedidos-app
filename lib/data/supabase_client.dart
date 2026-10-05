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
/// Auth no entra en este spec, así que la sesión no se persiste y no se observa
/// el deep link: con eso la app no necesita `SharedPreferences` ni el
/// `intent-filter` del callback de Auth todavía.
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
      persistSession: false,
      detectSessionInUri: false,
    ),
  );
}
