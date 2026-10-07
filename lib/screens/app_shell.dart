import 'package:flutter/material.dart';

import '../data/apartados_repository.dart';
import '../data/manualidades_repository.dart';
import '../data/pedidos_productos_repository.dart';
import '../data/usuarios_repository.dart';
import '../theme/app_colors.dart';
import 'apartados_screen.dart';
import 'home_screen.dart';
import 'manualidades_screen.dart';
import 'pedidos_productos_screen.dart';
import 'usuarios_screen.dart';

class _Pestana {
  final Destino destino;
  final String label;
  final IconData icon;

  const _Pestana(this.destino, this.label, this.icon);
}

/// El orden de la barra es el de la spec, no el de las tarjetas del Home:
/// Inicio abre la barra por la izquierda.
///
/// `BottomNavigationBar` y no `NavigationBar`: el clásico sigue midiendo 56px
/// y no dibuja la píldora de indicador de Material 3, así que da la barra plana
/// que pide la spec. Los cuatro ítems son blancos, como en la spec, y la
/// etiqueta del destino activo va en negrita porque del color solo no se puede
/// saber en cuál se está.
const _pestanas = <_Pestana>[
  _Pestana(Destino.inicio, 'Inicio', Icons.home),
  _Pestana(Destino.productos, 'Productos', Icons.shopping_bag),
  _Pestana(Destino.apartados, 'Apartados', Icons.shopping_cart_checkout),
  _Pestana(Destino.manualidades, 'Manualidades', Icons.checkroom),
];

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

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static int _indiceDe(Destino destino) =>
      _pestanas.indexWhere((p) => p.destino == destino);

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
    if (indice < 0 || indice == _indice) {
      return;
    }
    setState(() => _indice = indice);
  }

  void _abrirUsuarios() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _cuerpo(Destino.usuarios)),
    );
  }

  /// El `switch` es la mitad de la tabla de navegación: si se agrega un
  /// destino a [_pestanas] y se olvida este caso, no compila. `usuarios` no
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
    Destino.usuarios => UsuariosScreen(repositorio: _usuarios),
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
          children: [for (final pestana in _pestanas) _cuerpo(pestana.destino)],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _indice,
          // El mismo camino que las tarjetas del Home: tocar el tab que ya
          // está activo no reconstruye nada.
          onTap: (indice) => _irA(_pestanas[indice].destino),
          type: BottomNavigationBarType.fixed,
          backgroundColor: AppColors.primary,
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white,
          selectedLabelStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(color: Colors.white),
          elevation: 0,
          items: [
            for (final pestana in _pestanas)
              BottomNavigationBarItem(
                icon: Icon(pestana.icon),
                label: pestana.label,
              ),
          ],
        ),
      ),
    );
  }
}
