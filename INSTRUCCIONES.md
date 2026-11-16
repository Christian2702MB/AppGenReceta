# Instrucciones para levantar AppGenReceta

Al analizar este proyecto, vemos que tiene una arquitectura e infraestructura **idénticas** a las del proyecto `AppCalidadHilos`. También es una aplicación **ASP.NET MVC** bajo **.NET Framework 4.5.2** y utiliza la **misma base de datos** (`LibroReclamaciones`).

Para levantarlo en tu máquina, los pasos son prácticamente los mismos:

### 1. Requisitos previos
* **Visual Studio** con la carga de trabajo de "Desarrollo de ASP.NET y web" y soporte para **.NET Framework 4.5.2** instalado.
* **SQL Server** instalado.

### 2. Base de Datos
Como comparte la base de datos `LibroReclamaciones` con el otro proyecto, si ya la creaste, puedes reutilizarla. Si el proyecto requiere tablas adicionales, asegúrate de ejecutar los scripts ubicados en las carpetas `ScriptsDB` o `Scripts_SQL` dentro de la carpeta de este proyecto.

### 3. Actualizar la Cadena de Conexión (Connection String)
Abre el archivo `Web.config` y actualiza la sección `<connectionStrings>` para que apunte a tu servidor SQL local, de la misma forma que lo hiciste en el otro proyecto:
```xml
<connectionStrings>
    <add name="SenatiLR_SQL" connectionString="server=TU_SERVIDOR_SQL; database=LibroReclamaciones; User Id=tu_usuario; Pwd=tu_contraseña" />
</connectionStrings>
```

### 4. Compilar y Ejecutar en Visual Studio
1. Abre el archivo de solución `AppGenReceta.sln` con Visual Studio.
2. En el Explorador de Soluciones, haz clic derecho sobre el proyecto principal (**AppGenReceta.Web**) y selecciona **"Establecer como proyecto de inicio"**.
3. Restaura los paquetes NuGet (clic derecho en la solución -> "Restaurar paquetes NuGet").
4. Presiona **F5** para iniciar la depuración y levantar la aplicación web en tu navegador.

---

## Lecciones aprendidas

Base de conocimiento para no empezar desde cero en futuras sesiones. Agregar una entrada nueva cada vez que se resuelva un problema no obvio.

### Formato de cada entrada
* **Contexto / síntoma:** qué pasó o qué se intentaba hacer.
* **Causa:** por qué ocurría.
* **Solución:** qué se hizo.
* **Prevención:** cómo evitarlo la próxima vez.

### Entradas

#### Proyecto hermano con la misma infraestructura
* **Contexto:** AppGenReceta comparte arquitectura (ASP.NET MVC, .NET Framework 4.5.2) y base de datos (`LibroReclamaciones`) con `AppCalidadHilos`.
* **Solución:** reutilizar la base de datos y la forma de configurar el connection string (`SenatiLR_SQL`) del otro proyecto.
* **Prevención:** antes de configurar algo desde cero, revisar cómo se resolvió en `AppCalidadHilos`.

#### Archivos de configuración local en el control de versiones
* **Contexto:** `Web.config`, `*.csproj`, `packages.config` y `FolderProfile.pubxml` aparecen modificados con frecuencia (connection string local, restauración de paquetes NuGet, perfiles de publicación).
* **Prevención:** no commitear credenciales ni servidores locales en `Web.config`; revisar el `git diff` de estos archivos antes de cada commit.

#### Scripts SQL
* **Contexto:** las tablas adicionales viven en `ScriptsDB` / `Scripts_SQL`.
* **Prevención:** guardar los scripts ahí (no sueltos en la raíz, como `search_1mm211.sql`) y documentar en qué orden ejecutarlos.

