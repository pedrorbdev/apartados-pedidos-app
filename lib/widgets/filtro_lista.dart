import 'package:flutter/widgets.dart';

/// Caché del resultado de un filtro de lista y del widget que lo pinta
/// (SPEC 17).
///
/// Escribir en el buscador de una lista reevalúa el filtro y vuelve a construir
/// la pantalla, y con ella el campo de búsqueda, la fila de chips y todas las
/// tarjetas visibles. Casi nada de eso depende del texto: las tarjetas solo
/// cambian si los resultados cambian, y el campo de búsqueda cambia porque el
/// propio `EditableText` ya se reconstruye al teclear.
///
/// Esta clase resuelve lo que sí depende del filtro:
///
/// * [refiltrar] devuelve la **misma instancia** de lista mientras sus
///   elementos sean los mismos —comparados por identidad, que es lo que
///   distingue un registro editado de uno intacto—, de modo que
///   [pintar] pueda devolver el `ListView` cacheado y las tarjetas no se
///   reconstruyan.
/// * [pintar] no invalida nada por su cuenta: solo lo hace [refiltrar], y
///   únicamente cuando el resultado cambió de verdad.
///
/// El `setState` sigue siendo el que redibuja, así que el comportamiento no
/// cambia: la lista se actualiza en el mismo frame, los filtros se leen igual y
/// la lista vacía se sigue mostrando con sus textos.
class FiltroLista<T> {
  FiltroLista(this._calcular);

  final List<T> Function() _calcular;

  List<T> _items = const [];
  Widget? _widget;

  /// Los resultados del último [refiltrar], con la instancia estable mientras no
  /// cambian.
  List<T> get items => _items;

  /// Recalcula el filtro. Devuelve `true` solo cuando el resultado cambió, que
  /// es el único caso en que hay que rehacer la lista.
  bool refiltrar() {
    final calculado = _calcular();
    if (_mismosElementos(calculado, _items)) {
      return false;
    }
    _items = calculado;
    _widget = null;
    return true;
  }

  /// Libera el widget cacheado aunque los resultados sigan siendo los mismos.
  /// Se usa cuando cambió algo que la lista pinta y el filtro no ve.
  void invalidar() => _widget = null;

  /// El widget de la lista, construido con [construir] la primera vez que los
  /// resultados cambian y devuelto tal cual mientras no cambien.
  Widget pintar(Widget Function(List<T> items) construir) {
    final cacheado = _widget;
    if (cacheado != null) {
      return cacheado;
    }
    return _widget = construir(_items);
  }

  static bool _mismosElementos<T>(List<T> a, List<T> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) {
        return false;
      }
    }
    return true;
  }
}
