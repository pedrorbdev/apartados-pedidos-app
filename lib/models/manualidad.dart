import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'abono.dart';
import 'producto_manualidad.dart';

enum EstadoManualidad {
  pendiente,
  completado,
  pagado,
  retrasado,
  entregado,
  cancelado,
}

const Object _sinCambio = Object();

extension EstadoManualidadLabel on EstadoManualidad {
  String get label {
    switch (this) {
      case EstadoManualidad.pendiente:
        return 'Pendiente';
      case EstadoManualidad.completado:
        return 'Completado';
      case EstadoManualidad.pagado:
        return 'Pagado';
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
      case EstadoManualidad.pagado:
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
  final String? telefono;
  final String producto;
  final DateTime fechaEntrega;
  final EstadoManualidad estado;
  final String creadoPor;
  final DateTime createdAt;
  final double? anticipo;
  final bool? pagado;
  final List<String>? imagenes;
  final List<ProductoManualidad>? productos;
  final List<Abono> abonos;

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el trabajo
  /// está abierto. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  const Manualidad({
    required this.id,
    required this.cliente,
    this.telefono,
    required this.producto,
    required this.fechaEntrega,
    required this.estado,
    required this.creadoPor,
    required this.createdAt,
    this.anticipo,
    this.pagado,
    this.imagenes,
    this.productos,
    this.abonos = const [],
    this.fechaCierre,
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
    Object? fechaCierre = _sinCambio,
  }) {
    return Manualidad(
      id: id,
      cliente: cliente ?? this.cliente,
      telefono: telefono ?? this.telefono,
      producto: producto ?? this.producto,
      fechaEntrega: fechaEntrega ?? this.fechaEntrega,
      estado: estado ?? this.estado,
      creadoPor: creadoPor,
      createdAt: createdAt,
      anticipo: anticipo == _sinCambio ? this.anticipo : anticipo as double?,
      pagado: pagado ?? this.pagado,
      imagenes: imagenes ?? this.imagenes,
      productos: productos ?? this.productos,
      abonos: abonos ?? this.abonos,
      fechaCierre: fechaCierre == _sinCambio
          ? this.fechaCierre
          : fechaCierre as DateTime?,
    );
  }

  // El costo ya no se guarda: se deriva de los productos.
  double? get costoCalculado => totalProductos(productos);

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

  static double? totalProductos(List<ProductoManualidad>? productos) {
    if (productos == null ||
        productos.every((producto) => producto.costo == null)) {
      return null;
    }
    final suma = productos.fold<double>(0, (acc, p) => acc + (p.costo ?? 0));
    return (suma * 100).roundToDouble() / 100;
  }

  static String resumenProductos(List<ProductoManualidad>? productos) {
    if (productos == null || productos.isEmpty) {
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
    final costoTotal = costoCalculado;
    if (costoTotal == null) {
      return null;
    }
    // Un trabajo marcado como pagado está liquidado por fuera del registro:
    // el anticipo no aplica y no queda nada por cobrar.
    if (pagado ?? false) {
      return 0;
    }
    return redondearMonto(costoTotal - totalPagado);
  }

  // 0 cuando el trabajo está pagado o el saldo ya está cubierto;
  // null cuando no hay costo definido, en cuyo caso no hay tope.
  double? get topeAbono {
    if (pagado ?? false) {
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

  // El estado Pagado nunca se guarda en el campo `estado`: se deriva del saldo
  // para que volver atrás sea automático (borrar un abono, subir el costo de un
  // producto o destapar la fecha de entrega devuelven el trabajo a su estado)
  // y para que no pueda quedar pegado en el registro. El switch manual de
  // `pagado` también cuenta: al estar encendido `saldo` ya devuelve 0.
  bool get estaPagado {
    final saldoActual = saldo;
    return !esCerrado && saldoActual != null && saldoActual <= 0;
  }

  // Cerrado > Completado > Pagado > Retrasado > estado.
  // Completado le gana a Pagado por la misma razón que le gana a Retrasado: si
  // la producción terminó, que el dinero ya haya entrado o no deja de importar.
  EstadoManualidad get estadoEfectivo {
    if (esCerrado) return estado;
    if (estado == EstadoManualidad.completado) return estado;
    if (estaPagado) return EstadoManualidad.pagado;
    return esPendienteVencido ? EstadoManualidad.retrasado : estado;
  }
}
