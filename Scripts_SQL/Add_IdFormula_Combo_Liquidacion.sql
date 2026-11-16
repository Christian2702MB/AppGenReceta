-- =========================================================================================
-- CONTROL OPERATIVO (NPs): AGRUPACION POR NP-ITEM-COMBO
-- Una liquidacion = una fila de LIQ_Formulas (NP, Item, Combo), identificada por IdFormula.
-- El stock (recepciones / snapshot) sigue a nivel NP-Item y se comparte entre combos.
--
-- ANTES DE EJECUTAR: comparar cada SP de este script con la version desplegada en HIALPESA
-- (sp_helptext). Los scripts del repo no siempre estan al dia. Los cambios respecto a la
-- version del repo estan marcados con "-- [COMBO]".
-- Script idempotente. Todos los parametros nuevos son opcionales: sin @IdFormulaSel el
-- comportamiento es el de siempre.
-- =========================================================================================

-- 1. COLUMNAS E INDICES ------------------------------------------------------------------
IF COL_LENGTH('dbo.LIQ_OperacionesDetalle', 'IdFormula') IS NULL
    ALTER TABLE dbo.LIQ_OperacionesDetalle ADD IdFormula INT NULL;
GO
IF COL_LENGTH('dbo.LIQ_MER_MermasColor', 'IdFormula') IS NULL
    ALTER TABLE dbo.LIQ_MER_MermasColor ADD IdFormula INT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_OperDet_IdFormula_CodInsumo_TipoOp' AND object_id = OBJECT_ID('dbo.LIQ_OperacionesDetalle'))
    CREATE NONCLUSTERED INDEX IX_OperDet_IdFormula_CodInsumo_TipoOp
        ON dbo.LIQ_OperacionesDetalle (IdFormula, CodInsumo, TipoOperacion);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_MermasColor_IdFormula' AND object_id = OBJECT_ID('dbo.LIQ_MER_MermasColor'))
    CREATE NONCLUSTERED INDEX IX_MermasColor_IdFormula
        ON dbo.LIQ_MER_MermasColor (IdFormula, NombreColor);
GO

-- 2. BACKFILL: solo donde NP-Item tiene UNA fórmula (los ambiguos quedan NULL) -------------
;WITH Unicas AS (
    SELECT NP, ISNULL(Item, '0000') AS Item, MIN(IdFormula) AS IdFormula
    FROM dbo.LIQ_Formulas
    WHERE ISNULL(Eliminado, 0) = 0
    GROUP BY NP, ISNULL(Item, '0000')
    HAVING COUNT(*) = 1
)
UPDATE OD SET IdFormula = U.IdFormula
FROM dbo.LIQ_OperacionesDetalle OD
INNER JOIN Unicas U ON OD.NP = U.NP AND ISNULL(OD.Item, '0000') = U.Item
WHERE OD.IdFormula IS NULL;
GO

UPDATE MC SET IdFormula = FC.IdFormula
FROM dbo.LIQ_MER_MermasColor MC
INNER JOIN dbo.LIQ_FormulaColores FC ON MC.IdFormulaColor = FC.IdFormulaColor
INNER JOIN dbo.LIQ_Formulas F ON F.IdFormula = FC.IdFormula
WHERE MC.IdFormula IS NULL
  AND (SELECT COUNT(*) FROM dbo.LIQ_Formulas F2
       WHERE F2.NP = F.NP AND ISNULL(F2.Item, '0000') = ISNULL(F.Item, '0000') AND ISNULL(F2.Eliminado, 0) = 0) = 1;
GO

