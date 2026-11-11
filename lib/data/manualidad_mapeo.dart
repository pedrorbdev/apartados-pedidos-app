import '../models/abono.dart';
import '../models/manualidad.dart';
import '../models/producto_manualidad.dart';
import '../widgets/ruta_imagen.dart';
import 'reloj.dart';

/// Columnas de `manualidades` que hacen falta para armar el modelo.
///
/// `actualizado_en` va en la lista (SPEC 27) porque esta constante es la que
/// viaja en el `select`: sin ella, el pull del sincronizador no podría comparar
/// la versión de la fila remota y perdería todos los conflictos.
const String columnasManualidad =
    'id, cliente, producto, telefono, fecha_entrega, estado, usuario_creador, '
    'fecha_creacion, fecha_cierre, anticipo, pagado, imagenes, actualizado_en';

/// Columnas de `productos_manualidades` que hacen falta para armar el modelo.
/// `posicion` se lee pero no se usa para ordenar: el orden lo fija la consulta
/// (ver [selectConHijos]) y es dato del dominio, no un accidente del recorrido.
const String columnasProducto = 'posicion, nombre, costo, nota, created_at';

/// Columnas de `abonos_manualidades` que hacen falta para armar el modelo.
/// `created_at` se pide solo para el desempate del orden, que hace Postgres, y
/// ese desempate funciona porque el default de la columna es `clock_timestamp()`
/// y no `now()`: `now()` es el inicio de la transacción, así que los abonos de un
/// mismo `INSERT` múltiple salían todos con el mismo sello y el orden quedaba al
/// arbitrio de la base.
const String columnasAbono = 'fecha, monto, created_at';

/// Embebido que trae los dos conjuntos de hijos anidados en la fila del trabajo.
///
/// Los dos órdenes los fija la consulta, no Dart: `List.sort` no es estable y ni
/// [ProductoManualidad] ni [Abono] guardan la clave que desempata. Por eso los
/// hijos viajan ordenados por la consulta y aquí solo se copian, en ese orden.
const String selectConHijos =
    '$columnasManualidad, productos_manualidades($columnasProducto), '
    'abonos_manualidades($columnasAbono)';

/// Estados que admite la columna `estado`. El saldo cubierto no es un estado y
/// no hay nada que persistir por él. `retrasado` tampoco se elige con un botón,
/// pero se admite para no reventar una fila editada a mano desde el panel.
const Map<String, EstadoManualidad> _estados = {
  'pendiente': EstadoManualidad.pendiente,
  'completado': EstadoManualidad.completado,
  'retrasado': EstadoManualidad.retrasado,
  'entregado': EstadoManualidad.entregado,
  'cancelado': EstadoManualidad.cancelado,
};

EstadoManualidad estadoDesdeTexto(Object? valor) {
  final estado = _estados['$valor'];
  if (estado == null) {
    throw FormatException(
      'La columna estado trae un valor desconocido: $valor',
    );
  }
  return estado;
}

String textoDeEstado(EstadoManualidad estado) => estado.name;

/// `numeric` vuelve de PostgREST como `int` cuando llega sin decimales y como
/// `double` cuando los trae, así que hay que pasar por `num` y no por uno de los
/// dos. El redondeo a centavos es el mismo que usa el modelo.
///
/// No es anulable en `abonos_manualidades.monto`, que es `NOT NULL`; el
/// anulable de este módulo es el `costo` de un producto, que va por
/// [leerMontoOpcional].
double leerMonto(Object? valor) =>
    Manualidad.redondearMonto((valor as num).toDouble());

/// El `costo` de un producto puede ser nulo, y no es un descuido: "el precio
/// todavía no se define" es un estado real de un trabajo. Con `costo` nulo no hay
/// saldo ni tope de abono.
double? leerMontoOpcional(Object? valor) =>
    valor == null ? null : Manualidad.redondearMonto((valor as num).toDouble());

/// `timestamptz` llega con offset; la app trabaja en hora local y así los mocks
/// y la base se comparan igual.
///
/// Es el lector del sello con hora (`fecha_cierre`) y de los abonos. Las dos
/// fechas de solo día —`fecha_entrega` y `fecha_creacion`— van por
/// [diaDeZonaBase]: ver `reloj.dart`.
DateTime leerFecha(Object? valor) => DateTime.parse(valor! as String).toLocal();

