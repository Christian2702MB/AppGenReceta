-- =========================================================================================
-- CORRECCION: STOCK OPERATIVO INICIAL NEGATIVO EN LIQ_NP_StockSnapshot
--
-- Síntoma (21/10/2026): I8913-ES082961 · Orange mostraba Stock Inicial -500 / Ini -1000 / Glob -4000
--   y el popup de consumo "Stock Operativo -8000" para PL000300 (y -10000 para PL000279),
--   aunque Gestión de Stock muestra 4 kg recibidos y 0 de inicial.
--
-- Causa: LIQ_SP_TomarSnapshotStockNP calcula
--     Stock operativo = Stock global (inicial + TODO lo recibido + ajustes - consumos ...)
--                       - Stock por liquidar de las NP activas
--   pero el "por liquidar" se sumaba UNA VEZ POR CADA FILA fórmula-color-insumo, no una vez por NP.
--   Con varios combos (fórmulas) por NP, lo recibido por la NP se restaba N veces:
--     4 000 g recibidos - (3 filas x 4 000 g) = -8 000 g.  Hoy I8913 ya tiene 11 filas para PL000300.
--   Además no excluía fórmulas eliminadas ni consideraba las NP secundarias del grupo.
--
-- Corrección:
--   1. Función dbo.LIQ_FN_StockOperativoDisponible(@CodInsumo): mismo cálculo, pero el
--      "por liquidar" se agrupa POR NP (principal + sus NP secundarias de LIQ_FormulaNPs),
--      solo fórmulas no eliminadas, cada NP aporta como mínimo 0 y el resultado nunca es negativo.
--   2. LIQ_SP_TomarSnapshotStockNP usa esa función (misma lógica de borrado/inserción que antes).
--   3. Respaldo y recálculo SOLO de los snapshots que hoy están en negativo.
--
-- Ejecutar desde SSMS con un login autorizado (trigger Audit_Principal_Objects).
-- Compatible con nivel de compatibilidad 80. Script idempotente.
-- =========================================================================================

-- 1. FUNCION: STOCK OPERATIVO DISPONIBLE DE UN INSUMO (en gramos) ---------------------------
IF OBJECT_ID('dbo.LIQ_FN_StockOperativoDisponible', 'FN') IS NULL
    EXEC('CREATE FUNCTION dbo.LIQ_FN_StockOperativoDisponible (@CodInsumo VARCHAR(50)) RETURNS DECIMAL(18,4) AS BEGIN RETURN 0; END');
GO
ALTER FUNCTION dbo.LIQ_FN_StockOperativoDisponible (@CodInsumo VARCHAR(50))
RETURNS DECIMAL(18,4)
AS
BEGIN
    DECLARE @Global DECIMAL(18,4), @PorLiquidar DECIMAL(18,4);

    -- 1. STOCK GLOBAL del insumo (igual que la versión anterior del snapshot)
    SET @Global =
          ISNULL((SELECT TOP 1 CASE WHEN LOWER(LTRIM(RTRIM(ISNULL(UnidadMedida, 'gr')))) = 'kg' THEN ISNULL(StockActual, 0) * 1000.0 ELSE ISNULL(StockActual, 0) END
                  FROM dbo.LIQ_STK_StockInsumos WHERE CodInsumo = @CodInsumo), 0)
        + ISNULL((SELECT SUM(D.CantidadRecibida * 1000.0) FROM dbo.LIQ_REQ_RecepcionesDetalle D
                  INNER JOIN dbo.LIQ_REQ_Recepciones R ON D.NumRequerimiento = R.NumRequerimiento
                  WHERE D.CodInsumo = @CodInsumo), 0)
        + ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE CodInsumo = @CodInsumo AND TipoOperacion = 'Ajuste Directo' AND FuenteConsumo = 'Ingreso'), 0)
        - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE CodInsumo = @CodInsumo AND TipoOperacion IN ('Consumo', 'Consumo Desarrollo') AND FuenteConsumo IN ('Stock Inicial', 'Stock Solicitado', 'Solicitud Realizada')), 0)
        - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE CodInsumo = @CodInsumo AND TipoOperacion = 'Ajuste' AND FuenteConsumo IN ('Stock Inicial', 'Stock Solicitado', 'Solicitud Realizada')), 0)
        - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE CodInsumo = @CodInsumo AND TipoOperacion = 'Ajuste Directo' AND FuenteConsumo = 'Salida'), 0)
        - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE CodInsumo = @CodInsumo AND (TipoOperacion = 'Devolucion Central' OR (TipoOperacion = 'Devolucion' AND Motivo LIKE '%Central%'))), 0);

    -- 2. POR LIQUIDAR: UNA VEZ POR NP (no por fórmula/color). Recibido de la NP y de sus NP secundarias.
    SET @PorLiquidar = ISNULL((
        SELECT SUM(CASE WHEN Base.Pendiente > 0 THEN Base.Pendiente ELSE 0 END)
        FROM (
            SELECT N.NP,
                   ISNULL((SELECT SUM(D.CantidadRecibida * 1000.0) FROM dbo.LIQ_REQ_RecepcionesDetalle D
                           INNER JOIN dbo.LIQ_REQ_Recepciones R ON D.NumRequerimiento = R.NumRequerimiento
                           WHERE D.CodInsumo = @CodInsumo
                             AND (R.CodOrdPro = N.NP
                                  OR R.CodOrdPro IN (SELECT G.NP FROM dbo.LIQ_FormulaNPs G
                                                     INNER JOIN dbo.LIQ_Formulas FG ON FG.IdFormula = G.IdFormula
                                                     WHERE FG.NP = N.NP AND G.EsPrincipal = 0 AND ISNULL(FG.Eliminado, 0) = 0))), 0)
                 - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE NP = N.NP AND CodInsumo = @CodInsumo AND TipoOperacion IN ('Consumo', 'Consumo Desarrollo') AND FuenteConsumo IN ('Stock Solicitado', 'Solicitud Realizada', 'Stock Recibido')), 0)
                 - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE NP = N.NP AND CodInsumo = @CodInsumo AND TipoOperacion = 'Ajuste' AND FuenteConsumo IN ('Stock Solicitado', 'Solicitud Realizada', 'Stock Recibido')), 0)
                 - ISNULL((SELECT SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle WHERE NP = N.NP AND CodInsumo = @CodInsumo AND TipoOperacion = 'Devolucion'), 0) AS Pendiente
            FROM (
                SELECT DISTINCT F2.NP
                FROM dbo.LIQ_Formulas F2
                INNER JOIN dbo.LIQ_FormulaColores C2 ON F2.IdFormula = C2.IdFormula
                INNER JOIN dbo.LIQ_FormulaInsumos FI2 ON C2.IdFormulaColor = FI2.IdFormulaColor
                WHERE F2.Estado <> 'Cerrada' AND ISNULL(F2.Eliminado, 0) = 0 AND FI2.CodigoInsumo = @CodInsumo
            ) N
        ) Base
    ), 0);

    -- El stock operativo físico no puede ser negativo
    RETURN CASE WHEN @Global - @PorLiquidar < 0 THEN 0 ELSE @Global - @PorLiquidar END;
