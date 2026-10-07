import 'package:flutter/material.dart';

import '../screens/home_screen.dart';
import '../theme/app_colors.dart';

/// Un destino de la barra: el [Destino], la etiqueta y el ícono van juntos
/// para que el orden de la spec viva en un solo archivo.
class Pestana {
  const Pestana(this.destino, this.label, this.icon);

  final Destino destino;
  final String label;
  final IconData icon;
}

/// El orden de la barra es el de la spec, no el de las tarjetas del Home:
/// Inicio abre la barra por la izquierda.
const barraPestanas = <Pestana>[
  Pestana(Destino.inicio, 'Inicio', Icons.home),
  Pestana(Destino.productos, 'Productos', Icons.shopping_bag),
  Pestana(Destino.apartados, 'Apartados', Icons.shopping_cart_checkout),
  Pestana(Destino.manualidades, 'Manualidades', Icons.checkroom),
];

/// La barra de los cuatro destinos. Va en un widget propio porque la pintan
/// dos dueños: el shell —que cambia de tab— y `UsuariosScreen`, que se empuja
/// encima del shell y, sin su propia barra, no podría saltar a otro módulo
/// sin volver atrás primero.
///
/// `BottomNavigationBar` y no `NavigationBar`: el clásico sigue midiendo 56px
/// y no dibuja la píldora de indicador de Material 3, así que da la barra
/// plana que pide la spec. Los cuatro ítems son blancos, como en la spec, y la
/// etiqueta del destino activo va en negrita porque del color solo no se puede
/// saber en cuál se está.
///
/// El toque no se resuelve acá: el índice va afuera en [onSeleccionarIndice]
/// y cada dueño decide qué hacer con él. Así la barra no se entera de nada de
/// la navegación y las dos copias no pueden divergir.
class BarraInferior extends StatelessWidget {
  const BarraInferior({
    super.key,
    required this.indiceActual,
    required this.onSeleccionarIndice,
  });

  /// Cuál de los cuatro destinos está marcado como activo.
  final int indiceActual;

  /// El índice tocado. El shell cambia de tab; UsuariosScreen se cierra
  /// devolviendo el índice como resultado de su ruta.
  final ValueChanged<int> onSeleccionarIndice;

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: indiceActual,
      onTap: onSeleccionarIndice,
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
        for (final pestana in barraPestanas)
          BottomNavigationBarItem(
            icon: Icon(pestana.icon),
            label: pestana.label,
          ),
      ],
    );
  }
}
