import 'dart:io';

import 'package:flutter/material.dart';

import '../data/imagen_firmada.dart';
import 'imagen_cargando.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La imagen entera, que es lo único que el visor necesita pintar.
///
/// Va separada por plataforma igual que `ImagenMiniatura` para que `dart:io`
/// nunca llegue al build web. Aquí sí se decodifica a resolución completa: a
/// diferencia de la miniatura, este tamaño es el que se quiere ver.
///
/// [esRutaDeObjeto] es el mismo predicado que usa la miniatura: un trabajo que
/// viene de la base trae rutas de objeto y uno que se está capturando trae rutas
/// de archivo. Las primeras se pintan con la URL firmada.
class ImagenCompleta extends StatefulWidget {
  const ImagenCompleta({super.key, required this.ruta});

  final String ruta;

  @override
  State<ImagenCompleta> createState() => _ImagenCompletaState();
}

class _ImagenCompletaState extends State<ImagenCompleta> {
  /// `null` cuando la entrada es un archivo local: pintar un `File` es síncrono y
  /// no tiene por qué pasar por un `FutureBuilder`.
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

  @override
  Widget build(BuildContext context) {
    final firma = _firma;
    if (firma == null) {
      return Image.file(
        File(widget.ruta),
        fit: BoxFit.contain,
        // Las rutas son de la caché temporal: una imagen puede ya no estar.
        errorBuilder: (context, error, stack) => const ImagenNoDisponible(),
      );
    }
    return FutureBuilder<String?>(
      future: firma,
      builder: (context, snapshot) {
        // La caja de espera va sin tamaño a propósito: el visor le pasa un
        // `SizedBox.expand` y lo que se quiere es que el hueco se vea entero
        // mientras llega la firma, no una casilla en una esquina.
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
          // Una ruta guardada puede desaparecer —y con el bucket privado también
          // una sesión caducada devuelve 401—, y el archivo de la caché también.
          errorBuilder: (context, error, stack) => const ImagenNoDisponible(),
        );
      },
    );
  }
}
