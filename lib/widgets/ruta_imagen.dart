/// Máximo de imágenes de referencia por trabajo.
/// Vive acá y no en el widget porque lo necesitan tres capas:
/// - el control que las elige,
/// - el repositorio que las sube,
/// - la columna, que lo vuelve a exigir con un `CHECK`.
const int maxImagenesManualidad = 3;

/// Una imagen guardada es una URL de Storage; una recién tomada es una ruta de
/// la caché del teléfono. `image_picker` siempre devuelve una ruta absoluta de
/// archivo, así que el prefijo no se confunde con el de una URL.
bool esRutaRemota(String ruta) => ruta.startsWith('http');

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
/// una a [maxImagenesManualidad] URLs, nunca `{}`.
///
/// El modelo usa `[]` como default porque en memoria es cómodo, así que sin esta
/// normalización la app rompería su propia restricción en el caso más común de
/// todos, que es un trabajo sin fotos. La comparten el mapa de escritura y el
/// `PATCH` que deja la lista final de URLs.
List<String>? imagenesCanonicas(List<String>? rutas) =>
    (rutas == null || rutas.isEmpty) ? null : List<String>.from(rutas);
