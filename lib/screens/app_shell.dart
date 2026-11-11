import 'package:flutter/material.dart';

import '../data/apartados_repository.dart';
import '../data/estado_de_sincronizacion.dart';
import '../data/manualidades_repository.dart';
import '../data/pedidos_productos_repository.dart';
import '../data/usuarios_repository.dart';
import '../theme/app_colors.dart';
import '../widgets/barra_inferior.dart';
import 'apartados_screen.dart';
import 'home_screen.dart';
import 'manualidades_screen.dart';
import 'pedidos_productos_screen.dart';
import 'usuarios_screen.dart';

/// Raíz de la app: los cuatro destinos vivos a la vez detrás de la barra.
///
/// No tiene `AppBar` propio. Cada módulo conserva el suyo dentro de su
/// `Scaffold`, y los flujos que se empujan encima (alta, detalle, historial,
/// abono) tapan la barra, que es lo que corresponde a una pantalla completa.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.pedidosProductos = const PedidosProductosMockRepository(),
    this.apartados = const ApartadosMockRepository(),
    this.manualidades = const ManualidadesMockRepository(),
    this.usuarios,
    this.onCerrarSesion,
    this.estadoSincronizacion,
  });

  final PedidosProductosRepository pedidosProductos;
  final ApartadosRepository apartados;
  final ManualidadesRepository manualidades;

  /// SPEC 23 §3.8. En memoria solo cuando nadie lo inyecta: el mock muta
  /// —`crearUsuario` agrega filas—, así que no puede ser `const` como los otros
  /// tres y su default vive en el estado, que es el que lo conserva entre
  /// reconstrucciones.
  final UsuariosRepository? usuarios;

  /// SPEC 22 §5.4. Se lo pasa al `HomeScreen`, que es donde está el botón.
  ///
  /// Opcional y no requerido: `MainApp` —la que bombean las pruebas— construye
  /// este shell sin sesión que cerrar (5.3), y hacerlo requerido la obligaría a
  /// cambiar. Con nulo, `HomeScreen` no pinta el botón de logout.
  final VoidCallback? onCerrarSesion;

  /// SPEC 27 §3.9. El estado del sincronizador, para el aviso de "Sin
  /// conexión" y el contador de cambios pendientes. Nulo en los caminos sin
  /// motor (pruebas y `MainApp`), donde el shell simplemente no pinta el aviso.
  final EstadoDeSincronizacion? estadoSincronizacion;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static int _indiceDe(Destino destino) =>
      barraPestanas.indexWhere((p) => p.destino == destino);

  int _indice = _indiceDe(Destino.inicio);

  /// El repositorio de cuentas que la lista usa: el inyectado, o uno en
  /// memoria. `late` y no un getter, para que el mock sobreviva a las
  /// reconstrucciones: un `UsuariosMockRepository()` por build borraría lo que
  /// el alta acaba de crear.
  late final UsuariosRepository _usuarios =
      widget.usuarios ?? UsuariosMockRepository();

  /// SPEC 23 §4: Usuarios no es un quinto tab, es una pantalla que se empuja
  /// encima del shell, igual que alta, detalle o historial. Por eso la tarjeta
  /// no pasa por `_indice`: la barra conserva sus cuatro ítems y atrás la
  /// cierra dejando el tab que estaba.
  void _irA(Destino destino) {
    if (destino == Destino.usuarios) {
      _abrirUsuarios();
      return;
    }
    final indice = _indiceDe(destino);
    // El mismo camino que las tarjetas del Home: tocar el tab que ya está
    // activo no reconstruye nada.
    if (indice < 0 || indice == _indice) {
      return;
    }
    setState(() => _indice = indice);
  }

  /// SPEC 23 §4: Usuarios entra por una ruta, no por un quinto tab, así que
  /// abrirlo no toca [_indice]. La pantalla lleva su propia copia de la barra
  /// —tapada sobre la de acá— para poder saltar a otro módulo, y al cerrarse
  /// devuelve el índice elegido: el cambio de tab se aplica acá, que es donde
  /// vive el estado. Si se cierra por atrás el resultado es `null` y la barra
  /// se queda como estaba.
  Future<void> _abrirUsuarios() async {
    final indice = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(builder: (_) => _cuerpo(Destino.usuarios)),
    );
    if (!mounted || indice == null || indice == _indice) {
      return;
    }
    setState(() => _indice = indice);
  }

  /// El `switch` es la mitad de la tabla de navegación: si se agrega un
  /// destino a [barraPestanas] y se olvida este caso, no compila. `usuarios` no
  /// está en la barra —lo abre [_abrirUsuarios]—, pero su pantalla sigue
  /// resolviéndose aquí para que cada destino tenga un solo dueño.
  Widget _cuerpo(Destino destino) => switch (destino) {
    Destino.productos => PedidosProductosScreen(
      repositorio: widget.pedidosProductos,
    ),
    Destino.apartados => ApartadosScreen(repositorio: widget.apartados),
    Destino.inicio => HomeScreen(
      onIrAModulo: _irA,
      onCerrarSesion: widget.onCerrarSesion,
    ),
    Destino.manualidades => ManualidadesScreen(
      repositorio: widget.manualidades,
    ),
    Destino.usuarios => UsuariosScreen(
      repositorio: _usuarios,
      // El índice del shell, para que su barra marque el tab que quedó activo
      // debajo. Se lee al construir la ruta, que es cuando se empuja.
      indiceActual: _indice,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final estaEnInicio = _indice == _indiceDe(Destino.inicio);

    return PopScope<Object?>(
      // Atrás desde un módulo vuelve a Inicio; en Inicio se comporta como
      // siempre. Este `PopScope` vive en la ruta raíz, así que no interfiere
      // con los de `ConfirmarSalida`: cada uno se registra en la ruta que lo
      // envuelve y atrás siempre consulta la de arriba.
      canPop: estaEnInicio,
      onPopInvokedWithResult: (puedeSalir, _) {
        if (puedeSalir) {
          return;
        }
        _irA(Destino.inicio);
      },
      child: Scaffold(
        // El `IndexedStack` es lo que conserva el buscador, el chip de estado,
        // el rango de fechas y el scroll de cada módulo al cambiar de tab.
        //
        // Su costo: los cuatro módulos quedan vivos a la vez, así que al
        // empujar una ruta el `HeroController` recorre el subárbol entero de
        // la ruta anterior y ve los `Hero` de los tres FAB. Con el tag por
        // defecto los tres colisionan y cualquier detalle o alta revienta con
        // "There are multiple heroes that share the same tag". Por eso cada
        // FAB lleva su propio `heroTag`.
        body: IndexedStack(
          index: _indice,
          children: [
            for (final pestana in barraPestanas) _cuerpo(pestana.destino),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // SPEC 27 §3.9: el aviso va pegado a la barra y no arriba del
            // cuerpo para no tapar los `AppBar` de cada módulo. Es discreto:
            // una franja que solo existe cuando hay algo que decir.
            _AvisoSincronizacion(estado: widget.estadoSincronizacion),
            BarraInferior(
              indiceActual: _indice,
              onSeleccionarIndice: (indice) => _irA(
                barraPestanas[indice].destino,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La franja de estado de la sincronización (SPEC 27 §3.9).
///
/// Solo existe cuando hay algo que decir: sin conexión y/o cambios pendientes.
/// Cuando el motor está al día no ocupa ni un píxel, para que el caso normal no
/// cargue con un banner permanente.
class _AvisoSincronizacion extends StatelessWidget {
  const _AvisoSincronizacion({required this.estado});

  final EstadoDeSincronizacion? estado;

  @override
  Widget build(BuildContext context) {
    final estado = this.estado;
    if (estado == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final sinConexion = estado.sinConexion;
        final pendientes = estado.pendientes;
        if (!sinConexion && pendientes == 0) {
          return const SizedBox.shrink();
        }

        final textos = [
          if (sinConexion) 'Sin conexión',
          if (pendientes > 0)
            pendientes == 1
                ? '1 cambio pendiente'
                : '$pendientes cambios pendientes',
        ];
        final color = sinConexion ? AppColors.alert : AppColors.secondary;

        return Container(
          width: double.infinity,
          color: color.withValues(alpha: 0.10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                sinConexion ? Icons.cloud_off : Icons.cloud_upload_outlined,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  textos.join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
