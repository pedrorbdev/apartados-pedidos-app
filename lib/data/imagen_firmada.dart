import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

import '../widgets/ruta_imagen.dart';
import 'supabase_client.dart';

/// SPEC 22 §6.2. Con el bucket privado, una fila de `manualidades.imagenes` trae
/// una **ruta** de objeto y pintar esa ruta por `Image.network` no devuelve nada:
/// hay que cambiarla por una URL firmada antes. Este archivo es el que sabe
/// cambiarla, y lo sabe **una vez por ruta**, no una vez por miniatura.
///
/// **Vive en `lib/data/` y no en `lib/widgets/`.** Firmar necesita el cliente de
/// Supabase, y `lib/data/` ya depende de `lib/widgets/ruta_imagen.dart`; al revés
/// se crea un ciclo entre directorios que Dart tolera y que después nadie sabe
/// explicar.

/// Lo que dura la firma que pide el bucket. El mismo número va en la petición y
/// en la caducidad de la caché: si el cacheo viviera más que la firma, la app
/// estaría pintando bytes con una URL que ya no sirve.
const Duration _ttlFirma = Duration(hours: 1);

/// La caducidad se adelanta un minuto a la de la firma real. Sin esto, una
/// miniatura que se pinte en el segundo 3599 recibe una URL que expira mientras
/// baja, y el síntoma es una foto que aparece y desaparece.
const Duration _margenCaducidad = Duration(minutes: 1);

/// La URL firmada de una ruta y el momento en que se pidió.
class _Firma {
  const _Firma(this.url, this.pedidaEn);

  final String url;
  final DateTime pedidaEn;

  bool get vigente => (_relojDePrueba ?? DateTime.now)().isBefore(
    pedidaEn.add(_ttlFirma - _margenCaducidad),
  );
}

/// Las firmas ya pedidas, por ruta de objeto. Vive lo que el proceso: tres
/// imágenes por trabajo y un trabajo por pantalla, así que el techo lo pone la
/// sesión, no la memoria.
final Map<String, _Firma> _firmas = <String, _Firma>{};

/// Las firmas que están en camino, por ruta de objeto.
///
/// Sin este segundo mapa, tres miniaturas de la misma foto —la lista, el detalle
/// y el visor— piden tres firmas y en una conexión mala se caen entre sí. Con él,
/// la segunda y la tercera se enganchan a la primera.
final Map<String, Future<String?>> _enVuelo = <String, Future<String?>>{};

/// Sube en uno cada vez que se vacía la caché. Una firma que ya venía en camino
/// cuando se cerró sesión **no** se guarda cuando llega: si se guardara, cerrarla
/// y volver a entrar dejaría en pantalla bytes que pidió el usuario anterior.
int _generacion = 0;

/// La URL firmada de [ruta], o `null` si no se pudo conseguir.
///
/// `null` no distingue entre "no hay sesión" y "la sesión caducó", y es a
/// propósito: en la pantalla las dos son lo mismo —una foto que no se ve— y el
/// detalle va al log, no al usuario.
Future<String?> urlFirmada(String ruta) async {
  final guardada = _firmas[ruta];
  if (guardada != null && guardada.vigente) {
    return guardada.url;
  }
  final compartida = _enVuelo[ruta];
  if (compartida != null) {
    return compartida;
  }
  final firma = _pedirYMemoizar(ruta);
  _enVuelo[ruta] = firma;
  try {
    return await firma;
  } finally {
    _enVuelo.remove(ruta);
  }
}

/// Vacía la caché. La app lo llama al cerrar sesión; las pruebas, en su `tearDown`.
///
/// **No hay `dispose()` que lo llame.** La caché es del cliente de la app, no de
/// un widget: vive y muere con el proceso, no con una pantalla.
void limpiarFirmas() {
  _generacion++;
  _firmas.clear();
  _enVuelo.clear();
}

Future<String?> _pedirYMemoizar(String ruta) async {
  final generacion = _generacion;
  final url = await _pedirFirma(ruta);
  if (url != null && generacion == _generacion) {
    _firmas[ruta] = _Firma(url, (_relojDePrueba ?? DateTime.now)());
  }
  return url;
}

Future<String?> _pedirFirma(String ruta) async {
  final dePrueba = _firmadorDePrueba;
  if (dePrueba != null) {
    return dePrueba(ruta);
  }
  final cliente = clienteSupabase;
  if (cliente == null) {
    return null;
  }
  try {
    return await cliente.storage
        .from(prefijoImagenesManualidad)
        .createSignedUrl(ruta, _ttlFirma.inSeconds);
  } on Exception catch (error) {
    // El bucket responde 401 si la sesión caducó con la app abierta, y ese 401
    // trae la URL del proyecto en el cuerpo: al log, nunca a la pantalla.
    debugPrint('No se pudo firmar la imagen $ruta: $error');
    return null;
  }
}

/// Sustituye a Supabase para pedir firmas, y a `DateTime.now` para medir la
/// caducidad. Los dos en una sola función porque las dos pruebas que los
/// necesitan —la que comprueba que la caché no repregunta y la que comprueba que
/// sí repregunta al vencer— son la misma prueba con el reloj corrido.
///
/// Sin argumentos devuelve el comportamiento real. Es una costura y solo existe
/// por esto: en las pruebas no hay `--dart-define`, así que `clienteSupabase` es
/// `null` y `urlFirmada` no tiene a quién preguntarle.
@visibleForTesting
void configurarFirmasDePrueba({
  Future<String?> Function(String ruta)? firmador,
  DateTime Function()? reloj,
}) {
  _firmadorDePrueba = firmador;
  _relojDePrueba = reloj;
}

Future<String?> Function(String ruta)? _firmadorDePrueba;
DateTime Function()? _relojDePrueba;
