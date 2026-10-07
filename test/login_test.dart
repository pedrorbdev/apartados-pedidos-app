import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pedidos_apartados_app/data/imagen_firmada.dart';
import 'package:pedidos_apartados_app/screens/app_shell.dart';
import 'package:pedidos_apartados_app/screens/login_screen.dart';
import 'package:pedidos_apartados_app/screens/principal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// SPEC 22 §9.2. Las siete bombas `LoginScreen` dentro de un `Principal` y con
/// un `SupabaseClient` armado sobre el `http.Client` falso de SPEC 21.
///
/// **Por qué se puede probar con `testWidgets` y sin `runAsync`.** El
/// `GoTrueClient` deja un `Timer.periodic` de refresco de token corriendo desde
/// su constructor a menos que `autoRefreshToken` sea `false`; con esa bandera
/// apagada no queda ningún `Timer` pendiente al final de la prueba, y por eso
/// tampoco hace falta `addTearDown(() => cliente.dispose())` —que bajo el reloj
/// falso se cuelga esperando al `RealtimeClient`. El `SupabaseClient` (Realtime,
/// Postgrest, Storage) no arranca timers al construirse: los arranca al
/// conectar, y acá nadie conecta.
const _mensajeError =
    'no se pudo iniciar sesión. Revisa el correo y la contraseña.';

/// La respuesta que GoTrue manda para correo o contraseña mal.
const _credencialesMalas = '{"request":"request"}';

/// La sesión de 7.1: `access_token` y `user` mínimo —la librería no exige más.
Map<String, dynamic> _sesion() => {
  'access_token': 'jwt-de-prueba',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-de-prueba',
  'user': {
    'id': 'u-1',
    'email': 'ana@pedidos.local',
    'user_metadata': {'nombre': 'Ana Torres'},
    'app_metadata': {'rol': 'vendedor'},
  },
};

/// El `http.Client` falso de SPEC 21, con dos añadidos: recuerda las URLs que
/// se pidieron —para el criterio 3, que sin sesión no hay un solo viaje— y puede
/// quedar atascado hasta que la prueba lo suelta —para probar el velo con la
/// respuesta a medio llegar—.
class _HttpFalso extends http.BaseClient {
  _HttpFalso({this.respuestas = const [], this.puerta});

  final List<String> respuestas;
  final Completer<void>? puerta;
  final List<String> urls = <String>[];

