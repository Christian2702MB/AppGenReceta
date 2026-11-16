-- =========================================================================================
-- ELIMINACION EN DOS PASOS: CONTROL OPERATIVO (RETIRAR) -> FORMULAS (ELIMINAR)
-- Reglas:
--   * Solo usuarios activos en LIQ_UsuariosAutorizados para la accion 'ELIMINAR_FORMULA'.
--   * Control Operativo: "Retirar de Operaciones" solo en estado Activa/Creada y SIN movimientos.
--     La fórmula sigue existiendo, pero deja de verse en el Control Operativo.
--   * Fórmulas: "Eliminar" solo si la fórmula NO está en Operaciones (nunca habilitada o ya
--     retirada) y SIN movimientos. Eliminación lógica: Eliminado = 1, Estado = 'Eliminada'.
--   * Movimientos = consumos, ajustes, devoluciones o mermas (no cuenta 'Consumo Anulado').
--
-- REQUISITO: ejecutar antes Scripts_SQL/Add_IdFormula_Combo_Liquidacion.sql (columna IdFormula).
-- ANTES DE EJECUTAR: guardar con sp_helptext las versiones actuales de LIQ_SP_EliminarFormula
-- y LIQ_SP_ObtenerMenuNPs.
-- Script idempotente. No borra ni modifica datos existentes.
-- =========================================================================================

IF COL_LENGTH('dbo.LIQ_OperacionesDetalle', 'IdFormula') IS NULL
    OR COL_LENGTH('dbo.LIQ_MER_MermasColor', 'IdFormula') IS NULL
BEGIN
    RAISERROR('Falta la columna IdFormula. Ejecute primero Add_IdFormula_Combo_Liquidacion.sql.', 16, 1);
    SET NOEXEC ON;
END
GO

-- 1. TABLA DE USUARIOS AUTORIZADOS ---------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_UsuariosAutorizados', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LIQ_UsuariosAutorizados (
        CodUsuario      VARCHAR(50)  NOT NULL,              -- SEGURIDAD.dbo.SEG_USUARIOS.COD_USUARIO
        Accion          VARCHAR(50)  NOT NULL CONSTRAINT DF_LIQ_UsuAut_Accion DEFAULT 'ELIMINAR_FORMULA',
        Activo          BIT          NOT NULL CONSTRAINT DF_LIQ_UsuAut_Activo DEFAULT 1,
        FechaRegistro   DATETIME     NOT NULL CONSTRAINT DF_LIQ_UsuAut_Fecha DEFAULT GETDATE(),
        UsuarioRegistro VARCHAR(100) NULL,
        CONSTRAINT PK_LIQ_UsuariosAutorizados PRIMARY KEY (CodUsuario, Accion)
    );
END
GO

-- Alta de usuarios autorizados (ejecutar manualmente con los códigos reales):
-- INSERT INTO dbo.LIQ_UsuariosAutorizados (CodUsuario, Accion, UsuarioRegistro)
-- VALUES ('COD_USUARIO_AQUI', 'ELIMINAR_FORMULA', 'ADMIN');

-- 2. COLUMNAS DE RETIRO DE OPERACIONES -----------------------------------------------------
IF COL_LENGTH('dbo.LIQ_Formulas', 'RetiradaOperacion') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD RetiradaOperacion BIT NOT NULL CONSTRAINT DF_LIQ_Formulas_Retirada DEFAULT 0;
GO
IF COL_LENGTH('dbo.LIQ_Formulas', 'UsuarioRetiro') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD UsuarioRetiro VARCHAR(100) NULL;
GO
IF COL_LENGTH('dbo.LIQ_Formulas', 'FechaRetiro') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD FechaRetiro DATETIME NULL;
GO
IF COL_LENGTH('dbo.LIQ_Formulas', 'ComentarioRetiro') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD ComentarioRetiro VARCHAR(500) NULL;
GO

-- 3. FUNCIONES DE APOYO (reglas en un solo lugar) -------------------------------------------
IF OBJECT_ID('dbo.LIQ_FN_FormulaTieneMovimientos', 'FN') IS NULL
    EXEC('CREATE FUNCTION dbo.LIQ_FN_FormulaTieneMovimientos (@IdFormula INT) RETURNS BIT AS BEGIN RETURN 0; END');
