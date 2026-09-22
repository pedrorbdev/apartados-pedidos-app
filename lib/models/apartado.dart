enum ApartadoEstado {
  activo('Activo'),
  retrasado('Retrasado'),
  liquidado('Liquidado');

  const ApartadoEstado(this.label);

  final String label;
}

class Apartado {
  final String id;
  final String cliente;
  final ApartadoEstado estado;
  final String creadoPor;
  final DateTime fechaCreacion;
  final DateTime vencimiento;
  final double total;
  final double saldo;

  const Apartado({
    required this.id,
    required this.cliente,
    required this.estado,
    required this.creadoPor,
    required this.fechaCreacion,
    required this.vencimiento,
    required this.total,
    required this.saldo,
  });
}
