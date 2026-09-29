import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'producto_manualidad.dart';

enum EstadoManualidad { pendiente, completado, entregado, retrasado, cancelado }

extension EstadoManualidadLabel on EstadoManualidad {
  String get label {
    switch (this) {
      case EstadoManualidad.pendiente:
        return 'Pendiente';
      case EstadoManualidad.completado:
        return 'Completado';
      case EstadoManualidad.entregado:
        return 'Entregado';
      case EstadoManualidad.retrasado:
        return 'Retrasado';
      case EstadoManualidad.cancelado:
        return 'Cancelado';
    }
  }

  Color get color {
    switch (this) {
      case EstadoManualidad.pendiente:
        return AppColors.secondary;
      case EstadoManualidad.completado:
        return AppColors.primary;
      case EstadoManualidad.entregado:
        return AppColors.text;
      case EstadoManualidad.retrasado:
      case EstadoManualidad.cancelado:
        return AppColors.alert;
    }
  }
}

class Manualidad {
  final String id;
  final String cliente;
  final String producto;
  final DateTime fechaEntrega;
  final EstadoManualidad estado;
  final String creadoPor;
  final DateTime createdAt;
  final double? costo;
  final double? anticipo;
  final String telefono;
  final String especificaciones;
  final bool pagado;
  final List<String> imagenes;
  final List<ProductoManualidad> productos;

  const Manualidad({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaEntrega,
    required this.estado,
    required this.creadoPor,
    required this.createdAt,
    this.costo,
    this.anticipo,
    this.telefono = '',
    this.especificaciones = '',
    this.pagado = false,
    this.imagenes = const [],
    this.productos = const [],
  });

  static double? totalProductos(List<ProductoManualidad> productos) {
    if (productos.every((producto) => producto.costo == null)) {
      return null;
    }
    final suma = productos.fold<double>(0, (acc, p) => acc + (p.costo ?? 0));
    return (suma * 100).roundToDouble() / 100;
  }

  static String resumenProductos(List<ProductoManualidad> productos) {
    if (productos.isEmpty) {
      return '';
    }
    if (productos.length == 1) {
      return productos.first.nombre;
    }
    return '${productos.first.nombre} y ${productos.length - 1} más';
  }
}