DateTime? leerFechaOpcional(Object? valor) =>
    valor == null ? null : DateTime.parse(valor as String).toLocal();

/// `text[]` acepta un array JSON tal cual, así que vuelve como `List` de `String`
/// o `null`. `null` significa "este trabajo no tiene imágenes de referencia" y se
/// conserva: las dos pantallas normalizan con `?? []` y no ven la diferencia.
List<String>? leerImagenes(Object? valor) {
  if (valor is! List) return null;
  return List.unmodifiable(valor.map((e) => '$e'));
}

/// Arma los productos embebidos. Vienen ordenados por `posicion ASC` desde la
/// consulta y aquí solo se copian, en ese orden.
List<ProductoManualidad> productosDesdeFila(Object? filas) {
  if (filas is! List) return const [];
  return List.unmodifiable(
    filas.map((fila) {
      final producto = fila as Map<String, dynamic>;
      return ProductoManualidad(
        nombre: producto['nombre'] as String,
        costo: leerMontoOpcional(producto['costo']),
        nota: producto['nota'] as String,
      );
    }),
  );
}

/// Arma los abonos embebidos. Vienen ordenados por `fecha ASC, created_at ASC`
/// desde la consulta y aquí solo se copian, en ese orden.
List<Abono> abonosDesdeFila(Object? filas) {
  if (filas is! List) return const [];
  return List.unmodifiable(
    filas.map((fila) {
      final abono = fila as Map<String, dynamic>;
      return Abono(
        fecha: leerFecha(abono['fecha']),
        monto: leerMonto(abono['monto']),
      );
    }),
  );
}

/// Lo que sale de la base se pasa a local y se redondea a centavos, así el modelo
/// es indistinguible del que arma el formulario.
///
/// No se mapean `totalProductos`, `totalAbonado`, `saldo`, `topeAbono`,
/// `esCerrado`, `estaPagado`, `esPendienteVencido`, `estadoEfectivo` ni
/// `resumenProductos`: son getters y siguen derivándose en Dart con la misma
/// lógica. El esquema no tiene dónde persistirlos.
///
/// `fecha_entrega` y `fecha_creacion` son día de calendario: se leen con
/// [diaDeZonaBase] para que el día capturado por un dispositivo lo vean todos
/// igual, aunque su reloj esté en otra zona.
Manualidad manualidadDesdeFila(Map<String, dynamic> fila) => Manualidad(
  id: fila['id'] as String,
  cliente: fila['cliente'] as String,
  producto: fila['producto'] as String,
  telefono: fila['telefono'] as String,
  fechaEntrega: diaDeZonaBase(fila['fecha_entrega']),
  estado: estadoDesdeTexto(fila['estado']),
  creadoPor: fila['usuario_creador'] as String,
  createdAt: diaDeZonaBase(fila['fecha_creacion']),
  fechaCierre: leerFechaOpcional(fila['fecha_cierre']),
  anticipo: leerMontoOpcional(fila['anticipo']),
  pagado: fila['pagado'] as bool? ?? false,
  imagenes: leerImagenes(fila['imagenes']),
  productos: productosDesdeFila(fila['productos_manualidades']),
  abonos: abonosDesdeFila(fila['abonos_manualidades']),
  actualizadoEn: leerFechaOpcional(fila['actualizado_en']),
);

