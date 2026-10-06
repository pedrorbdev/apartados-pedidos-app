import 'package:flutter/material.dart';

import 'data/apartados_repository.dart';
import 'data/apartados_supabase_repository.dart';
import 'data/manualidades_repository.dart';
import 'data/manualidades_supabase_repository.dart';
import 'data/pedidos_productos_repository.dart';
import 'data/pedidos_productos_supabase_repository.dart';
import 'data/supabase_client.dart';
import 'screens/app_shell.dart';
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
  runApp(
    MainApp(
      repositorio: _repositorioInicial(),
      apartados: ApartadosSupabaseRepository(cliente: clienteSupabase!),
      manualidades:
          ManualidadesSupabaseRepository(cliente: clienteSupabase!),
    ),
  );
}

PedidosProductosRepository _repositorioInicial() =>
    PedidosProductosSupabaseRepository(cliente: clienteSupabase!);

class MainApp extends StatelessWidget {
  const MainApp({
    super.key,
    this.repositorio,
    this.apartados,
    this.manualidades,
  });

  final PedidosProductosRepository? repositorio;
  final ApartadosRepository? apartados;
  final ManualidadesRepository? manualidades;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: AppShell(
        pedidosProductos: repositorio ?? const PedidosProductosMockRepository(),
        apartados: apartados ?? const ApartadosMockRepository(),
        manualidades: manualidades ?? const ManualidadesMockRepository(),
      ),
    );
  }
}
