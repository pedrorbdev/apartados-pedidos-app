import 'dart:io';

import 'package:flutter/material.dart';

/// La imagen entera, que es lo único que el visor necesita pintar.
///
/// Va separada por plataforma igual que `ImagenMiniatura` para que `dart:io`
/// nunca llegue al build web. Aquí sí se decodifica a resolución completa: a
/// diferencia de la miniatura, este tamaño es el que se quiere ver.
class ImagenCompleta extends StatelessWidget {
  const ImagenCompleta({super.key, required this.ruta});

  final String ruta;

  @override
  Widget build(BuildContext context) {
    return Image.file(
      File(ruta),
      fit: BoxFit.contain,
      // Las rutas son de la caché temporal: una imagen puede ya no estar.
      errorBuilder: (context, error, stack) => const _ImagenNoDisponible(),
    );
  }
}

class _ImagenNoDisponible extends StatelessWidget {
  const _ImagenNoDisponible();

  @override
  Widget build(BuildContext context) {
    // `FittedBox` porque este mismo marcador sale en el visor y en la miniatura
    // de la tira, y en 60 px de alto el icono y el texto no caben.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: Colors.white70,
            ),
            const SizedBox(height: 8),
            const Text(
              'No se pudo cargar la imagen',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
