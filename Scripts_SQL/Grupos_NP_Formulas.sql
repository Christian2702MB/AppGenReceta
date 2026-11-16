-- =========================================================================================
-- GRUPOS DE NP EN FORMULAS / CONTROL OPERATIVO
--   * Una fórmula (liquidación) puede abarcar varias NP: la principal (LIQ_Formulas.NP) y
--     secundarias tomadas del grupo aprobado de la receta (AGR_RecetasNP).
--   * Las recepciones de cualquier NP del grupo suman a la misma liquidación.
--   * La base está en compatibilidad 80: no se usan funciones de tabla con columnas como parámetro.
--   * LIQ_Formulas.Prendas = suma de prendas del grupo (base del requerido).
--
-- REQUISITOS: ejecutar antes Sincronizar_NP_Prendas_Recetas.sql (tabla AGR_RecetasNP) y
--             Eliminar_Formula_Autorizados.sql (columna RetiradaOperacion).
-- Ejecutar desde SSMS con un login autorizado (trigger Audit_Principal_Objects).
-- Script idempotente. No modifica datos existentes.
-- =========================================================================================

-- 1. TABLA: NP DE CADA FORMULA ----------------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_FormulaNPs', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_FormulaNPs (
        IdFormula     INT          NOT NULL,
        NP            VARCHAR(50)  NOT NULL,
        EsPrincipal   BIT          NOT NULL CONSTRAINT DF_LIQ_FormulaNPs_Principal DEFAULT 0,
        Version       VARCHAR(10)  NULL,
        Prendas       INT          NOT NULL CONSTRAINT DF_LIQ_FormulaNPs_Prendas DEFAULT 0,
        Usuario       VARCHAR(100) NULL,
        FechaRegistro DATETIME     NOT NULL CONSTRAINT DF_LIQ_FormulaNPs_Fecha DEFAULT GETDATE(),
        CONSTRAINT PK_LIQ_FormulaNPs PRIMARY KEY (IdFormula, NP)
    );
    CREATE INDEX IX_LIQ_FormulaNPs_NP ON dbo.LIQ_FormulaNPs (NP) INCLUDE (IdFormula, EsPrincipal);
END
GO