#### Módulo Logística: "Cantidad" es proporción de mezcla y el vínculo receta → fórmula es débil (noviembre 2026)
* **Contexto:** se creó el perfil "Logistica" (IdRol 8) con Horizonte de Stock, Consumo Real, Receta vs Fórmula y Parámetros (`Scripts_SQL/Modulo_Logistica.sql`, `LogisticaController`).
* **Hallazgos que cambian cualquier cálculo de demanda:**
  * La `Cantidad` de `AGR_Insumos` y `LIQ_FormulaInsumos` es **proporción de mezcla**, no g/prenda. El "Requerido = Cantidad × Prendas" de Control Operativo infla la demanda unas 250 veces (TS000292: 104 432 kg requeridos frente a 381 kg consumidos).
  * La demanda se proyecta con el consumo real por prenda del historial (Vintage ≈ 13,5 g; Plastisol ≈ 5,7 g; Waterbase ≈ 4,8 g), y la receta solo reparte ese consumo entre insumos.
  * Solo 3 de 494 fórmulas guardan `IdRecetaOrigen`. Emparejando por Item/Estilo + Combo se llega a 33. Forty Seven y Varsity casi no tienen recetas.
  * Solo un 5–10 % de las NP pendientes del ERP tiene receta o fórmula: el resto se muestra como "no estimable".
  * El stock de tintas del ERP está en el almacén **60** (Ins. Estampados) y en el **90** (Continuo QyC), no en el 51 que usa `USP_EST_OBTENER_STOCK_ACTUAL`. Es configurable en `LOG_ParametrosGenerales.AlmacenesERP`. El precio está en `LG_ITEM.Pre_UltComp` (USD/kg).
* **Prevención:**
  * No usar `Cantidad × Prendas` para comprar.
  * Para mejorar la proyección: guardar `IdRecetaOrigen` al crear fórmulas desde receta y que Desarrollo registre la receta antes de la NP.
  * En SQL 2008 no se puede usar un agregado sobre una subconsulta (`SUM(x / (SELECT ...))`); se precalcula en una tabla temporal.
  * `Prendas` es VARCHAR: convertir con `CASE WHEN ... NOT LIKE '%[^0-9]%'` para no romper la consulta.

#### Control Operativo (NPs): una liquidación por NP-Item-Combo (octubre 2026)
* **Contexto / síntoma:** el mismo NP-Item (ej. I9300-ES081071) tiene varios combos (una fila de `LIQ_Formulas` por combo). La pantalla indexaba por `NP-Item`, así que un combo pisaba a los otros y los SPs mezclaban consumos y mermas.
* **Causa:** la clave NP-Item se usaba en JS, controller y SPs como identificador de la liquidación, y `LIQ_OperacionesDetalle` / `LIQ_MER_MermasColor` no guardaban a qué fórmula pertenecía cada fila.
* **Solución:** se usa `IdFormula` como clave (script `Scripts_SQL/Add_IdFormula_Combo_Liquidacion.sql`). Las columnas nuevas son opcionales, y el parámetro `@IdFormulaSel` de los SPs también. Sin ellos todo se comporta como antes. El stock (recepción y snapshot) sigue a nivel NP-Item y se reparte entre los colores de todos los combos. Los saldos "Glob" y las devoluciones siguen a nivel NP-Item.
* **Prevención:** los SPs del repo no siempre coinciden con los desplegados. Comparar con `sp_helptext` antes de ejecutar el script. No concatenar el combo a la clave, porque los SPs parten el texto por guion. Versionado (`-Vn`) y Habilitar NP siguen a nivel NP-Item y quedaron fuera de este cambio.
* **Ajuste: mermas heredadas con varios combos (noviembre 2026, caso I8523 de Matizados):**
  * *Síntoma:* "Faltan 1 color(es) sin merma registrada", aunque la pantalla mostraba BASE como "No existe merma" (botón Merma bloqueado) y no ofrecía declarar "sin merma". Sin salida desde la pantalla.
  * *Causa:* la pantalla y los SP usaban reglas distintas para las mermas antiguas (`IdFormula` NULL). La pantalla las aceptaba con NP o `NP-Item` para cualquier combo; el SP con combo seleccionado solo con NP exacto. El `NO_MERMA` de BASE del combo 385 (07/10) contaba como "ya registrado" para el combo 509 solo en pantalla.
  * *Solución:* regla única: una merma sin `IdFormula` pertenece solo al combo más antiguo del NP-Item (`MIN(IdFormula)` no eliminado). Aplicada en `Liquidacion_DA` (suma de merma, `BloqueoMerma` y NO_MERMA de `RegistrarMermaColor`) y en los SP de `Scripts_SQL/Fix_Merma_Heredada_Combo.sql` (`LIQ_SP_AvanzarEstadoNP`, `LIQ_SP_RegistrarNoMermaGlobal`, `LIQ_MER_SP_ObtenerMermasPorColor`; se ejecutan en SSMS). Datos: `Fix_I8523_Merma_BASE_Combo509.sql` declara "No existe merma" para BASE del combo 509.
  * *Prevención:* toda regla que decide si un color/insumo "ya tiene" algo debe vivir en un solo criterio, igual en pantalla y en SP. Si se repite la condición en varios sitios, cambiarlos juntos. Los consumos/ajustes históricos sin `IdFormula` siguen con la regla antigua (se atribuyen a todos los combos del NP). Se corrigen caso por caso, asignando cada fila a su combo por fecha de creación del combo y color (ej. `Scripts_SQL/Reasignar_I8523_Movimientos_Por_Combo.sql`, con log en `LIQ_ReasignacionCombo_Log`). Esto no cambia el stock, que se calcula por NP e insumo, no por combo. Mientras no se asignen, "Retirar de Operaciones" queda bloqueado para ese combo. I8728, I8803 e I8913 siguen pendientes.

