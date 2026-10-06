import 'package:flutter/material.dart';

import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// Stub web del visor: en web no se puede leer un archivo local, así que una
/// ruta de la caché muestra el nombre del archivo y una URL de Storage —que sí
/// se puede pedir por red, pero en esta fase no se descarga a propósito— muestra
/// el mismo marcador que usa la miniatura. [esRutaRemota] es el predicado que
/// decide entre las dos.
class ImagenCompleta extends StatelessWidget {
  const ImagenCompleta({super.key, required this.ruta});

  final String ruta;

  String get _nombreArchivo {
    final segmentos = ruta.split('?').first.split('/');
    final nombre = segmentos.isEmpty ? '' : segmentos.last;
    return nombre.isEmpty ? 'Imagen' : nombre;
  }

  @override
  Widget build(BuildContext context) {
    if (esRutaRemota(ruta)) return const ImagenNoDisponible();
    // `FittedBox` porque este mismo marcador sale en el visor y en la miniatura
    // de la tira, y en 60 px de alto el icono y el nombre no caben.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.image, size: 40, color: Colors.white70),
            const SizedBox(height: 8),
            Text(
              _nombreArchivo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}