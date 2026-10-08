import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pedidos_apartados_app/data/usuarios_repository.dart';
import 'package:pedidos_apartados_app/models/cuenta_usuario.dart';
import 'package:pedidos_apartados_app/models/usuario.dart';
import 'package:pedidos_apartados_app/screens/nuevo_usuario_screen.dart';
import 'package:pedidos_apartados_app/screens/usuarios_screen.dart';
import 'package:pedidos_apartados_app/widgets/estado_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repositorio falso de SPEC 23: las mismas palancas que las otras pruebas de
/// estado —`fallasLectura` para la lectura que no entra, `fallaGuardar` para la
/// escritura que no entra y `enVuelo` para dejar un alta suspendida en el
/// aire—, sobre una lista que crece con cada alta para que la prueba de "el alta
/// aparece" tenga dónde mirar.
class _RepoUsuarios implements UsuariosRepository {
  _RepoUsuarios({this.fallasLectura = 0, this.fallaGuardar, this.enVuelo});

  /// Cuántas lecturas iniciales fallan; después de eso la fuente responde.
  int fallasLectura;
  PostgrestException? fallaGuardar;
  Completer<void>? enVuelo;

  int lecturas = 0;
  int guardados = 0;
  final List<CuentaUsuario> cuentas = [];

  @override
  Future<List<CuentaUsuario>> listarUsuarios({
    bool? activo,
    RolUsuario? rol,
    String? busqueda,
  }) async {
    lecturas++;
    if (fallasLectura > 0) {
      fallasLectura--;
      throw PostgrestException(message: 'sin red', code: '500');
    }
    return List.unmodifiable(cuentas);
  }

  @override
  Future<void> crearUsuario({
    required String nombre,
    required String correo,
    required String rol,
    required String clave,
  }) async {
    guardados++;
    final vuelo = enVuelo;
    if (vuelo != null) {
      await vuelo.future;
    }
    final falla = fallaGuardar;
    if (falla != null) {
      throw falla;
    }
    cuentas.add(
      CuentaUsuario(
        id: 'u-${cuentas.length + 1}',
        correo: correo,
        nombre: nombre,
        rol: RolUsuario.desde(rol),
        activo: true,
      ),
    );
  }

  @override
  Future<void> actualizarUsuario({
    required String id,
    required String nombre,
    required String rol,
    String? clave,
  }) async {
    final i = cuentas.indexWhere((c) => c.id == id);
    if (i >= 0) {
      final vieja = cuentas[i];
      cuentas[i] = CuentaUsuario(
        id: vieja.id,
        correo: vieja.correo,
        nombre: nombre,
        rol: RolUsuario.desde(rol),
        activo: vieja.activo,
      );
    }
  }

  @override
  Future<void> cambiarEstadoUsuario({
    required String id,
    required bool activo,
  }) async {
    final i = cuentas.indexWhere((c) => c.id == id);
    if (i >= 0) {
      final vieja = cuentas[i];
      cuentas[i] = CuentaUsuario(
        id: vieja.id,
        correo: vieja.correo,
        nombre: vieja.nombre,
        rol: vieja.rol,
        activo: activo,
      );
    }
  }
}

/// El patrón de las otras pruebas de estado: una pantalla mínima con un FAB y
/// un guardar que se queda en vuelo, para mirar el velo sin arrastrar el
/// formulario completo.
class _PantallaAltaPrueba extends StatefulWidget {
  const _PantallaAltaPrueba({required this.repositorio});

  final _RepoUsuarios repositorio;

  @override
  State<_PantallaAltaPrueba> createState() => _PantallaAltaPruebaState();
}

class _PantallaAltaPruebaState extends State<_PantallaAltaPrueba> {
  bool _guardando = false;

  Future<void> _guardar() async {
    if (_guardando) return;
    setState(() => _guardando = true);
    try {
      await widget.repositorio.crearUsuario(
        nombre: 'Rosa',
        correo: 'rosa@local',
        rol: 'vendedor',
        clave: 'secreta123',
      );
    } on PostgrestException {
      // El error lo reporta la pantalla real; acá solo importa que el velo
      // se vaya.
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alta de prueba')),
      body: Stack(
        children: [
          Center(
            child: FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: const Text('Guardar'),
            ),
          ),
          if (_guardando) const IndicadorGuardado(mensaje: 'Guardando...'),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        // Mismo corte que el de la pantalla real: mientras hay una escritura en
        // vuelo el FAB queda apagado, y el `AbsorbPointer` del velo es la otra
        // barrera por si el Scaffold lo pinta encima.
        onPressed: _guardando ? null : () {},
        child: const Icon(Icons.person_add),
      ),
    );
  }
}

