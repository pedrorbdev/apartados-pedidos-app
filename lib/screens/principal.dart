import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login_screen.dart';

/// SPEC 22 §5.2. El que decide si la app es el shell o el login.
///
/// Un solo archivo, y no un `Stream` inyectable en `MainApp`, por dos razones:
///
/// - `MainApp` se puede construir sin tocar nada —sus tres repositorios ya son
///   opcionales con default en memoria— y las pruebas que la bombean siguen
///   bombeando el shell. Agregarle un parámetro de sesión obligaría a decidir
///   qué es "sin sesión" en cada prueba, y `null` significaría dos cosas
///   distintas ("sin probar" y "probando que no hay sesión").
/// - Un widget que exige un `SupabaseClient` real no se puede bombear sin
///   cliente, y la regla del repo es que eso no se negocia: el doble de pruebas
///   va en el repositorio, no en el árbol de widgets. Misma regla que impide a
///   los stubs de imagen importar `dart:io`.
///
/// **Por eso solo `main()` construye esto** (5.3): `MainApp` —la que sí se
/// bombean las pruebas— sigue con su `AppShell` directo como `home`. La
/// asimetría entre los dos caminos de arranque es deliberada y es la primera vez
/// que divergen.
class Principal extends StatelessWidget {
  const Principal({super.key, required this.cliente, required this.hijo});

  final SupabaseClient cliente;

  /// El shell, ya construido con sus repositorios. Se recibe entero y no se arma
  /// acá a propósito: son singletons que `main()` crea una vez, y construirlos
  /// dentro del `builder` los volvería a crear en cada evento de sesión.
  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: cliente.auth.onAuthStateChange,
      builder: (context, instantanea) {
        // Sin evento todavía es `initialSession` todavía no llegado, y el login
        // es lo que se muestra en ese hueco. Sin este corte el shell se
        // construiría antes de saber si hay sesión, y dispararía las tres
        // lecturas que con el RLS endurecido (3.3) fallan con 401 y pintarían
        // tres `LecturaFallida` a la vez.
        final haySesion = instantanea.data?.session != null;
        return haySesion ? hijo : LoginScreen(cliente: cliente);
      },
    );
  }
}
