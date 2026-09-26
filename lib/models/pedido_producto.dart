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

  double? get saldo {
    if (costo == null) return null;
    return costo! - (anticipo ?? 0);
  }
}
