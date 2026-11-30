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

#### Pruebas de receta sin marcar "envío para producción" (noviembre 2026)
* **Síntoma:** en Home/VisitaCorregirSCTR, recetas con pruebas cargadas (S/O #02, MUESTRA VENTA…) no tenían el radio de producción marcado en ningún color. Al 17/11/2026 eran 634 colores de 124 recetas.
* **Causa:**
  * La marca (`AGR_Insumos_Prueba.EsPrincipal`) es manual y opcional al guardar.
  * `LIQ_SP_CrearFormulaDesdeReceta` copia solo los gramos de la prueba con `EsPrincipal = 1`. Sin marca, la fórmula se crea con todos los insumos en 0.
* **Solución:**
  * `Scripts_SQL/Fix_Marcar_Prueba_Principal_Recetas.sql`: idempotente, con vista previa (`@Aplicar = 0`) y respaldo por lote en `AGR_Insumos_Prueba_BkpPrincipal`. Criterio por color:
    * A: la única prueba con gramos;
    * B: la que coincide con STRIKE OFF, o la marcada en otros colores;
    * C: la última columna con gramos;
    * D: si ninguna prueba tiene gramos, no se marca.
  * Bloqueos y avisos en la aplicación (`VisitaDA.ListarColoresSinPruebaPrincipal`):
    * bloquea la creación de la fórmula desde la receta (`Liquidacion_BL`);
    * bloquea el cierre de la receta (`VisitaBL`);
    * avisa al guardar la receta (`VisitaCorregirSCTR.js`).
* **Prevención:**
  * **Cierre de recetas:** ninguna receta se ha cerrado nunca (`EstaCerrado` NULL y `FechaCierre` vacía en las 572). Una validación que se aplique solo al cerrar no protege nada; hay que validar donde se usa el dato.
  * **Orden de las pruebas:** "última prueba" significa la columna de más a la derecha, en el orden de `MIN(IdPrueba)` dentro de la receta. No es el número del nombre: MUESTRA VENTA puede ir después de S/O #02. Es la misma regla que aplica `EditarFormula.js` al cargar.
  * **Ejecución del script:** las pruebas se borran y reinsertan al guardar la receta (`DELETE` en el SP de guardado). Hay que correr el script cuando nadie tenga recetas abiertas.
* **Reversión (20/11/2026):** el lote del 17/11/2026 16:32 (1892 filas: A 1596, B 39, C 257) se revirtió con `Scripts_SQL/Revertir_Marcar_Prueba_Principal_Recetas.sql`.
  * Se revirtieron 1798 filas por el respaldo; el total de pruebas marcadas pasó de 2519 a 721.
  * Las 94 restantes ya no existían con el mismo `IdPrueba`: sus recetas (30, 31, 120 y 143) se habían vuelto a guardar con las marcas del script. Como antes del lote esos colores no tenían ninguna marca, se desmarcaron también (94 filas; detalle en `Doc/Marcas quitadas en reversion - 2026-11-20.csv`). Estado final: 627 pruebas marcadas y ningún color del lote con marca.
  * La tabla `AGR_Insumos_Prueba_BkpPrincipal` se conserva.
  * Los bloqueos de la aplicación siguen activos: sin marca, no se cierra la receta ni se crea la fórmula. Si el marcado masivo no se va a repetir, la marca debe hacerla Desarrollo en pantalla.

#### Recetas creadas en modo ITEM sin estilo (noviembre 2026)
* **Síntoma:** en Home/MantenimientoVisitas, 39 recetas (25 de Tommy Bahama) salen con la columna "Estilo / Propio" vacía. Sin ese dato no se les puede asignar NP.
* **Causa:**
  * En modo ITEM (`Visita.js`) se omite la validación de estilos. Si el ERP no devuelve estilos para el ítem, la receta se guarda con `Estilo` y `EstiloPropio` en blanco.
  * La NP depende del estilo: `AGR_SP_CandidatasNPReceta` y `AGR_SP_GuardarGrupoNPReceta` parten de `AGR_Recetas.EstiloPropio`.
  * La pantalla de edición no lo corrige: `USP_ACTUALIZAR_RECETA_SCTR_XML` tiene el estilo comentado, los campos son `readonly` y el SP borra y reinserta colores e insumos.
* **Solución:**
  * `Scripts_SQL/Asignar_Estilo_Receta.sql` (lo ejecuta el usuario en SSMS): tabla de auditoría `AGR_RecetasCambiosEstilo`, `AGR_SP_SugerirEstiloReceta` y `AGR_SP_AsignarEstiloReceta`.
  * Botón "Asignar estilo" en MantenimientoVisitas para Administrador y Editor (`Mantenimiento.js`, función `asignarEstilo`). El servidor valida el rol (`HomeController.PuedeAsignarEstilo`).
  * Sugerido:
    * por ítem, con `ES_ESTPROCOMP` + `TG_ESTCLIEST`;
    * si el ítem no da ninguno, por cliente y temporada con el combo coincidente en `ES_ESTPROPRE.DES_PRESENT`;
    * confianza Alta = combo y temporada coinciden; Media = coincide uno; Baja = solo el ítem.
  * Nunca se asigna sin que el usuario confirme. La receta debe estar abierta y sin estilo; el `UPDATE` solo toca `Estilo`, `EstiloPropio` y `FechaUpdate`.
* **Prevención:**
  * `TG_ESTCLIEST` repite filas por temporada y código de cliente: usar `DISTINCT`/`GROUP BY` al sugerir.
  * Un mismo nombre de cliente tiene varios códigos (`tg_cliente`): comparar con `IN`/`EXISTS`, no con un solo código.
  * El combo se compara normalizado (sin espacios, guiones ni apóstrofes, en mayúsculas). Un combo que no coincide, como TURBULENCE, baja la confianza a Media y exige revisar.
  * Con el sugerido por ítem, 34 de 39 recetas tenían un único estilo; 2 solo se resolvieron por cliente y temporada.
  * Tras asignar el estilo, la NP se aprueba en Home/SincronizarNPRecetas.

#### Búsqueda rápida que filtraba solo el rango de fechas, y listado que dibujaba todo (noviembre 2026)
* **Síntoma:** en Home/MantenimientoVisitas, la búsqueda rápida no encontraba recetas que sí existen. Con el rango por defecto de 3 meses, "Tommy Bahama" daba 50 de 183, "sin estilo" 11 de 39 y "A8750" ninguna de 2. Con varias palabras ("tommy white") daba 0 aunque hubiera 22. La primera corrección (buscar en todo el historial y devolver hasta 1000 filas) no se aceptó: cargar todo hace lenta la búsqueda.
* **Causa:**
  * Dos filtros con modelos distintos bajo una sola barra: las fechas las aplica el servidor (`SP_VISITA_LISTAR_MANTENIMIENTO`) y el texto lo filtraba `filtrarTablaGlobal` en el navegador, solo sobre las filas ya cargadas.
  * El JS exigía el texto completo dentro de una sola celda, no distinguía tildes ni recortaba espacios al borde, y fallaba con `TypeError` si el rango no tenía recetas (la tabla no se dibuja). La NP no es una columna visible, así que no se podía buscar.
  * **El costo no estaba en SQL:** el listado y la búsqueda responden en 5-15 ms (586 filas, 232 KB, solo índice por clave). Lo que pesa es dibujar cada fila (~46 etiquetas HTML con botones, menú y atributos `data-*`): con 584 filas son miles de nodos y varios MB de HTML (estimado, no medido), y cada búsqueda recargaba toda la página.
* **Solución:**
  * `AGR_SP_ListarRecetasMantenimientoPag` (`Scripts_SQL/Buscar_Recetas_Mantenimiento.sql`, lo ejecuta el usuario en SSMS; elimina `AGR_SP_BuscarRecetasMantenimiento`, la versión sin paginar). Devuelve el total y solo la página pedida (50 filas); si la página no existe, devuelve la última.
    * Sin texto filtra por rango de fechas. Con texto busca en todo el historial e ignora las fechas.
    * Hasta 5 palabras, cada una en cualquier campo (cliente, temporada, estilos, combo, ítem, NP, fecha dd/mm/aaaa y "Sin estilo"), sin distinguir mayúsculas ni tildes (`COLLATE Latin1_General_CI_AI`). Los comodines de LIKE se escapan en `VisitaDA`.
    * Paginación compatible con nivel 80: tabla temporal con `IDENTITY`, sin `OFFSET/FETCH` ni `ROW_NUMBER`.
  * La pantalla pide la tabla por AJAX (`HomeController.MantenimientoVisitasTabla` → vista parcial `_TablaMantenimiento.cshtml`) con una pausa de 0,4 s al escribir. Se descartan las respuestas viejas, y Enter, Filtrar y el cambio de fechas funcionan sin recargar. La URL conserva fechas, texto y página.
  * No se modificó `SP_VISITA_LISTAR_MANTENIMIENTO`: el desplegado puede diferir del repo.
  * La papelera sigue por rango, sin paginar, con filtro instantáneo corregido (por palabras, sin tildes, con la tabla ausente protegida).
* **Prevención:**
  * Antes de optimizar, medir: aquí SQL tardaba 5-15 ms y el costo era el HTML. No agregar índices ni cambiar consultas sin medir.
  * No cargar ni dibujar todo para filtrar en el navegador: paginar en el servidor y devolver el total. Con búsqueda, el alcance no debe depender de un filtro previo, o debe decir claramente en qué conjunto busca.
  * Un filtro de texto debe partir en palabras y buscar cada una en toda la fila, no el texto completo en una celda.
  * Los scripts de la pantalla deben tolerar que la tabla no exista (`Model.Count == 0`).
  * El SP se puede probar sin crearlo: reemplazar el encabezado por `DECLARE`/`SET` y ejecutar el cuerpo como consulta. Así se comprobaron totales, orden y ajuste de página fuera de rango.
  * El JS del paginado se probó con `jsdom` y un servidor falso (pausa, respuestas viejas, paginador, errores 401 y 500).
  * Despliegue: ejecutar primero el script SQL y luego publicar BE, DA, BL y Web con las dos vistas. Si el SP aún no existe (error 2812), la pantalla vuelve al listado anterior por rango, sin búsqueda global ni paginación, en vez de caerse.

#### Rediseño del listado de recetas: encabezado fijo, colores por cliente y vista previa sin servidor (noviembre 2026)
* **Contexto:** el listado de Home/MantenimientoVisitas se veía pesado (encabezado de 1.2 rem, bordes en todas las celdas, acciones sin jerarquía). Se rediseñó como tabla refinada, sin cambiar columnas ni lógica: filtros en tarjeta, cliente con inicial de color, estilo cliente y propio en etiquetas ("Sin estilo" en ámbar con la fila resaltada), fecha relativa con la completa debajo, acciones de color por tipo con ayuda al pasar el cursor, y paginador y estado vacío nuevos.
* **Decisiones no obvias:**
  * **Ancho de la página:** el layout pone el contenido en `.container.main-container`, que Bootstrap 3 fija en 1170 px desde los 1200 px de pantalla. Con 7 columnas la tabla quedaba 29 px más ancha y aparecía scroll horizontal. Se amplió el contenedor solo en esta vista (`width: auto; max-width: 1600px`, dentro de `@media (min-width: 1200px)`, escrito `@@media` en la vista) y se ajustaron los rellenos de celda, el mínimo de la columna Cliente y el tamaño de las acciones. Medido con la maqueta: sin desborde de 1280 a 1920 px. Como el CSS vive en la vista, el resto de pantallas sigue igual.
  * **NP en el listado:** va en la columna "Ítem / NP" (segunda línea), no en una columna aparte: una columna más vuelve a producir scroll horizontal por debajo de ~1400 px. `AGR_Recetas.NP` no guarda solo NP. Al 20/11/2026 había 398 NP reales (Q8296, O9004), 141 "S/O" o vacías y marcadores de etapa escritos en el mismo campo: PROTO, M.V, MV, PS, PP. S, TESTING. La vista los separa (`TipoNP`): NP real en azul, etapa con borde punteado y "Sin NP" en gris. No asumir que todo valor de `NP` es una orden de producción.
  * **Encabezado de dos filas (Sincronizar NP):** tenía `position: sticky; top: 0` en cada `th`. Al bajar, la segunda fila (NP / Prendas) se montaba sobre la primera y dejaba un hueco por donde se veían las filas de datos. La solución fue fijar el `<thead>` completo (`thead { position: sticky; top: 0 }`), que apila las filas solo, sea cual sea su altura. Además, la tabla pasó a `border-collapse: separate`, con borde derecho e inferior por celda: con bordes colapsados el borde pertenece a la tabla, no viaja con el encabezado y dejaba una franja de 2 px transparente. Medido en la maqueta: 128 píxeles del encabezado mostraban datos antes y 0 después. La misma vista también amplía su contenedor a 1600 px.
  * **Encabezado fijo:** `position: sticky` se pega al contenedor con scroll más cercano. `.table-responsive` de Bootstrap 3 (`overflow-x: auto`) se convierte en ese contenedor y rompe el efecto, así que dentro de `.contenedor-tabla-scroll` se deja con `overflow: visible`.
  * **Estilos antiguos:** `.table thead th` traía `font-size: 1.2rem !important` y `padding: 18px !important`. Para sobreescribir hay que subir la especificidad (`.contenedor-tabla-scroll .tabla-recetas thead th`) y repetir `!important`.
  * **Color por cliente:** se calcula con un hash estable (`MatizCliente`, multiplicador 5 y semilla 17, matices de 10 en 10). Con multiplicador 31 los 14 clientes caían 5 en rosados y 4 en naranjas; se eligió la semilla que separa a los que comparten inicial (Tommy, Travis y Tuckernuck). Los clientes nuevos reciben un color estable, pero no garantizado distinto.
  * **Fecha relativa:** se calcula en la vista con `DateTime.Today`. La fecha completa se deja siempre visible debajo, porque la papelera filtra por el texto de la celda y porque la relativa no sirve para auditar.
  * **Sin `@` suelto en el CSS:** en Razor las `@media` y `@keyframes` se escriben `@@media` y `@@keyframes`.
* **Prevención:**
  * Para revisar un cambio visual sin levantar el sitio (necesita sesión): maqueta HTML con el CSS real de la vista y filas reales de la base, y captura con `msedge --headless=new --screenshot`. Sirve para comparar roles, búsqueda y estado vacío antes de publicar.
  * Compilar una copia en una ruta corta (por ejemplo `%TEMP%\bge`): bajo la ruta larga del scratchpad, MSBuild no encuentra los paquetes NuGet por el límite de 260 caracteres y avisa que faltan.
  * El servidor de compilación de Roslyn (`VBCSCompiler`) retiene la copia; hay que detenerlo antes de borrarla.

#### Editar una receta borraba la NP aprobada: Matizados no veía espalda ni etiqueta (noviembre 2026)
* **Síntoma:** correo de Matizados del 23/11/2026. En Liquidación → Fórmula desde Receta, la NP J1759 (Tommy Bahama, A8981, VANILLA ICE) solo traía el delantero, aunque la prenda lleva espalda y etiqueta.
* **Causa:**
  * Cada ubicación es una receta distinta con su propio ítem: delantero ES044393 (receta 118), espalda ES083063 (145), escote interior, que es la "etiqueta", ES083640 (672). Cada una genera su propia fórmula.
  * `LIQ_SP_ListarRecetasParaFormula` solo lista recetas con `LEN(NP) = 5`. La espalda tenía "S/O" y la etiqueta "M.V".
  * La espalda sí tenía J1759 aprobada desde el 26/10 (`AGR_RecetasCambiosNP` y grupo activo en `AGR_RecetasNP`). El 23/11 a las 10:13 se guardó desde la edición de recetas y `USP_ACTUALIZAR_RECETA_SCTR_XML` escribió NP y prendas con lo que traía el campo "NP - MV" ("S/O", 14). Es el mismo campo que Desarrollo usa para la etapa de muestra (MV, PP. S, PROTO).
  * No era un caso aislado: 9 recetas con NP aprobada estaban pisadas (145, 618, 647, 653, 654, 656, 657, 659 y 662).
  * La etiqueta (672) nunca tuvo NP aprobada, aunque el ERP confirma que J1759 programa ese ítem.
* **Solución:**
  * `VisitaBL.ActualizarRecetaCompleta`: si la receta tiene un grupo activo en `AGR_RecetasNP`, guarda la NP principal y la suma de `PrendasCombo` del grupo, no lo que trae el formulario (`VisitaDA.ObtenerNPAprobadaReceta`). No se cambió el SP de guardado, porque el desplegado puede diferir del repo. Si una receta ya estaba pisada, el siguiente guardado la repara.
  * La edición (`ObtenerRecetaCompleta` → `VisitaBL.ObtenerRecetaParaEdicion`) muestra la NP aprobada y deja NP y prendas en solo lectura, con la nota "NP aprobada (grupo: …). Para cambiarla use Sincronizar NP". `ObtenerRecetaPorId`, que también usa Liquidación, no se tocó.
  * Datos: el usuario reaprueba en Sincronizar NP la espalda (145), la etiqueta (672) y las demás recetas pisadas.
* **Prevención:**
  * `AGR_Recetas.NP` tiene dos dueños: Desarrollo (etapa de muestra) y Sincronizar NP (NP de producción). Una vez aprobada, la NP de producción solo se cambia en Sincronizar NP.
  * Para detectar recetas pisadas: comparar `AGR_Recetas.NP` con la NP principal activa de `AGR_RecetasNP`.
  * Pendiente, no aprobado aún:
    * el filtro de Fórmula desde Receta valida solo el largo (`LEN = 5`), así que "PP. S" y "PROTO" pasan (13 recetas; así nació la fórmula 687 con NP "PP. S");
    * el listado no muestra qué ubicaciones de una NP faltan.

#### Íconos y cuadros de diálogo no cargaban en PC de planta: librerías desde CDN (noviembre 2026)
* **Síntoma:** en la PC de Segundo (planta), Mantenimiento de Recetas mostraba los botones de acción como cuadros de color vacíos y las etiquetas sin íconos. En otras PC se veía bien.
* **Causa:**
  * Las vistas cargaban librerías desde internet. Desde esa PC, `cdnjs.cloudflare.com` y `cdn.jsdelivr.net` cortan la conexión (`ERR_CONNECTION_RESET` en F12 → Consola y al abrir la URL).
  * No faltaban solo los íconos (Font Awesome): tampoco cargaban SweetAlert2, así que no abrían los cuadros de eliminar, asignar estilo, cerrar o abrir registro ni las confirmaciones, ni bootstrap-select o select2.
  * El diseño anterior lo disimulaba porque varios botones tenían texto; el nuevo usa solo íconos.
  * Inventario al 24/11/2026: unas 30 vistas dependían de CDN (Font Awesome 5.15.3 y 6.0.0, SweetAlert2 @11 sin versión fija y 9.1.5, bootstrap-select, select2, DataTables, jszip, pdfmake, jsPDF, html2canvas, Chart.js, jQuery UI, es6-promise y Google Fonts).
* **Solución (fase 1, pantallas de Recetas):**
  * Copias locales en `Content/lib/<librería>-<versión>/`, con las mismas versiones que se usaban. SweetAlert2 "@11" quedó fijado en 11.26.25, el archivo idéntico (comparado byte a byte) a lo que entregaba el CDN ese día. Detalle en `Content/lib/LEEME.txt`.
  * Vistas: `_Layout`, `Home/Index` (login), `MenuProveedor`, `MantenimientoVisitas`, `Visita`, `VisitaCorregirSCTR` y `SincronizarNPRecetas` usan `@Url.Content("~/Content/lib/...")`. Se cambiaron 21 referencias.
  * Los 32 archivos están registrados en `AppGenReceta.Web.csproj`. Sin eso no se publican.
  * `Web.config`: `mimeMap` para `.woff2` y `.woff` con `remove` previo, porque algunos IIS no sirven `.woff2` y sin el `remove` daría error de entrada duplicada.
  * Verificado con IIS Express y Edge con los CDN bloqueados (`--host-resolver-rules`): Font Awesome sólido y regular, `Swal` v11.26.25, `selectpicker`, `select2` y `Promise` disponibles; fuentes servidas como `font/woff2` y `font/woff`.
* **Prevención:**
  * No enlazar librerías de CDN en vistas nuevas: copiarlas a `Content/lib` con la versión en el nombre de la carpeta y registrarlas en el `.csproj`.
  * No usar versiones abiertas (`@11`): cambian solas.
  * Desde la consola de esta PC, cdnjs también corta la conexión (curl o PowerShell), aunque Edge sí lo carga por el proxy del sistema. Para descargar librerías se usó el paquete npm vía jsdelivr.
  * Pendiente (fase 2): Liquidación, Insumo Estampado, Consumo Adicional, Movimientos, Proveedor y Logística siguen con CDN.
  * El login devuelve 500 al ejecutar la app en IIS Express local, también con el `Web.config` original. Es del entorno local, no de este cambio; para probar recursos estáticos, pedirlos antes que una página MVC.

#### Sincronizar NP: aprobación masiva podía cambiar una NP de producción por una contramuestra (noviembre 2026)
* **Síntoma:** en Home/SincronizarNPRecetas, filas "Diferente" con la advertencia "El item … no figura en esta NP" podían aprobarse por accidente con "Seleccionar todo" + "Aprobar seleccionadas" (151 a la vez). En recetas con I9334 (1,293 prendas) la propuesta era Q7959, una contramuestra de 4 prendas.
* **Causa:**
  * I9334, I9304 e I9303 se aprobaron el 26/10/2026 y el ERP les puso `FEC_CANCELACION` el 28 y el 31/10. `AGR_SP_CandidatasNPReceta` descarta las NP canceladas, así que la principal aprobada dejaba de ser candidata y la pantalla elegía la siguiente: muestra o contramuestra.
  * La advertencia del ítem era solo texto: la fila seguía en la selección masiva.
  * En el ERP, la cancelación puede significar NP cerrada o anulada; no se puede decidir automáticamente.
* **Solución:**
  * Estado **"Revisar"** (y tarjeta "Requieren revisión") cuando la aprobación:
    * deja una NP de producción que ya no está vigente;
    * usa una principal sin el ítem de la receta;
    * o reemplaza una NP de producción por una muestra o contramuestra (versión M o C).
  * Si la NP aprobada ya no está vigente, no se propone otra: el selector queda en "Mantener …" y se elige a mano solo si corresponde.
  * Las filas "Revisar" no tienen casilla, no entran en "Seleccionar todo" ni en el lote. Se aprueban una por una con "Revisar y aprobar", que muestra los motivos y exige marcar "Entiendo el riesgo".
  * Servidor: `HomeController.AprobarNPRecetas` rechaza estas aprobaciones si no llega `ConfirmaRiesgo`, usando `VisitaBL.MotivosRevisionNP`. La misma regla está en el JS (`motivosRevision`); se verificó que coinciden en las 862 combinaciones receta × NP candidata.
  * `Scripts_SQL/Sincronizar_NP_Revision.sql` agrega al SP la "NP de referencia" (aprobada o actual) con su versión y fecha de cancelación. Sin el script la aplicación funciona igual, pero el mensaje no muestra la fecha.
  * Con datos al 25/11/2026: 130 "Diferente" (aprobación normal) y 21 "Revisar" (20 NP aprobadas canceladas y 1 sin el ítem).
* **Prevención:**
  * Una NP aprobada puede dejar de ser candidata después: comparar siempre con la NP de referencia, no solo con las candidatas vigentes.
  * Una regla que protege datos debe estar también en el servidor, no solo en la pantalla.
  * Si se cambia la regla en C# o en JS, actualizar ambas.

#### Anular un consumo de producción registrado por error (noviembre 2026)
* **Síntoma:** Matizados registró 19 consumos con el producto equivocado en la espalda de J1759 (fórmula 695, Activa, 25/11/2026) y pidió "eliminarlos" para registrarlos de nuevo. "Retirar de Operaciones" respondía "Tiene movimientos históricos sin combo asignado… Solicite el retiro a Sistemas".
* **Causa:**
  * No existía cómo anular un consumo puntual de producción: el botón Anular solo existía para consumos de Desarrollo (receta), y Retirar saca todo el combo de operación.
  * El bloqueo del retiro era un falso positivo: `LIQ_FN_BloqueoRetiroFormula` contaba 6 consumos de Desarrollo de la receta 618 (IdFormula e Item nulos, color COCOA DUSK, que también es un color de la espalda) como "movimientos históricos compartidos". Pendiente, no aprobado: excluir de la regla los `Consumo Desarrollo` con `IdVisita`.
* **Solución:**
  * Anular, no borrar: el consumo pasa a `Consumo Anulado` y el stock vuelve solo a su fuente, porque se calcula sumando movimientos.
  * `Scripts_SQL/Anular_Consumo_Liquidacion.sql`: tabla `LIQ_AnulacionesConsumo` (auditoría con el estado anterior completo; el `Motivo` de la fila se recorta a 250 caracteres al anteponer "ANULADO:…") y SP `LIQ_SP_AnularConsumoFormula`. El SP:
    * exige usuario autorizado `ELIMINAR_FORMULA` y motivo;
    * solo anula `Consumo` de la fórmula indicada, con la fórmula Activa o Creada, no retirada ni eliminada;
    * corre en una transacción con bloqueo de la fila de la fórmula.
  * Liquidación de Insumos → modal de consumo → Histórico: columna "Acción" con "Anular" para los autorizados (`LiquidacionController.AnularConsumoLiquidacion`). No aparece en consumos de Desarrollo ni de otra fórmula, ni con la liquidación En Proceso.
  * Caso puntual: `Scripts_SQL/Anular_Consumos_F695_J1759_Espalda.sql`.
    * Tiene vista previa, valida 19 líneas y 14,830.65 g, y no aplica si algo cambió.
    * Es idempotente y deja auditoría con `Origen = 'Script Sistemas'`.
    * Incluye la reversión desde la auditoría.
* **Prevención:**
  * Probar la lógica de SP y scripts de datos sin tocar producción: copiar las filas a tablas temporales de la sesión (`SELECT … INTO #Tabla`) y ejecutar el cuerpo apuntando a esas copias.
  * Auditoría de que lo anulado no suma (30/11/2026): se revisaron los 31 objetos de la base que leen `LIQ_OperacionesDetalle` (sin copias `_BK`) y el SQL en línea de la capa DA. Todas las sumas filtran en positivo (`TipoOperacion IN ('Consumo', 'Consumo Desarrollo')`, `= 'Ajuste'`...); ninguna incluye `Consumo Anulado`. Las únicas con `<>`/`NOT IN` lo excluyen a propósito (bloqueo de retiro y `LIQ_FN_FormulaTieneMovimientos`). Con la fórmula 695 (19 consumos anulados) el stock del sistema coincidió con el cálculo independiente en 4 insumos, y el Control Operativo mostró consumo 0 en sus 36 insumos.
  * Defecto encontrado y corregido: la columna `Trazabilidad` (último `Motivo` del insumo) tomaba cualquier operación y mostraba el texto "ANULADO: ..." completo. Ahora ignora `Consumo Anulado` (`Liquidacion_DA.ObtenerLiquidacionesConsolidadas`). Es solo texto: no afectaba cantidades.
  * Prevención: toda consulta nueva sobre `LIQ_OperacionesDetalle` debe filtrar los tipos que quiere sumar; nunca `<> 'Ajuste'` ni sin filtro. Un SQL en línea dentro de una cadena `@"..."` de C# no puede llevar comillas dobles, ni en los comentarios.
  * Solo asandoval y NGABRIEL tienen `ELIMINAR_FORMULA` (27/11/2026). Si Matizados (Yobana) debe anular sola, hay que autorizarla, lo que también le permite retirar y eliminar fórmulas.