#### "Error" sin texto al pulsar acciones de Control Operativo (noviembre 2026)
* **Contexto / síntoma:** al confirmar "Solicitar Liquidación" salía un SweetAlert "Error" vacío. El SP, probado con la misma NP y combo (en una transacción revertida), respondía bien.
* **Causa:** `LiquidacionController.OnActionExecuting` redirige a Home/Index si la sesión no tiene rol Liquidador. En una llamada AJAX el navegador sigue el redirect y jQuery recibe el HTML del login: `res.success` y `res.message` quedan `undefined`. Pasa al recompilar o reiniciar el sitio (sesión InProc) con la página ya abierta, o al expirar la sesión.
* **Solución:** si `Request.IsAjaxRequest()`, el filtro responde JSON `{ success:false, sesionExpirada:true, message, error }`. En la vista, `msgError(res)` muestra un texto de respaldo cuando la respuesta no trae mensaje.
* **Prevención:** un "Error" vacío casi siempre es una respuesta no JSON. Revisar F12 → Red antes de depurar el SP. No probar POST de estados contra localhost: usa la BD de producción.

#### Botón Eliminar fórmula/liquidación reconstruido (octubre 2026)
* **Contexto / síntoma:** se perdió el trabajo del botón Eliminar, que tenía acceso restringido y condiciones de estado. No quedó en git, en `publish/` ni en las DLL.
* **Causa:** el trabajo nunca se commiteó. Además, el botón original de `MantenimientoFormulas` dependía del rol Administrador, pero `LiquidacionController.OnActionExecuting` solo deja entrar al rol Liquidador, así que nunca se veía.
* **Solución:**
  * Nueva tabla `LIQ_UsuariosAutorizados (CodUsuario, Accion='ELIMINAR_FORMULA')` y SP `LIQ_SP_UsuarioAutorizado`.
  * `LIQ_SP_EliminarFormula` valida usuario, estado (Activa/Creada) y que no haya movimientos. Marca `Eliminado=1` y `Estado='Eliminada'` (script `Scripts_SQL/Eliminar_Formula_Autorizados.sql`).
  * El botón aparece en Mantenimiento de Fórmulas y en Control Operativo; en este último elimina solo el combo.
* **Ajuste (flujo en dos pasos):**
  1. **Control Operativo** "Retirar de Operaciones" (`LIQ_SP_RetirarFormulaOperacion`): marca `RetiradaOperacion=1` y la liquidación deja de verse en el menú. Solo se permite en estado Activa y sin movimientos.
  2. **Fórmulas** "Eliminar": solo si la fórmula no está en Operaciones (nunca habilitada o ya retirada) y no tiene movimientos.
  * Las reglas viven en `LIQ_FN_FormulaEnOperacion` y `LIQ_FN_FormulaTieneMovimientos`.
