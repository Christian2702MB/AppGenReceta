-- =========================================================================================
-- NP I8523: ASIGNAR CADA MOVIMIENTO HISTORICO A SU COMBO Y DEVOLVER EL COMBO 509 A "Activa"
--
-- Contexto (03/11/2026):
--   Los 21 movimientos y 2 mermas de I8523 son anteriores a la separacion por combo
--   (IdFormula NULL) y el sistema los mostraba en los dos combos. Se asignan por fecha y color:
--     * Combo 385 Black Heather/Black (creado 05/10, Terminado 07/10):
--         consumos y ajustes del 07/10 de BASE y BLACK (16 filas) y mermas 1075 (BLACK 120 g)
--         y 1076 (BASE "No existe merma").
--     * Combo 509 Blue Nights/Blue Nig (creado 09/10 14:52):
--         consumos del 10/10 de SLEET 16-3916 TCX (5 filas, 362 g; incluye 300 g de la merma
--         reutilizada MER-2026-0084).
--   Luego el combo 509 vuelve de "En Proceso" a "Activa" para poder usar "Retirar de Operaciones".
--
-- Impacto: solo cambia a que combo pertenece cada fila (IdFormula). NO cambia cantidades ni
-- stock: el stock del NP-Item se calcula por NP e insumo, no por combo. Este script NO anula
-- consumos; la anulacion la hara el usuario con "Retirar de Operaciones" si Matizados confirma
-- que los consumos de Blue Nights fueron un error.
--
-- Cada cambio queda registrado en dbo.LIQ_ReasignacionCombo_Log (para revertir: volver
-- IdFormula a NULL en las filas del log). Validaciones: si algo no cuadra, no cambia nada.
-- Script idempotente. Ejecutar en SSMS.
-- =========================================================================================

-- 1. TABLA DE LOG ---------------------------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_ReasignacionCombo_Log', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_ReasignacionCombo_Log (
        IdLog            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LIQ_ReasignacionCombo_Log PRIMARY KEY,
        Tabla            VARCHAR(50)  NOT NULL,   -- LIQ_OperacionesDetalle / LIQ_MER_MermasColor / LIQ_Formulas
        IdRegistro       INT          NOT NULL,
        Campo            VARCHAR(50)  NOT NULL,
        ValorAnterior    VARCHAR(100) NULL,
        ValorNuevo       VARCHAR(100) NULL,
        Motivo           VARCHAR(500) NULL,
        Usuario          VARCHAR(100) NULL,
        FechaRegistro    DATETIME     NOT NULL CONSTRAINT DF_LIQ_ReasignacionCombo_Log_Fecha DEFAULT GETDATE()
    );
END
GO

