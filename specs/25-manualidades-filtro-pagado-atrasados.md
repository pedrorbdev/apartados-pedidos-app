# SPEC 25 — Filtro "Pagado" para manualidades pendientes/retrasados con saldo 0

**Estado:** Aprobado  
**Fecha:** 2026-10-28  
**Dependencias:** Ninguna  
**Objetivo:** Añadir un acceso directo en la lista de manualidades para filtrar los trabajos que se encuentran en estado Pendiente o Retrasado, pero que ya se encuentran completamente pagados (saldo 0) y aún no han sido entregados.

## Alcance

### En alcance

- Añadir la opción `Pagado` dentro del **bottom sheet de filtros** de la **lista de manualidades** (pantalla principal del módulo).
- Al activarlo, mostrar únicamente manualidades con **estado = Pendiente o Retrasado** y **saldo = 0** (total - suma de abonos = 0).
- Reutilizar la lógica existente para el cálculo de `Retrasado` (basada en `ahoraEnZonaBase()` / `diaCanonico`, sin modificarla).
- Reutilizar la lógica existente para el cálculo de saldo/suma de abonos.
- Respetar la regla: **únicamente** cuando el estado sea `Entregado` es cuando el trabajo debe ir al **historial de manualidades**.
- Permitir que este filtro sea **combinable con la búsqueda**.
- Aplicable únicamente al módulo de manualidades.

### Fuera de alcance

- Módulos `pedidos` y `apartados`.
- Modificar la regla base que define el estado `Retrasado`.
- Modificar la lógica de "enviar al historial". Únicamente se respeta tal como ya existe.
- Modificar el modelo de datos, tablas o repositorios (se espera cálculo en capa de UI/filtros).
- Cambiar el comportamiento de "Pagado" en otros contextos (detalle, altas, etc).
- Crear nuevos estados o flags persistidos.
- Añadir chips rápidos fuera del bottom sheet de filtros.

## Modelo de datos

**No se requiere añadir nuevos campos al modelo.**

Se utilizarán los campos ya existentes:

- `total`
- `abonos` (para obtener la suma de abonos)
- `estado` (o la derivación que ya use la lista para obtener `Pendiente`/`Retrasado`)
- `fecha_entrega` (para mantener la coherencia con el cálculo canónico de días)

El criterio a aplicar es puramente derivado:

`saldo = total - sumaAbonos`  
`cumple = (estado == Pendiente || estado == Retrasado) && (saldo == 0)`

## Plan de implementación

1. **Localizar lógica de filtros** - Encontrar el controlador/provider/state que maneja los filtros y el bottom sheet de la lista de manualidades.
2. **Definir el criterio unificado** - Crear o reutilizar una función que determine si un elemento cumple el criterio: `(Pendiente || Retrasado) && (total - sumaAbonos) == 0` con **comparación estricta a 0**.
3. **Añadir el filtro `Pagado` al bottom sheet** - Integrarlo dentro del bottom sheet de "Filtros" con su estado activo/inactivo, siguiendo el estilo y estructura de los filtros ya existentes.
4. **Aplicar filtrado** - Al tenerlo activo, aplicar el criterio anterior. Debe seguir funcionando con el texto de búsqueda sin limpiar ni sobreescribirlo. **No** debe mostrar trabajos con estado `Entregado`.
5. **Respetar regla de historial** - Verificar que no se altera la condición para enviar al historial. **Solo** debe enviarse al historial cuando el estado sea `Entregado`. Los trabajos pagados en `Pendiente`/`Retrasado` deben seguir en la lista principal.
6. **Validar con lógica de fechas** - Verificar que no se rompe el comportamiento de zona horaria (debe seguir usando `diaCanonico`/`ahoraEnZonaBase()`).
7. **Pruebas manuales** - Probar casos: pagado y pendiente, pagado y retrasado, parcialmente pagado + retrasado, sin abonos + retrasado, pagado + entregado (no debe aparecer en lista principal / debe ir a historial), y combinación con búsqueda activa.

## Criterios de aceptación

- [ ] En el **bottom sheet de filtros** de la lista de manualidades existe la opción `Pagado`.
- [ ] Al activarlo, solo se muestran manualidades con estado `Pendiente` o `Retrasado` y con saldo **estrictamente 0** (`total - sumaAbonos == 0`).
- [ ] Los manualidades con estado `Entregado` **nunca** aparecen con este filtro, independientemente de si están pagados. La única forma de que un manualidad vaya al historial es que su estado sea `Entregado`.
- [ ] Los manualidades pagados con estado `Pendiente` o `Retrasado` **permanecen en la lista principal** y sí aparecen al activar el filtro `Pagado`.
- [ ] El filtro `Pagado` es **combinable con la búsqueda** (el texto del buscador se conserva y se aplica junto al filtro).
- [ ] El cálculo de `Retrasado` no se modifica ni se altera su comportamiento.
- [ ] La lógica para enviar al historial **no se modifica**. Solo se respeta que es exclusiva para estado `Entregado`.
- [ ] Funciona correctamente con la lógica de día canónico (no depende de la zona horaria del dispositivo).
- [ ] No afecta a las listas de `pedidos` ni `apartados`.
- [ ] La suma de abonos se utiliza correctamente para calcular el saldo.

## Decisiones tomadas y descartadas

- **Tomada:** Ubicar `Pagado` dentro del **bottom sheet de filtros** para mantenerlo coherente con el resto de filtros existentes.
- **Tomada:** Comparación **estricta** a 0 (`== 0`). No se añade margen/epsilon en este spec.
- **Tomada:** Filtrar por derivado (saldo 0) en lugar de añadir un nuevo campo persistido. Más barato, menos riesgo de inconsistencia con abonos.
- **Tomada:** Limitar el filtro a `Pendiente` o `Retrasado`. Ahí es donde tiene sentido este acceso directo, ya que esos trabajos aún no han sido marcados como `Entregado`.
- **Tomada:** Respetar la regla existente: **solo** con estado `Entregado` va al historial. No se generaliza a otros estados.
- **Tomada:** Hacerlo combinable con búsqueda.
- **Descartada:** Cambiar el cálculo global del estado `Retrasado`. Se trata de un acceso directo/filtrado, no de una refactorización de esa regla.
- **Descartada:** Mover manualidades `Pendiente`/`Retrasado` al historial por el hecho de estar pagados. Eso queda explícitamente fuera.
- **Descartada:** Extender a `pedidos`/`apartados` en este spec.
- **Descartada:** Usar un chip rápido fuera del bottom sheet.

## Riesgos identificados

- **Fuente de verdad del saldo:** Asegurarse de usar exactamente el mismo cálculo de suma de abonos que ya se utiliza en la lista/detalle para evitar discrepancias entre ambas vistas.
- **Interacción con el filtro de estados existente:** Si ya existe un filtro de estados en ese bottom sheet, hay que tener cuidado para que al activar `Pagado` se aplique correctamente el subconjunto `Pendiente`/`Retrasado` sin generar combinaciones contradictorias.
- **Regla de historial:** Confirmar que no exista ningún flujo que ya esté enviando al historial por "saldo 0". En caso de que lo haya, este spec **no debe** tocarlo, solo debe respetarlo.
- **Valores monetarios con decimales:** Al ser comparación estricta a 0, cualquier residuo por redondeo impediría que un trabajo efectivamente cubierto aparezca. Si esto ocurre en la práctica, se evaluará en un spec aparte (no en el alcance de este).
