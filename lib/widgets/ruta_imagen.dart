/// Máximo de imágenes de referencia por trabajo.
/// Vive acá y no en el widget porque lo necesitan tres capas:
/// - el control que las elige,
/// - el repositorio que las sube,
/// - la columna, que lo vuelve a exigir con un `CHECK`.
const int maxImagenesManualidad = 3;

/// El bucket de las imágenes, y el prefijo que genera
/// `ManualidadesSupabaseRepository._rutaDeObjeto`. No es una constante inventada:
/// es el prefijo real de todo lo que hay en `manualidades.imagenes`.
const String prefijoImagenesManualidad = 'manualidades';

/// SPEC 22 §6.1. Una imagen guardada es una **ruta de objeto** —`manualidades/…`,
/// sin protocolo— y una recién tomada es una ruta de la caché del teléfono.
/// `image_picker` siempre devuelve una ruta absoluta de archivo, así que los dos
/// prefijos no se confunden.
///
/// Con el bucket privado una ruta de objeto **no se pinta sola**: hay que firmarla
/// antes ([urlFirmada](data/imagen_firmada.dart)). El predicado solo dice cuál de
/// las dos formas es; quién la firma es del widget.
bool esRutaDeObjeto(String ruta) =>
    ruta.startsWith('$prefijoImagenesManualidad/');

/// Todo lo que no es ruta de objeto.
///
/// **Incluye la URL pública heredada** `https://…/object/public/manualidades/…`, y
/// a propósito: esa forma solo existe en la ventana entre que la app nueva está
/// desplegada y termina la migración de la columna, y en esa ventana lo honesto
/// es un trabajo sin foto —el `errorBuilder` la convierte en
/// [ImagenNoDisponible]— en vez de una foto que no carga sin explicación. Por eso
/// el criterio 8 exige que el `count` de URLs sea `0` antes de lanzar: la tercera
/// forma es una red de seguridad, no una funcionalidad.
bool esRutaLocal(String ruta) => !esRutaDeObjeto(ruta);

/// Une [nuevas] a [actuales] sin repetir rutas y sin pasar de [maximo].
/// Corta en cuanto llega al tope: si entran cuatro archivos con dos imágenes,
/// se quedan las dos y se descartan los otros dos.
List<String> anexarImagenes(
  List<String> actuales,
  Iterable<String> nuevas, {
  int maximo = maxImagenesManualidad,
}) {
  final resultado = List<String>.from(actuales);
  for (final ruta in nuevas) {
    if (resultado.contains(ruta) || resultado.length >= maximo) {
      continue;
    }
    resultado.add(ruta);
  }
  return resultado;
}

/// La forma canónica que acepta la columna `manualidades.imagenes`: `NULL` o de
/// una a [maxImagenesManualidad] rutas, nunca `{}`.
///
/// El modelo usa `[]` como default porque en memoria es cómodo, así que sin esta
/// normalización la app rompería su propia restricción en el caso más común de
/// todos, que es un trabajo sin fotos. La usa el mapa de escritura, que ya no
/// necesita un `PATCH` aparte: la ruta del objeto se conoce antes de subirla.
List<String>? imagenesCanonicas(List<String>? rutas) =>
    (rutas == null || rutas.isEmpty) ? null : List<String>.from(rutas);