* **Ajuste (noviembre 2026): retirar con consumos registrados por error** (`Scripts_SQL/Retirar_Operacion_Con_Consumos.sql`):
  * En estado Activa, si el combo solo tiene consumos propios, "Retirar de Operaciones" los anula (`Consumo Anulado`, formato `ANULADO: RETIRO DE OPERACIONES - motivo | Por | Fecha | Orig`) y retira, en una sola transacción. El stock no se guarda: se calcula sumando movimientos, así que al anular vuelve solo al NP-Item (o a la merma reutilizable si salió de Stock Merma).
  * Siguen bloqueando: ajustes, devoluciones, mermas, movimientos históricos sin `IdFormula` (compartidos con otros combos) y que la NP sea secundaria en el grupo de otra liquidación vigente. Las reglas están en `LIQ_FN_BloqueoRetiroFormula`. La pantalla consulta `LIQ_SP_PrevisualizarRetiroFormula` y muestra los consumos a anular, con una advertencia y una casilla de confirmación obligatoria.
  * Concurrencia: la pantalla envía `@ConsumosEsperados`. Si la cantidad cambió, el SP no aplica nada y pide reintentar.
  * Un combo retirado y vuelto a habilitar no recupera los consumos anulados.
* **UI:** en la tabla, la acción destructiva va como ícono secundario y la principal (Editar) con texto. Si está bloqueada se muestra un candado que explica el motivo; el botón no desaparece en silencio.
* **Prevención:** commitear al terminar cada funcionalidad. Los permisos por usuario se dan con un `INSERT` en `LIQ_UsuariosAutorizados`, no en el código. Las vistas Razor se validan con `aspnet_compiler` sobre una copia sin `obj/`.

#### Tooltips y modales que "no funcionan" en Gestión de Stock (octubre 2026)
* **Contexto / síntoma:** el tooltip de "Stock Actual" mostraba el HTML crudo y el botón "Ajuste Manual Directo" no abría el popup.
* **Causa:** la red bloquea `cdn.datatables.net` (la conexión se reinicia). DataTables no cargaba, `$(...).DataTable` lanzaba un error y el resto del `$(document).ready` no se ejecutaba: ni los tooltips de Bootstrap ni el evento del botón.
* **Solución:**
  * DataTables, Buttons y los i18n se cargan desde `cdn.jsdelivr.net` (sí accesible) en StockActual, Requerimientos, ConsumoAdicional y Movimientos.
  * En StockActual, los tooltips se inicializan antes y la tabla se protege si DataTables no carga.
* **Prevención:**
  * Si un plugin de jQuery "no hace nada", revisar la consola (F12): suele ser un error anterior en el mismo `ready`.
  * Para comprobar si un CDN es accesible: `curl -I <url>` o Edge headless.
  * No inicializar lo crítico después de librerías opcionales.

#### "Error de conexión al cargar la matriz" en Matriz de Consumos (octubre 2026)
* **Contexto / síntoma:** la pestaña Matriz de Consumos mostraba "Error de conexión". El AJAX caía en `error`, o sea una respuesta HTTP fallida y no un `success:false`.
* **Causa (más probable):** `ObtenerMatrizCruzada` devolvía `Json(...)`. JavaScriptSerializer tiene un límite de 2 MB y la matriz, con una columna por fecha/NP/color, lo supera. La serialización ocurre fuera del `try/catch`, por eso el error salía como HTTP 500.
* **Solución:** `new JsonResult { MaxJsonLength = int.MaxValue }` (mismo patrón que HomeController e InsumoEstampadoController) y `DBNull` convertido a `null`. El JS ahora muestra el código HTTP y deja el detalle en la consola.
* **Prevención:** todo endpoint que devuelva listas grandes o pivots debe usar `MaxJsonLength = int.MaxValue`.