-- 2. SP: SINCRONIZAR GRUPO DE UNA FORMULA DESDE LA RECETA --------------------------------------
--   Receta: IdRecetaOrigen; si es fórmula en blanco (o su receta no tiene grupo), la receta cuyo
--   grupo contiene la NP de la fórmula con el mismo Item y Combo. La NP de la fórmula queda como
--   principal del grupo de la fórmula (con ella se registran sus operaciones).
--   Las NP que tienen fórmula propia se omiten.
IF OBJECT_ID('dbo.LIQ_SP_SincronizarGrupoFormula', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_SincronizarGrupoFormula AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_SincronizarGrupoFormula
    @IdFormula INT,
    @Usuario   VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NP VARCHAR(50), @Item VARCHAR(100), @ComboNorm VARCHAR(100), @IdReceta INT;
    SELECT @NP = LTRIM(RTRIM(NP)), @Item = ISNULL(Item, ''), @IdReceta = NULLIF(IdRecetaOrigen, 0),
           @ComboNorm = LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(Combo, ''), '-', ''), '''', '')))
    FROM dbo.LIQ_Formulas WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0;

    IF @NP IS NULL
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula no existe o fue eliminada.' AS Mensaje, 0 AS Cantidad;
        RETURN;
    END

    IF @IdReceta IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.AGR_RecetasNP WHERE IdRecetas = @IdReceta AND NP = @NP AND Activo = 1)
        SELECT TOP 1 @IdReceta = G.IdRecetas
        FROM dbo.AGR_RecetasNP G
        INNER JOIN dbo.AGR_Recetas R ON R.IdRecetas = G.IdRecetas
        WHERE G.NP = @NP AND G.Activo = 1
          AND ISNULL(R.Item, '') = @Item
          AND LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(R.Combo, ''), '-', ''), '''', ''))) = @ComboNorm
        ORDER BY G.EsPrincipal DESC, G.FechaRegistro DESC;

    IF @IdReceta IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.AGR_RecetasNP WHERE IdRecetas = @IdReceta AND NP = @NP AND Activo = 1)
    BEGIN
        SELECT 0 AS Resultado, 'La receta no tiene un grupo de NP aprobado que incluya la NP ' + @NP + '. Apruébelo en "NP y Prendas".' AS Mensaje, 0 AS Cantidad;
        RETURN;
    END

    DECLARE @Grupo TABLE (NP VARCHAR(50) PRIMARY KEY, Version VARCHAR(10), Prendas INT, EsPrincipal BIT);
    INSERT INTO @Grupo
    SELECT G.NP, G.Version, G.PrendasCombo, CASE WHEN G.NP = @NP THEN 1 ELSE 0 END
    FROM dbo.AGR_RecetasNP G
    WHERE G.IdRecetas = @IdReceta AND G.Activo = 1
      AND (G.NP = @NP OR NOT EXISTS (
              SELECT 1 FROM dbo.LIQ_Formulas F2
              WHERE F2.NP = G.NP AND F2.IdFormula <> @IdFormula AND ISNULL(F2.Eliminado, 0) = 0
                AND ISNULL(F2.Item, '') = @Item
                AND LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(F2.Combo, ''), '-', ''), '''', ''))) = @ComboNorm));

    DECLARE @Total INT = (SELECT SUM(Prendas) FROM @Grupo), @Cant INT = (SELECT COUNT(*) FROM @Grupo);

    BEGIN TRY
        BEGIN TRANSACTION;
        DELETE FROM dbo.LIQ_FormulaNPs WHERE IdFormula = @IdFormula;
        INSERT INTO dbo.LIQ_FormulaNPs (IdFormula, NP, EsPrincipal, Version, Prendas, Usuario)
        SELECT @IdFormula, NP, EsPrincipal, Version, Prendas, @Usuario FROM @Grupo;

        UPDATE dbo.LIQ_Formulas
        SET Prendas = CAST(@Total AS VARCHAR(100)), UsuarioModificacion = @Usuario, FechaModificacion = GETDATE()
        WHERE IdFormula = @IdFormula;
        COMMIT TRANSACTION;

        SELECT 1 AS Resultado,
               'Grupo sincronizado: ' + CAST(@Cant AS VARCHAR(5)) + ' NP, ' + CAST(@Total AS VARCHAR(10)) + ' prendas en total.' AS Mensaje,
               @Cant AS Cantidad;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje, 0 AS Cantidad;
    END CATCH
END
GO

-- 3. EN OPERACION: recepción de cualquier NP del grupo ---------------------------------------
ALTER FUNCTION dbo.LIQ_FN_FormulaEnOperacion (@IdFormula INT)
RETURNS BIT
AS
BEGIN
    IF EXISTS (
        SELECT 1 FROM dbo.LIQ_Formulas F
        WHERE F.IdFormula = @IdFormula
          AND ISNULL(F.RetiradaOperacion, 0) = 0
          AND EXISTS (
              SELECT 1 FROM dbo.LIQ_REQ_Recepciones R
              WHERE R.CodOrdPro = F.NP
                 OR R.CodOrdPro = (CASE WHEN ISNULL(F.Item, '0000') = '0000' THEN F.NP ELSE F.NP + '-' + F.Item END)
                 OR R.CodOrdPro IN (SELECT G.NP FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula)
                 OR R.CodOrdPro IN (SELECT G.NP + '-' + F.Item FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula)
          )
    )
        RETURN 1;
    RETURN 0;
END
GO

-- 4. MENU DE CONTROL OPERATIVO: recepción de cualquier NP del grupo --------------------------
ALTER PROCEDURE [dbo].[LIQ_SP_ObtenerMenuNPs]
    @Estado VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        F.IdFormula, F.NP, ISNULL(F.Item, '0000') AS Item, ISNULL(F.Combo, '') AS Combo,
        F.Cliente, F.Estilo, F.Temporada, F.EstiloPropio, F.Estado,
        CONVERT(VARCHAR(10), ISNULL(F.FechaCreacion, GETDATE()), 103) AS FechaCreacion,
        ISNULL(F.FechaCierre, '--') AS FechaCierre
    FROM LIQ_Formulas F
    WHERE F.Eliminado = 0
      AND ISNULL(F.RetiradaOperacion, 0) = 0
      AND (
          (@Estado = 'Activa' AND F.Estado IN ('Activa', 'En Proceso', 'Pendiente', 'Liquidado')) OR
          (@Estado = 'Cerrada' AND F.Estado IN ('Terminado', 'Cerrada')) OR
          (@Estado NOT IN ('Activa', 'Cerrada') AND F.Estado = @Estado)
      )
      AND EXISTS (
          SELECT 1 FROM LIQ_REQ_Recepciones R
          WHERE R.CodOrdPro = F.NP
             OR R.CodOrdPro = (CASE WHEN ISNULL(F.Item, '0000') = '0000' THEN F.NP ELSE F.NP + '-' + F.Item END)
             OR R.CodOrdPro IN (SELECT G.NP FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula) -- [GRUPO NP]
             OR R.CodOrdPro IN (SELECT G.NP + '-' + F.Item FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula)
      );
END
GO

-- 5. TERMINAR NP: el saldo recibido considera las recepciones de todo el grupo ----------------
-- (misma versión de Add_IdFormula_Combo_Liquidacion.sql; solo cambia el filtro de recepciones)
ALTER PROCEDURE [dbo].[LIQ_SP_TerminarNP_Fase5]
    @NP VARCHAR(100),
    @DestinoGlobal VARCHAR(100),
    @Usuario VARCHAR(100),
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @HayOtrosCombosActivos BIT = 0; -- [COMBO]
        IF @IdFormulaSel IS NOT NULL
        BEGIN
            IF EXISTS (
                SELECT 1 FROM LIQ_Formulas F
                INNER JOIN LIQ_Formulas S ON S.IdFormula = @IdFormulaSel
                WHERE F.IdFormula <> @IdFormulaSel AND F.Eliminado = 0
                  AND F.NP = S.NP AND ISNULL(F.Item, '0000') = ISNULL(S.Item, '0000')
                  AND F.Estado NOT IN ('Terminado', 'Cerrada')
            ) SET @HayOtrosCombosActivos = 1;
        END

        IF ISNULL(@DestinoGlobal, '') <> '' AND @HayOtrosCombosActivos = 0
        BEGIN
            INSERT INTO LIQ_OperacionesDetalle (NP, Item, CodInsumo, NombreColor, TipoOperacion, Cantidad, Motivo, FechaRegistro, UsuarioRegistro, IdFormula)
            SELECT
                F.NP,
                ISNULL(F.Item, '0000'),
                I.CodigoInsumo,
                (SELECT TOP 1 NombreColor FROM LIQ_FormulaColores WHERE IdFormula = F.IdFormula),
                'Devolucion',
                (
                    ISNULL((SELECT SUM(D.CantidadRecibida * 1000.00) FROM LIQ_REQ_Recepciones R INNER JOIN LIQ_REQ_RecepcionesDetalle D ON R.NumRequerimiento = D.NumRequerimiento WHERE (R.CodOrdPro = F.NP OR R.CodOrdPro = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = R.CodOrdPro OR R.CodOrdPro IN (SELECT G.NP FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula) /* [GRUPO NP] */) AND D.CodInsumo = I.CodigoInsumo), 0)
                    - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Consumo' AND FuenteConsumo = 'Solicitud Realizada'), 0)
                    - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Ajuste' AND FuenteConsumo = 'Solicitud Realizada'), 0)
                    - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Devolucion'), 0)
                ) AS SaldoPendiente,
                @DestinoGlobal,
                GETDATE(),
                @Usuario,
                @IdFormulaSel
            FROM LIQ_Formulas F
            INNER JOIN LIQ_FormulaColores C ON F.IdFormula = C.IdFormula
            INNER JOIN LIQ_FormulaInsumos I ON C.IdFormulaColor = I.IdFormulaColor
            WHERE ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
              AND F.Eliminado = 0
            GROUP BY F.NP, F.Item, I.CodigoInsumo, F.IdFormula
            HAVING (
                ISNULL((SELECT SUM(D.CantidadRecibida * 1000.00) FROM LIQ_REQ_Recepciones R INNER JOIN LIQ_REQ_RecepcionesDetalle D ON R.NumRequerimiento = D.NumRequerimiento WHERE (R.CodOrdPro = F.NP OR R.CodOrdPro = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = R.CodOrdPro OR R.CodOrdPro IN (SELECT G.NP FROM dbo.LIQ_FormulaNPs G WHERE G.IdFormula = F.IdFormula) /* [GRUPO NP] */) AND D.CodInsumo = I.CodigoInsumo), 0)
                - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Consumo' AND FuenteConsumo = 'Solicitud Realizada'), 0)
                - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Ajuste' AND FuenteConsumo = 'Solicitud Realizada'), 0)
                - ISNULL((SELECT SUM(Cantidad) FROM LIQ_OperacionesDetalle WHERE (NP = F.NP OR NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = NP) AND CodInsumo = I.CodigoInsumo AND TipoOperacion = 'Devolucion'), 0)
            ) > 0;
        END

        UPDATE LIQ_Formulas
        SET Estado = 'Terminado'
        WHERE ((@IdFormulaSel IS NULL AND (NP = @NP OR (NP + '-' + ISNULL(Item, '')) = @NP)) OR IdFormula = @IdFormulaSel)
          AND Eliminado = 0; -- [COMBO]

        COMMIT TRANSACTION;
        SELECT 1 AS Exito,
            CASE WHEN @HayOtrosCombosActivos = 1
                 THEN 'Liquidación terminada. El saldo de stock se devolverá al terminar el último combo activo del NP-Item.'
                 ELSE 'Liquidación terminada y saldos devueltos a ' + @DestinoGlobal END AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SELECT 0 AS Exito, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
