-- =========================================================================================
-- LIQUIDACIÓN DE INSUMOS: ANULAR UN CONSUMO REGISTRADO POR ERROR (nov. 2026)
--
-- Contexto: Matizados registró consumos con el producto equivocado (J1759, espalda, fórmula 695)
-- y no podía corregirlos: "Retirar de Operaciones" retira todo el combo y, además, se bloqueaba.
--
-- Regla de negocio:
--   * Anular, no borrar: el consumo pasa a 'Consumo Anulado' (igual que el botón Anular de
--     Desarrollo y que el retiro). El stock no se guarda en tablas: se calcula sumando
--     movimientos, así que al anular vuelve solo a su origen (Stock Inicial, Solicitud o la
--     merma reutilizable si salió de Stock Merma).
--   * Solo consumos de producción ('Consumo') de la fórmula indicada, con la fórmula en estado
--     Activa o Creada, no retirada ni eliminada. Desde "En Proceso" no se anula.
--   * Solo usuarios de LIQ_UsuariosAutorizados con acción ELIMINAR_FORMULA (los mismos que
--     pueden retirar). Motivo obligatorio.
--   * Auditoría: LIQ_AnulacionesConsumo guarda el estado anterior completo (tipo, motivo
--     original sin recortar, cantidad, insumo, color) y quién, cuándo, por qué y desde dónde.
--
-- Objetos: tabla LIQ_AnulacionesConsumo, SP LIQ_SP_AnularConsumoFormula.
-- Base en compatibilidad 80. Ejecutar en SSMS con un login con permiso DDL (trigger
-- Audit_Principal_Objects). Idempotente. No modifica datos existentes.
-- =========================================================================================

-- 1. AUDITORÍA DE ANULACIONES -------------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_AnulacionesConsumo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_AnulacionesConsumo (
        IdAnulacion           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LIQ_AnulacionesConsumo PRIMARY KEY,
        IdOperacion           INT           NOT NULL,
        IdFormula             INT           NULL,
        NP                    VARCHAR(20)   NULL,
        Item                  VARCHAR(100)  NULL,
        CodInsumo             VARCHAR(50)   NULL,
        NombreColor           VARCHAR(100)  NULL,
        Cantidad              DECIMAL(18,4) NULL,
        FuenteConsumo         VARCHAR(50)   NULL,
        TipoOperacionAnterior VARCHAR(20)   NOT NULL,
        MotivoAnterior        VARCHAR(250)  NULL,
        UsuarioRegistroOrig   VARCHAR(100)  NULL,
        FechaRegistroOrig     DATETIME      NULL,
        MotivoAnulacion       VARCHAR(250)  NOT NULL,
        Usuario               VARCHAR(100)  NULL,
        CodUsuario            VARCHAR(50)   NULL,
        Origen                VARCHAR(30)   NOT NULL,   -- 'Pantalla' o 'Script Sistemas'
        FechaAnulacion        DATETIME      NOT NULL CONSTRAINT DF_LIQ_AnulacionesConsumo_Fecha DEFAULT GETDATE()
    );
    CREATE INDEX IX_LIQ_AnulacionesConsumo_Operacion ON dbo.LIQ_AnulacionesConsumo (IdOperacion);
END
GO

-- 2. SP: ANULAR UN CONSUMO DE PRODUCCIÓN DE UNA FÓRMULA -----------------------------------
IF OBJECT_ID('dbo.LIQ_SP_AnularConsumoFormula', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_AnularConsumoFormula AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_AnularConsumoFormula
    @IdOperacion INT,
    @IdFormula   INT,
    @Motivo      VARCHAR(200),
    @Usuario     VARCHAR(100),
    @CodUsuario  VARCHAR(50),
    @Origen      VARCHAR(30) = 'Pantalla'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.LIQ_UsuariosAutorizados WHERE CodUsuario = @CodUsuario AND Accion = 'ELIMINAR_FORMULA' AND Activo = 1)
    BEGIN
        SELECT 0 AS Resultado, 'Su usuario no está autorizado para anular consumos.' AS Mensaje;
        RETURN;
    END

    IF LTRIM(RTRIM(ISNULL(@Motivo, ''))) = ''
    BEGIN
        SELECT 0 AS Resultado, 'El motivo es obligatorio.' AS Mensaje;
        RETURN;
    END

    DECLARE @Estado VARCHAR(20), @Retirada BIT, @Existe BIT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Bloquea la fila de la fórmula mientras se anula (evita que avance de estado a la vez)
        UPDATE dbo.LIQ_Formulas SET Estado = Estado WHERE IdFormula = @IdFormula;

        SET @Existe = 0;
        SELECT @Estado = ISNULL(Estado, 'Activa'), @Retirada = ISNULL(RetiradaOperacion, 0), @Existe = 1
        FROM dbo.LIQ_Formulas
        WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0;

        IF @Existe = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'La fórmula no existe o fue eliminada.' AS Mensaje;
            RETURN;
        END
        IF @Retirada = 1
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'La liquidación fue retirada de Operaciones.' AS Mensaje;
            RETURN;
        END
        IF @Estado NOT IN ('Activa', 'Creada')
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'Solo se pueden anular consumos con la liquidación en estado Activa. Estado actual: ' + @Estado + '.' AS Mensaje;
            RETURN;
        END

        -- Auditoría con el estado anterior completo (antes de modificar)
        INSERT INTO dbo.LIQ_AnulacionesConsumo
            (IdOperacion, IdFormula, NP, Item, CodInsumo, NombreColor, Cantidad, FuenteConsumo, TipoOperacionAnterior, MotivoAnterior,
             UsuarioRegistroOrig, FechaRegistroOrig, MotivoAnulacion, Usuario, CodUsuario, Origen)
        SELECT OD.IdOperacion, OD.IdFormula, OD.NP, OD.Item, OD.CodInsumo, OD.NombreColor, OD.Cantidad, OD.FuenteConsumo, OD.TipoOperacion, OD.Motivo,
               OD.UsuarioRegistro, OD.FechaRegistro, LTRIM(RTRIM(@Motivo)), @Usuario, @CodUsuario, ISNULL(@Origen, 'Pantalla')
        FROM dbo.LIQ_OperacionesDetalle OD
        WHERE OD.IdOperacion = @IdOperacion AND OD.IdFormula = @IdFormula AND OD.TipoOperacion = 'Consumo';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'El consumo ya fue anulado o no pertenece a esta liquidación.' AS Mensaje;
            RETURN;
        END

        -- Mismo formato que el botón Anular y que el retiro
        UPDATE dbo.LIQ_OperacionesDetalle
        SET TipoOperacion = 'Consumo Anulado',
            Motivo = LEFT('ANULADO: ' + LTRIM(RTRIM(@Motivo))
                          + ' | Por: ' + ISNULL(@Usuario, '')
                          + ' | Fecha: ' + CONVERT(VARCHAR(20), GETDATE(), 120)
                          + CASE WHEN ISNULL(Motivo, '') <> '' THEN ' | Orig: ' + Motivo ELSE '' END, 250)
        WHERE IdOperacion = @IdOperacion AND IdFormula = @IdFormula AND TipoOperacion = 'Consumo';

        IF @@ROWCOUNT <> 1
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'El consumo cambió durante la anulación. No se aplicó ningún cambio; vuelva a intentarlo.' AS Mensaje;
            RETURN;
        END

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado, 'Consumo anulado. Su stock volvió a la fuente de origen; puede registrar el consumo correcto.' AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, 'No se aplicó ningún cambio. Error: ' + ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
