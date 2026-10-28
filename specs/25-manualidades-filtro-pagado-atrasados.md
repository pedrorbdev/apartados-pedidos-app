# SPEC 25 — Filtro "Pagado" para manualidades pendientes/retrasados con saldo 0

**Estado:** Aprobado  
**Fecha:** 2026-10-28  
**Dependencias:** Ninguna  
**Objetivo:** Añadir un acceso directo en la lista de manualidades para filtrar los trabajos que se encuentran en estado Pendiente o Retrasado, pero que ya se encuentran completamente pagados (saldo 0) y aún no han sido entregados.

## Alcance

### En alcance

- Añadir la opción `Pagado` dentro de los **filtros en línea existentes** de la **lista de manualidades** (pantalla principal del módulo).
- Al activarlo, mostrar únicamente manualidades con **estado efectivo = Pendiente o Retrasado** y **saldo = 0** según el getter financiero existente.
- Reutilizar la lógica existente para el cálculo de `Retrasado` (basada en `ahoraEnZonaBase()` / `diaCanonico`, sin modificarla).
- Reutilizar la lógica existente para el cálculo de saldo/suma de abonos.
- Respetar la lógica actual del **historial de manualidades**: se muestran los trabajos cuyo `esCerrado` sea true (`Entregado` o `Cancelado`), sin modificarla.
- Permitir que este filtro sea **combinable con la búsqueda**.
- Aplicable únicamente al módulo de manualidades.

### Fuera de alcance

- Módulos `pedidos` y `apartados`.
- Modificar la regla base que define el estado `Retrasado`.
- Modificar la lógica de "enviar al historial". Únicamente se respeta tal como ya existe.
- Modificar el modelo de datos, tablas o repositorios (se espera cálculo en capa de UI/filtros).
- Cambiar el comportamiento de "Pagado" en otros contextos (detalle, altas, etc).
- Crear nuevos estados o flags persistidos.
- Añadir un bottom sheet nuevo de filtros; se conservan los controles en línea existentes.

## Modelo de datos

**No se requiere añadir nuevos campos al modelo.**

Se utilizarán los campos y getters ya existentes:

- `costoCalculado` (total), `anticipo`, `abonos` y `pagado` (fuentes del getter existente `saldo`)
- `estado` (o la derivación que ya use la lista para obtener `Pendiente`/`Retrasado`)
- `fechaEntrega` (para mantener la coherencia con el cálculo canónico de días)

El criterio a aplicar es puramente derivado:

`saldo = Manualidad.saldo` (cálculo existente a partir del costo, anticipo y abonos; el switch `pagado` también lo cubre)

`cumple = (estadoEfectivo == Pendiente || estadoEfectivo == Retrasado) && (saldo == 0)`

## Plan de implementación

1. **Localizar lógica de filtros** - Encontrar el controlador/provider/state que maneja los filtros en línea de la lista de manualidades.
2. **Definir el criterio unificado** - Crear o reutilizar una función que determine si un elemento cumple el criterio: `(Pendiente || Retrasado) && Manualidad.saldo == 0` con **comparación estricta a 0**.
3. **Añadir el filtro `Pagado` a los filtros en línea** - Integrarlo junto a los chips de estado existentes, con su estado activo/inactivo y siguiendo el estilo y estructura actuales.
4. **Aplicar filtrado** - Al tenerlo activo, aplicar el criterio anterior. Debe seguir funcionando con el texto de búsqueda sin limpiar ni sobreescribirlo. **No** debe mostrar trabajos cerrados (`Entregado` o `Cancelado`).
5. **Respetar regla de historial** - Verificar que no se altera la condición existente basada en `esCerrado` (`Entregado` o `Cancelado`). Los trabajos pagados en `Pendiente`/`Retrasado` deben seguir en la lista principal.
6. **Validar con lógica de fechas** - Verificar que no se rompe el comportamiento de zona horaria (debe seguir usando `diaCanonico`/`ahoraEnZonaBase()`).
7. **Pruebas manuales** - Probar casos: pagado y pendiente, pagado y retrasado, parcialmente pagado + retrasado, sin abonos + retrasado, pagado + entregado (no debe aparecer en lista principal / debe ir a historial), y combinación con búsqueda activa.