END
GO

-- 2. SP: TOMAR SNAPSHOT (misma estructura; el cálculo pasa a la función) -------------------
ALTER PROCEDURE dbo.LIQ_SP_TomarSnapshotStockNP
    @NP VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    -- Eliminar la foto anterior si existiera para tomar una nueva
    DELETE FROM LIQ_NP_StockSnapshot
    WHERE (CASE WHEN ISNULL(Item, '0000') = '0000' THEN NP ELSE NP + '-' + Item END) = @NP;

    -- Una fila por NP + Item + Insumo (antes DISTINCT sobre filas fórmula-color)
    INSERT INTO LIQ_NP_StockSnapshot (NP, Item, CodInsumo, StockOperativoInicial, FechaCaptura)
    SELECT X.NP, X.Item, X.CodigoInsumo, dbo.LIQ_FN_StockOperativoDisponible(X.CodigoInsumo), GETDATE()
    FROM (
        SELECT DISTINCT F.NP, ISNULL(F.Item, '0000') AS Item, I.CodigoInsumo
        FROM LIQ_Formulas F
        INNER JOIN LIQ_FormulaColores C ON F.IdFormula = C.IdFormula
        INNER JOIN LIQ_FormulaInsumos I ON C.IdFormulaColor = I.IdFormulaColor
        WHERE (CASE WHEN ISNULL(F.Item, '0000') = '0000' THEN F.NP ELSE F.NP + '-' + F.Item END) = @NP
          AND ISNULL(F.Eliminado, 0) = 0
    ) X;
END
GO

-- 3. CORRECCION DE DATOS: solo snapshots negativos (con respaldo) -------------------------
IF OBJECT_ID('dbo.LIQ_NP_StockSnapshot_Correccion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_NP_StockSnapshot_Correccion (
        IdCorreccion      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LIQ_NP_StockSnapshot_Correccion PRIMARY KEY,
        IdSnapshot        INT            NOT NULL,
        NP                VARCHAR(100)   NULL,
        Item              VARCHAR(100)   NULL,
        CodInsumo         VARCHAR(50)    NULL,
        ValorAnterior     DECIMAL(18,4)  NULL,
        ValorCorregido    DECIMAL(18,4)  NULL,
        FechaCaptura      DATETIME       NULL,
        FechaCorreccion   DATETIME       NOT NULL CONSTRAINT DF_LIQ_NP_StockSnapshot_Correccion_Fecha DEFAULT GETDATE(),
        Motivo            VARCHAR(200)   NULL
    );
END
GO

-- Revisión previa (ejecutar solo este SELECT si se quiere ver qué se corregirá):
-- SELECT Id, NP, Item, CodInsumo, StockOperativoInicial AS Actual,
--        dbo.LIQ_FN_StockOperativoDisponible(CodInsumo) AS Corregido, FechaCaptura
-- FROM LIQ_NP_StockSnapshot WHERE StockOperativoInicial < 0;

BEGIN TRANSACTION;

INSERT INTO dbo.LIQ_NP_StockSnapshot_Correccion (IdSnapshot, NP, Item, CodInsumo, ValorAnterior, ValorCorregido, FechaCaptura, Motivo)
SELECT S.Id, S.NP, S.Item, S.CodInsumo, S.StockOperativoInicial, dbo.LIQ_FN_StockOperativoDisponible(S.CodInsumo), S.FechaCaptura,
       'Snapshot negativo por doble descuento del stock por liquidar (una vez por fórmula-color)'
FROM LIQ_NP_StockSnapshot S
WHERE S.StockOperativoInicial < 0;

UPDATE S
SET S.StockOperativoInicial = dbo.LIQ_FN_StockOperativoDisponible(S.CodInsumo)
FROM LIQ_NP_StockSnapshot S
WHERE S.StockOperativoInicial < 0;

COMMIT TRANSACTION;
GO