#### NP y Prendas de recetas desde el ERP (octubre 2026)
* **Contexto:** las recetas (`AGR_Recetas`) quedan con NP "MV" / "M.V" / "S/O" y prendas de muestra. Se pidió llenarlas con la NP y las prendas reales del ERP, comparando antes y aprobando como Administrador.
* **Solución:** script `Scripts_SQL/Sincronizar_NP_Prendas_Recetas.sql` y pantalla Home/SincronizarNPRecetas (tarjeta "NP y Prendas" en el menú de administrador).
  * Candidatas: `ES_ORDPRO` (fábrica 001, no cancelada) del mismo `COD_ESTPRO` que el `EstiloPropio` de la receta.
  * El combo de la receta se cruza con `ES_ESTPROPRE.DES_PRESENT`, normalizando espacios, `-` y `'`.
  * Prendas = `dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', NP, COD_PRESENT)` (prendas del combo). El SP de aprobación las recalcula; no confía en el valor que manda la pantalla.
  * La actualización solo cambia NP, Prendas y FechaUpdate, y queda auditada en `AGR_RecetasCambiosNP`.
* **Prevención:**
  * No usar `USP_ACTUALIZAR_RECETA_SCTR_XML` para cambios puntuales: borra y reinserta colores e insumos.
  * Las fórmulas ya creadas (`LIQ_Formulas`) no se sincronizan con la receta.
  * Los scripts SQL se pueden validar sin ejecutarlos con `SET NOEXEC ON`.

#### Combo retirado que no aparece en "Habilitar NP" (octubre 2026)
* **Síntoma:** después de "Retirar de Operaciones" I9300-ES081071 · COAL, no aparecía en "Habilitar NP" para volver a activarlo. I9300-ES057402 sí aparecía.
* **Causa:**
  * `ObtenerNPsSinRecepcion` solo lista fórmulas cuyo NP-Item no tiene recepción. La recepción (9000297) es del NP-Item y la comparten todos sus combos, y retirar solo marca `RetiradaOperacion = 1`.
  * La lista además agrupaba por NP-Item y mostraba el color en lugar del cliente.
* **Solución:**
  * "Habilitar NP" muestra dos grupos: "Sin habilitar", que crea la recepción en blanco como antes, y "Retiradas de Operaciones".
  * Las retiradas se reactivan con `LIQ_SP_ReactivarFormulaOperacion`, que quita la marca y guarda usuario y fecha. No se crea otra recepción.
* **Prevención:** las marcas por combo (`RetiradaOperacion`) no deben depender de datos a nivel NP-Item (recepción). Toda acción que oculta algo necesita su camino de vuelta.

#### Varias NP candidatas en "NP y Prendas" (octubre 2026)
* **Síntoma:** recetas con 2 a 5 NP candidatas, prendas del combo mayores que el "Total NP" y NP propuestas con muy pocas prendas.
* **Causas:**
  1. El ERP genera varias NP por Estilo Propio y Combo: versiones de muestra (M1), otras versiones (C1–C4) y producción (P1/P2), además de despachos separados (73085/73086). El cruce Estilo + Combo no las distingue.
  2. "Prendas combo" es `NUM_PREPRO` (programadas, con ~8% de sobreproducción) y "Total NP" es `NUM_PRENREQ` (requeridas por el cliente). Por eso 4752 es mayor que 4400. No es un error, pero la etiqueta confundía.
  3. **Error del SP:** listaba NP que no tenían el combo programado (J1780, Q7521, con prendas 0 o vacías).
  4. La preselección tomaba la NP más reciente; por ejemplo, Q8360 con 3 prendas.
* **Solución:**
  * Se excluyen las NP sin el combo programado.
  * Orden y preselección: con item, producción (P) primero, más prendas y más reciente.
  * El desplegable muestra la versión, y las etiquetas indican "programadas" y "Req. cliente NP".
* **Prevención:** al cruzar con el ERP, distinguir el tipo de NP (`COD_VERSION`) y validar que el combo exista en `ES_ORDPROCOLTAL`.