-- 2. REASIGNACION Y CAMBIO DE ESTADO --------------------------------------------------------
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @Motivo VARCHAR(500), @Error VARCHAR(500), @Estado509 VARCHAR(20);
    DECLARE @n385 INT, @n509 INT, @nMer INT;
    SET @Motivo = 'I8523: asignacion de movimientos historicos por fecha y color (05/10-09/10 combo 385, desde 09/10 combo 509). Solicitado 03/11/2026.';
    SET @Error = NULL;

    SELECT @Estado509 = Estado FROM dbo.LIQ_Formulas WHERE IdFormula = 509 AND NP = 'I8523' AND ISNULL(Eliminado, 0) = 0;

    -- Filas a asignar (solo las que aun no tienen combo)
    SELECT @n385 = COUNT(*) FROM dbo.LIQ_OperacionesDetalle
    WHERE NP = 'I8523' AND IdFormula IS NULL AND NombreColor IN ('BASE', 'BLACK') AND FechaRegistro < '20261009 14:52';

    SELECT @n509 = COUNT(*) FROM dbo.LIQ_OperacionesDetalle
    WHERE NP = 'I8523' AND IdFormula IS NULL AND NombreColor = 'SLEET 16-3916 TCX' AND FechaRegistro >= '20261009 14:52';

    SELECT @nMer = COUNT(*) FROM dbo.LIQ_MER_MermasColor
    WHERE IdMermaColor IN (1075, 1076) AND NP = 'I8523-ES083046' AND IdFormula IS NULL;

    IF @Estado509 IS NULL
        SET @Error = 'El combo 509 de I8523 no existe o esta eliminado.';
    ELSE IF @Estado509 NOT IN ('En Proceso', 'Activa')
        SET @Error = 'El combo 509 esta en estado "' + @Estado509 + '". Se esperaba "En Proceso".';
    ELSE IF EXISTS (SELECT 1 FROM dbo.LIQ_MER_MermasColor WHERE IdFormula = 509)
        SET @Error = 'El combo 509 tiene mermas registradas. Revisar antes de devolverlo a Activa.';
    ELSE IF EXISTS (SELECT 1 FROM dbo.LIQ_OperacionesDetalle WHERE IdFormula = 509 AND TipoOperacion NOT IN ('Consumo', 'Consumo Anulado'))
        SET @Error = 'El combo 509 tiene ajustes u otros movimientos propios. Revisar antes de devolverlo a Activa.';
    ELSE IF EXISTS (SELECT 1 FROM dbo.LIQ_OperacionesDetalle WHERE NP = 'I8523' AND IdFormula IS NULL
                    AND NOT ((NombreColor IN ('BASE', 'BLACK') AND FechaRegistro < '20261009 14:52')
                          OR (NombreColor = 'SLEET 16-3916 TCX' AND FechaRegistro >= '20261009 14:52')))
        SET @Error = 'Hay movimientos de I8523 sin combo que no encajan en la regla de fecha y color. Revisar a mano.';
    ELSE IF @n385 NOT IN (0, 16) OR @n509 NOT IN (0, 5) OR @nMer NOT IN (0, 2)
        SET @Error = 'Cantidad de filas inesperada (385: ' + CAST(@n385 AS VARCHAR(10)) + ', 509: ' + CAST(@n509 AS VARCHAR(10))
                   + ', mermas: ' + CAST(@nMer AS VARCHAR(10)) + '). Se esperaba 16, 5 y 2.';

    IF @Error IS NOT NULL
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'NO SE APLICO NINGUN CAMBIO: ' + @Error;
    END
    ELSE
    BEGIN
        -- Log (antes de cambiar)
        INSERT INTO dbo.LIQ_ReasignacionCombo_Log (Tabla, IdRegistro, Campo, ValorAnterior, ValorNuevo, Motivo, Usuario)
        SELECT 'LIQ_OperacionesDetalle', IdOperacion, 'IdFormula', NULL,
               CASE WHEN NombreColor = 'SLEET 16-3916 TCX' THEN '509' ELSE '385' END, @Motivo, SUSER_SNAME()
        FROM dbo.LIQ_OperacionesDetalle
        WHERE NP = 'I8523' AND IdFormula IS NULL
          AND ((NombreColor IN ('BASE', 'BLACK') AND FechaRegistro < '20261009 14:52')
            OR (NombreColor = 'SLEET 16-3916 TCX' AND FechaRegistro >= '20261009 14:52'));

        INSERT INTO dbo.LIQ_ReasignacionCombo_Log (Tabla, IdRegistro, Campo, ValorAnterior, ValorNuevo, Motivo, Usuario)
        SELECT 'LIQ_MER_MermasColor', IdMermaColor, 'IdFormula', NULL, '385', @Motivo, SUSER_SNAME()
        FROM dbo.LIQ_MER_MermasColor
        WHERE IdMermaColor IN (1075, 1076) AND NP = 'I8523-ES083046' AND IdFormula IS NULL;

        -- Asignacion
        UPDATE dbo.LIQ_OperacionesDetalle SET IdFormula = 385
        WHERE NP = 'I8523' AND IdFormula IS NULL AND NombreColor IN ('BASE', 'BLACK') AND FechaRegistro < '20261009 14:52';
        PRINT 'Movimientos asignados al combo 385: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

        UPDATE dbo.LIQ_OperacionesDetalle SET IdFormula = 509
        WHERE NP = 'I8523' AND IdFormula IS NULL AND NombreColor = 'SLEET 16-3916 TCX' AND FechaRegistro >= '20261009 14:52';
        PRINT 'Movimientos asignados al combo 509: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

        UPDATE dbo.LIQ_MER_MermasColor SET IdFormula = 385
        WHERE IdMermaColor IN (1075, 1076) AND NP = 'I8523-ES083046' AND IdFormula IS NULL;
        PRINT 'Mermas asignadas al combo 385: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

        -- Estado del combo 509
        IF @Estado509 = 'En Proceso'
        BEGIN
            INSERT INTO dbo.LIQ_ReasignacionCombo_Log (Tabla, IdRegistro, Campo, ValorAnterior, ValorNuevo, Motivo, Usuario)
            VALUES ('LIQ_Formulas', 509, 'Estado', 'En Proceso', 'Activa', 'I8523 combo 509 devuelto a Activa para Retirar de Operaciones.', SUSER_SNAME());

            UPDATE dbo.LIQ_Formulas
            SET Estado = 'Activa', UsuarioModificacion = SUSER_SNAME(), FechaModificacion = GETDATE()
            WHERE IdFormula = 509 AND Estado = 'En Proceso';
            PRINT 'Combo 509 devuelto a "Activa".';
        END
        ELSE
            PRINT 'El combo 509 ya estaba en "Activa".';

        COMMIT TRANSACTION;
    END
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'ERROR, no se aplico ningun cambio: ' + ERROR_MESSAGE();
END CATCH
GO

-- 3. VERIFICACION ---------------------------------------------------------------------------
SELECT IdFormula, Estado, UsuarioModificacion, FechaModificacion FROM dbo.LIQ_Formulas WHERE NP = 'I8523';
SELECT IdFormula, TipoOperacion, NombreColor, COUNT(*) AS Filas, SUM(Cantidad) AS Cantidad
FROM dbo.LIQ_OperacionesDetalle WHERE NP = 'I8523' GROUP BY IdFormula, TipoOperacion, NombreColor ORDER BY 1, 2, 3;
SELECT IdMermaColor, IdFormula, NombreColor, Gramos, CodigoMerma FROM dbo.LIQ_MER_MermasColor WHERE NP LIKE 'I8523%';
GO
