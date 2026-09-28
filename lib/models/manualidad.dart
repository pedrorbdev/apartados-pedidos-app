import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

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
  final String telefono;
  final String especificaciones;
  final bool pagado;
  final List<String> imagenes;

  const Manualidad({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaEntrega,
    required this.estado,
    required this.creadoPor,
    required this.createdAt,
    this.costo,
    this.telefono = '',
    this.especificaciones = '',
    this.pagado = false,
    this.imagenes = const [],
  });
}
