import 'package:flutter/material.dart';

/// Paleta de la app.
///
/// El rol de cada token importa tanto como su valor: [surface] es el fondo de
/// las pantallas y nada más, así que cualquier relleno *dentro* de una tarjeta
/// blanca usa [superficieSuave]. Confundir los dos deja un elemento invisible.
class AppColors {
  /// Ciruela. AppBar, FAB y acciones principales.
  static const Color primary = Color(0xFF4A154B);

  /// Teal. Bordes, iconos de campo, nombre del cliente y chip de filtro activo.
  static const Color secondary = Color(0xFF00695C);

  /// Fondo de pantalla y de las barras de filtro fijadas.
  static const Color surface = Color(0xFFFFFFFF);

  /// Relleno suave dentro de una superficie blanca: campos, filas de totales,
  /// marcadores de imagen.
  static const Color superficieSuave = Color(0xFFE0F2F1);

  /// Carmesí. Badges de estado, validaciones y acciones destructivas.
  static const Color alert = Color(0xFFC2185B);

  /// Gris azulado. Cuerpo de texto.
  static const Color text = Color(0xFF37474F);
}