-- 3. MENU: agregar Combo -------------------------------------------------------------------
ALTER PROCEDURE [dbo].[LIQ_SP_ObtenerMenuNPs]
    @Estado VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        F.IdFormula, F.NP, ISNULL(F.Item, '0000') AS Item, ISNULL(F.Combo, '') AS Combo, -- [COMBO]
        F.Cliente, F.Estilo, F.Temporada, F.EstiloPropio, F.Estado,
        CONVERT(VARCHAR(10), ISNULL(F.FechaCreacion, GETDATE()), 103) AS FechaCreacion,
        ISNULL(F.FechaCierre, '--') AS FechaCierre
    FROM LIQ_Formulas F
    WHERE F.Eliminado = 0
      AND (
          (@Estado = 'Activa' AND F.Estado IN ('Activa', 'En Proceso', 'Pendiente', 'Liquidado')) OR
          (@Estado = 'Cerrada' AND F.Estado IN ('Terminado', 'Cerrada')) OR
          (@Estado NOT IN ('Activa', 'Cerrada') AND F.Estado = @Estado)
      )
      AND EXISTS (
          SELECT 1 FROM LIQ_REQ_Recepciones R
          WHERE R.CodOrdPro = F.NP OR R.CodOrdPro = (CASE WHEN ISNULL(F.Item, '0000') = '0000' THEN F.NP ELSE F.NP + '-' + F.Item END)
      );
END
GO

-- 4. REGISTRAR OPERACION -------------------------------------------------------------------
ALTER PROCEDURE [dbo].[LIQ_SP_RegistrarOperacion]
    @NP VARCHAR(100),
    @CodInsumo VARCHAR(50),
    @TipoOperacion VARCHAR(20),
    @Cantidad DECIMAL(18,4),
    @Motivo VARCHAR(250),
    @MermaReutilizada VARCHAR(50),
    @Usuario VARCHAR(100),
    @FuenteConsumo VARCHAR(50),
    @NombreColor VARCHAR(100) = NULL,
    @IdVisita INT = NULL,
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @RealNP VARCHAR(100) = @NP;
        DECLARE @RealItem VARCHAR(100) = '0000';

        IF @IdFormulaSel IS NOT NULL -- [COMBO] NP/Item salen de la fórmula elegida
        BEGIN
            SELECT TOP 1 @RealNP = F.NP, @RealItem = ISNULL(F.Item, '0000')
            FROM LIQ_Formulas F WHERE F.IdFormula = @IdFormulaSel;
        END
        ELSE IF @NP <> 'STOCK-DIR' AND CHARINDEX('-', @NP) > 0
        BEGIN
            SELECT TOP 1 @RealNP = F.NP, @RealItem = ISNULL(F.Item, '0000')
            FROM LIQ_Formulas F
            WHERE (F.NP + '-' + ISNULL(F.Item, '')) = @NP AND F.Eliminado = 0;

            IF @@ROWCOUNT = 0
            BEGIN
                SET @RealNP = LEFT(@NP, CHARINDEX('-', @NP) - 1);
                SET @RealItem = SUBSTRING(@NP, CHARINDEX('-', @NP) + 1, LEN(@NP));
            END
        END
        ELSE IF @NP <> 'STOCK-DIR'
        BEGIN
            SELECT TOP 1 @RealItem = ISNULL(Item, '0000') FROM LIQ_Formulas WHERE NP = @NP AND Eliminado = 0;
        END

        INSERT INTO LIQ_OperacionesDetalle (NP, Item, CodInsumo, TipoOperacion, Cantidad, Motivo, MermaReutilizada, FechaRegistro, UsuarioRegistro, FuenteConsumo, NombreColor, IdVisita, IdFormula)
        VALUES (@RealNP, @RealItem, @CodInsumo, @TipoOperacion, @Cantidad, @Motivo, @MermaReutilizada, GETDATE(), @Usuario, @FuenteConsumo, @NombreColor, @IdVisita, @IdFormulaSel); -- [COMBO]

        IF @TipoOperacion = 'Merma'
        BEGIN
            DECLARE @CodMerma VARCHAR(50) = 'MER-' + RIGHT(CONVERT(VARCHAR(4), YEAR(GETDATE())), 2) + RIGHT('0' + CONVERT(VARCHAR(2), MONTH(GETDATE())), 2) + '-' + RIGHT('000' + CONVERT(VARCHAR(4), SCOPE_IDENTITY()), 4);
            DECLARE @DescInsumo VARCHAR(250) = '';
            DECLARE @Tecnica VARCHAR(100) = '';

            SELECT TOP 1 @DescInsumo = Descripcion FROM LIQ_FormulaInsumos WHERE CodigoInsumo = @CodInsumo;
            SELECT TOP 1 @Tecnica = Tecnica FROM LIQ_Formulas
            WHERE ((@IdFormulaSel IS NOT NULL AND IdFormula = @IdFormulaSel)
                OR (@IdFormulaSel IS NULL AND (NP = @NP OR (NP + '-' + ISNULL(Item, '')) = @NP)))
              AND Eliminado = 0; -- [COMBO]

            INSERT INTO LIQ_MermasStock (CodigoMerma, NPOrigen, Item, CodInsumo, Descripcion, Tecnica, CantidadOriginal, CantidadDisponible, FechaVencimiento)
            VALUES (@CodMerma, @RealNP, @RealItem, @CodInsumo, 'Merma de ' + ISNULL(@DescInsumo, @CodInsumo), @Tecnica, @Cantidad, @Cantidad, DATEADD(MONTH, 3, GETDATE()));
        END
        ELSE IF @TipoOperacion = 'Ingreso' AND ISNULL(@MermaReutilizada, '') <> ''
        BEGIN
            UPDATE LIQ_MermasStock
            SET CantidadDisponible = CantidadDisponible - @Cantidad
            WHERE CodigoMerma = @MermaReutilizada;

            UPDATE LIQ_MermasStock
            SET Estado = 'Agotado'
            WHERE CodigoMerma = @MermaReutilizada AND CantidadDisponible <= 0;
        END

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado, 'Operación registrada correctamente.' AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO

-- 5. REGISTRAR MERMA POR COLOR --------------------------------------------------------------
ALTER PROCEDURE [dbo].[LIQ_SP_RegistrarMermaColor]
    @NP VARCHAR(100), -- [COMBO] antes VARCHAR(20)
    @NombreColor VARCHAR(100),
    @Gramos DECIMAL(18,4),
    @FechaVencimiento DATETIME = NULL,
    @Usuario VARCHAR(100),
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @IdFormulaColor INT = NULL;
        DECLARE @NPReal VARCHAR(100) = @NP;

        IF @IdFormulaSel IS NOT NULL -- [COMBO]
        BEGIN
            SELECT TOP 1 @IdFormulaColor = C.IdFormulaColor, @NPReal = F.NP
            FROM LIQ_FormulaColores C
            INNER JOIN LIQ_Formulas F ON C.IdFormula = F.IdFormula
            WHERE F.IdFormula = @IdFormulaSel AND C.NombreColor = @NombreColor;
        END
        ELSE
        BEGIN
            SELECT TOP 1 @IdFormulaColor = C.IdFormulaColor
            FROM LIQ_FormulaColores C
            INNER JOIN LIQ_Formulas F ON C.IdFormula = F.IdFormula
            WHERE F.NP = @NP AND C.NombreColor = @NombreColor;
        END

        INSERT INTO LIQ_MER_MermasColor (IdFormulaColor, NP, NombreColor, Gramos, FechaVencimiento, UsuarioRegistro, IdFormula)
        VALUES (@IdFormulaColor, @NPReal, @NombreColor, @Gramos, @FechaVencimiento, @Usuario, @IdFormulaSel); -- [COMBO]

        DECLARE @IdGenerado INT = SCOPE_IDENTITY();
        DECLARE @CodMerma VARCHAR(50) = 'MER-' + CONVERT(VARCHAR(4), YEAR(GETDATE())) + '-' + RIGHT('000' + CONVERT(VARCHAR(4), @IdGenerado), 4);

        UPDATE LIQ_MER_MermasColor SET CodigoMerma = @CodMerma WHERE IdMermaColor = @IdGenerado;

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado, 'Merma por color registrada con código ' + @CodMerma AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO

