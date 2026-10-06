import 'dart:io';

import 'package:flutter/material.dart';

import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La imagen entera, que es lo único que el visor necesita pintar.
///
/// Va separada por plataforma igual que `ImagenMiniatura` para que `dart:io`
/// nunca llegue al build web. Aquí sí se decodifica a resolución completa: a
/// diferencia de la miniatura, este tamaño es el que se quiere ver.
///
/// El predicado [esRutaRemota] es el mismo que usa la miniatura: un trabajo que
/// viene de la base trae URLs y uno que se está capturando trae rutas.
class ImagenCompleta extends StatelessWidget {
  const ImagenCompleta({super.key, required this.ruta});

  final String ruta;

  @override
  Widget build(BuildContext context) {
    return esRutaRemota(ruta)
        ? Image.network(
            ruta,
            fit: BoxFit.contain,
            // Una URL guardada puede desaparecer; el archivo de la caché también.
            errorBuilder: (context, error, stack) =>
                const ImagenNoDisponible(),
          )
        : Image.file(
            File(ruta),
            fit: BoxFit.contain,
            // Las rutas son de la caché temporal: una imagen puede ya no estar.
            errorBuilder: (context, error, stack) =>
                const ImagenNoDisponible(),
          );
  }
}