import 'abono.dart';

enum EstadoPedido { pendiente, retrasado, entregado, cancelado }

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
      anticipo: anticipo == _sinCambio
          ? this.anticipo
          : anticipo as double?,
      nota: nota == _sinCambio ? this.nota : nota as String?,
      abonos: abonos ?? this.abonos,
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

  EstadoPedido get estadoEfectivo =>
      esPendienteVencido ? EstadoPedido.retrasado : estado;

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  double get totalPagado => (anticipo ?? 0) + totalAbonado;

  double? get saldo {
    final costoTotal = costo;
    if (costoTotal == null) return null;
    return redondearMonto(costoTotal - totalPagado);
  }

  bool get saldoNegativo => (saldo ?? 0) < 0;

  double? get topeAbono {
    final saldoActual = saldo;
    if (saldoActual == null) return null;
    return saldoActual > 0 ? saldoActual : 0;
  }

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;
}
