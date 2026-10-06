import 'package:flutter/material.dart';

class ImagenNoDisponible extends StatelessWidget {
  const ImagenNoDisponible({super.key, this.color = Colors.white70});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: color,
            ),
            const SizedBox(height: 8),
            Text(
              'No se pudo cargar la imagen',
              textAlign: TextAlign.center,
              style: TextStyle(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