#### Los SP no se pueden modificar con el usuario de la aplicación (octubre 2026)
* **Síntoma:** al ejecutar un script con `ALTER PROCEDURE` usando el connection string de la app (usuario `soporte`) sale "You may not modify stored procedures...." y el lote se anula.
* **Causa:** el trigger DDL de base de datos `Audit_Principal_Objects` solo permite crear, modificar o borrar SP a los logins registrados en `Auditoria.dbo.DDLDesignUsers`. Además, audita cada cambio en `Auditoria.dbo.UP_MAN_DDL_EVENTS`.
* **Prevención:**
  * Los scripts con SP o funciones se ejecutan desde SSMS con un login autorizado (el del desarrollador), no con el usuario de la app.
  * Para comprobar si un SP está actualizado, buscar en `OBJECT_DEFINITION` un texto exclusivo de la versión nueva, no un término que también tenía la versión anterior.

#### Grupos de NP: principal + secundarias (octubre 2026)
* **Contexto:** una receta (cliente + estilo + item + combo) puede corresponder a varias NP del ERP. Ejemplo: J1759 (2355), J1760 (342), Q8343 (4) y Q8360 (3).
* **Diseño:**
  * Se aprueban en "NP y Prendas" (tabla `AGR_RecetasNP`; la principal es la de más prendas y se puede cambiar).
  * Se copian a la fórmula (`LIQ_FormulaNPs`) al crearla o con el botón "Sincronizar grupo".
  * Prendas = suma del grupo. Las recepciones de cualquier NP del grupo suman a la misma liquidación.
  * Una NP con fórmula propia no puede ser secundaria.
* **UI:** patrón único "NP principal + píldora `+N NP` con popover" (`Scripts/Liquidacion/GrupoNP.js`), usado en Fórmula desde Receta, Fórmulas de Producción, Control Operativo y Habilitar NP. Editar fórmula y el detalle de Control Operativo muestran chips.
* **Lecciones técnicas:**
  * HIALPESA está en **nivel de compatibilidad 80**: no se pueden pasar columnas a funciones de tabla (`fn(F.IdFormula)`). Usar subconsultas (`IN (SELECT ... WHERE G.IdFormula = F.IdFormula)`). Para verificarlo: `SELECT compatibility_level FROM sys.databases`.
  * Bootstrap 3.4.1 sanea el HTML de popovers y tooltips y elimina `<table>`. Usar `sanitize: false` solo con contenido ya escapado.
  * Orden de scripts: `Sincronizar_NP_Prendas_Recetas.sql` y luego `Grupos_NP_Formulas.sql`, desde SSMS con un login autorizado.

#### Stock operativo negativo en Control Operativo (octubre 2026, producción)
* **Síntoma:** I8913-ES082961 · Orange mostraba Stock Inicial -500 / Ini -1000 / Glob -4000 y el popup "Stock Operativo -8000" en PL000300, aunque Gestión de Stock tenía 4 kg recibidos y 0 de inicial.
* **Causa:**
  * `LIQ_SP_TomarSnapshotStockNP` (se ejecuta al confirmar una recepción) calcula: stock operativo = stock global − stock por liquidar de las NP activas.
  * El "por liquidar" se sumaba **una vez por cada fila fórmula-color-insumo**, no una vez por NP. Con varios combos por NP, lo recibido se restaba N veces: 4000 − 3×4000 = −8000.
  * El problema creció al pasar a una fórmula por combo.
* **Solución** (`Scripts_SQL/Fix_Snapshot_StockNegativo.sql`):
  * Función `LIQ_FN_StockOperativoDisponible`: el "por liquidar" se agrupa por NP (incluye las NP secundarias del grupo), excluye fórmulas eliminadas y nunca devuelve un valor negativo.
  * El SP de snapshot usa esa función.
  * Corrección respaldada en `LIQ_NP_StockSnapshot_Correccion`, solo de los snapshots negativos.
* **Prevención:** en subconsultas que suman por entidad (NP), no partir de joins a nivel de detalle (fórmula-color-insumo) sin `DISTINCT` por la entidad. Antes de pasar a producción, probar con NP de varios combos.

