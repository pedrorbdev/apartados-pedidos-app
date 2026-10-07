/// Un solo reloj para todos los dispositivos.
///
/// Dos preguntas gobiernan los estados automáticos de la app: "¿qué día es
/// hoy?" y "¿el día que pedieron ya pasó?". Las dos se contestaban con el
/// reloj del dispositivo, y así dos teléfonos con la zona horaria distinta
/// veían cosas distintas: en uno el pedido aparecía Retrasado y en el otro no.
/// Este archivo es la respuesta: la app decide por un reloj fijo que no depende
/// de la configuración de nadie.
///
/// El criterio es **siempre el día de calendario**, nunca el instante: un
/// pedido hecho para hoy sigue siendo Pendiente hasta que termine hoy, y solo
/// a partir de mañana pasa a Retrasado. Comparar instantes contra la medianoche
/// del día —lo que hacía `DateTime.now().isAfter(limite)`— marcaba Retrasado a
/// todo el día vencido desde las 00:00:01, y ese es el bug que corrige este
/// archivo.
library;

/// La zona horaria del negocio: `-06:00`, Ciudad de México.
///
/// Es un desfase **fijo**, sin horario de verano: desde 2022 México no mueve el
/// reloj, y el mismo criterio con el que SPEC 20 sembró la base de datos. Como
/// es fijo, el día que un dispositivo captura es el día que leen los demás.
const Duration desfaseZonaBase = Duration(hours: -6);

/// El "ahora" leído con el reloj de la zona canónica.
///
/// Se parece a `DateTime.now()`: devuelve hora local (la hora de pared del
/// negocio, no la de Greenwich), así que es un reemplazo directo en los
/// formularios y en las comparaciones. En un dispositivo bien configurado
/// devuelve exactamente lo mismo que `DateTime.now()`; en uno mal configurado,
/// devuelve la hora que comparten todos los demás dispositivos.
///
/// [ahora] es inyectable para las pruebas, igual que en `validarAbonoFechaNoPasada`.
DateTime ahoraEnZonaBase([DateTime? ahora]) {
  final reloj = (ahora ?? DateTime.now()).toUtc().add(desfaseZonaBase);
  return DateTime(
    reloj.year,
    reloj.month,
    reloj.day,
    reloj.hour,
    reloj.minute,
    reloj.second,
    reloj.millisecond,
    reloj.microsecond,
  );
}

/// El día de calendario de [momento], como una fecha sin hora.
///
/// Se arma en UTC y no en local para que recortar no dependa del horario de
/// verano del dispositivo: `DateTime.utc` siempre existe a medianoche y su
/// orden cronológico es el orden de los días.
DateTime diaCanonico(DateTime momento) =>
    DateTime.utc(momento.year, momento.month, momento.day);

/// `true` cuando el día de [fecha] es anterior al día de [respectoA].
///
/// La comparación es día contra día: ambos operandos se recortan a su día de
/// calendario antes de ordenarse, igual que hace [validarAbonoFechaNoPasada].
/// El día en curso y los futuros no son anteriores, así que lo que vence hoy
/// sigue estando vigente hasta mañana.
///
/// El nombre dice "anterior" y no "vencido" porque la función no sabe qué es
/// una fecha de entrega: solo responde a la pregunta del calendario y los tres
/// estados automáticos la traducen.
bool esDiaAnterior(DateTime fecha, DateTime respectoA) =>
    diaCanonico(fecha).isBefore(diaCanonico(respectoA));

/// La cadena ISO que lleva a la base un día de solo día.
///
/// El día que eligió el usuario viaja como la medianoche de la zona canónica,
/// no como la medianoche del dispositivo: `2026-10-07T06:00:00.000Z` es la
/// medianoche del 7 de octubre en `-06:00`. Cualquier dispositivo que lo lea
/// con [diaDeZonaBase] recupera el 7 de octubre, aunque su reloj esté en otra
/// zona. Escribir `fecha.toUtc().toIso8601String()` en cambio mandaba la
/// medianoche local, que en un dispositivo equivocado cae al día vecino.
String diaAZonaBaseIso(DateTime fecha) =>
    diaCanonico(fecha).subtract(desfaseZonaBase).toIso8601String();

/// El día de calendario que corresponde a un `timestamptz` de solo día.
///
/// Inverso exacto de [diaAZonaBaseIso]: el instante se trae a UTC, se mueve al
/// reloj de la zona canónica y se recorta a su día, que es como lo usan el
/// modelo y la interfaz (formateo, pickers y comparaciones). El resultado es
/// la medianoche local de ese día, igual que la que devuelve `leerFecha`, así
/// que las filas viejas —guardadas con la hora del capturista— siguen leyendo
/// el mismo día en un dispositivo bien configurado.
DateTime diaDeZonaBase(Object? valor) {
  final dia = DateTime.parse(valor! as String)
      .toUtc()
      .add(desfaseZonaBase);
  return DateTime(dia.year, dia.month, dia.day);
}

/// [diaDeZonaBase] para columnas anulables.
DateTime? diaDeZonaBaseOpcional(Object? valor) =>
    valor == null ? null : diaDeZonaBase(valor);
