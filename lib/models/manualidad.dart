import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'abono.dart';
import 'producto_manualidad.dart';

enum EstadoManualidad { pendiente, completado, entregado, retrasado, cancelado }

const Object _sinCambio = Object();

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
<<<<<<< HEAD
  final double? anticipo;
=======
  final double? costo;
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  final String telefono;
  final String especificaciones;
  final bool pagado;
  final List<String> imagenes;
<<<<<<< HEAD
  final List<ProductoManualidad> productos;
  final List<Abono> abonos;
=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48

  const Manualidad({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaEntrega,
    required this.estado,
    required this.creadoPor,
    required this.createdAt,
<<<<<<< HEAD
    this.anticipo,
=======
    this.costo,
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
    this.telefono = '',
    this.especificaciones = '',
    this.pagado = false,
    this.imagenes = const [],
<<<<<<< HEAD
    this.productos = const [],
    this.abonos = const [],
=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  });

  Manualidad copyWith({
    String? cliente,
    String? telefono,
    String? producto,
    DateTime? fechaEntrega,
    EstadoManualidad? estado,
    Object? anticipo = _sinCambio,
    bool? pagado,
    List<String>? imagenes,
    List<ProductoManualidad>? productos,
    List<Abono>? abonos,
  }) {
    return Manualidad(
      id: id,
      cliente: cliente ?? this.cliente,
      producto: producto ?? this.producto,
      fechaEntrega: fechaEntrega ?? this.fechaEntrega,
      estado: estado ?? this.estado,
      creadoPor: creadoPor,
      createdAt: createdAt,
      telefono: telefono ?? this.telefono,
      especificaciones: especificaciones,
      anticipo: anticipo == _sinCambio ? this.anticipo : anticipo as double?,
      pagado: pagado ?? this.pagado,
      imagenes: imagenes ?? this.imagenes,
      productos: productos ?? this.productos,
      abonos: abonos ?? this.abonos,
    );
  }

  // El costo ya no se guarda: se deriva de los productos.
  double? get costo => totalProductos(productos);

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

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

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  double get totalPagado => (anticipo ?? 0) + totalAbonado;

  // null cuando ningún producto define costo: no hay saldo ni tope.
  double? get saldo {
    final costoTotal = costo;
    if (costoTotal == null) {
      return null;
    }
    return redondearMonto(costoTotal - totalPagado);
  }

  // 0 cuando el trabajo está pagado o el saldo ya está cubierto;
  // null cuando no hay costo definido, en cuyo caso no hay tope.
  double? get topeAbono {
    if (pagado) {
      return 0;
    }
    final saldoActual = saldo;
    if (saldoActual == null) {
      return null;
    }
    return saldoActual > 0 ? saldoActual : 0;
  }

  // Estado terminal: no admite cambios de estado ni abonos.
  bool get esCerrado =>
      estado == EstadoManualidad.entregado ||
      estado == EstadoManualidad.cancelado;

  // El README define Retrasado como automático al superar la fecha de entrega.
  bool get esPendienteVencido {
    if (estado != EstadoManualidad.pendiente) {
      return false;
    }
    final limite = DateTime(
      fechaEntrega.year,
      fechaEntrega.month,
      fechaEntrega.day,
    );
    return DateTime.now().isAfter(limite);
  }

  EstadoManualidad get estadoEfectivo =>
      esPendienteVencido ? EstadoManualidad.retrasado : estado;
}
