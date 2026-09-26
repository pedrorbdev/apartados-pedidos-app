enum EstadoPedido { pendiente, retrasado, entregado, cancelado }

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
  });

  PedidoProducto copyWith({
    String? cliente,
    String? telefono,
    String? producto,
    DateTime? fechaSolicitada,
    EstadoPedido? estado,
    double? costo,
    double? anticipo,
    String? nota,
  }) {
    return PedidoProducto(
      id: id,
      cliente: cliente ?? this.cliente,
      producto: producto ?? this.producto,
      fechaSolicitada: fechaSolicitada ?? this.fechaSolicitada,
      usuarioCreador: usuarioCreador,
      estado: estado ?? this.estado,
      telefono: telefono ?? this.telefono,
      costo: costo ?? this.costo,
      anticipo: anticipo ?? this.anticipo,
      nota: nota ?? this.nota,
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

  double? get saldo {
    if (costo == null) return null;
    return costo! - (anticipo ?? 0);
  }
}
