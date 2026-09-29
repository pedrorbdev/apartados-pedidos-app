class ProductoApartado {
  final String nombre;
  final double costo;
  final String nota;

  const ProductoApartado({
    required this.nombre,
    required this.costo,
    this.nota = '',
  });
}
