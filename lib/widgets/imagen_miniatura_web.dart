import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// Stub web de la miniatura: en web no hay `File`, así que una ruta de la caché
/// no se puede pintar. Lo único que se distingue es si la entrada ya está
/// guardada —una URL de Storage— o es una foto recién capturada, y eso lo dice
/// [esRutaRemota]. Las dos formas acaban en el marcador; el móvil es el que
/// muestra las fotos de verdad.
class ImagenMiniatura extends StatelessWidget {
  const ImagenMiniatura({
    super.key,
    required this.ruta,
    required this.alQuitar,
  });

  final String ruta;
  final VoidCallback alQuitar;

  String get _nombreArchivo {
    final segmentos = ruta.split('?').first.split('/');
    final nombre = segmentos.isEmpty ? '' : segmentos.last;
    return nombre.isEmpty ? 'Imagen' : nombre;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (esRutaRemota(ruta))
          const ImagenNoDisponible(color: AppColors.text)
        else
          _tarjetaConNombre(),
        Positioned(top: 0, right: 0, child: _botonQuitar()),
      ],
    );
  }

  Widget _tarjetaConNombre() {
    return Container(
      width: 72,
      height: 72,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.superficieSuave,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.image, color: AppColors.primary),
          const SizedBox(height: 4),
          Text(
            _nombreArchivo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: AppColors.text),
          ),
        ],
      ),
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