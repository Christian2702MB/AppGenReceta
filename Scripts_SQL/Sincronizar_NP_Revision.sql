-- =========================================================================================
-- Sincronizar NP: datos para detectar aprobaciones de riesgo (estado "Revisar")
--
-- Contexto (25/11/2026): en Home/SincronizarNPRecetas, "Aprobar seleccionadas" podía cambiar una
-- receta con NP de producción ya aprobada (p. ej. I9334, 1,293 prendas) por una contramuestra de
-- 4 prendas. Pasaba cuando la NP aprobada se cancelaba en el ERP después de aprobarla: el SP la
-- descarta como candidata y la pantalla proponía la siguiente. También se aprobaban en lote NP que
-- no incluyen el ítem de la receta.
--
-- Cambio: AGR_SP_CandidatasNPReceta devuelve, por receta, su "NP de referencia" (la principal del
-- grupo aprobado en AGR_RecetasNP o, si no hay grupo, la NP actual de la receta) con su versión,
-- su fecha de cancelación y si existe en el ERP. El resto del SP no cambia.
--
-- Columnas nuevas (una vez por fila, mismas para todas las candidatas de la receta):
--   NPReferencia, VersionReferencia, CanceladaReferencia, ExisteReferencia
--
-- La aplicación tolera la versión anterior del SP (sin estas columnas) hasta que se ejecute este
-- script. Ejecutar en SSMS con un login autorizado (trigger DDL Audit_Principal_Objects).
-- Idempotente.
-- =========================================================================================
IF OBJECT_ID('dbo.AGR_SP_CandidatasNPReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_CandidatasNPReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_CandidatasNPReceta
    @FechaInicio DATE = NULL,
    @FechaFin    DATE = NULL,
    @IdRecetas   INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH R AS (
        SELECT IdRecetas, NP, Prendas, Cliente, Temporada, Estilo, EstiloPropio, Combo, Item,
               FechaRegistro,
               CAST(CASE WHEN LTRIM(RTRIM(ISNULL(FechaCierre, ''))) <> '' THEN 1 ELSE 0 END AS BIT) AS Cerrada,
               LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(Combo, ''), '-', ''), '''', ''))) AS ComboNorm,
               -- NP de referencia: la principal del grupo aprobado; si no hay grupo, la NP actual de la receta
               ISNULL((SELECT TOP 1 LTRIM(RTRIM(G2.NP)) FROM dbo.AGR_RecetasNP G2
                       WHERE G2.IdRecetas = AGR_Recetas.IdRecetas AND G2.Activo = 1 AND G2.EsPrincipal = 1),
                      LTRIM(RTRIM(ISNULL(NP, '')))) AS NPReferencia
        FROM dbo.AGR_Recetas
        WHERE (@IdRecetas IS NOT NULL AND IdRecetas = @IdRecetas)
           OR (@IdRecetas IS NULL
               AND (@FechaInicio IS NULL OR FechaRegistro >= @FechaInicio)
               AND (@FechaFin IS NULL OR FechaRegistro < DATEADD(DAY, 1, @FechaFin)))
    )
    SELECT R.IdRecetas, R.NP, R.Prendas, R.Cliente, R.Temporada, R.Estilo, R.EstiloPropio, R.Combo, R.Item,
           R.FechaRegistro, R.Cerrada,
           C.NPCandidata, C.Version, C.PrendasCombo, C.PrendasTotalNP, C.FechaNP, C.TieneItem,
           -- Estado actual del grupo aprobado y fórmula propia (una NP con fórmula propia no puede ser secundaria)
           CAST(CASE WHEN G.NP IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS EnGrupo,
           CAST(ISNULL(G.EsPrincipal, 0) AS BIT) AS EsPrincipalGrupo,
           (SELECT TOP 1 F.IdFormula FROM dbo.LIQ_Formulas F
            WHERE F.NP = C.NPCandidata AND ISNULL(F.Eliminado, 0) = 0
              AND ISNULL(F.Item, '') = ISNULL(R.Item, '')
              AND LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(F.Combo, ''), '-', ''), '''', ''))) = R.ComboNorm) AS FormulaPropia,
           -- NP de referencia en el ERP (puede estar cancelada; por eso no figura entre las candidatas)
           R.NPReferencia,
           REF.VersionReferencia,
           REF.CanceladaReferencia,
           CAST(CASE WHEN REF.Existe = 1 THEN 1 ELSE 0 END AS BIT) AS ExisteReferencia
    FROM R
    OUTER APPLY (
        SELECT NPCandidata, Version, PrendasCombo, PrendasTotalNP, FechaNP, TieneItem
        FROM (
            SELECT LTRIM(RTRIM(O.COD_ORDPRO)) AS NPCandidata,
                   LTRIM(RTRIM(O.COD_VERSION)) AS Version,       -- M = muestra, C = counter, P = producción
                   CAST(dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', O.COD_ORDPRO, P.COD_PRESENT) AS INT) AS PrendasCombo, -- programadas del combo
                   O.NUM_PRENREQ AS PrendasTotalNP,                -- requeridas por el cliente (toda la NP)
                   O.FEC_CREACION AS FechaNP,
                   CAST(CASE WHEN EXISTS (
                        SELECT 1 FROM ES_ESTPROCOMP A
                        WHERE A.COD_ESTPRO = O.COD_ESTPRO AND A.COD_VERSION = O.COD_VERSION AND A.COD_ITEM = R.Item
                   ) THEN 1 ELSE 0 END AS BIT) AS TieneItem
            FROM ES_ORDPRO O
            INNER JOIN ES_ESTPROPRE P ON P.COD_ESTPRO = O.COD_ESTPRO
            WHERE O.COD_ESTPRO = R.EstiloPropio
              AND O.COD_FABRICA = '001'
              AND O.FEC_CANCELACION IS NULL
              AND LTRIM(RTRIM(REPLACE(REPLACE(P.DES_PRESENT, '-', ''), '''', ''))) = R.ComboNorm
        ) X
        WHERE ISNULL(X.PrendasCombo, 0) > 0 -- la NP debe tener ese combo programado
    ) C
    OUTER APPLY (
        SELECT TOP 1 LTRIM(RTRIM(O2.COD_VERSION)) AS VersionReferencia,
               O2.FEC_CANCELACION AS CanceladaReferencia,
               1 AS Existe
        FROM ES_ORDPRO O2
        WHERE O2.COD_ORDPRO = R.NPReferencia   -- igualdad sin LTRIM para usar el índice (los espacios finales no cuentan)
          AND O2.COD_FABRICA = '001'
          AND R.NPReferencia <> ''
    ) REF
    LEFT JOIN dbo.AGR_RecetasNP G ON G.IdRecetas = R.IdRecetas AND G.NP = C.NPCandidata AND G.Activo = 1
    -- Orden de candidatas = orden de preselección de la principal: con item, más prendas, producción (P), más reciente
    ORDER BY R.FechaRegistro DESC, R.IdRecetas DESC,
             C.TieneItem DESC,
             C.PrendasCombo DESC,
             CASE WHEN LEFT(C.Version, 1) = 'P' THEN 0 ELSE 1 END,
             C.FechaNP DESC;
END
GO