-- 6. HISTORIAL DE MERMAS POR COLOR -----------------------------------------------------------
ALTER PROCEDURE [dbo].[LIQ_MER_SP_ObtenerMermasPorColor]
    @NP VARCHAR(100),
    @NombreColor VARCHAR(100),
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @RealNP VARCHAR(100) = @NP;
    IF CHARINDEX('-', @NP) > 0 AND @NP <> 'STOCK-DIR'
        SET @RealNP = LEFT(@NP, CHARINDEX('-', @NP) - 1);

    SELECT
        IdMermaColor, CodigoMerma, Gramos AS Cantidad, FechaVencimiento, FechaRegistro, UsuarioRegistro,
        CASE WHEN Gramos = 0 AND CodigoMerma = 'NO_MERMA' THEN 'No existe merma' ELSE 'Registrado' END AS EstadoIndicador
    FROM LIQ_MER_MermasColor
    WHERE NombreColor = @NombreColor
      AND (
            (@IdFormulaSel IS NULL AND NP IN (@NP, @RealNP))
         OR (@IdFormulaSel IS NOT NULL AND (IdFormula = @IdFormulaSel
                OR (IdFormula IS NULL AND NP = (SELECT TOP 1 NP FROM LIQ_Formulas WHERE IdFormula = @IdFormulaSel))))
          ) -- [COMBO]
    ORDER BY FechaRegistro DESC;
END
GO