GO
-- Movimientos propios del combo (IdFormula) o históricos sin IdFormula del mismo NP-Item y colores
ALTER FUNCTION dbo.LIQ_FN_FormulaTieneMovimientos (@IdFormula INT)
RETURNS BIT
AS
BEGIN
    DECLARE @NP VARCHAR(100), @Item VARCHAR(100);
    SELECT @NP = NP, @Item = ISNULL(Item, '0000') FROM dbo.LIQ_Formulas WHERE IdFormula = @IdFormula;

    IF EXISTS (
        SELECT 1 FROM dbo.LIQ_OperacionesDetalle OD
        WHERE OD.TipoOperacion <> 'Consumo Anulado'
          AND (
                OD.IdFormula = @IdFormula
             OR (OD.IdFormula IS NULL
                 AND OD.NP IN (@NP, @NP + '-' + @Item)
                 AND ISNULL(OD.Item, '0000') IN (@Item, '0000')
                 AND (OD.NombreColor IS NULL OR OD.NombreColor IN (SELECT NombreColor FROM dbo.LIQ_FormulaColores WHERE IdFormula = @IdFormula)))
          )
    )
    OR EXISTS (
        SELECT 1 FROM dbo.LIQ_MER_MermasColor MC
        WHERE MC.IdFormula = @IdFormula
           OR (MC.IdFormula IS NULL
               AND MC.NP IN (@NP, @NP + '-' + @Item)
               AND MC.NombreColor IN (SELECT NombreColor FROM dbo.LIQ_FormulaColores WHERE IdFormula = @IdFormula))
    )
        RETURN 1;

    RETURN 0;
END
GO

IF OBJECT_ID('dbo.LIQ_FN_FormulaEnOperacion', 'FN') IS NULL
    EXEC('CREATE FUNCTION dbo.LIQ_FN_FormulaEnOperacion (@IdFormula INT) RETURNS BIT AS BEGIN RETURN 0; END');
GO
-- En Operación = habilitada en Control Operativo (tiene recepción) y no retirada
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
          )
    )
        RETURN 1;

    RETURN 0;
END
GO

