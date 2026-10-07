import 'package:flutter/material.dart';

import '../data/imagen_firmada.dart';
import 'imagen_cargando.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La imagen entera en web, que es lo único que el visor necesita pintar.
///
/// **Web también firma.** `createSignedUrl` es HTTP y no necesita `dart:io`, así
/// que una ruta de objeto se pinta igual que en móvil: se firma y se pide por red.
/// Lo único que web no puede es leer un archivo local, así que una ruta de la
/// caché sigue mostrando el nombre del archivo —que es lo que hacía hasta ahora—.
class ImagenCompleta extends StatefulWidget {
  const ImagenCompleta({super.key, required this.ruta});

  final String ruta;

  @override
  State<ImagenCompleta> createState() => _ImagenCompletaState();
}

class _ImagenCompletaState extends State<ImagenCompleta> {
  /// `null` cuando la entrada es un archivo local, que en web no se puede pintar.
  Future<String?>? _firma;

  @override
  void initState() {
    super.initState();
    _firmar();
  }

  @override
  void didUpdateWidget(ImagenCompleta anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.ruta != widget.ruta) {
      _firmar();
    }
  }

  void _firmar() {
    _firma = esRutaDeObjeto(widget.ruta) ? urlFirmada(widget.ruta) : null;
  }

  String get _nombreArchivo {
    final segmentos = widget.ruta.split('?').first.split('/');
    final nombre = segmentos.isEmpty ? '' : segmentos.last;
    return nombre.isEmpty ? 'Imagen' : nombre;
  }

  @override
  Widget build(BuildContext context) {
    final firma = _firma;
    if (firma == null) {
      return _tarjetaConNombre();
    }
    return FutureBuilder<String?>(
      future: firma,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const ImagenCargando(
            ancho: double.infinity,
            alto: double.infinity,
          );
        }
        final url = snapshot.data;
        if (url == null || snapshot.hasError) {
          return const ImagenNoDisponible();
        }
        return Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => const ImagenNoDisponible(),
        );
      },
    );
  }

  Widget _tarjetaConNombre() {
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
