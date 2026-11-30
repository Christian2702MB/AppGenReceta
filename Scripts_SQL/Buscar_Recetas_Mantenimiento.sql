-- =========================================================================================
-- Listado paginado y búsqueda global de recetas (Home/MantenimientoVisitas)
--
-- Contexto: la búsqueda rápida filtraba en el navegador solo las filas del rango de fechas ya
-- cargado, así que una receta fuera del rango no aparecía. Cargar todo para buscar tampoco sirve:
-- el costo no está en SQL (5-15 ms) sino en dibujar cientos de filas con ~46 etiquetas cada una.
-- Este SP devuelve solo la página pedida (50 filas) más el total, y la pantalla la pide por AJAX.
--
-- Comportamiento:
--   * Sin texto  -> filtra por rango de fechas (mismo criterio que SP_VISITA_LISTAR_MANTENIMIENTO).
--   * Con texto  -> busca en todo el historial e ignora las fechas. Hasta 5 palabras; cada una debe
--                   aparecer en alguna parte de la receta (Cliente, Temporada, Estilo, EstiloPropio,
--                   Combo, Item, NP, fecha de registro dd/mm/yyyy y la marca "Sin estilo"), sin
--                   distinguir mayúsculas ni tildes. Los comodines de LIKE vienen escapados desde DA.
--   * Resultado 1: Total (filas que cumplen el filtro) y Pagina (ya ajustada al rango válido).
--   * Resultado 2: las filas de la página, con las mismas columnas que SP_VISITA_LISTAR_MANTENIMIENTO.
--
-- No modifica SP_VISITA_LISTAR_MANTENIMIENTO. Elimina AGR_SP_BuscarRecetasMantenimiento, una
-- versión anterior sin paginación (si existe). Ejecutar en SSMS con un login autorizado
-- (trigger DDL Audit_Principal_Objects). Idempotente. Compatible con nivel de compatibilidad 80:
-- sin OFFSET/FETCH, ROW_NUMBER ni CTE; la paginación usa una tabla temporal con IDENTITY.
-- =========================================================================================
IF OBJECT_ID('dbo.AGR_SP_BuscarRecetasMantenimiento', 'P') IS NOT NULL
    DROP PROCEDURE dbo.AGR_SP_BuscarRecetasMantenimiento;
GO

IF OBJECT_ID('dbo.AGR_SP_ListarRecetasMantenimientoPag', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_ListarRecetasMantenimientoPag AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_ListarRecetasMantenimientoPag
    @FechaInicio VARCHAR(10)  = NULL,  -- dd/mm/yyyy
    @FechaFin    VARCHAR(10)  = NULL,  -- dd/mm/yyyy
    @T1          VARCHAR(100) = NULL,
    @T2          VARCHAR(100) = NULL,
    @T3          VARCHAR(100) = NULL,
    @T4          VARCHAR(100) = NULL,
    @T5          VARCHAR(100) = NULL,
    @Pagina      INT          = 1,
    @TamPagina   INT          = 50
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @FInicio DATETIME, @FFin DATETIME, @Buscando BIT, @Total INT, @Paginas INT, @Desde INT, @Hasta INT;

    IF @TamPagina < 10  SET @TamPagina = 10;
    IF @TamPagina > 200 SET @TamPagina = 200;
    IF @Pagina < 1      SET @Pagina = 1;

    SET @Buscando = CASE WHEN @T1 IS NULL AND @T2 IS NULL AND @T3 IS NULL AND @T4 IS NULL AND @T5 IS NULL THEN 0 ELSE 1 END;

    IF ISNULL(@FechaInicio, '') <> ''
        SET @FInicio = CONVERT(DATETIME, @FechaInicio, 103);
    IF ISNULL(@FechaFin, '') <> ''
        SET @FFin = DATEADD(DAY, 1, CONVERT(DATETIME, @FechaFin, 103));

    -- Las filas que cumplen el filtro, numeradas de la más reciente a la más antigua
    CREATE TABLE #R (Fila INT IDENTITY(1,1) NOT NULL PRIMARY KEY, IdRecetas INT NOT NULL);

    IF @Buscando = 1
        INSERT INTO #R (IdRecetas)
        SELECT R.IdRecetas
        FROM (
            SELECT A.IdRecetas,
                   ISNULL(A.Cliente, '')      + ' ' + ISNULL(A.Temporada, '')    + ' ' + ISNULL(A.Estilo, '') + ' ' +
                   ISNULL(A.EstiloPropio, '') + ' ' + ISNULL(A.Combo, '')        + ' ' + ISNULL(A.Item, '')   + ' ' +
                   ISNULL(A.NP, '')           + ' ' + CONVERT(VARCHAR, A.FechaRegistro, 103) + ' ' +
                   CASE WHEN LTRIM(RTRIM(ISNULL(A.EstiloPropio, ''))) = '' THEN 'Sin estilo' ELSE '' END AS TextoBusqueda
            FROM dbo.AGR_Recetas A (NOLOCK)
        ) R
        WHERE (@T1 IS NULL OR R.TextoBusqueda COLLATE Latin1_General_CI_AI LIKE '%' + @T1 + '%')
          AND (@T2 IS NULL OR R.TextoBusqueda COLLATE Latin1_General_CI_AI LIKE '%' + @T2 + '%')
          AND (@T3 IS NULL OR R.TextoBusqueda COLLATE Latin1_General_CI_AI LIKE '%' + @T3 + '%')
          AND (@T4 IS NULL OR R.TextoBusqueda COLLATE Latin1_General_CI_AI LIKE '%' + @T4 + '%')
          AND (@T5 IS NULL OR R.TextoBusqueda COLLATE Latin1_General_CI_AI LIKE '%' + @T5 + '%')
        ORDER BY R.IdRecetas DESC;
    ELSE
        INSERT INTO #R (IdRecetas)
        SELECT A.IdRecetas
        FROM dbo.AGR_Recetas A (NOLOCK)
        WHERE (@FInicio IS NULL OR A.FechaRegistro >= @FInicio)
          AND (@FFin IS NULL OR A.FechaRegistro < @FFin)
        ORDER BY A.IdRecetas DESC;

    SET @Total = @@ROWCOUNT;

    -- Si la página pedida ya no existe (p. ej. el filtro dio menos resultados), se devuelve la última
    SET @Paginas = (@Total + @TamPagina - 1) / @TamPagina;
    IF @Paginas < 1 SET @Paginas = 1;
    IF @Pagina > @Paginas SET @Pagina = @Paginas;

    SET @Desde = (@Pagina - 1) * @TamPagina + 1;
    SET @Hasta = @Pagina * @TamPagina;

    SELECT @Total AS Total, @Pagina AS Pagina;

    SELECT
        A.NP,
        A.IdRecetas AS Dato,
        A.Cliente,
        A.Temporada,
        A.Estilo,
        A.EstiloPropio,
        A.Item,
        A.OperarioUDP,
        A.Tecnica,
        A.Combo AS ComboCabecera,
        A.Ubicacion,
        CONVERT(VARCHAR, A.FechaUDP, 103)      AS FechaUDP,
        CONVERT(VARCHAR, A.FechaRegistro, 103) AS FechaRegistro,
        CONVERT(VARCHAR, A.FechaRegistro, 108) AS HoraRegistro
    FROM #R X
    INNER JOIN dbo.AGR_Recetas A (NOLOCK) ON A.IdRecetas = X.IdRecetas
    WHERE X.Fila BETWEEN @Desde AND @Hasta
    ORDER BY X.Fila;

    DROP TABLE #R;
END
GO
