import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/manualidades_repository.dart';
import 'package:pedidos_apartados_app/models/manualidad.dart';
import 'package:pedidos_apartados_app/screens/historial_manualidades_screen.dart';
import 'package:pedidos_apartados_app/screens/manualidades_screen.dart';

class _RepositorioManualidadesFalso implements ManualidadesRepository {
  _RepositorioManualidadesFalso();

  Exception? fallaAlListar;
  Exception? fallaAlGuardar;

  Completer<void>? esperaAlListar;
  Completer<void>? esperaAlGuardar;

  @override
  Future<List<Manualidad>> listar({bool incluirCerrados = false}) async {
    await esperaAlListar?.future;
    final falla = fallaAlListar;
    if (falla != null) throw falla;
    return <Manualidad>[];
  }

  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    await esperaAlGuardar?.future;
    final falla = fallaAlGuardar;
    if (falla != null) throw falla;
    return manualidad;
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    await esperaAlGuardar?.future;
    final falla = fallaAlGuardar;
    if (falla != null) throw falla;
    return manualidad;
  }

  @override
  Future<void> eliminar(String id) async {}
}

void main() {
  Future<void> llenarAltaManualidad(WidgetTester tester) async {
    final camposIniciales = find.byType(TextFormField);
    if (camposIniciales.evaluate().isNotEmpty) {
      await tester.enterText(camposIniciales.at(0), 'Ana');
      await tester.pump();
    }
    if (camposIniciales.evaluate().length > 1) {
      await tester.enterText(camposIniciales.at(1), '5512345678');
      await tester.pump();
    }

    await tester.tap(find.text('Agregar producto'));
    await tester.pumpAndSettle();

    final camposProducto = find.byType(TextFormField);
    if (camposProducto.evaluate().isNotEmpty) {
      await tester.enterText(camposProducto.first, 'Vaso');
      await tester.pump();
    }
    if (camposProducto.evaluate().length > 2) {
      await tester.enterText(camposProducto.at(2), '250');
    } else if (camposProducto.evaluate().length > 1) {
      await tester.enterText(camposProducto.at(1), '250');
    }
    await tester.pump();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(find.text('Agregar producto'), findsOneWidget);
  }

  group('estados de red manualidades', () {
    testWidgets('lectura fallida muestra LecturaFallida con que "los trabajos"',
        (tester) async {
      final repo = _RepositorioManualidadesFalso()
        ..fallaAlListar = Exception('sin red');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('No se pudieron leer los trabajos'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('historial: lectura fallida muestra LecturaFallida',
        (tester) async {
      final repo = _RepositorioManualidadesFalso()
        ..fallaAlListar = Exception('sin red');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistorialManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('No se pudieron leer los trabajos'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    testWidgets('veloz de escritura bloquea el FAB mientras guarda',
        (tester) async {
      final espera = Completer<void>();
      final repo = _RepositorioManualidadesFalso()..esperaAlGuardar = espera;

      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final fabFinderInicial = find.byType(FloatingActionButton);
      expect(fabFinderInicial, findsOneWidget);
      expect(
        tester.widget<FloatingActionButton>(fabFinderInicial).onPressed,
        isNotNull,
      );

      await tester.tap(fabFinderInicial);
      await tester.pumpAndSettle();

      await llenarAltaManualidad(tester);

      expect(find.text('Agregar producto'), findsOneWidget);
      final botonGuardarManualidad = find.text('Guardar').last;
      await tester.ensureVisible(botonGuardarManualidad);
      await tester.pump();
      await tester.tap(botonGuardarManualidad);
      await tester.pump();
      await tester.pump();

      final fabDurante = find.byType(FloatingActionButton);
      expect(fabDurante, findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<FloatingActionButton>(fabDurante).onPressed, isNull);

      espera.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('escritura fallida no anuncia un alta', (tester) async {
      final repo = _RepositorioManualidadesFalso()
        ..fallaAlGuardar = Exception('sin red');

      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualidadesScreen(repositorio: repo),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await llenarAltaManualidad(tester);

      expect(find.text('Agregar producto'), findsOneWidget);
      final botonGuardarManualidad = find.text('Guardar').last;
      await tester.ensureVisible(botonGuardarManualidad);
      await tester.pump();
      await tester.tap(botonGuardarManualidad);
      await tester.pumpAndSettle();

      expect(find.textContaining('Pedido registrado'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('No se pudo guardar el trabajo. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });
  });
}