-- 7. MAQUINA DE ESTADOS -------------------------------------------------------------------
ALTER PROCEDURE [dbo].[LIQ_SP_AvanzarEstadoNP]
    @NP VARCHAR(100),
    @NuevoEstado VARCHAR(20),
    @Usuario VARCHAR(100),
    @Resultado INT OUTPUT,
    @Mensaje VARCHAR(500) OUTPUT,
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @EstadoActual VARCHAR(20);
    DECLARE @IdFormula INT;

    SELECT TOP 1 @EstadoActual = Estado, @IdFormula = IdFormula
    FROM LIQ_Formulas
    WHERE Eliminado = 0
      AND ((@IdFormulaSel IS NOT NULL AND IdFormula = @IdFormulaSel)
        OR (@IdFormulaSel IS NULL AND (NP = @NP OR (NP + '-' + ISNULL(Item, '')) = @NP))); -- [COMBO]

    IF @IdFormula IS NULL
    BEGIN
        SET @Resultado = 0;
        SET @Mensaje = 'No se encontro la NP especificada.';
        RETURN;
    END

    IF NOT (
        (@EstadoActual = 'Activa' AND @NuevoEstado = 'En Proceso') OR
        (@EstadoActual = 'En Proceso' AND @NuevoEstado = 'Pendiente') OR
        (@EstadoActual = 'Pendiente' AND @NuevoEstado = 'Liquidado')
    )
    BEGIN
        SET @Resultado = 0;
        SET @Mensaje = 'Transicion no permitida: de "' + @EstadoActual + '" a "' + @NuevoEstado + '".';
        RETURN;
    END

    IF @EstadoActual = 'Activa' AND @NuevoEstado = 'En Proceso'
    BEGIN
        DECLARE @InsumosSinConsumo INT;
        SELECT @InsumosSinConsumo = COUNT(*)
        FROM LIQ_FormulaInsumos FI
        INNER JOIN LIQ_FormulaColores FC ON FI.IdFormulaColor = FC.IdFormulaColor
        INNER JOIN LIQ_Formulas F ON FC.IdFormula = F.IdFormula
        WHERE F.Eliminado = 0
          AND ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
          AND NOT EXISTS (
              SELECT 1 FROM LIQ_OperacionesDetalle OD
              WHERE OD.CodInsumo = FI.CodigoInsumo AND OD.TipoOperacion = 'Consumo'
                AND (
                    (@IdFormulaSel IS NULL AND (OD.NP = @NP OR OD.NP = F.NP OR (OD.NP + '-' + ISNULL(OD.Item, '')) = @NP))
                 OR (@IdFormulaSel IS NOT NULL AND (OD.IdFormula = @IdFormulaSel OR (OD.IdFormula IS NULL AND OD.NP = F.NP)))
                )
          ); -- [COMBO]

        IF @InsumosSinConsumo > 0
        BEGIN
            SET @Resultado = 0;
            SET @Mensaje = 'Faltan ' + CAST(@InsumosSinConsumo AS VARCHAR) + ' insumo(s) sin consumo registrado. Registre todos los consumos antes de avanzar.';
            RETURN;
        END
    END

    IF @EstadoActual = 'En Proceso' AND @NuevoEstado = 'Pendiente'
    BEGIN
        DECLARE @ColoresSinMerma INT;
        SELECT @ColoresSinMerma = COUNT(*)
        FROM LIQ_FormulaColores FC
        INNER JOIN LIQ_Formulas F ON FC.IdFormula = F.IdFormula
        WHERE F.Eliminado = 0
          AND ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
          AND NOT EXISTS (
              SELECT 1 FROM LIQ_MER_MermasColor MC
              WHERE MC.NombreColor = FC.NombreColor
                AND (
                    (@IdFormulaSel IS NULL AND (MC.NP = @NP OR MC.NP = F.NP))
                 OR (@IdFormulaSel IS NOT NULL AND (MC.IdFormula = @IdFormulaSel OR (MC.IdFormula IS NULL AND MC.NP = F.NP)))
                )
          ); -- [COMBO]

        IF @ColoresSinMerma > 0
        BEGIN
            SET @Resultado = 0;
            SET @Mensaje = 'Faltan ' + CAST(@ColoresSinMerma AS VARCHAR) + ' color(es) sin merma registrada. Registre mermas o use "No existe merma global".';
            RETURN;
        END
    END

    IF @EstadoActual = 'Pendiente' AND @NuevoEstado = 'Liquidado'
    BEGIN
        DECLARE @InsumosSinAjuste INT;
        SELECT @InsumosSinAjuste = COUNT(*)
        FROM LIQ_FormulaInsumos FI
        INNER JOIN LIQ_FormulaColores FC ON FI.IdFormulaColor = FC.IdFormulaColor
        INNER JOIN LIQ_Formulas F ON FC.IdFormula = F.IdFormula
        WHERE F.Eliminado = 0
          AND ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
          AND NOT EXISTS (
              SELECT 1 FROM LIQ_OperacionesDetalle OD
              WHERE OD.CodInsumo = FI.CodigoInsumo AND OD.TipoOperacion = 'Ajuste'
                AND (
                    (@IdFormulaSel IS NULL AND (OD.NP = @NP OR OD.NP = F.NP OR (OD.NP + '-' + ISNULL(OD.Item, '')) = @NP))
                 OR (@IdFormulaSel IS NOT NULL AND (OD.IdFormula = @IdFormulaSel OR (OD.IdFormula IS NULL AND OD.NP = F.NP)))
                )
          ); -- [COMBO]

        IF @InsumosSinAjuste > 0
        BEGIN
            SET @Resultado = 0;
            SET @Mensaje = 'Faltan ' + CAST(@InsumosSinAjuste AS VARCHAR) + ' insumo(s) sin ajuste registrado. Registre ajustes o use "No existen ajustes globales".';
            RETURN;
        END
    END

    UPDATE LIQ_Formulas
    SET Estado = @NuevoEstado, UsuarioModificacion = @Usuario, FechaModificacion = GETDATE()
    WHERE IdFormula = @IdFormula;

    IF @NuevoEstado = 'Liquidado'
    BEGIN
        UPDATE LIQ_Formulas
        SET UsuarioCierre = @Usuario,
            FechaCierre = CONVERT(VARCHAR(10), GETDATE(), 103),
            ComentarioCerrar = 'Liquidacion completada via maquina de estados'
        WHERE IdFormula = @IdFormula;
    END

    SET @Resultado = 1;
    SET @Mensaje = 'Estado actualizado exitosamente a "' + @NuevoEstado + '".';
END
GO

