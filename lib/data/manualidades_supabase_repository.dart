import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/manualidad.dart';
import '../widgets/ruta_imagen.dart';
import 'manualidad_mapeo.dart';
import 'manualidades_repository.dart';

/// La fuente real del módulo Pedidos de Manualidades (SPEC 20). Habla con las
/// tablas `manualidades`, `productos_manualidades` y `abonos_manualidades`, y
/// sube las imágenes de referencia al bucket `manualidades`.
///
/// `dart:io` sí puede tocar este archivo: el build web nunca lo compila porque
/// `main.dart` es el único que construye este repositorio y `dart:io` no llega
/// a los stubs de imagen ([ImagenMiniatura](imagen_miniatura.dart)).
class ManualidadesSupabaseRepository implements ManualidadesRepository {
  const ManualidadesSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _manualidades = 'manualidades';
  static const String _productos = 'productos_manualidades';
  static const String _abonos = 'abonos_manualidades';
  static const String _bucket = 'manualidades';

  static final Random _rnd = Random();

  @override
  Future<List<Manualidad>> listar() async =>
      (await _consulta()).map(manualidadDesdeFila).toList();

  PostgrestTransformBuilder<PostgrestList> _consulta() => cliente
      .from(_manualidades)
      .select(selectConHijos)
      .order('posicion', referencedTable: _productos, ascending: true)
      .order('fecha', referencedTable: _abonos, ascending: true)
      .order('created_at', referencedTable: _abonos, ascending: true);

  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    _verificarTopeDeImagenes(manualidad.imagenes);
    final fila = await cliente
        .from(_manualidades)
        .insert(filaDesdeManualidad(manualidad))
        .select(selectConHijos)
        .single();
    return _guardar(manualidadDesdeFila(fila), manualidad);
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    _verificarTopeDeImagenes(manualidad.imagenes);
    final imagenesPrevias = await _imagenesGuardadas(manualidad.id);
    final fila = await cliente
        .from(_manualidades)
        .update(filaDesdeManualidad(manualidad))
        .eq('id', manualidad.id)
        .select(selectConHijos)
        .single();
    final guardada = await _guardar(manualidadDesdeFila(fila), manualidad);
    // Después de que la fila quedó escrita: si la escritura falla, la foto sigue
    // en la fila y borrarla dejaría un trabajo con una imagen que no se ve.
    await _borrarImagenesHuerfanas(imagenesPrevias, guardada.imagenes);
    return guardada;
  }

  @override
  Future<void> eliminar(String id) async {
    await cliente.from(_manualidades).delete().eq('id', id);
  }

  /// El `select` de arriba corrió **antes** de subir las imágenes y de escribir los
  /// hijos, así que la fila que vuelve trae los productos, abonos e imágenes que
  /// ya había —en una edición, los viejos— y en un alta no trae ninguno. Todo eso
  /// sale del modelo del formulario: es lo que se acaba de guardar. El `id` sale
  /// de la base.
  Future<Manualidad> _guardar(
    Manualidad desdeLaFila,
    Manualidad delFormulario,
  ) async {
    final subidas = await _subirImagenes(delFormulario.imagenes);
    final guardado = desdeLaFila.copyWith(
      productos: List.unmodifiable(delFormulario.productos ?? const []),
      abonos: List.unmodifiable(delFormulario.abonos),
      imagenes: subidas,
    );
    await cliente.from(_productos).delete().eq('manualidad_id', guardado.id);
    await cliente.from(_abonos).delete().eq('manualidad_id', guardado.id);
    final productos = filasDesdeProductos(guardado);
    if (productos.isNotEmpty) {
      await cliente.from(_productos).insert(productos);
    }
    final abonos = filasDesdeAbonos(guardado);
    if (abonos.isNotEmpty) {
      await cliente.from(_abonos).insert(abonos);
    }
    // La fila se escribe dos veces: la primera sin imágenes fiables y esta con la
    // lista definitiva de URLs. Es un viaje extra y compra dos cosas: que el
    // `select` que devuelve la fila no compita con las subidas por el mismo
    // `await`, y que la columna quede con la lista final aunque una subida falle.
    await _actualizarImagenes(guardado);
    return guardado;
  }

  /// Sube solo lo local. Una entrada que ya es URL se queda como está: son fotos
  /// de una edición anterior que ya están en el bucket.
  ///
  /// Devuelve `null` —no una lista vacía— cuando no queda ninguna foto, porque
  /// `null` es la forma canónica de "sin imágenes de referencia" en la base y el
  /// `CHECK` de la columna rechaza `{}`.
  Future<List<String>?> _subirImagenes(List<String>? rutas) async {
    _verificarTopeDeImagenes(rutas);
    if (rutas == null || rutas.isEmpty) return null;
    final api = cliente.storage.from(_bucket);
    final resultado = <String>[];
    for (final ruta in rutas) {
      if (esRutaRemota(ruta)) {
        resultado.add(ruta);
        continue;
      }
      final path = _rutaDeObjeto(ruta);
      await api.uploadBinary(
        path,
        await File(ruta).readAsBytes(),
        fileOptions: FileOptions(
          contentType: _mimeDe(ruta),
          upsert: false,
        ),
      );
      resultado.add(api.getPublicUrl(path));
    }
    return List.unmodifiable(resultado);
  }

  /// El `PATCH` de la columna con la lista final de URLs.
  Future<void> _actualizarImagenes(Manualidad manualidad) async {
    await cliente
        .from(_manualidades)
        .update({'imagenes': imagenesCanonicas(manualidad.imagenes)})
        .eq('id', manualidad.id);
  }

  Future<List<String>> _imagenesGuardadas(String id) async {
    final fila = await cliente
        .from(_manualidades)
        .select('imagenes')
        .eq('id', id)
        .single();
    return leerImagenes(fila['imagenes']) ?? const [];
  }

  /// Quitar una foto y guardar no puede dejar el objeto en el bucket: sin esto el
  /// bucket crecería sin límite. Es la diferencia entre lo que había y lo que
  /// quedó.
  Future<void> _borrarImagenesHuerfanas(
    List<String> anteriores,
    List<String>? nuevas,
  ) async {
    final nuevasSet = nuevas?.toSet() ?? const <String>{};
    final aBorrar = <String>[];
    for (final url in anteriores) {
      if (nuevasSet.contains(url)) continue;
      final path = _rutaDeObjetoDeUrl(url);
      if (path != null) aBorrar.add(path);
    }
    if (aBorrar.isEmpty) return;
    await cliente.storage.from(_bucket).remove(aBorrar);
  }

  /// El tope de tres es la segunda de las tres capas: `ControlImagenes` no deja
  /// elegir más y la columna lo vuelve a exigir con un `CHECK`, pero el
  /// repositorio es el que se asegura de que un bug futuro del control falle
  /// **antes** de subir cuatro objetos y de dejar la fila a medias.
  ///
  /// `crear` y `actualizar` la llaman antes de su primer viaje, para que un
  /// `ArgumentError` no deje una fila escrita a medias.
  ///
  /// `ArgumentError` y no un estado imposible del sistema porque la lista es un
  /// argumento inválido. Lo captura `_escribir`, que muestra el snackbar fijo de
  /// fallo y no anuncia el alta.
  static void _verificarTopeDeImagenes(List<String>? rutas) {
    if (rutas != null && rutas.length > maxImagenesManualidad) {
      throw ArgumentError.value(
        rutas.length,
        'imagenes',
        'un trabajo admite hasta $maxImagenesManualidad imágenes de referencia',
      );
    }
  }

  /// `manualidades/{microsegundos}-{8 caracteres aleatorios}.{ext}`.
  ///
  /// La ruta **no lleva el `id` de la fila** a propósito: en el alta el
  /// formulario manda `id: ''` y `gen_random_uuid()` responde después del insert,
  /// así que una ruta con el id solo se podría armar en un segundo viaje. Con una
  /// ruta aleatoria, subir y guardar son independientes.
  String _rutaDeObjeto(String ruta) {
    final extension = _extension(ruta).replaceAll(RegExp('[^a-z0-9]'), '');
    final sufijo = extension.isEmpty ? 'jpg' : extension;
    final aleatorio = _rnd.nextInt(0x100000000).toRadixString(16).padLeft(8, '0');
    return '$_bucket/${DateTime.now().microsecondsSinceEpoch}-$aleatorio.$sufijo';
  }

  /// La inversa de [getPublicUrl]: la ruta del objeto es lo que va detrás de
  /// `/object/public/`, y ya incluye el bucket. `null` cuando la URL no parece
  /// del bucket —mejor no borrar nada que borrar el objeto equivocado—.
  String? _rutaDeObjetoDeUrl(String url) {
    const marca = '/object/public/';
    final indice = url.indexOf(marca);
    if (indice < 0) return null;
    final path = url.substring(indice + marca.length);
    return path.startsWith('$_bucket/') ? path : null;
  }

  String _extension(String ruta) {
    final punto = ruta.lastIndexOf('.');
    if (punto < 0 || punto == ruta.length - 1) return 'jpg';
    return ruta.substring(punto + 1).toLowerCase();
  }

  /// El bucket solo admite los cuatro tipos de [allowed_mime_types], y el que
  /// importa es `image/heic`: con `imageQuality` puesto, iOS recodifica a HEIC y
  /// sin ese valor la subida falla en iPhone.
  String _mimeDe(String ruta) => switch (_extension(ruta)) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' || 'heif' => 'image/heic',
    _ => 'image/jpeg',
  };
}