-- 4. SP: CONSULTAR AUTORIZACION ------------------------------------------------------------
IF OBJECT_ID('dbo.LIQ_SP_UsuarioAutorizado', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_UsuarioAutorizado AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_UsuarioAutorizado
    @CodUsuario VARCHAR(50),
    @Accion     VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT CAST(CASE WHEN EXISTS (
        SELECT 1 FROM dbo.LIQ_UsuariosAutorizados
        WHERE CodUsuario = @CodUsuario AND Accion = @Accion AND Activo = 1
    ) THEN 1 ELSE 0 END AS BIT) AS Autorizado;
END
GO

-- 5. SP: ESTADO DE ELIMINACION POR FORMULA (para pintar la pantalla de Fórmulas) ------------
IF OBJECT_ID('dbo.LIQ_SP_EstadoEliminacionFormulas', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_EstadoEliminacionFormulas AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_EstadoEliminacionFormulas
    @Ids VARCHAR(MAX) -- lista de IdFormula separados por coma
AS
BEGIN
    SET NOCOUNT ON;
    SELECT F.IdFormula,
           dbo.LIQ_FN_FormulaEnOperacion(F.IdFormula)      AS EnOperacion,
           dbo.LIQ_FN_FormulaTieneMovimientos(F.IdFormula) AS TieneMovimientos,
           CAST(ISNULL(F.RetiradaOperacion, 0) AS BIT)     AS RetiradaOperacion
    FROM dbo.LIQ_Formulas F
    WHERE ISNULL(F.Eliminado, 0) = 0
      AND ',' + REPLACE(@Ids, ' ', '') + ',' LIKE '%,' + CAST(F.IdFormula AS VARCHAR(20)) + ',%';
END
GO

-- 6. SP: RETIRAR DE OPERACIONES (Control Operativo) -----------------------------------------
IF OBJECT_ID('dbo.LIQ_SP_RetirarFormulaOperacion', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_RetirarFormulaOperacion AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_RetirarFormulaOperacion
    @IdFormula  INT,
    @Usuario    VARCHAR(100),
    @Comentario VARCHAR(500),
    @CodUsuario VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.LIQ_UsuariosAutorizados WHERE CodUsuario = @CodUsuario AND Accion = 'ELIMINAR_FORMULA' AND Activo = 1)
    BEGIN
        SELECT 0 AS Resultado, 'Su usuario no está autorizado para retirar liquidaciones.' AS Mensaje;
        RETURN;
    END

    IF LTRIM(RTRIM(ISNULL(@Comentario, ''))) = ''
    BEGIN
        SELECT 0 AS Resultado, 'El motivo es obligatorio.' AS Mensaje;
        RETURN;
    END

    DECLARE @Estado VARCHAR(20), @Retirada BIT;
    SELECT @Estado = ISNULL(Estado, 'Activa'), @Retirada = ISNULL(RetiradaOperacion, 0)
    FROM dbo.LIQ_Formulas
    WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0;

    IF @Estado IS NULL
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula no existe o fue eliminada.' AS Mensaje;
        RETURN;
    END

    IF @Retirada = 1
    BEGIN
        SELECT 0 AS Resultado, 'La liquidación ya fue retirada de Operaciones.' AS Mensaje;
        RETURN;
    END

    IF @Estado NOT IN ('Activa', 'Creada')
    BEGIN
        SELECT 0 AS Resultado, 'Solo se pueden retirar liquidaciones en estado Activa. Estado actual: ' + @Estado + '.' AS Mensaje;
        RETURN;
    END

    IF dbo.LIQ_FN_FormulaTieneMovimientos(@IdFormula) = 1
    BEGIN
        SELECT 0 AS Resultado, 'La liquidación ya tiene movimientos registrados (consumos, ajustes, devoluciones o mermas).' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.LIQ_Formulas
    SET RetiradaOperacion = 1,
        UsuarioRetiro = @Usuario,
        FechaRetiro = GETDATE(),
        ComentarioRetiro = @Comentario
    WHERE IdFormula = @IdFormula;

    SELECT 1 AS Resultado, 'Liquidación retirada de Operaciones. Ahora puede eliminar la fórmula desde Fórmulas de Producción.' AS Mensaje;
END
GO

-- 7. SP: ELIMINAR FORMULA (pantalla Fórmulas) ----------------------------------------------
IF OBJECT_ID('dbo.LIQ_SP_EliminarFormula', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_EliminarFormula AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_EliminarFormula
    @IdFormula      INT,
    @UsuarioElimina VARCHAR(100),
    @Comentario     VARCHAR(500),
    @CodUsuario     VARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.LIQ_UsuariosAutorizados WHERE CodUsuario = @CodUsuario AND Accion = 'ELIMINAR_FORMULA' AND Activo = 1)
    BEGIN
        SELECT 0 AS Resultado, 'Su usuario no está autorizado para eliminar fórmulas.' AS Mensaje;
        RETURN;
    END

    IF LTRIM(RTRIM(ISNULL(@Comentario, ''))) = ''
    BEGIN
        SELECT 0 AS Resultado, 'El motivo de eliminación es obligatorio.' AS Mensaje;
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.LIQ_Formulas WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0)
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula no existe o ya fue eliminada.' AS Mensaje;
        RETURN;
    END

    IF dbo.LIQ_FN_FormulaEnOperacion(@IdFormula) = 1
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula está en Control Operativo. Primero retírela de Operaciones.' AS Mensaje;
        RETURN;
    END

    IF dbo.LIQ_FN_FormulaTieneMovimientos(@IdFormula) = 1
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula tiene movimientos registrados (consumos, ajustes, devoluciones o mermas). No se puede eliminar.' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.LIQ_Formulas
    SET Eliminado = 1,
        Estado = 'Eliminada',
        UsuarioElimina = @UsuarioElimina,
        FechaElimina = GETDATE(),
        ComentarioElimina = @Comentario
    WHERE IdFormula = @IdFormula;

    SELECT 1 AS Resultado, 'Fórmula eliminada correctamente.' AS Mensaje;
END
GO

-- 8. MENU DE CONTROL OPERATIVO: excluir las retiradas ---------------------------------------
-- (misma versión de Add_IdFormula_Combo_Liquidacion.sql + filtro RetiradaOperacion)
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
      AND ISNULL(F.RetiradaOperacion, 0) = 0 -- [RETIRO]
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

-- 9. REACTIVAR UNA LIQUIDACION RETIRADA (Habilitar NP > "Retiradas de Operaciones") ---------
-- El NP-Item ya tiene recepción (compartida entre combos): no se crea otra, solo se quita la marca.
IF COL_LENGTH('dbo.LIQ_Formulas', 'UsuarioReactivacion') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD UsuarioReactivacion VARCHAR(100) NULL;
GO
IF COL_LENGTH('dbo.LIQ_Formulas', 'FechaReactivacion') IS NULL
    ALTER TABLE dbo.LIQ_Formulas ADD FechaReactivacion DATETIME NULL;
GO
IF OBJECT_ID('dbo.LIQ_SP_ReactivarFormulaOperacion', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_ReactivarFormulaOperacion AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_ReactivarFormulaOperacion
    @IdFormula INT,
    @Usuario   VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Retirada BIT, @NP VARCHAR(100), @Item VARCHAR(100);
    SELECT @Retirada = ISNULL(RetiradaOperacion, 0), @NP = NP, @Item = ISNULL(Item, '0000')
    FROM dbo.LIQ_Formulas
    WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0;

    IF @NP IS NULL
    BEGIN
        SELECT 0 AS Resultado, 'La fórmula no existe o fue eliminada.' AS Mensaje;
        RETURN;
    END

    IF @Retirada = 0
    BEGIN
        SELECT 0 AS Resultado, 'La liquidación no está retirada de Operaciones.' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.LIQ_Formulas
    SET RetiradaOperacion = 0,
        UsuarioReactivacion = @Usuario,
        FechaReactivacion = GETDATE()
    WHERE IdFormula = @IdFormula;

    IF EXISTS (SELECT 1 FROM dbo.LIQ_REQ_Recepciones R
               WHERE R.CodOrdPro = @NP OR R.CodOrdPro = (CASE WHEN @Item = '0000' THEN @NP ELSE @NP + '-' + @Item END))
        SELECT 1 AS Resultado, 'Liquidación reactivada. Ya aparece nuevamente en el Control Operativo.' AS Mensaje;
    ELSE
        SELECT 1 AS Resultado, 'Retiro anulado, pero el NP-Item no tiene recepción: habilítelo desde "Sin habilitar" para verlo en el Control Operativo.' AS Mensaje;
END
GO

SET NOEXEC OFF;
GO
