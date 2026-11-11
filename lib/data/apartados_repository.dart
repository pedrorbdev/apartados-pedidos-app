import '../models/apartado.dart';
import 'mock_apartados.dart';

/// Fuente de datos del módulo Apartados (SPEC 19).
///
/// Las pantallas ya no tocan `mockApartados`: hablan con esta interfaz y no saben
/// si detrás hay memoria o Supabase. Todas las operaciones son asíncronas aunque
/// la implementación en memoria resuelva en el acto, porque la de red no puede.
///
/// [crear] y [actualizar] devuelven **el registro ya persistido**, con el id que
/// le puso la fuente: el modelo que entra es un borrador y el que sale es el que
/// se puede volver a leer. En Supabase ese id lo genera `gen_random_uuid()`.
///
/// Cuatro métodos y ni uno más. No hay `obtener` ni `listarStream` porque nadie
/// los usa, y no hay `incluirCerrados` porque la base no podría cumplirlo: ver
/// [listar].
abstract class ApartadosRepository {
  /// Todos los apartados, con sus productos y abonos. Sin filtros: `esCerrado`
  /// sale de `saldo <= 0`, y `saldo` sale de sumar las dos tablas hijas, así
  /// que la base no puede decidir cuáles son. Cada pantalla filtra en Dart
  /// (la lista con `!esCerrado`, el historial con `esCerrado`).
  Future<List<Apartado>> listar();

  /// El `id` de [apartado] se ignora: lo asigna la fuente.
  Future<Apartado> crear(Apartado apartado);

  /// Localiza por [Apartado.id] y reemplaza la fila, sus productos y sus abonos.
  Future<Apartado> actualizar(Apartado apartado);

  /// Productos y abonos caen por el `ON DELETE CASCADE`.
  Future<void> eliminar(String id);
}

/// La fuente con la que arrancan las pantallas cuando no se pasa otra, y la que
/// usan las pruebas.
///
/// Envuelve `mockApartados` **en vivo**: lee y escribe esa misma lista, sin
/// copiarla, así que quien la toca por fuera (las pruebas) sigue viendo los
/// efectos. Por eso el constructor es `const` y no hay estado: dos instancias
/// son la misma fuente.
class ApartadosMockRepository implements ApartadosRepository {
  const ApartadosMockRepository();

  /// Devuelve los mismos objetos, no copias: `FiltroLista` compara por
  /// identidad, así que recargar sin cambios no reconstruye las tarjetas.
  @override
  Future<List<Apartado>> listar() async => mockApartados.toList();

  @override
  Future<Apartado> crear(Apartado apartado) async {
    final nuevo = _conId(apartado, _siguienteId());
    mockApartados.add(nuevo);
    return nuevo;
  }

  @override
  Future<Apartado> actualizar(Apartado apartado) async {
    final indice = mockApartados.indexWhere((a) => a.id == apartado.id);
    // No se da: el detalle devuelve el mismo `Apartado` que recibió, así que el
    // id siempre está. Si llegara, no se inserta —un `actualizar` que agrega un
    // apartado nuevo es peor que uno que no hace nada.
    if (indice < 0) return apartado;
    mockApartados[indice] = apartado;
    return apartado;
  }

  @override
  Future<void> eliminar(String id) async {
    mockApartados.removeWhere((a) => a.id == id);
  }

  /// `A-001`, `A-002`… como en los mocks. En Supabase lo pone la base.
  static String _siguienteId() =>
      'A-${(mockApartados.length + 1).toString().padLeft(3, '0')}';

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano.
  static Apartado _conId(Apartado apartado, String id) => Apartado(
    id: id,
    cliente: apartado.cliente,
    creadoPor: apartado.creadoPor,
    fechaCreacion: apartado.fechaCreacion,
    vencimiento: apartado.vencimiento,
    telefono: apartado.telefono,
    productos: apartado.productos,
    abonos: apartado.abonos,
    fechaCierre: apartado.fechaCierre,
    actualizadoEn: apartado.actualizadoEn,
  );
}