/// `id` no viaja por defecto: en una edición viaja en el `WHERE`, no en el
/// cuerpo. En un alta sí puede viajar ([incluirId]) y es lo que hace el push de
/// SPEC 27: el id UUID lo generó SQLite y tiene que ser el mismo en Supabase.
/// Un id vacío —el del formulario, que todavía no pasó por un repositorio— se
/// omite para que lo ponga `gen_random_uuid()`.
///
/// `fecha_creacion` sí viaja, y es la única columna de auditoría que se manda:
/// es `NOT NULL` sin default, así que si no fuera en el mapa el alta fallaría.
/// La manda el formulario (`ahoraEnZonaBase()`) y no el usuario.
///
/// Las dos fechas de solo día viajan como la medianoche de la zona canónica
/// ([diaAZonaBaseIso]), para que el día capturado se lea igual en cualquier
/// dispositivo.
///
/// Las columnas anulables viajan nulas, nunca se omiten: omitirlas en un
/// `actualizar` dejaría el valor viejo pegado en la fila, y quitar un `anticipo`
/// o un `fecha_cierre` tiene que borrarlo de verdad.
///
/// **`imagenes` sí viaja, y son rutas de objeto** (SPEC 22 §6.4): la columna
/// guarda el nombre del objeto —`manualidades/{microsegundos}-{aleatorio}.jpg`—,
/// no una URL pública y no la ruta de la caché del teléfono. El nombre se genera
/// **antes** de subir el archivo, así que el mapa lleva la lista definitiva y la
/// fila se escribe **una sola vez**: ya no hace falta el `PATCH` debara que SPEC
/// 20 pagaba para dejar las URLs finales.
///
/// En la edición esto tampoco deja al trabajo sin fotos a mitad de camino: el
/// `update` lleva la columna entera, así que o se escriben todas las rutas o no
/// se escribe ninguna.
///
/// `actualizado_en` (SPEC 27) solo viaja cuando el modelo ya trae sello: la
/// columna es la versión de la fila para el last-write-wins del sincronizador.
/// Omitirla con el sello nulo es a propósito —en un alta queda el default de la
/// base y en una edición se conserva el valor viejo— porque mandarla nula
/// borraría la versión remota y la dejaría perdiendo todos los conflictos.
Map<String, dynamic> filaDesdeManualidad(
  Manualidad manualidad, {
  bool incluirId = false,
}) => {
  if (incluirId && manualidad.id.isNotEmpty) 'id': manualidad.id,
  'cliente': manualidad.cliente,
  'producto': manualidad.producto,
  'telefono': manualidad.telefono,
  'fecha_entrega': diaAZonaBaseIso(manualidad.fechaEntrega),
  'estado': textoDeEstado(manualidad.estado),
  'usuario_creador': manualidad.creadoPor,
  'fecha_creacion': diaAZonaBaseIso(manualidad.createdAt),
  'fecha_cierre': manualidad.fechaCierre?.toUtc().toIso8601String(),
  'anticipo': manualidad.anticipo,
  'pagado': manualidad.pagado ?? false,
  'imagenes': imagenesCanonicas(manualidad.imagenes),
  if (manualidad.actualizadoEn != null)
    'actualizado_en': manualidad.actualizadoEn!.toUtc().toIso8601String(),
};

/// Filas hijas de un alta o una edición: los modelos `ProductoManualidad` y
/// `Abono` no tienen id, así que la escritura es borrar todas las del trabajo y
/// reinsertar las que haya.
///
/// `posicion` es el índice en la lista del modelo: el orden de los productos es
/// un dato, y el `UNIQUE (manualidad_id, posicion)` hace que un borrado fallido
/// se vea como error de escritura en vez de duplicar productos en silencio.
///
/// Ninguna de las dos manda `created_at`: lo pone el default de la columna, que
/// es `clock_timestamp()`. En abonos es lo que permite que dos abonos de la misma
/// fecha regresen en el orden en que se insertaron.
List<Map<String, dynamic>> filasDesdeProductos(Manualidad manualidad) {
  final productos = manualidad.productos ?? const <ProductoManualidad>[];
  return [
    for (var i = 0; i < productos.length; i++)
      {
        'manualidad_id': manualidad.id,
        'posicion': i,
        'nombre': productos[i].nombre,
        'costo': productos[i].costo,
        'nota': productos[i].nota,
      },
  ];
}

List<Map<String, dynamic>> filasDesdeAbonos(Manualidad manualidad) => [
  for (final abono in manualidad.abonos)
    {
      'manualidad_id': manualidad.id,
      'fecha': abono.fecha.toUtc().toIso8601String(),
      'monto': abono.monto,
    },
];

/// El trabajo completo como JSON del outbox (SPEC 27).
///
/// Es la fila del mapeo —con `id` y `actualizado_en`— más los dos conjuntos de
/// hijos, en la misma forma en que vienen embebidos de PostgREST. Así el push
/// reconstruye el modelo con [manualidadDesdeFila] y no hay una segunda forma
/// canónica que se pueda desincronizar de la primera.
Map<String, dynamic> payloadDesdeManualidad(Manualidad manualidad) => {
  ...filaDesdeManualidad(manualidad),
  'id': manualidad.id,
  'productos_manualidades': filasDesdeProductos(manualidad),
  'abonos_manualidades': filasDesdeAbonos(manualidad),
};

/// La vuelta de [payloadDesdeManualidad].
Manualidad manualidadDesdePayload(Map<String, dynamic> payload) =>
    manualidadDesdeFila(payload);
