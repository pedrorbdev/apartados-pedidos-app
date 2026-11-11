import '../models/manualidad.dart';
import 'mock_manualidades.dart';

/// Fuente de datos del módulo Pedidos de Manualidades (SPEC 20).
///
/// Las pantallas ya no tocan `mockManualidades`: hablan con esta interfaz y no
/// saben si detrás hay memoria o Supabase. Todas las operaciones son asíncronas
/// aunque la implementación en memoria resuelva en el acto, porque la de red no
/// puede.
///
/// [crear] y [actualizar] devuelven **el registro ya persistido**, con el id que
/// le puso la fuente: el modelo que entra es un borrador y el que sale es el que
/// se puede volver a leer. En Supabase ese id lo genera `gen_random_uuid()`.
abstract class ManualidadesRepository {
  /// Todos los trabajos, con sus productos, abonos e imágenes. Sin filtros:
  /// cada pantalla decide en Dart (la lista con `!esCerrado`, el historial con
  /// `esCerrado`), igual que en los módulos 1 y 3.
  Future<List<Manualidad>> listar();

  /// El `id` de [manualidad] se ignora: lo asigna la fuente.
  Future<Manualidad> crear(Manualidad manualidad);

  /// Localiza por [Manualidad.id] y reemplaza la fila, sus productos, sus
  /// abonos y sus imágenes.
  Future<Manualidad> actualizar(Manualidad manualidad);

  /// Productos y abonos caen por el `ON DELETE CASCADE`.
  Future<void> eliminar(String id);
}

/// La fuente con la que arranca la app cuando la build no trae credenciales de
/// Supabase, y la que usan las pruebas.
///
/// Envuelve `mockManualidades` **en vivo**: lee y escribe esa misma lista, sin
/// copiarla, así que quien la toca por fuera (las pruebas) sigue viendo los
/// efectos. Por eso el constructor es `const` y no hay estado: dos instancias
/// son la misma fuente.
class ManualidadesMockRepository implements ManualidadesRepository {
  const ManualidadesMockRepository();

  /// Devuelve los mismos objetos, no copias: `FiltroLista` compara por
  /// identidad, así que recargar sin cambios no reconstruye las tarjetas.
  @override
  Future<List<Manualidad>> listar() async => mockManualidades.toList();

  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    final nuevo = _conId(manualidad, _siguienteId());
    mockManualidades.add(nuevo);
    return nuevo;
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    final indice = mockManualidades.indexWhere((m) => m.id == manualidad.id);
    if (indice < 0) return manualidad;
    mockManualidades[indice] = manualidad;
    return manualidad;
  }

  @override
  Future<void> eliminar(String id) async {
    mockManualidades.removeWhere((m) => m.id == id);
  }

  /// `m001`, `m002`… como en los mocks. En Supabase lo pone la base.
  static String _siguienteId() =>
      'm${(mockManualidades.length + 1).toString().padLeft(3, '0')}';

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano.
  static Manualidad _conId(Manualidad manualidad, String id) => Manualidad(
        id: id,
        cliente: manualidad.cliente,
        producto: manualidad.producto,
        telefono: manualidad.telefono,
        fechaEntrega: manualidad.fechaEntrega,
        estado: manualidad.estado,
        creadoPor: manualidad.creadoPor,
        createdAt: manualidad.createdAt,
        fechaCierre: manualidad.fechaCierre,
        anticipo: manualidad.anticipo,
        pagado: manualidad.pagado,
        imagenes: manualidad.imagenes,
        productos: manualidad.productos,
        abonos: manualidad.abonos,
        actualizadoEn: manualidad.actualizadoEn,
      );
}
