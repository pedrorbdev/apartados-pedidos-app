import 'package:flutter/material.dart';

/// En web no se puede leer un archivo local, así que el visor muestra el mismo
/// marcador que usa la miniatura en vez de la foto.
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
