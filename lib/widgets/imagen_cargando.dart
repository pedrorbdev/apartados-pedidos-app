import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Lo que se pinta mientras se pide la firma de una imagen guardada (SPEC 22
/// §6.3).
///
/// **No es [ImagenNoDisponible].** Ese marcador dice "no se pudo ver", y durante
/// los doscientos milisegundos que tarda la firma todavía no se sabe si se va a
/// poder: mostrarla sería contarle a alguien que la foto no existe cuando capaz
/// todavía no ha llegado a preguntarse por ella.
///
/// Es una caja y no un `CircularProgressIndicator` a propósito: el indicador
/// anima para siempre, y en una prueba que espera a que la pantalla se quede
/// quieta eso es un temporizador que nunca termina.
class ImagenCargando extends StatelessWidget {
  const ImagenCargando({super.key, this.ancho = 72, this.alto = 72});

  /// El ancho y el alto son los de la miniatura. El visor le pasa
  /// `double.infinity` —o nada, porque ahí el `Container` se ajusta a lo que le
  /// da el padre— para que la caja ocupe la foto entera en vez de flotar en una
  /// esquina.
  final double ancho;
  final double alto;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ancho,
      height: alto,
      decoration: BoxDecoration(
        color: AppColors.superficieSuave,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}