#### Cantidades con suma/resta en Control Operativo (octubre 2026)
* **Contexto:** los operarios pesan por partes y sumaban con una calculadora externa.
* **Solución:** `Scripts/Liquidacion/CantidadCalculable.js` (`CantidadCalc`) en los 5 campos `.conversion-gramos`: Consumo, Ajuste, Merma, Devolución e Ingreso.
  * Acepta `200+522+478` o `1500-120`, sin `eval` y en milésimas para evitar errores de coma flotante.
  * Muestra el resultado en vivo en la línea "Equivale a". Enter o "=" resuelve la operación; "↶ editar" la recupera.
  * La operación se guarda al final del motivo: ` [Cálculo: 200+522+478 = 1200 g]`. El histórico de consumos la muestra con un ícono de calculadora.
* **Cuidados:**
  * Los campos pasaron de `type="number"` a `type="text" inputmode="decimal"`, porque `number` no admite "+" y devuelve vacío.
  * No agregar el cálculo a "No existe ajuste": el bloqueo de ajuste compara ese texto exacto.
  * En devoluciones, el motivo debe seguir empezando por el destino ("Almacén Central…"), porque los saldos filtran con `LIKE`.
  * La merma por color no tiene columna de motivo: ahí solo se guarda el resultado.
  * Los JS con tildes se guardan con BOM UTF-8.

#### Combo de la receta: dos rutas y clientes especiales (noviembre 2026)
* **Síntoma:** en Home/Visita, modo "Búsqueda por Item", el estilo B4488 (Vineyard Vines) no tenía presentación en el ERP y el combo mostraba la combinación de arte del item (ej. "CHARM PINK / MOONSHINE 194030TCX / …"), no el color de cuerpo (BERMUDA PINK). Segundo Muñoz no podía registrar la receta.
* **Causa:** el combo se llena por dos rutas:
  * **Ruta 1:** presentaciones del estilo propio (`ES_ESTPROPRE.Des_Present`), por `SP_ListarDatosPorItem` (3.er resultado) y `SP_ListarCombosPorEstilo`.
  * **Ruta 2 (respaldo, solo modo Item):** `LG_ITEMCOMB.Des_Comb` (combinaciones de arte), con guiones y apóstrofes eliminados. Solo se usa cuando la ruta 1 viene vacía.
  * Son datos de distinto tipo. Las pantallas que enlazan con la NP (p. ej. "NP y Prendas") comparan el combo con `Des_Present`, así que un texto de arte nunca coincide.
  * Al 02/11/2026: 473 recetas con combo de ruta 1, 7 solo de ruta 2 y 32 con texto que no coincide con ninguna. 1 198 estilos / 1 117 items de estampado no tienen presentación pero sí combinaciones de arte.
* **Solución** (`Scripts_SQL/Clientes_Especiales_Combo.sql`, sin SP):
  * Tabla `AGR_ClientesEspecialesCombo` (clave `CodCliente` del ERP, `Activo`). Clientes cargados: 10734 VINEYARD VINES, 10425 TOMMY BAHAMA, 10277 LIFE IS GOOD, 10783 ROLLER RABBIT y 10785 SUN DAY RED, más las variantes de Tommy Bahama con código propio: 10395 DENIM, 10786 WOMENS y 10207 TOMMY BAHAMAS.
  * `VisitaDA.BuscarDatosPorItem`: si la ruta 1 viene vacía y el cliente del item está en la tabla, no consulta la ruta 2, devuelve `ClienteEspecial = true` y Visita.js deja el combo vacío y editable (select2 con `tags`). Solo en ese caso; si el estilo sí tiene presentaciones se elige de la lista como siempre.
  * Si la tabla no existe (despliegue sin el script) o falla la consulta, todo se comporta como antes.
  * Para agregar un cliente: `INSERT INTO dbo.AGR_ClientesEspecialesCombo (CodCliente, NombreCliente, Motivo, Usuario) VALUES (...)`.
* **Prevención:** un dato que viene de una ruta de respaldo no debe mezclarse con el dato principal sin avisar al usuario. Las presentaciones del estilo se registran en el ERP: Producción → Estilos Propios → Presentaciones. La bitácora `Es_EstProPre_Bitacora` solo registra guardados desde esa pantalla (acción "A"), no altas ni bajas.