  int _consumidas = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    urls.add(request.url.toString());
    await request.finalize().bytesToString();
    final puerta = this.puerta;
    if (puerta != null) {
      await puerta.future;
    }
    final cuerpo = _consumidas < respuestas.length
        ? respuestas[_consumidas++]
        : '[]';
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([utf8.encode(cuerpo)]),
      200,
      request: request,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

SupabaseClient _clienteCon(_HttpFalso http) => SupabaseClient(
  'https://proyecto.supabase.co',
  'anon',
  httpClient: http,
  // Sin el auto-refresh, el `GoTrueClient` no arranca el temporizador de
  // refresco en su constructor: la condición para poder probar esto con
  // `testWidgets` sin `runAsync` ni `dispose`.
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

Future<void> _bombearPrincipal(
  WidgetTester tester, {
  required SupabaseClient cliente,
  Widget? hijo,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Principal(cliente: cliente, hijo: hijo ?? const AppShell()),
    ),
  );
  await tester.pump();
}

/// El velo de `IndicadorGuardado` anima mientras está arriba, así que
/// `pumpAndSettle` no termina: se avanza de a medio segundo hasta que la
/// pantalla se queda quieta.
Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder campo(String label) => find.widgetWithText(TextFormField, label);

void main() {
  setUp(() {
    // El aislamiento de 9.2: una sesión que una prueba anterior persistió no
    // puede aparecer en esta.
    SharedPreferences.setMockInitialValues({});
  });

  group('login', () {
    testWidgets('sin sesión muestra el login y no construye el shell', (
      tester,
    ) async {
      final http = _HttpFalso();
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      // Criterio 3: sin sesión no hay un solo viaje.
      expect(http.urls, isEmpty);
    });

    testWidgets('credenciales malas muestran el mensaje fijo y bajan el velo', (
      tester,
    ) async {
      final http = _HttpFalso(respuestas: const [_credencialesMalas]);
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      await tester.enterText(campo('Correo'), 'ana@pedidos.local');
      await tester.enterText(campo('Contraseña'), 'incorrecta');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await _asentar(tester);

      final mensaje = tester
          .widget<Text>(find.text(_mensajeError))
          .data;
      // Criterio 12: el mensaje fijo no nombra al proveedor ni trae una URL.
      expect(mensaje, _mensajeError);
      expect(mensaje, isNot(contains('supabase')));
      expect(mensaje, isNot(contains('http')));
      expect(find.text('Entrando…'), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
    });

    testWidgets('credenciales buenas cambian al shell con sus cuatro ítems', (
      tester,
    ) async {
      final http = _HttpFalso(respuestas: [jsonEncode(_sesion())]);
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      await tester.enterText(campo('Correo'), 'ana@pedidos.local');
      await tester.enterText(campo('Contraseña'), 'Pedidos2026!');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await _asentar(tester);

      expect(find.byType(LoginScreen), findsNothing);
      final barra = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(barra.items, hasLength(4));
    });

    testWidgets('el botón Entrar queda deshabilitado mientras entra el velo', (
      tester,
    ) async {
      final puerta = Completer<void>();
      final http = _HttpFalso(
        respuestas: const [_credencialesMalas],
        puerta: puerta,
      );
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      await tester.enterText(campo('Correo'), 'ana@pedidos.local');
      await tester.enterText(campo('Contraseña'), 'incorrecta');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pump();

      expect(find.text('Entrando…'), findsOneWidget);
      final boton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Entrar'),
      );
      expect(boton.onPressed, isNull);

      puerta.complete();
      await _asentar(tester);

      expect(find.text('Entrando…'), findsNothing);
      final botonFinal = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Entrar'),
      );
      expect(botonFinal.onPressed, isNotNull);
    });

    testWidgets('volver atrás con texto pide ConfirmarSalida y "Seguir '
        'editando" deja el login', (tester) async {
      final http = _HttpFalso();
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      await tester.enterText(campo('Correo'), 'ana@pedidos.local');
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsOneWidget);
      expect(find.text('Salir sin guardar'), findsOneWidget);

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('volver atrás con los campos vacíos no pide confirmación', (
      tester,
    ) async {
      final http = _HttpFalso();
      final cliente = _clienteCon(http);
      await _bombearPrincipal(tester, cliente: cliente);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Descartar cambios'), findsNothing);
      expect(find.text('Salir sin guardar'), findsNothing);
    });

    testWidgets('cerrar sesión pide confirmación y la destructiva vuelve al '
        'login', (tester) async {
      final http = _HttpFalso(respuestas: [jsonEncode(_sesion())]);
      final cliente = _clienteCon(http);
      Future<void> cerrarSesion() async {
        await cliente.auth.signOut();
        limpiarFirmas();
      }
      await _bombearPrincipal(
        tester,
        cliente: cliente,
        hijo: AppShell(onCerrarSesion: cerrarSesion),
      );

      await tester.enterText(campo('Correo'), 'ana@pedidos.local');
      await tester.enterText(campo('Contraseña'), 'Pedidos2026!');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await _asentar(tester);
      expect(find.byType(LoginScreen), findsNothing);

      await tester.tap(find.byTooltip('Cerrar sesión'));
      await _asentar(tester);
      expect(find.text('¿Cerrar sesión?'), findsOneWidget);

      // Con la de seguir, el shell sigue donde estaba y no pasó nada.
      await tester.tap(find.text('Seguir editando'));
      await _asentar(tester);
      expect(find.text('¿Cerrar sesión?'), findsNothing);
      expect(find.byType(BottomNavigationBar), findsOneWidget);

      // Otra vez, ahora la destructiva: `signOut` emite `signedOut` y el
      // `Principal` vuelve al login.
      await tester.tap(find.byTooltip('Cerrar sesión'));
      await _asentar(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await _asentar(tester);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
    });
  });
}