import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/estado_de_sincronizacion.dart';
import 'package:pedidos_apartados_app/screens/app_shell.dart';

/// SPEC 27 §3.9: el shell pinta "Sin conexión" y el contador de cambios
/// pendientes, y no ocupa nada cuando el motor está al día.
class _EstadoFalso extends ChangeNotifier implements EstadoDeSincronizacion {
  @override
  bool sinConexion = false;

  @override
  int pendientes = 0;

  void cambiar({bool? sinConexion, int? pendientes}) {
    if (sinConexion != null) this.sinConexion = sinConexion;
    if (pendientes != null) this.pendientes = pendientes;
    notifyListeners();
  }
}

void main() {
  group('aviso de sincronización', () {
    testWidgets('aparece, cambia de texto y desaparece con el estado',
        (tester) async {
      final estado = _EstadoFalso();
      await tester.pumpWidget(
        MaterialApp(home: AppShell(estadoSincronizacion: estado)),
      );

      expect(find.text('Sin conexión'), findsNothing);
      expect(find.textContaining('cambio'), findsNothing);

      estado.cambiar(sinConexion: true);
      await tester.pump();
      expect(find.text('Sin conexión'), findsOneWidget);

      estado.cambiar(pendientes: 2);
      await tester.pump();
      expect(find.text('Sin conexión · 2 cambios pendientes'), findsOneWidget);

      estado.cambiar(sinConexion: false, pendientes: 1);
      await tester.pump();
      expect(find.text('1 cambio pendiente'), findsOneWidget);

      estado.cambiar(pendientes: 0);
      await tester.pump();
      expect(find.textContaining('cambio'), findsNothing);
      expect(find.text('Sin conexión'), findsNothing);
    });

    testWidgets('sin motor el shell no pinta aviso', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AppShell()));

      expect(find.text('Sin conexión'), findsNothing);
      expect(find.textContaining('pendiente'), findsNothing);
    });
  });
}
