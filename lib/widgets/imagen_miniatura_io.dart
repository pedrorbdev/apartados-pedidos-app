import 'dart:io';

import 'package:flutter/material.dart';

import '../data/imagen_firmada.dart';
import '../theme/app_colors.dart';
import 'imagen_cargando.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La miniatura de la tira de imágenes de referencia.
///
/// Una imagen guardada es una ruta de objeto y una recién tomada es una ruta de
/// la caché del teléfono: [esRutaDeObjeto] decide cuál de las dos se pinta. La
/// guardada no se pinta sola —el bucket es privado— así que pasa por
/// [urlFirmada], y por eso esto es `StatefulWidget` y no `StatelessWidget`.
///
/// El `errorBuilder` es el mismo para las dos, porque los modos de fallo son el
/// mismo —un archivo que ya no está, una ruta que no existe y una sesión que
/// caducó— y ninguno puede quedar como un error de Flutter sin manejar.
class ImagenMiniatura extends StatefulWidget {
  const ImagenMiniatura({
    super.key,
    required this.ruta,
    required this.alQuitar,
  });

  final String ruta;
  final VoidCallback alQuitar;

  @override
  State<ImagenMiniatura> createState() => _ImagenMiniaturaState();
}

class _ImagenMiniaturaState extends State<ImagenMiniatura> {
  /// `null` cuando la entrada es un archivo local: pintar un `File` es síncrono y
  /// no tiene por qué pasar por un `FutureBuilder`.
  Future<String?>? _firma;

  @override
  void initState() {
    super.initState();
    _firmar();
  }

  @override
  void didUpdateWidget(ImagenMiniatura anterior) {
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
    final firma = _firma;
    if (firma == null) {
      return Image.file(
        File(widget.ruta),
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        errorBuilder: (context, error, stack) =>
            const ImagenNoDisponible(color: AppColors.text),
      );
    }
    return FutureBuilder<String?>(
      future: firma,
      builder: (context, snapshot) {
        // `hasError` solo se distingue para que el `null` de una firma fallida
        // no se lea como "todavía no ha llegado".
        if (snapshot.connectionState != ConnectionState.done) {
          return const ImagenCargando();
        }
        final url = snapshot.data;
        if (url == null || snapshot.hasError) {
          return const ImagenNoDisponible(color: AppColors.text);
        }
        return Image.network(
          url,
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          cacheWidth: cacheWidth,
          errorBuilder: (context, error, stack) =>
              const ImagenNoDisponible(color: AppColors.text),
        );
      },
    );
  }

  Widget _botonQuitar() {
    return IconButton(
      onPressed: widget.alQuitar,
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