## Criterios de aceptación

- [ ] Entre los **filtros en línea** de la lista de manualidades existe la opción `Pagado`.
- [ ] Al activarlo, solo se muestran manualidades con estado efectivo `Pendiente` o `Retrasado` y con `Manualidad.saldo` **estrictamente igual a 0**.
- [ ] Los trabajos con estado `Entregado` o `Cancelado` **nunca** aparecen con este filtro. La lógica existente del historial, basada en `esCerrado`, no se modifica.
- [ ] Los manualidades pagados con estado `Pendiente` o `Retrasado` **permanecen en la lista principal** y sí aparecen al activar el filtro `Pagado`.
- [ ] El filtro `Pagado` es **combinable con la búsqueda** (el texto del buscador se conserva y se aplica junto al filtro).
- [ ] El cálculo de `Retrasado` no se modifica ni se altera su comportamiento.
- [ ] La lógica para enviar al historial **no se modifica**: siguen apareciendo allí los trabajos cuyo `esCerrado` sea true (`Entregado` o `Cancelado`).
- [ ] Funciona correctamente con la lógica de día canónico (no depende de la zona horaria del dispositivo).
- [ ] No afecta a las listas de `pedidos` ni `apartados`.
- [ ] Se reutiliza el saldo existente, derivado del costo de productos, anticipo, abonos y el switch `pagado`.

## Decisiones tomadas y descartadas

- **Tomada:** Ubicar `Pagado` junto a los filtros en línea existentes para mantenerlo coherente con la interfaz actual de la lista.
- **Tomada:** Comparación **estricta** a 0 (`saldo == 0`). No se añade margen/epsilon en este spec.
- **Tomada:** Filtrar por derivado (saldo 0) en lugar de añadir un nuevo campo persistido. Más barato, menos riesgo de inconsistencia con abonos.
- **Tomada:** Limitar el filtro a `Pendiente` o `Retrasado`. Ahí es donde tiene sentido este acceso directo, ya que esos trabajos aún no han sido marcados como `Entregado`.
- **Tomada:** Preservar la lógica existente del historial: se filtra por `esCerrado`, que incluye `Entregado` y `Cancelado`.
- **Tomada:** Hacerlo combinable con búsqueda.
- **Descartada:** Cambiar el cálculo global del estado `Retrasado`. Se trata de un acceso directo/filtrado, no de una refactorización de esa regla.
- **Descartada:** Mover manualidades `Pendiente`/`Retrasado` al historial por el hecho de estar pagados. Eso queda explícitamente fuera.
- **Descartada:** Extender a `pedidos`/`apartados` en este spec.
- **Descartada:** Añadir un bottom sheet nuevo para filtros; la lista conserva sus controles en línea actuales.

## Riesgos identificados

- **Fuente de verdad del saldo:** Usar `Manualidad.saldo`, el mismo cálculo financiero existente en la lista/detalle, para evitar discrepancias entre ambas vistas.
- **Interacción con el filtro de estados existente:** Al activar `Pagado` se aplica el subconjunto `Pendiente`/`Retrasado` junto con los filtros en línea, sin generar combinaciones contradictorias.
- **Regla de historial:** Confirmar que no exista ningún flujo que ya esté enviando al historial por "saldo 0". En caso de que lo haya, este spec **no debe** tocarlo, solo debe respetarlo.
- **Valores monetarios con decimales:** Al ser comparación estricta a 0, cualquier residuo por redondeo impediría que un trabajo efectivamente cubierto aparezca. Si esto ocurre en la práctica, se evaluará en un spec aparte (no en el alcance de este).
