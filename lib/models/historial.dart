/// Días que un registro cerrado permanece en el historial antes de la purga.
const int diasEnHistorial = 21;

/// `true` cuando pasaron más de [diasEnHistorial] días desde [fechaCierre].
/// Un cierre nulo nunca vence: es un dato incompleto, no una orden de borrado.
bool vencidoEnHistorial(DateTime? fechaCierre, DateTime ahora) {
  if (fechaCierre == null) return false;
  return ahora.isAfter(fechaCierre.add(const Duration(days: diasEnHistorial)));
}

/// Elimina de [registros] los que llevan más de [diasEnHistorial] días en el
/// historial. [fechaCierreDe] lee el sello de cada registro y [ahora] es
/// inyectable para las pruebas.
void depurarHistorial<T>(
  List<T> registros,
  DateTime? Function(T registro) fechaCierreDe, {
  DateTime? ahora,
}) {
  final momento = ahora ?? DateTime.now();
  registros.removeWhere((r) => vencidoEnHistorial(fechaCierreDe(r), momento));
}