Future<void> _escribirAlta(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre').first,
    'Rosa Molina',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Correo').first,
    'rosa@ejemplo.com',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Contraseña').first,
    'secreta123',
  );
  await tester.pumpAndSettle();
}

void main() {
  group('estado de Supabase en usuarios', () {
    testWidgets('la lectura fallida deja de girar, dice "los usuarios" y '
        'Reintentar vuelve a pedir', (tester) async {
      final repo = _RepoUsuarios(fallasLectura: 1)..cuentas.add(
        CuentaUsuario(
          id: 'u1',
          correo: 'ana@local',
          nombre: 'Ana',
          rol: RolUsuario.admin,
          activo: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: UsuariosScreen(repositorio: repo)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LecturaFallida), findsOneWidget);
      expect(find.textContaining('los usuarios'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.byType(LecturaFallida), findsNothing);
      expect(find.text('Ana'), findsOneWidget);
      expect(repo.lecturas, 2);
    });

    testWidgets('el velo bloquea el FAB mientras la escritura sigue en vuelo',
        (tester) async {
      final vuelo = Completer<void>();
      final repo = _RepoUsuarios(enVuelo: vuelo);

      await tester.pumpWidget(
        MaterialApp(home: _PantallaAltaPrueba(repositorio: repo)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar'));

      // El velo gira para siempre, así que no se puede usar `pumpAndSettle`
      // hasta que el vuelo termine: se avanza a mano, igual que en el resto
      // de los tests del repo.
      await tester.pump();
      expect(find.byType(IndicadorGuardado), findsOneWidget);
      expect(
        tester.widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNull,
      );

      // Tocar el FAB tapado no arranca un segundo alta.
      await tester.tap(
        find.byType(FloatingActionButton),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(repo.guardados, 1);

      vuelo.complete();
      await tester.pumpAndSettle();

      expect(find.byType(IndicadorGuardado), findsNothing);
      expect(
        tester.widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('una escritura fallida no cierra el formulario y muestra el '
        'message del P0001', (tester) async {
      final repo = _RepoUsuarios(
        fallaGuardar: PostgrestException(
          message: 'ya existe una cuenta con ese correo',
          code: 'P0001',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: NuevoUsuarioScreen(repositorio: repo)),
      );
      await tester.pumpAndSettle();
      await _escribirAlta(tester);

      // El botón vive al fondo de un `ListView`: sin bajar hasta él el tap
      // cae en el vacío y la prueba pasaría sin llegar a guardar nunca.
      final guardar = find.widgetWithText(FilledButton, 'Guardar');
      await tester.ensureVisible(guardar);
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();

      expect(repo.guardados, 1);
      // El mensaje se pinta al inicio del `ListView` y la prueba quedó abajo
      // con el botón: hay que volver arriba para que el contenedor exista.
      await tester.drag(find.byType(ListView).first, const Offset(0, 800));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('ya existe una cuenta con ese correo'),
        findsOneWidget,
      );
      // Sigue en el formulario: sin este corte el alta "funcionaría" cerrando
      // la pantalla, que es la mitad del bug que cubre este test.
      expect(find.byType(NuevoUsuarioScreen), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Nombre'), findsOneWidget);
      expect(repo.guardados, 1);
    });

    testWidgets('un alta exitosa cierra el formulario y aparece en la lista',
        (tester) async {
      final repo = _RepoUsuarios();

      await tester.pumpWidget(
        MaterialApp(home: UsuariosScreen(repositorio: repo)),
      );
      await tester.pumpAndSettle();
      expect(find.text('No se pudieron leer los usuarios'), findsNothing);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await _escribirAlta(tester);

      final guardar = find.widgetWithText(FilledButton, 'Guardar');
      await tester.ensureVisible(guardar);
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();

      expect(find.byType(NuevoUsuarioScreen), findsNothing);
      expect(find.text('Rosa Molina'), findsOneWidget);
      expect(find.text('rosa@ejemplo.com'), findsOneWidget);
      expect(repo.guardados, 1);
      expect(repo.lecturas, 2);
    });
  });
}
