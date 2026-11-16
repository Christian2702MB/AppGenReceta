-- =========================================================================================
-- CONTROL OPERATIVO (NPs): MERMAS HEREDADAS (IdFormula NULL) CUANDO UN NP-ITEM TIENE VARIOS COMBOS
--
-- Sintoma (caso Matizados, NP I8523, 02/11/2026):
--   "Faltan 1 color(es) sin merma registrada" aunque la pantalla mostraba el color BASE como
--   "No existe merma" (boton Merma bloqueado) y no ofrecia declarar "sin merma".
-- Causa:
--   La pantalla (Liquidacion_DA.ObtenerLiquidacionesConsolidadas) aceptaba mermas antiguas sin
--   IdFormula con NP = 'NP' o 'NP-Item' para CUALQUIER combo del NP-Item; los SP validadores con
--   combo seleccionado solo aceptaban NP exacto. Una merma antigua del combo 385 contaba como
--   "ya registrada" para el combo 509 en pantalla, pero no para el SP.
-- Regla unica (acordada con el area usuaria):
--   Una merma sin IdFormula (anterior a la separacion por combo) pertenece SOLO al combo mas
--   antiguo del NP-Item (MIN(IdFormula) entre los no eliminados). Los demas combos registran
--   sus propias mermas. Con un solo combo el comportamiento no cambia.
--
-- Este script reemplaza (ALTER) tres SP con la misma regla que ahora usa la pantalla:
--   LIQ_SP_AvanzarEstadoNP, LIQ_SP_RegistrarNoMermaGlobal, LIQ_MER_SP_ObtenerMermasPorColor.
-- Las versiones base se tomaron de HIALPESA103 (02/11/2026); solo cambia la condicion de merma
-- heredada, marcada con "-- [HEREDADA]".
-- Ejecutar con un usuario con permiso DDL (SSMS). Script idempotente.
-- Si se vuelve a ejecutar Add_IdFormula_Combo_Liquidacion.sql, ejecutar este script despues.
-- =========================================================================================

-- 1. MAQUINA DE ESTADOS ---------------------------------------------------------------------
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
                 OR (@IdFormulaSel IS NOT NULL AND (
                        MC.IdFormula = @IdFormulaSel
                     OR (MC.IdFormula IS NULL
                         AND MC.NP IN (F.NP, F.NP + '-' + ISNULL(F.Item, ''))
                         AND F.IdFormula = (SELECT MIN(F2.IdFormula) FROM LIQ_Formulas F2
                                            WHERE F2.NP = F.NP AND ISNULL(F2.Item, '0000') = ISNULL(F.Item, '0000') AND F2.Eliminado = 0))
                    )) -- [HEREDADA]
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

-- 2. NO EXISTE MERMA GLOBAL -----------------------------------------------------------------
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
             OR (@IdFormulaSel IS NOT NULL AND (
                    MC.IdFormula = @IdFormulaSel
                 OR (MC.IdFormula IS NULL
                     AND MC.NP IN (F.NP, F.NP + '-' + ISNULL(F.Item, ''))
                     AND F.IdFormula = (SELECT MIN(F2.IdFormula) FROM LIQ_Formulas F2
                                        WHERE F2.NP = F.NP AND ISNULL(F2.Item, '0000') = ISNULL(F.Item, '0000') AND F2.Eliminado = 0))
                )) -- [HEREDADA]
            )
      ); -- [COMBO]
END
GO

-- 3. HISTORIAL DE MERMAS POR COLOR ----------------------------------------------------------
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
        M.IdMermaColor, M.CodigoMerma, M.Gramos AS Cantidad, M.FechaVencimiento, M.FechaRegistro, M.UsuarioRegistro,
        CASE WHEN M.Gramos = 0 AND M.CodigoMerma = 'NO_MERMA' THEN 'No existe merma' ELSE 'Registrado' END AS EstadoIndicador
    FROM LIQ_MER_MermasColor M
    WHERE M.NombreColor = @NombreColor
      AND (
            (@IdFormulaSel IS NULL AND M.NP IN (@NP, @RealNP))
         OR (@IdFormulaSel IS NOT NULL AND (
                M.IdFormula = @IdFormulaSel
             OR (M.IdFormula IS NULL AND EXISTS (
                    SELECT 1 FROM LIQ_Formulas F
                    WHERE F.IdFormula = @IdFormulaSel
                      AND M.NP IN (F.NP, F.NP + '-' + ISNULL(F.Item, ''))
                      AND F.IdFormula = (SELECT MIN(F2.IdFormula) FROM LIQ_Formulas F2
                                         WHERE F2.NP = F.NP AND ISNULL(F2.Item, '0000') = ISNULL(F.Item, '0000') AND F2.Eliminado = 0)
                ))
            )) -- [HEREDADA]
          ) -- [COMBO]
    ORDER BY M.FechaRegistro DESC;
END
GO
