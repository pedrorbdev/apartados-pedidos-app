import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'abono.dart';

enum EstadoPedido { pendiente, pagado, retrasado, entregado, cancelado }

extension EstadoPedidoLabel on EstadoPedido {
  String get label => switch (this) {
    EstadoPedido.pendiente => 'Pendiente',
    EstadoPedido.pagado => 'Pagado',
    EstadoPedido.retrasado => 'Retrasado',
    EstadoPedido.entregado => 'Entregado',
    EstadoPedido.cancelado => 'Cancelado',
  };

  Color get color => switch (this) {
    EstadoPedido.pendiente => AppColors.secondary,
    EstadoPedido.pagado => AppColors.primary,
    EstadoPedido.retrasado => AppColors.alert,
    EstadoPedido.entregado => AppColors.text,
    EstadoPedido.cancelado => AppColors.alert,
  };
}

const Object _sinCambio = Object();

/// Días que un pedido cerrado permanece en el historial antes de la purga.
const int diasEnHistorial = 21;

class PedidoProducto {
  final String id;
  final String cliente;
  final String producto;
  final DateTime fechaSolicitada;
  final String usuarioCreador;
  final EstadoPedido estado;
  final String? telefono;
  final double? costo;
  final double? anticipo;
  final String? nota;
  final List<Abono> abonos;

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el pedido
  /// está abierto. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  const PedidoProducto({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaSolicitada,
    required this.usuarioCreador,
    required this.estado,
    this.telefono,
    this.costo,
    this.anticipo,
    this.nota,
    this.abonos = const [],
    this.fechaCierre,
  });

  PedidoProducto copyWith({
    String? cliente,
    Object? telefono = _sinCambio,
    String? producto,
    DateTime? fechaSolicitada,
    EstadoPedido? estado,
    Object? costo = _sinCambio,
    Object? anticipo = _sinCambio,
    Object? nota = _sinCambio,
    List<Abono>? abonos,
    Object? fechaCierre = _sinCambio,
  }) {
    return PedidoProducto(
      id: id,
      cliente: cliente ?? this.cliente,
      producto: producto ?? this.producto,
      fechaSolicitada: fechaSolicitada ?? this.fechaSolicitada,
      usuarioCreador: usuarioCreador,
      estado: estado ?? this.estado,
      telefono: telefono == _sinCambio ? this.telefono : telefono as String?,
      costo: costo == _sinCambio ? this.costo : costo as double?,
      anticipo: anticipo == _sinCambio ? this.anticipo : anticipo as double?,
      nota: nota == _sinCambio ? this.nota : nota as String?,
      abonos: abonos ?? this.abonos,
      fechaCierre: fechaCierre == _sinCambio
          ? this.fechaCierre
          : fechaCierre as DateTime?,
    );
  }

  bool get esCerrado =>
      estado == EstadoPedido.entregado || estado == EstadoPedido.cancelado;

  bool get esPendienteVencido {
    if (estado != EstadoPedido.pendiente) return false;
    final limite = DateTime(
      fechaSolicitada.year,
      fechaSolicitada.month,
      fechaSolicitada.day,
    );
    return DateTime.now().isAfter(limite);
  }

  EstadoPedido get estadoEfectivo {
    if (esCerrado) return estado;
    if (estaPagado) return EstadoPedido.pagado;
    return esPendienteVencido ? EstadoPedido.retrasado : estado;
  }

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  double get totalPagado => (anticipo ?? 0) + totalAbonado;

  double? get saldo {
    final costoTotal = costo;
    if (costoTotal == null) return null;
    return redondearMonto(costoTotal - totalPagado);
  }

  bool get saldoNegativo => (saldo ?? 0) < 0;

  // El estado Pagado nunca se guarda en el campo `estado`: se deriva del saldo
  // para que volver atrás sea automático (borrar un abono o subir el costo
  // devuelve el pedido a Pendiente/Retrasado) y para que no pueda quedar
  // pegado en el registro.
  bool get estaPagado {
    final saldoActual = saldo;
    return !esCerrado && saldoActual != null && saldoActual <= 0;
  }

  double? get topeAbono {
    final saldoActual = saldo;
    if (saldoActual == null) return null;
    return saldoActual > 0 ? saldoActual : 0;
  }

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

  /// `true` cuando pasaron más de [diasEnHistorial] días desde el cierre.
  /// Un cierre nulo nunca vence.
  bool vencidoEnHistorial(DateTime ahora) {
    final cierre = fechaCierre;
    if (cierre == null) return false;
    return ahora.isAfter(cierre.add(const Duration(days: diasEnHistorial)));
  }
}

/// Elimina de [registros] los cerrados que llevan más de 21 días en el
/// historial. [ahora] es inyectable para las pruebas.
void depurarHistorial(List<PedidoProducto> registros, {DateTime? ahora}) {
  final momento = ahora ?? DateTime.now();
  registros.removeWhere((p) => p.vencidoEnHistorial(momento));
}
