import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/apartado.dart';
import '../models/producto_apartado.dart';
import '../theme/app_colors.dart';
import '../widgets/validacion_pedido.dart';

/// Detalle de solo lectura de un apartado del historial. Replica la estructura
/// visual del detalle editable sin `Form`, sin `ConfirmarSalida` y sin ningún
/// control: el historial es inmutable y su única salida es la purga.
///
/// Las cards son copias privadas de las del detalle editable, como decidieron
/// SPEC 09, SPEC 11, SPEC 12, SPEC 13 y SPEC 14. Si el copy se desincroniza se
/// corrige aquí sin tocar la pantalla editable.
class ApartadoHistorialDetalleScreen extends StatelessWidget {
  const ApartadoHistorialDetalleScreen({super.key, required this.apartado});

  final Apartado apartado;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del historial'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _EstadoBadge(
                texto: apartado.etiquetaHistorial,
                color: apartado.colorHistorial,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CabeceraCard(apartado: apartado),
            const SizedBox(height: 16),
            _ResumenFinancieroCard(apartado: apartado),
            const SizedBox(height: 16),
            _AbonosCard(abonos: apartado.abonos),
            const SizedBox(height: 16),
            _ProductosCard(productos: apartado.productos),
          ],
        ),
      ),
    );
  }
}

class _CabeceraCard extends StatelessWidget {
  const _CabeceraCard({required this.apartado});

  final Apartado apartado;

  @override
  Widget build(BuildContext context) {
    final sinTelefono = apartado.telefono.trim().isEmpty;
    final cierre = apartado.fechaCierre;
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              apartado.cliente,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              apartado.resumenProductos,
              style: const TextStyle(color: AppColors.text),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.phone_outlined,
                  size: 16,
                  color: AppColors.text,
                ),
                const SizedBox(width: 4),
                Text(
                  sinTelefono ? 'Sin teléfono' : apartado.telefono,
                  style: TextStyle(
                    color: sinTelefono
                        ? AppColors.text.withValues(alpha: 0.6)
                        : AppColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Vencimiento: ${formatearFecha(apartado.vencimiento)}',
              style: const TextStyle(color: AppColors.text),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 16,
                  color: AppColors.text,
                ),
                const SizedBox(width: 4),
                Text(
                  'Registrado por: ${apartado.creadoPor}',
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${apartado.id} · '
              'Creado el ${formatearFecha(apartado.fechaCreacion)}',
              style: TextStyle(
                color: AppColors.text.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              cierre == null
                  ? 'Sin fecha de cierre'
                  : 'Cerrado el ${formatearFecha(cierre)}',
              style: TextStyle(
                color: AppColors.text.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.apartado});

  final Apartado apartado;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Resumen financiero',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            _FilaResumen(
              etiqueta: 'Total',
              valor: formatearMonto(apartado.total),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(apartado.totalAbonado),
            ),
            // En el historial el saldo siempre es 0, así que el rótulo nunca
            // es "Saldo pendiente".
            _FilaResumen(
              etiqueta: 'Estado de cuenta',
              valor: formatearMonto(apartado.saldo),
              destacado: true,
              color: AppColors.primary,
            ),
            const SizedBox(height: 8),
            const _AvisoResumen(
              texto: 'El apartado quedó saldado.',
              color: AppColors.primary,
              icono: Icons.check_circle_outline,
            ),
          ],
        ),
      ),
    );
  }
}

class _AvisoResumen extends StatelessWidget {
  const _AvisoResumen({
    required this.texto,
    this.color = AppColors.alert,
    this.icono = Icons.warning_amber_rounded,
  });

  final String texto;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaResumen extends StatelessWidget {
  const _FilaResumen({
    required this.etiqueta,
    required this.valor,
    this.destacado = false,
    this.color,
  });

  final String etiqueta;
  final String valor;
  final bool destacado;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            etiqueta,
            style: TextStyle(
              color: AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: color ?? AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
              fontSize: destacado ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _AbonosCard extends StatelessWidget {
  const _AbonosCard({required this.abonos});

  final List<Abono> abonos;

  @override
  Widget build(BuildContext context) {
    final ordenados = [...abonos]..sort((a, b) => b.fecha.compareTo(a.fecha));
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Abonos (${ordenados.length})',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (ordenados.isEmpty)
              const Text(
                'Sin abonos registrados',
                style: TextStyle(color: AppColors.text),
              )
            else
              for (final abono in ordenados) _FilaAbono(abono: abono),
          ],
        ),
      ),
    );
  }
}

class _FilaAbono extends StatelessWidget {
  const _FilaAbono({required this.abono});

  final Abono abono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 16,
                color: AppColors.text,
              ),
              const SizedBox(width: 4),
              Text(
                formatearFecha(abono.fecha),
                style: const TextStyle(color: AppColors.text),
              ),
            ],
          ),
          Text(
            formatearMonto(abono.monto),
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Los productos son la diferencia de fondo con el historial de pedidos: el
/// total de un apartado es la suma de estas filas, así que sin ellas el
/// resumen financiero no se puede auditar.
class _ProductosCard extends StatelessWidget {
  const _ProductosCard({required this.productos});

  final List<ProductoApartado> productos;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Productos (${productos.length})',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (productos.isEmpty)
              const Text(
                'Sin productos registrados',
                style: TextStyle(color: AppColors.text),
              )
            else
              for (final producto in productos)
                _FilaProducto(producto: producto),
          ],
        ),
      ),
    );
  }
}

class _FilaProducto extends StatelessWidget {
  const _FilaProducto({required this.producto});

  final ProductoApartado producto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  producto.nombre,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (producto.nota.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    producto.nota,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.text.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              formatearMonto(producto.costo),
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.texto, required this.color});

  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
