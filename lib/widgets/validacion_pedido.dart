import '../models/pedido_producto.dart';

String? validarObligatorio(String? valor) {
  if (valor == null || valor.trim().isEmpty) {
    return 'Este campo es obligatorio';
  }
  return null;
}

final _patronTelefono = RegExp(r"^\+?[\d ().-]*\d[\d ().-]*$");

String? validarTelefono(String? valor) {
  final texto = valor?.trim() ?? '';
  if (texto.isEmpty) {
    return 'Este campo es obligatorio';
  }
  if (!_patronTelefono.hasMatch(texto)) {
    return 'Usa solo números, +, espacios, guiones, puntos o paréntesis';
  }
  if (texto.replaceAll(RegExp(r'\D'), '').length < 10) {
    return 'El teléfono debe tener al menos 10 dígitos';
  }
  return null;
}

double? parseMonto(String? valor) {
  final texto = valor?.trim() ?? '';
  if (texto.isEmpty) return null;
  return double.tryParse(_normalizarMonto(texto));
}

String _normalizarMonto(String texto) {
  final conPunto = texto.contains('.');
  final conComa = texto.contains(',');
  if (conPunto && conComa) {
    return texto.replaceAll(',', '');
  }
  if (conComa) {
    final decimales = texto.split(',').last;
    if (!conPunto && decimales.length <= 2) {
      return texto.replaceFirst(',', '.');
    }
    return texto.replaceAll(',', '');
  }
  return texto;
}

String? validarMontoOpcional(String? valor) {
  if (valor == null || valor.trim().isEmpty) {
    return null;
  }
  return _validarMontoRango(valor, minimo: 0, minimoTexto: '0');
}

String? validarMontoPositivo(String? valor) {
  if (valor == null || valor.trim().isEmpty) {
    return 'Este campo es obligatorio';
  }
  return _validarMontoRango(valor, minimo: 0, minimoTexto: '0', estricto: true);
}

String? _validarMontoRango(
  String valor, {
  required double minimo,
  required String minimoTexto,
  bool estricto = false,
}) {
  final monto = parseMonto(valor);
  if (monto == null) {
    return 'Ingresa un número válido, por ejemplo 1500.50';
  }
  if (monto.isNaN || monto.isInfinite) {
    return 'El monto es demasiado grande';
  }
  final fueraDeRango = estricto ? monto <= minimo : monto < minimo;
  if (fueraDeRango) {
    return estricto
        ? 'Debe ser mayor a $minimoTexto'
        : 'Debe ser mayor o igual a $minimoTexto';
  }
  return null;
}

String? validarCostoSinSaldoNegativo({
  required String? valorCosto,
  required String? valorAnticipo,
  required double totalAbonado,
}) {
  final errorMonto = validarMontoOpcional(valorCosto);
  if (errorMonto != null) {
    return errorMonto;
  }
  final desglose = _pagoContraCosto(
    valorCosto: valorCosto,
    valorAnticipo: valorAnticipo,
    totalAbonado: totalAbonado,
  );
  if (desglose == null) {
    return null;
  }
  return 'El costo no puede ser menor a lo ya pagado '
      '(${formatearMonto(desglose.pagado)}), el saldo quedaría negativo';
}

String? validarAnticipoSinSaldoNegativo({
  required String? valorCosto,
  required String? valorAnticipo,
  required double totalAbonado,
}) {
  final errorMonto = validarMontoOpcional(valorAnticipo);
  if (errorMonto != null) {
    return errorMonto;
  }
  final desglose = _pagoContraCosto(
    valorCosto: valorCosto,
    valorAnticipo: valorAnticipo,
    totalAbonado: totalAbonado,
  );
  if (desglose == null) {
    return null;
  }
  if (totalAbonado > 0) {
    return 'El anticipo y los abonos no pueden superar el costo '
        '(${formatearMonto(desglose.costo)})';
  }
  return 'El anticipo no puede superar el costo '
      '(${formatearMonto(desglose.costo)})';
}

class _PagoContraCosto {
  const _PagoContraCosto({required this.costo, required this.pagado});

  final double costo;
  final double pagado;
}

_PagoContraCosto? _pagoContraCosto({
  required String? valorCosto,
  required String? valorAnticipo,
  required double totalAbonado,
}) {
  final costo = parseMonto(valorCosto);
  if (costo == null) {
    return null;
  }
  final pagado = PedidoProducto.redondearMonto(
    (parseMonto(valorAnticipo) ?? 0) + totalAbonado,
  );
  if (PedidoProducto.redondearMonto(costo - pagado) >= 0) {
    return null;
  }
  return _PagoContraCosto(costo: costo, pagado: pagado);
}

String? validarAbonoContrahSaldo({
  required String? valorMonto,
  required double? saldoDisponible,
}) {
  final errorMonto = validarMontoPositivo(valorMonto);
  if (errorMonto != null) {
    return errorMonto;
  }
  if (saldoDisponible == null) {
    return null;
  }
  final saldo = PedidoProducto.redondearMonto(saldoDisponible);
  final monto = PedidoProducto.redondearMonto(parseMonto(valorMonto) ?? 0);
  if (monto > saldo) {
    if (saldo <= 0) {
      return 'Este pedido ya no admite abonos, su saldo está cubierto';
    }
    return 'El abono no puede ser mayor al saldo pendiente '
        '(${formatearMonto(saldo)})';
  }
  return null;
}

/// Un abono se registra hoy o después: una fecha anterior es un pago que la
/// app no puede respaldar.
///
/// La comparación es **por día del calendario**, no por instante: `showDatePicker`
/// devuelve la fecha a medianoche, así que comparar contra `DateTime.now()` tal
/// cual rechazaría el abono de *hoy* en cuanto pasara de las 00:00. Por eso los
/// dos operandos se recortan a su día antes de ordenarse.
///
/// [ahora] es inyectable para las pruebas, igual que en `depurarHistorial`.
String? validarAbonoFechaNoPasada(DateTime fecha, {DateTime? ahora}) {
  final hoy = ahora ?? DateTime.now();
  final piso = DateTime(hoy.year, hoy.month, hoy.day);
  final dia = DateTime(fecha.year, fecha.month, fecha.day);
  if (dia.isBefore(piso)) {
    return 'La fecha del abono no puede ser anterior a hoy';
  }
  return null;
}

String formatearMonto(double monto) => '\$${monto.toStringAsFixed(2)}';

String formatearFecha(DateTime fecha) {
  final d = fecha.day.toString().padLeft(2, '0');
  final m = fecha.month.toString().padLeft(2, '0');
  return '$d/$m/${fecha.year}';
}
