import 'package:flutter/material.dart';

import '../data/imagen_firmada.dart';
import '../theme/app_colors.dart';
import 'imagen_cargando.dart';
import 'imagen_no_disponible.dart';
import 'ruta_imagen.dart';

/// La miniatura de la tira de imágenes de referencia, en web.
///
/// **Web también firma.** `createSignedUrl` es HTTP y no necesita `dart:io`, así
/// que este archivo deja de ser un stub para las rutas de objeto: firma igual y
/// pinta con `Image.network`. Lo único que web no puede es pintar una ruta
/// local —no hay `File`— y ahí sigue mostrando la tarjeta con el nombre del
/// archivo, que es lo que hacía hasta ahora.
///
/// El `errorBuilder` es el mismo en las tres ramas porque los modos de fallo son
/// el mismo: un archivo que ya no está, una ruta que no existe en el bucket y una
/// sesión que caducó con la app abierta.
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
  /// `null` cuando la entrada es un archivo local, que en web no se puede pintar.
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

  String get _nombreArchivo {
    final segmentos = widget.ruta.split('?').first.split('/');
    final nombre = segmentos.isEmpty ? '' : segmentos.last;
    return nombre.isEmpty ? 'Imagen' : nombre;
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
      return _tarjetaConNombre();
    }
    return FutureBuilder<String?>(
      future: firma,
      builder: (context, snapshot) {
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
