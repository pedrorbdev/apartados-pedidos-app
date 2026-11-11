import 'package:flutter/material.dart';

import '../data/reloj.dart';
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

  Color get color => AppColors.alert;

  /// Entregado y Cancelado cierran el pedido y lo mandan al historial: no se
  /// ofrecen como filtro en el listado principal porque ahí siempre
  /// devolverían una lista vacía.
  bool get esTerminal =>
      this == EstadoPedido.entregado || this == EstadoPedido.cancelado;
}

const Object _sinCambio = Object();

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

  /// Versión de la fila para el last-write-wins de la sincronización (SPEC 27).
  /// La estampa el repositorio local-first en cada alta y edición —nunca el
  /// formulario— y es la misma que viaja a Supabase en `actualizado_en`. Nula
  /// solo en un modelo que todavía no pasó por un repositorio.
  final DateTime? actualizadoEn;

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
    this.actualizadoEn,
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
    Object? actualizadoEn = _sinCambio,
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
      actualizadoEn: actualizadoEn == _sinCambio
          ? this.actualizadoEn
          : actualizadoEn as DateTime?,
    );
  }

  bool get esCerrado =>
      estado == EstadoPedido.entregado || estado == EstadoPedido.cancelado;

  // Vencido = el día de entrega ya pasó. El día en curso no cuenta: el pedido
  // hecho para hoy es Pendiente durante todo hoy y pasa a Retrasado recién
  // mañana. La comparación es por día de calendario y por el reloj de la zona
  // compartida, no por el del dispositivo (ver `reloj.dart`).
  bool get esPendienteVencido {
    if (estado != EstadoPedido.pendiente) return false;
    return esDiaAnterior(fechaSolicitada, ahoraEnZonaBase());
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
}
