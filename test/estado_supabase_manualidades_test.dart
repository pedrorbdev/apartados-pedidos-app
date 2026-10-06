import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pedidos_apartados_app/data/manualidades_supabase_repository.dart';
import 'package:pedidos_apartados_app/screens/manualidades_screen.dart';
import 'package:pedidos_apartados_app/screens/historial_manualidades_screen.dart';

class _FakeClient extends http.BaseClient {
  _FakeClient({this.getStatus = 200, this.postStatus = 201});

  final int getStatus;
  final int postStatus;
  final List<http.Request> requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request is http.Request) {
      requests.add(request);
    }
    final method = request.method;
    String body;
    int statusCode = 200;
    if (method == 'GET') {
      body = '[]';
      statusCode = getStatus;
    } else if (method == 'POST') {
      body = jsonEncode({
        'id': 'm-uuid-test',
        'cliente': 'Test',
        'producto': 'Trabajo',
        'telefono': '',
        'fecha_entrega': '2026-10-15T00:00:00.000Z',
        'estado': 'pendiente',
        'usuario_creador': 'test',
        'fecha_creacion': '2026-10-05T00:00:00.000Z',
        'fecha_cierre': null,
        'anticipo': null,
        'pagado': false,
        'imagenes': null,
        'productos_manualidades': <dynamic>[],
        'abonos_manualidades': <dynamic>[],
      });
      statusCode = postStatus;
    } else {
      body = '[]';
      statusCode = 200;
    }
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([utf8.encode(body)]),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );
  }
}

SupabaseClient _buildClient(http.BaseClient fake) {
  return SupabaseClient(
    'https://test.supabase.co',
    'anon',
    httpClient: fake,
  );
}

void main() {
  group('estados de red manualidades', () {
    testWidgets('lectura fallida muestra LecturaFallida con que "los trabajos"',
        (tester) async {
      final fake = _FakeClient(getStatus: 500);
      final cliente = _buildClient(fake);
      final repo = ManualidadesSupabaseRepository(cliente: cliente);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(find.text('No se pudieron leer los trabajos'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('historial: lectura fallida muestra LecturaFallida',
        (tester) async {
      final fake = _FakeClient(getStatus: 500);
      final cliente = _buildClient(fake);
      final repo = ManualidadesSupabaseRepository(cliente: cliente);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistorialManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(find.text('No se pudieron leer los trabajos'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('veloz de escritura bloquea el FAB mientras guarda',
        (tester) async {
      final fake = _FakeClient();
      final cliente = _buildClient(fake);
      final repo = ManualidadesSupabaseRepository(cliente: cliente);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      final fabFinder = find.byType(FloatingActionButton);
      expect(fabFinder, findsOneWidget);
      expect(tester.widget<FloatingActionButton>(fabFinder).onPressed, isNotNull);

      await tester.tap(fabFinder);
      await tester.pumpAndSettle();

      final guardar = find.text('Guardar');
      expect(guardar, findsOneWidget);

      await tester.ensureVisible(guardar);
      await tester.tap(guardar);
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final fabDuranteEscritura = tester.widget<FloatingActionButton>(fabFinder);
      expect(fabDuranteEscritura.onPressed, isNull);

      await tester.pumpAndSettle();
    });

    testWidgets('escritura fallida no anuncia un alta', (tester) async {
      final repo = ManualidadesSupabaseRepository(cliente: _buildClient(_HttpFalso()));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(find.textContaining('Pedido registrado'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('No se pudo guardar el trabajo. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });
  });
}

class _HttpFalso extends http.BaseClient {
  _HttpFalso();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'POST' &&
        request.url.toString().contains('/manualidades')) {
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable([utf8.encode('{"message":"error"}')]),
        500,
        headers: const {'content-type': 'application/json'},
      );
    }
    return _FakeClient().send(request);
  }
}
