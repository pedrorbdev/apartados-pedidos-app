import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/manualidad.dart';
import '../widgets/ruta_imagen.dart';
import 'manualidad_mapeo.dart';
import 'manualidades_repository.dart';



class ManualidadesSupabaseRepository implements ManualidadesRepository {
  const ManualidadesSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _manualidades = 'manualidades';
  static const String _productos = 'productos_manualidades';
  static const String _abonos = 'abonos_manualidades';

  /// El bucket **es** el prefijo que [esRutaDeObjeto] reconoce, así que uno solo
  /// de los dos puede mentir: si se cambiaran por separado, la app firmaría
  /// rutas de un bucket y subiría a otro.
  static const String _bucket = prefijoImagenesManualidad;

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

  /// Una fila puntual con sus hijos. La usa el sincronizador para comparar la
  /// versión remota (`actualizado_en`) antes de pisarla (SPEC 27).
  Future<Manualidad?> obtener(String id) async {
    final fila = await cliente
        .from(_manualidades)
        .select(selectConHijos)
        .eq('id', id)
        .maybeSingle();
    return fila == null ? null : manualidadDesdeFila(fila);
  }

  /// El alta manda el `id` del modelo cuando ya lo tiene (SPEC 27): el push del
  /// sincronizador sube un registro que nació en SQLite y el id tiene que ser el
  /// mismo en los dos lados. Con `id` vacío lo pone `gen_random_uuid()`.
  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    _verificarTopeDeImagenes(manualidad.imagenes);
    final rutas = _rutasDeObjeto(manualidad.imagenes);
    final fila = await cliente
        .from(_manualidades)
        .insert(
          filaDesdeManualidad(
            manualidad.copyWith(imagenes: rutas),
            incluirId: true,
          ),
        )
        .select(selectConHijos)
        .single();
    return _guardar(manualidadDesdeFila(fila), manualidad, rutas);
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    _verificarTopeDeImagenes(manualidad.imagenes);
    final imagenesPrevias = await _imagenesGuardadas(manualidad.id);
    final rutas = _rutasDeObjeto(manualidad.imagenes);
    final fila = await cliente
        .from(_manualidades)
        .update(filaDesdeManualidad(manualidad.copyWith(imagenes: rutas)))
        .eq('id', manualidad.id)
        .select(selectConHijos)
        .single();
    final guardada = await _guardar(
      manualidadDesdeFila(fila),
      manualidad,
      rutas,
    );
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
  ///
  /// [rutasDeImagen] es lo que ya fue escrito en la columna, y [delFormulario] es
  /// el modelo tal como lo armó el formulario, con las rutas de la caché. Los dos
  /// van por separado porque son las dos mitades de lo mismo: la primera dice qué
  /// hay en el bucket —o debería haber— y la segunda dónde está el archivo para
  /// subirlo.
  Future<Manualidad> _guardar(
    Manualidad desdeLaFila,
    Manualidad delFormulario,
    List<String>? rutasDeImagen,
  ) async {
    await _subirImagenes(delFormulario.imagenes, rutasDeImagen);
    final guardado = desdeLaFila.copyWith(
      productos: List.unmodifiable(delFormulario.productos ?? const []),
      abonos: List.unmodifiable(delFormulario.abonos),
      imagenes: rutasDeImagen,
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
    return guardado;
  }

  /// El nombre del objeto que le toca a cada entrada, en el mismo orden.
  ///
  /// Una entrada ya subida se queda con su ruta: son fotos de una edición
  /// anterior que ya están en el bucket y volver a subirlas las borraría.
  /// Cualquier otra —la foto recién capturada— recibe un nombre nuevo.
  ///
  /// Se calcula **antes** de la primera escritura a propósito: la fila se escribe
  /// una sola vez con la lista definitiva y no hace falta el `PATCH` que SPEC 20
  /// pagaba para dejar las URLs finales. Si la subida de una foto falla, la fila
  /// queda apuntando a un objeto que no está, que se ve como un trabajo sin foto y
  /// no como un trabajo a medias.
  List<String>? _rutasDeObjeto(List<String>? rutas) {
    if (rutas == null || rutas.isEmpty) return null;
    return List.unmodifiable(
      rutas.map((ruta) => esRutaDeObjeto(ruta) ? ruta : _rutaDeObjeto(ruta)),
    );
  }

  /// Sube lo local. Una entrada ya subida se queda con su ruta, sin volver al
  /// bucket: son fotos de una edición anterior.
  ///
  /// [rutas] y [destinos] van en el mismo orden y la misma longitud porque los dos
  /// salen de [_rutasDeObjeto]: lo que sube es lo que ya está escrito en la fila.
  Future<void> _subirImagenes(
    List<String>? rutas,
    List<String>? destinos,
  ) async {
    if (rutas == null || destinos == null) return;
    final api = cliente.storage.from(_bucket);
    for (var i = 0; i < rutas.length; i++) {
      final ruta = rutas[i];
      if (esRutaDeObjeto(ruta)) continue;
      await api.uploadBinary(
        destinos[i],
        await File(ruta).readAsBytes(),
        fileOptions: FileOptions(contentType: _mimeDe(ruta), upsert: false),
      );
    }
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
  /// quedó, y las dos listas ya son rutas —la columna las guarda—, así que la
  /// huérfana es una resta y nada más.
  Future<void> _borrarImagenesHuerfanas(
    List<String> anteriores,
    List<String>? nuevas,
  ) async {
    final nuevasSet = nuevas?.toSet() ?? const <String>{};
    final aBorrar = anteriores
        .where((ruta) => !nuevasSet.contains(ruta))
        .toList();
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
  ///
  /// Y no lleva ninguna otra cosa: es un nombre, no un resultado. Se conoce antes
  /// de subir el archivo, que es lo que permite escribir la fila una sola vez
  /// (SPEC 22 §6.4).
  String _rutaDeObjeto(String ruta) {
    final extension = _extension(ruta).replaceAll(RegExp('[^a-z0-9]'), '');
    final sufijo = extension.isEmpty ? 'jpg' : extension;
    final aleatorio = _rnd
        .nextInt(0x100000000)
        .toRadixString(16)
        .padLeft(8, '0');
    return '$_bucket/${DateTime.now().microsecondsSinceEpoch}-$aleatorio.$sufijo';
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
