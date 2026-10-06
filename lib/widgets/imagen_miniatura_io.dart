import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La miniatura de la tira de imágenes de referencia.
///
/// Una imagen guardada es una URL de Storage y una recién tomada es una ruta de
/// la caché del teléfono: el predicado [esRutaRemota] decide cuál de las dos se
/// pinta. El `errorBuilder` es el mismo para las dos, porque los dos modos de
/// fallo son el mismo —un archivo que ya no está y una URL que responde 404— y
/// ninguno puede quedar como un error de Flutter sin manejar.
class ImagenMiniatura extends StatelessWidget {
  const ImagenMiniatura({
    super.key,
    required this.ruta,
    required this.alQuitar,
  });

  final String ruta;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: _imagen(context),
        ),
        Positioned(top: 0, right: 0, child: _botonQuitar()),
      ],
    );
  }

  Widget _imagen(BuildContext context) {
    final cacheWidth = (72 * MediaQuery.devicePixelRatioOf(context)).round();
    return esRutaRemota(ruta)
        ? Image.network(
            ruta,
            width: 72,
            height: 72,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (context, error, stack) =>
                const ImagenNoDisponible(color: AppColors.text),
          )
        : Image.file(
            File(ruta),
            width: 72,
            height: 72,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (context, error, stack) =>
                const ImagenNoDisponible(color: AppColors.text),
          );
  }

  Widget _botonQuitar() {
    return IconButton(
      onPressed: alQuitar,
      tooltip: 'Quitar imagen',
      icon: const Icon(Icons.close, size: 16, color: AppColors.alert),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        // `minimumSize` + `maximumSize`, y no `fixedSize`: con
        // `shrinkWrap` el `fixedSize` deja la X en 40×40 (24 del tamaño fijo más
        // el relleno del botón), y en una miniatura de 72×72 eso la ponía encima
        // del centro —tocar el centro quitaba la imagen en vez de ampliarla.
        minimumSize: const Size(24, 24),
        maximumSize: const Size(24, 24),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}