ALTER PROCEDURE [dbo].[LIQ_SP_RegistrarNoMermaGlobal]
    @NP VARCHAR(100),
    @Usuario VARCHAR(100),
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO LIQ_MER_MermasColor (IdFormulaColor, NP, NombreColor, Gramos, FechaVencimiento, CodigoMerma, FechaRegistro, UsuarioRegistro, IdFormula)
    SELECT FC.IdFormulaColor, F.NP, FC.NombreColor, 0, NULL, 'NO_MERMA', GETDATE(), @Usuario, @IdFormulaSel
    FROM LIQ_FormulaColores FC
    INNER JOIN LIQ_Formulas F ON FC.IdFormula = F.IdFormula
    WHERE F.Eliminado = 0
      AND ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
      AND NOT EXISTS (
          SELECT 1 FROM LIQ_MER_MermasColor MC
          WHERE MC.NombreColor = FC.NombreColor
            AND (
                (@IdFormulaSel IS NULL AND (MC.NP = @NP OR MC.NP = F.NP))
             OR (@IdFormulaSel IS NOT NULL AND (MC.IdFormula = @IdFormulaSel OR (MC.IdFormula IS NULL AND MC.NP = F.NP)))
            )
      ); -- [COMBO]
END
GO

ALTER PROCEDURE [dbo].[LIQ_SP_RegistrarNoAjusteGlobal]
    @NP VARCHAR(100),
    @Usuario VARCHAR(100),
    @IdFormulaSel INT = NULL -- [COMBO]
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO LIQ_OperacionesDetalle (NP, Item, CodInsumo, TipoOperacion, Cantidad, Motivo, MermaReutilizada, LoteVencimiento, FechaRegistro, UsuarioRegistro, FuenteConsumo, NombreColor, IdFormula)
    SELECT F.NP, ISNULL(F.Item, '0000'), FI.CodigoInsumo, 'Ajuste', 0, 'No existe ajuste', '', '', GETDATE(), @Usuario, NULL, FC.NombreColor, @IdFormulaSel
    FROM LIQ_FormulaInsumos FI
    INNER JOIN LIQ_FormulaColores FC ON FI.IdFormulaColor = FC.IdFormulaColor
    INNER JOIN LIQ_Formulas F ON FC.IdFormula = F.IdFormula
    WHERE F.Eliminado = 0
      AND ((@IdFormulaSel IS NULL AND (F.NP = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = @NP)) OR F.IdFormula = @IdFormulaSel)
      AND NOT EXISTS (
          SELECT 1 FROM LIQ_OperacionesDetalle OD
          WHERE OD.CodInsumo = FI.CodigoInsumo AND OD.TipoOperacion = 'Ajuste'
            AND (
                (@IdFormulaSel IS NULL AND (OD.NP = @NP OR OD.NP = F.NP OR (OD.NP + '-' + ISNULL(OD.Item, '')) = @NP))
             OR (@IdFormulaSel IS NOT NULL AND (OD.IdFormula = @IdFormulaSel OR (OD.IdFormula IS NULL AND OD.NP = F.NP)))
            )
      ); -- [COMBO]
END
GO

-- 8. TERMINAR NP (FASE 5) -------------------------------------------------------------------
-- Con @IdFormulaSel solo termina esa fórmula. El sobrante de stock es de NP-Item (compartido),
-- por eso solo se devuelve cuando termina el ULTIMO combo activo del NP-Item.
-- (Regla pendiente de confirmar con el área usuaria.)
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
                    ISNULL((SELECT SUM(D.CantidadRecibida * 1000.00) FROM LIQ_REQ_Recepciones R INNER JOIN LIQ_REQ_RecepcionesDetalle D ON R.NumRequerimiento = D.NumRequerimiento WHERE (R.CodOrdPro = F.NP OR R.CodOrdPro = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = R.CodOrdPro) AND D.CodInsumo = I.CodigoInsumo), 0)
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
                ISNULL((SELECT SUM(D.CantidadRecibida * 1000.00) FROM LIQ_REQ_Recepciones R INNER JOIN LIQ_REQ_RecepcionesDetalle D ON R.NumRequerimiento = D.NumRequerimiento WHERE (R.CodOrdPro = F.NP OR R.CodOrdPro = @NP OR (F.NP + '-' + ISNULL(F.Item, '')) = R.CodOrdPro) AND D.CodInsumo = I.CodigoInsumo), 0)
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
