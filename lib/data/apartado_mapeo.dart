import '../models/abono.dart';
import '../models/apartado.dart';
import '../models/producto_apartado.dart';
import 'reloj.dart';

/// Columnas de `productos_apartados` que hacen falta para armar el modelo.
/// `posicion` se lee pero no se usa para ordenar: el orden lo fija la consulta
/// (ver [selectConHijos]) y es dato del dominio, no un accidente del recorrido.
const String columnasProducto = 'posicion, nombre, costo, nota, created_at';

/// Columnas de `abonos_apartados` que hacen falta para armar el modelo.
/// `created_at` se pide solo para el desempate del orden, que hace Postgres, y
/// ese desempate funciona porque el default de la columna es
/// `clock_timestamp()` y no `now()`: `now()` es el inicio de la transacción, así
/// que los abonos de un mismo `INSERT` múltiple salían todos con el mismo
/// sello y el orden quedaba al arbitrio de la base.
const String columnasAbono = 'fecha, monto, created_at';

/// Embebido que trae los dos conjuntos de hijos anidados en la fila del
/// apartado.
///
/// Los dos órdenes los fija la consulta, no Dart: `List.sort` no es estable y ni
/// [ProductoApartado] ni [Abono] guardan la clave que desempata. Por eso los
/// hijos viajan ordenados por la consulta y aquí solo se copian, en ese orden.
const String selectConHijos =
    '*, productos_apartados($columnasProducto), abonos_apartados($columnasAbono)';

/// `numeric` vuelve de PostgREST como `int` cuando llega sin decimales y como
/// `double` cuando los trae, así que hay que pasar por `num` y no por uno de
/// los dos. El redondeo a centavos es el mismo que usa el modelo.
///
/// No es anulable porque en este módulo ningún monto lo es: `costo` de producto
/// y `monto` de abono son `NOT NULL` y en el modelo son `double`.
double leerMonto(Object? valor) =>
    Apartado.redondearMonto((valor as num).toDouble());

/// `timestamptz` llega con offset; la app trabaja en hora local y así los mocks
/// y la base se comparan igual.
///
/// Es el lector del sello con hora (`fecha_cierre`) y de los abonos. Las dos
/// fechas de solo día —`fecha_creacion` y `vencimiento`— van por
/// [diaDeZonaBase]: ver `reloj.dart`.
DateTime leerFecha(Object? valor) => DateTime.parse(valor! as String).toLocal();

DateTime? leerFechaOpcional(Object? valor) =>
    valor == null ? null : DateTime.parse(valor as String).toLocal();

