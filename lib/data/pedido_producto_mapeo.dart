import '../models/abono.dart';
import '../models/pedido_producto.dart';
import 'reloj.dart';

/// Columnas de `abonos_pedidos` que hacen falta para armar el modelo.
/// `created_at` se pide solo para el desempate del orden, que hace Postgres, y
/// ese desempate funciona porque el default de la columna es
/// `clock_timestamp()` y no `now()`: `now()` es el inicio de la transacción, así
/// que los abonos de un mismo `INSERT` múltiple salían todos con el mismo
/// sello y el orden quedaba al arbitrio de la base.
const String columnasAbono = 'fecha, monto, created_at';

/// Embebido que trae los abonos anidados en la fila del pedido. El orden de
/// esos hijos lo fija la consulta, no Dart: `List.sort` no es estable y el
/// modelo `Abono` no guarda el `created_at` que desempata.
const String selectConAbonos = '*, abonos_pedidos($columnasAbono)';

/// Estados que admite la columna `estado`. `pagado` no está y no puede estar:
/// sale del saldo ([PedidoProducto.estaPagado]) y jamás se persiste.
const Map<String, EstadoPedido> _estados = {
  'pendiente': EstadoPedido.pendiente,
  'retrasado': EstadoPedido.retrasado,
  'entregado': EstadoPedido.entregado,
  'cancelado': EstadoPedido.cancelado,
};

/// `CHECK (estado IN (...))` de la tabla: los cuatro que se guardan.
const List<String> estadosCerrados = ['entregado', 'cancelado'];

/// Los que no están cerrados. El complemento de [estadosCerrados].
const List<String> estadosAbiertos = ['pendiente', 'retrasado'];

EstadoPedido estadoDesdeTexto(Object? valor) {
  final estado = _estados['$valor'];
  if (estado == null) {
    throw FormatException(
      'La columna estado trae un valor desconocido: $valor',
    );
  }
  return estado;
}

String textoDeEstado(EstadoPedido estado) => switch (estado) {
  EstadoPedido.pagado => throw StateError(
    'El estado Pagado se deriva del saldo y no se persiste',
  ),
  _ => estado.name,
};

/// `numeric` vuelve de PostgREST como `int` cuando llega sin decimales y como
/// `double` cuando los trae, así que hay que pasar por `num` y no por uno de
/// los dos. El redondeo a centavos es el mismo que usa el modelo.
double? leerMonto(Object? valor) => valor == null
    ? null
    : PedidoProducto.redondearMonto((valor as num).toDouble());

/// `timestamptz` llega con offset; la app trabaja en hora local y así los
/// mocks y la base se comparan igual.
///
/// Es el lector de los sellos con hora (`fecha_cierre`) y de los abonos. Las
/// fechas de solo día —la que el usuario captura— van por [diaDeZonaBase]:
/// ver [diaDeZonaBase] en `reloj.dart`.
DateTime leerFecha(Object? valor) => DateTime.parse(valor! as String).toLocal();

DateTime? leerFechaOpcional(Object? valor) =>
    valor == null ? null : DateTime.parse(valor as String).toLocal();

/// Arma los abonos embebidos. Vienen ordenados por `fecha ASC, created_at ASC`
/// desde la consulta y aquí solo se copian, en ese orden.
List<Abono> abonosDesdeFila(Object? filas) {
  if (filas is! List) return const [];
  return List.unmodifiable(
    filas.map((fila) {
      final abono = fila as Map<String, dynamic>;
      return Abono(
        fecha: leerFecha(abono['fecha']),
        monto: PedidoProducto.redondearMonto(
          (abono['monto'] as num).toDouble(),
        ),
      );
    }),
  );
}

/// Lo que sale de la base se pasa a local y se redondea a centavos, así el
/// modelo es indistinguible del que arma el formulario.
///
/// `fecha_solicitada` es día de calendario, no instante: se lee con
/// [diaDeZonaBase] para que el día que capturó un dispositivo lo vean igual
/// todos, aunque su reloj esté en otra zona.
PedidoProducto pedidoDesdeFila(Map<String, dynamic> fila) => PedidoProducto(
  id: fila['id'] as String,
  cliente: fila['cliente'] as String,
  producto: fila['producto'] as String,
  fechaSolicitada: diaDeZonaBase(fila['fecha_solicitada']),
  usuarioCreador: fila['usuario_creador'] as String,
  estado: estadoDesdeTexto(fila['estado']),
  telefono: fila['telefono'] as String?,
  costo: leerMonto(fila['costo']),
  anticipo: leerMonto(fila['anticipo']),
  nota: fila['nota'] as String?,
  fechaCierre: leerFechaOpcional(fila['fecha_cierre']),
  abonos: abonosDesdeFila(fila['abonos_pedidos']),
);

/// `id` no viaja: en un alta lo pone `gen_random_uuid()` y en una edición
/// viaja en el `WHERE`, no en el cuerpo. `costo` y `anticipo` nulos se mandan
/// nulos porque `numeric` sin valor es "no hay tope de abono", no cero.
Map<String, dynamic> filaDesdePedido(PedidoProducto pedido) => {
  'cliente': pedido.cliente,
  'producto': pedido.producto,
  'fecha_solicitada': diaAZonaBaseIso(pedido.fechaSolicitada),
  'usuario_creador': pedido.usuarioCreador,
  'estado': textoDeEstado(pedido.estado),
  'telefono': pedido.telefono,
  'costo': pedido.costo,
  'anticipo': pedido.anticipo,
  'nota': pedido.nota,
  'fecha_cierre': pedido.fechaCierre?.toUtc().toIso8601String(),
};

/// Filas hijas de un alta o una edición: el modelo `Abono` no tiene id, así que
/// la escritura es borrar todas las del pedido y reinsertar las que haya.
///
/// No manda `created_at`: lo pone el default de la columna, que es
/// `clock_timestamp()`. Es lo que permite que dos abonos de la misma fecha
/// regresen en el orden en que se insertaron.
List<Map<String, dynamic>> filasDesdeAbonos(PedidoProducto pedido) => [
  for (final abono in pedido.abonos)
    {
      'pedido_id': pedido.id,
      'fecha': abono.fecha.toUtc().toIso8601String(),
      'monto': abono.monto,
    },
];
