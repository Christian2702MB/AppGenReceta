-- =========================================================================================
-- REVERSION: NP I8523, combo 509 (Blue Nights/Blue Nig) de "Pendiente" a "En Proceso"
--   Motivo (area usuaria, 03/11/2026): error al ingresar las mermas. Se registraran de nuevo.
--   1. Respalda en dbo.LIQ_MER_MermasColor_Respaldo las mermas del combo 509:
--        1536  SLEET 16-3916 TCX  250 g  MER-2026-1536
--        1807  BASE               0 g    NO_MERMA (script de correccion 02/11)
--   2. Las elimina de LIQ_MER_MermasColor.
--   3. Devuelve el combo 509 a "En Proceso". Los consumos NO se tocan.
--
-- Validaciones (si alguna falla, no cambia nada):
--   * El combo 509 existe, es de I8523 y esta en "Pendiente" (o ya en "En Proceso": solo respalda/borra).
--   * No tiene ajustes registrados (lo que se hace en "Pendiente").
--   * MER-2026-1536 no fue reutilizada en ningun consumo ni solicitud.
--
-- ANTES DE EJECUTAR: publicar el DA y ejecutar Fix_Merma_Heredada_Combo.sql. Si no, el color
-- BASE vuelve a verse bloqueado por la merma antigua del combo 385.
-- Para reactivar una merma: SET IDENTITY_INSERT dbo.LIQ_MER_MermasColor ON; INSERT ... SELECT
-- desde el respaldo (mismas columnas); SET IDENTITY_INSERT dbo.LIQ_MER_MermasColor OFF.
-- Script idempotente. Ejecutar en SSMS.
-- =========================================================================================

-- 1. TABLA DE RESPALDO ---------------------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_MER_MermasColor_Respaldo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_MER_MermasColor_Respaldo (
        IdRespaldo        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LIQ_MER_MermasColor_Respaldo PRIMARY KEY,
        IdMermaColor      INT           NOT NULL,
        IdFormulaColor    INT           NULL,
        NP                VARCHAR(20)   NULL,
        NombreColor       VARCHAR(100)  NULL,
        Gramos            DECIMAL(18,4) NULL,
        FechaVencimiento  DATETIME      NULL,
        CodigoMerma       VARCHAR(50)   NULL,
        FechaRegistro     DATETIME      NULL,
        UsuarioRegistro   VARCHAR(100)  NULL,
        IdFormula         INT           NULL,
        FechaRespaldo     DATETIME      NOT NULL CONSTRAINT DF_LIQ_MER_MermasColor_Respaldo_Fecha DEFAULT GETDATE(),
        UsuarioRespaldo   VARCHAR(100)  NULL,
        MotivoRespaldo    VARCHAR(500)  NULL
    );
END
GO

-- 2. REVERSION -----------------------------------------------------------------------------
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @IdFormula INT, @Estado VARCHAR(20), @Error VARCHAR(500);
    SET @IdFormula = 509;
    SET @Error = NULL;

    SELECT @Estado = Estado FROM dbo.LIQ_Formulas
    WHERE IdFormula = @IdFormula AND NP = 'I8523' AND ISNULL(Eliminado, 0) = 0;

    IF @Estado IS NULL
        SET @Error = 'El combo 509 de I8523 no existe o esta eliminado.';
    ELSE IF @Estado NOT IN ('Pendiente', 'En Proceso')
        SET @Error = 'El combo 509 esta en estado "' + @Estado + '". Solo se revierte desde "Pendiente".';
    ELSE IF EXISTS (SELECT 1 FROM dbo.LIQ_OperacionesDetalle WHERE IdFormula = @IdFormula AND TipoOperacion = 'Ajuste')
        SET @Error = 'El combo 509 ya tiene ajustes registrados. Revisar antes de revertir.';
    ELSE IF EXISTS (SELECT 1 FROM dbo.LIQ_OperacionesDetalle WHERE MermaReutilizada = 'MER-2026-1536')
         OR EXISTS (SELECT 1 FROM dbo.LIQ_MOV_SolicitudesDetalle WHERE CodMermaOrigen = 'MER-2026-1536')
         OR EXISTS (SELECT 1 FROM dbo.LIQ_MermasStock WHERE CodigoMerma = 'MER-2026-1536')
        SET @Error = 'La merma MER-2026-1536 ya fue reutilizada. No se puede eliminar.';

    IF @Error IS NOT NULL
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'NO SE APLICO NINGUN CAMBIO: ' + @Error;
    END
    ELSE
    BEGIN
        -- Respaldo (solo filas aun no respaldadas)
        INSERT INTO dbo.LIQ_MER_MermasColor_Respaldo
            (IdMermaColor, IdFormulaColor, NP, NombreColor, Gramos, FechaVencimiento, CodigoMerma,
             FechaRegistro, UsuarioRegistro, IdFormula, UsuarioRespaldo, MotivoRespaldo)
        SELECT M.IdMermaColor, M.IdFormulaColor, M.NP, M.NombreColor, M.Gramos, M.FechaVencimiento, M.CodigoMerma,
               M.FechaRegistro, M.UsuarioRegistro, M.IdFormula, SUSER_SNAME(),
               'Reversion I8523 combo 509 a En Proceso: error al ingresar mermas (solicitado 03/11/2026)'
        FROM dbo.LIQ_MER_MermasColor M
        WHERE M.IdMermaColor IN (1536, 1807) AND M.IdFormula = @IdFormula
          AND NOT EXISTS (SELECT 1 FROM dbo.LIQ_MER_MermasColor_Respaldo R WHERE R.IdMermaColor = M.IdMermaColor);

        PRINT 'Mermas respaldadas: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

        -- Eliminacion (solo si estan respaldadas)
        DELETE M
        FROM dbo.LIQ_MER_MermasColor M
        WHERE M.IdMermaColor IN (1536, 1807) AND M.IdFormula = @IdFormula
          AND EXISTS (SELECT 1 FROM dbo.LIQ_MER_MermasColor_Respaldo R WHERE R.IdMermaColor = M.IdMermaColor);

        PRINT 'Mermas eliminadas: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

        -- Estado
        IF @Estado = 'Pendiente'
        BEGIN
            UPDATE dbo.LIQ_Formulas
            SET Estado = 'En Proceso', UsuarioModificacion = SUSER_SNAME(), FechaModificacion = GETDATE()
            WHERE IdFormula = @IdFormula AND Estado = 'Pendiente';
            PRINT 'Combo 509 devuelto a "En Proceso".';
        END
        ELSE
            PRINT 'El combo 509 ya estaba en "En Proceso".';

        COMMIT TRANSACTION;
    END
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'ERROR, no se aplico ningun cambio: ' + ERROR_MESSAGE();
END CATCH
GO

-- 3. VERIFICACION --------------------------------------------------------------------------
SELECT IdFormula, NP, Estado, UsuarioModificacion, FechaModificacion FROM dbo.LIQ_Formulas WHERE NP = 'I8523';
SELECT IdMermaColor, IdFormula, NP, NombreColor, Gramos, CodigoMerma FROM dbo.LIQ_MER_MermasColor WHERE NP LIKE 'I8523%';
SELECT IdRespaldo, IdMermaColor, NombreColor, Gramos, CodigoMerma, FechaRespaldo, UsuarioRespaldo FROM dbo.LIQ_MER_MermasColor_Respaldo;
GO