/// Arma los productos embebidos. Vienen ordenados por `posicion ASC` desde la
/// consulta y aquí solo se copian, en ese orden.
List<ProductoApartado> productosDesdeFila(Object? filas) {
  if (filas is! List) return const [];
  return List.unmodifiable(
    filas.map((fila) {
      final producto = fila as Map<String, dynamic>;
      return ProductoApartado(
        nombre: producto['nombre'] as String,
        costo: leerMonto(producto['costo']),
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

/// Lo que sale de la base se pasa a local y se redondea a centavos, así el
/// modelo es indistinguible del que arma el formulario.
///
/// No se mapean `total`, `totalAbonado`, `saldo`, `resumenProductos`, `estado`
/// ni `esCerrado`: son getters y siguen derivándose en Dart con la misma lógica.
///
/// `fecha_creacion` y `vencimiento` son día de calendario: se leen con
/// [diaDeZonaBase] para que el día capturado por un dispositivo lo vean todos
/// igual, aunque su reloj esté en otra zona.
Apartado apartadoDesdeFila(Map<String, dynamic> fila) => Apartado(
  id: fila['id'] as String,
  cliente: fila['cliente'] as String,
  creadoPor: fila['usuario_creador'] as String,
  fechaCreacion: diaDeZonaBase(fila['fecha_creacion']),
  vencimiento: diaDeZonaBase(fila['vencimiento']),
  telefono: fila['telefono'] as String,
  productos: productosDesdeFila(fila['productos_apartados']),
  abonos: abonosDesdeFila(fila['abonos_apartados']),
  fechaCierre: leerFechaOpcional(fila['fecha_cierre']),
  actualizadoEn: leerFechaOpcional(fila['actualizado_en']),
);

/// `id` no viaja por defecto: en una edición viaja en el `WHERE`, no en el
/// cuerpo. En un alta sí puede viajar ([incluirId]) y es lo que hace el push de
/// SPEC 27: el id UUID lo generó SQLite y tiene que ser el mismo en Supabase.
/// Un id vacío se omite para que lo ponga `gen_random_uuid()`.
///
/// `fecha_creacion` sí viaja, y es la única columna de auditoría que se manda:
/// es `NOT NULL` sin default, así que si no fuera en el mapa el alta fallaría.
/// La manda el formulario (`ahoraEnZonaBase()`) y no el usuario. Las dos
/// fechas de solo día viajan como la medianoche de la zona canónica
/// ([diaAZonaBaseIso]), para que el día capturado se lea igual en cualquier
/// dispositivo.
///
/// `actualizado_en` (SPEC 27) solo viaja cuando el modelo ya trae sello: la
/// columna es la versión de la fila para el last-write-wins del sincronizador.
/// Omitirla con el sello nulo es a propósito —en un alta queda el default de
/// la base y en una edición se conserva el valor viejo— porque mandarla nula
/// borraría la versión remota y la dejaría perdiendo todos los conflictos.
Map<String, dynamic> filaDesdeApartado(
  Apartado apartado, {
  bool incluirId = false,
}) => {
  if (incluirId && apartado.id.isNotEmpty) 'id': apartado.id,
  'cliente': apartado.cliente,
  'usuario_creador': apartado.creadoPor,
  'fecha_creacion': diaAZonaBaseIso(apartado.fechaCreacion),
  'vencimiento': diaAZonaBaseIso(apartado.vencimiento),
  'telefono': apartado.telefono,
  'fecha_cierre': apartado.fechaCierre?.toUtc().toIso8601String(),
  if (apartado.actualizadoEn != null)
    'actualizado_en': apartado.actualizadoEn!.toUtc().toIso8601String(),
};

/// Filas hijas de un alta o una edición: los modelos `ProductoApartado` y
/// `Abono` no tienen id, así que la escritura es borrar todas las del apartado y
/// reinsertar las que haya.
///
/// `posicion` es el índice en la lista del modelo: el orden de los productos es
/// un dato, y el `UNIQUE (apartado_id, posicion)` hace que un borrado fallido
/// se vea como error de escritura en vez de duplicar productos en silencio.
///
/// Ninguna de las dos manda `created_at`: lo pone el default de la columna, que
/// es `clock_timestamp()`. En abonos es lo que permite que dos abonos de la misma
/// fecha regresen en el orden en que se insertaron.
List<Map<String, dynamic>> filasDesdeProductos(Apartado apartado) => [
  for (var i = 0; i < apartado.productos.length; i++)
    {
      'apartado_id': apartado.id,
      'posicion': i,
      'nombre': apartado.productos[i].nombre,
      'costo': apartado.productos[i].costo,
      'nota': apartado.productos[i].nota,
    },
];

List<Map<String, dynamic>> filasDesdeAbonos(Apartado apartado) => [
  for (final abono in apartado.abonos)
    {
      'apartado_id': apartado.id,
      'fecha': abono.fecha.toUtc().toIso8601String(),
      'monto': abono.monto,
    },
];

/// El apartado completo como JSON del outbox (SPEC 27).
///
/// Es la fila del mapeo —con `id` y `actualizado_en`— más los dos conjuntos de
/// hijos, en la misma forma en que vienen embebidos de PostgREST. Así el push
/// reconstruye el modelo con [apartadoDesdeFila] y no hay una segunda forma
/// canónica que se pueda desincronizar de la primera.
Map<String, dynamic> payloadDesdeApartado(Apartado apartado) => {
  ...filaDesdeApartado(apartado),
  'id': apartado.id,
  'productos_apartados': filasDesdeProductos(apartado),
  'abonos_apartados': filasDesdeAbonos(apartado),
};

/// La vuelta de [payloadDesdeApartado].
Apartado apartadoDesdePayload(Map<String, dynamic> payload) =>
    apartadoDesdeFila(payload);