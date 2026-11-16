-- =========================================================================================
-- CONTROL OPERATIVO: "RETIRAR DE OPERACIONES" CON CONSUMOS REGISTRADOS POR ERROR (nov. 2026)
--
-- Regla de negocio (acordada con el area usuaria, 03/11/2026):
--   * Solo en estado Activa (antes de "En Proceso"). Desde En Proceso no se puede retroceder.
--   * Al retirar, en la MISMA transaccion se anulan todos los consumos del combo
--     (TipoOperacion -> 'Consumo Anulado', igual que el boton Anular existente) y se marca el
--     combo como retirado. El stock no se guarda en tablas: se calcula sumando movimientos, por
--     eso al anular vuelve solo a su origen (Stock Inicial / Solicitud del NP-Item, o la merma
--     reutilizable si salio de Stock Merma). El stock devuelto queda en el NP-Item.
--   * Se BLOQUEA (como hoy) si el combo tiene ajustes, devoluciones u otros movimientos que no
--     son consumos, mermas, o movimientos historicos sin IdFormula compartidos con otros combos.
--   * Solo usuarios de LIQ_UsuariosAutorizados con accion ELIMINAR_FORMULA (sin cambios).
--   * Grupos de NP: los consumos de todas las NP del grupo se registran con la fórmula
--     principal, asi que retirar la principal anula y retira el grupo completo. Si la NP del
--     combo figura como secundaria en el grupo de OTRA liquidacion vigente, se bloquea con mensaje.
--   * Proteccion de concurrencia: la pantalla envia cuantos consumos mostro; si al retirar hay
--     otra cantidad (alguien registro uno nuevo), no se aplica nada y se pide reintentar.
--
-- Objetos: LIQ_FN_BloqueoRetiroFormula (reglas en un solo lugar),
--          LIQ_SP_PrevisualizarRetiroFormula (lo que se anulara),
--          LIQ_SP_RetirarFormulaOperacion (ALTER; nuevo parametro opcional @ConsumosEsperados).
-- Base en compatibilidad 80. Ejecutar en SSMS con un login con permiso DDL. Script idempotente.
-- No modifica datos existentes.
-- =========================================================================================

-- 1. FUNCION: MOTIVO DE BLOQUEO DEL RETIRO (NULL = se puede retirar) -------------------------
IF OBJECT_ID('dbo.LIQ_FN_BloqueoRetiroFormula', 'FN') IS NULL
    EXEC('CREATE FUNCTION dbo.LIQ_FN_BloqueoRetiroFormula (@IdFormula INT) RETURNS VARCHAR(500) AS BEGIN RETURN NULL; END');
GO
ALTER FUNCTION dbo.LIQ_FN_BloqueoRetiroFormula (@IdFormula INT)
RETURNS VARCHAR(500)
AS
BEGIN
    DECLARE @NP VARCHAR(100), @Item VARCHAR(100), @Estado VARCHAR(20), @Retirada BIT, @Existe BIT;
    DECLARE @Otra INT, @OtraNP VARCHAR(100);

    SET @Existe = 0;
    SELECT @NP = NP, @Item = ISNULL(Item, '0000'), @Estado = ISNULL(Estado, 'Activa'),
           @Retirada = ISNULL(RetiradaOperacion, 0), @Existe = 1
    FROM dbo.LIQ_Formulas
    WHERE IdFormula = @IdFormula AND ISNULL(Eliminado, 0) = 0;

    IF @Existe = 0
        RETURN 'La fórmula no existe o fue eliminada.';

    IF @Retirada = 1
        RETURN 'La liquidación ya fue retirada de Operaciones.';

    IF @Estado NOT IN ('Activa', 'Creada')
        RETURN 'Solo se pueden retirar liquidaciones en estado Activa. Estado actual: ' + @Estado + '. Desde En Proceso no se puede retroceder.';

    -- Movimientos historicos sin combo asignado (compartidos con otros combos del NP-Item)
    IF EXISTS (
        SELECT 1 FROM dbo.LIQ_OperacionesDetalle OD
        WHERE OD.IdFormula IS NULL
          AND OD.TipoOperacion <> 'Consumo Anulado'
          AND OD.NP IN (@NP, @NP + '-' + @Item)
          AND ISNULL(OD.Item, '0000') IN (@Item, '0000')
          AND (OD.NombreColor IS NULL OR OD.NombreColor IN (SELECT NombreColor FROM dbo.LIQ_FormulaColores WHERE IdFormula = @IdFormula))
    )
        RETURN 'Tiene movimientos históricos sin combo asignado, compartidos con otros combos de la NP. Solicite el retiro a Sistemas.';

    -- Movimientos propios que no son consumos (ajustes, devoluciones, etc.)
    IF EXISTS (
        SELECT 1 FROM dbo.LIQ_OperacionesDetalle OD
        WHERE OD.IdFormula = @IdFormula
          AND OD.TipoOperacion NOT IN ('Consumo', 'Consumo Desarrollo', 'Consumo Anulado')
    )
        RETURN 'Ya tiene ajustes, devoluciones u otros movimientos además de consumos.';

    -- Mermas (propias o historicas del mismo NP-Item y colores)
    IF EXISTS (
        SELECT 1 FROM dbo.LIQ_MER_MermasColor MC
        WHERE MC.IdFormula = @IdFormula
           OR (MC.IdFormula IS NULL
               AND MC.NP IN (@NP, @NP + '-' + @Item)
               AND MC.NombreColor IN (SELECT NombreColor FROM dbo.LIQ_FormulaColores WHERE IdFormula = @IdFormula))
    )
        RETURN 'Ya tiene mermas registradas.';

    -- Grupos de NP: la NP del combo es secundaria en el grupo de otra liquidacion vigente
    IF OBJECT_ID('dbo.LIQ_FormulaNPs', 'U') IS NOT NULL
    BEGIN
        SELECT TOP 1 @Otra = G.IdFormula, @OtraNP = F2.NP
        FROM dbo.LIQ_FormulaNPs G
        INNER JOIN dbo.LIQ_Formulas F2 ON F2.IdFormula = G.IdFormula
        WHERE G.NP = @NP AND G.EsPrincipal = 0 AND G.IdFormula <> @IdFormula
          AND ISNULL(F2.Eliminado, 0) = 0 AND ISNULL(F2.RetiradaOperacion, 0) = 0;

        IF @Otra IS NOT NULL
            RETURN 'La NP ' + @NP + ' forma parte del grupo de la liquidación de la NP ' + @OtraNP
                 + ' (fórmula ' + CAST(@Otra AS VARCHAR(10)) + '). Retire desde la liquidación principal del grupo.';
    END

    RETURN NULL;
END
GO

-- 2. SP: PREVISUALIZAR RETIRO (bloqueo + consumos que se anularan + NP del grupo) -------------
IF OBJECT_ID('dbo.LIQ_SP_PrevisualizarRetiroFormula', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_PrevisualizarRetiroFormula AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_PrevisualizarRetiroFormula
    @IdFormula INT
AS
BEGIN
    SET NOCOUNT ON;

    -- 1) Bloqueo (NULL = se puede retirar)
    SELECT dbo.LIQ_FN_BloqueoRetiroFormula(@IdFormula) AS Bloqueo;

    -- 2) Consumos activos del combo que se anularan
    SELECT OD.IdOperacion,
           OD.CodInsumo,
           ISNULL((SELECT TOP 1 FI.Descripcion
                   FROM dbo.LIQ_FormulaInsumos FI
                   INNER JOIN dbo.LIQ_FormulaColores FC ON FC.IdFormulaColor = FI.IdFormulaColor
                   WHERE FC.IdFormula = @IdFormula AND FI.CodigoInsumo = OD.CodInsumo), OD.CodInsumo) AS Descripcion,
           ISNULL(OD.NombreColor, '') AS NombreColor,
           OD.Cantidad,
           ISNULL(OD.FuenteConsumo, '') AS FuenteConsumo,
           ISNULL(OD.MermaReutilizada, '') AS MermaReutilizada,
           OD.FechaRegistro,
           ISNULL(OD.UsuarioRegistro, '') AS UsuarioRegistro
    FROM dbo.LIQ_OperacionesDetalle OD
    WHERE OD.IdFormula = @IdFormula
      AND OD.TipoOperacion IN ('Consumo', 'Consumo Desarrollo')
    ORDER BY OD.FechaRegistro;

    -- 3) NP del grupo de la fórmula (vacío si no tiene grupo)
    IF OBJECT_ID('dbo.LIQ_FormulaNPs', 'U') IS NOT NULL
        SELECT NP, EsPrincipal FROM dbo.LIQ_FormulaNPs WHERE IdFormula = @IdFormula ORDER BY EsPrincipal DESC, NP;
    ELSE
        SELECT CAST(NULL AS VARCHAR(50)) AS NP, CAST(NULL AS BIT) AS EsPrincipal WHERE 1 = 0;
END
GO

-- 3. SP: RETIRAR DE OPERACIONES (anula consumos + retira, en una transaccion) ----------------
IF OBJECT_ID('dbo.LIQ_SP_RetirarFormulaOperacion', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LIQ_SP_RetirarFormulaOperacion AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LIQ_SP_RetirarFormulaOperacion
    @IdFormula          INT,
    @Usuario            VARCHAR(100),
    @Comentario         VARCHAR(500),
    @CodUsuario         VARCHAR(50),
    @ConsumosEsperados  INT = NULL   -- consumos que la pantalla mostró en la confirmación
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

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

    DECLARE @Bloqueo VARCHAR(500), @Consumos INT, @Anulados INT, @Mensaje VARCHAR(500);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Bloquea la fila del combo mientras dura el retiro
        UPDATE dbo.LIQ_Formulas SET RetiradaOperacion = ISNULL(RetiradaOperacion, 0) WHERE IdFormula = @IdFormula;

        SET @Bloqueo = dbo.LIQ_FN_BloqueoRetiroFormula(@IdFormula);
        IF @Bloqueo IS NOT NULL
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'No se puede retirar: ' + @Bloqueo AS Mensaje;
            RETURN;
        END

        SELECT @Consumos = COUNT(*)
        FROM dbo.LIQ_OperacionesDetalle
        WHERE IdFormula = @IdFormula AND TipoOperacion IN ('Consumo', 'Consumo Desarrollo');

        IF @Consumos > 0 AND (@ConsumosEsperados IS NULL OR @ConsumosEsperados <> @Consumos)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado,
                   'Los consumos del combo cambiaron desde que abrió la confirmación (ahora son '
                   + CAST(@Consumos AS VARCHAR(10)) + '). Vuelva a pulsar Retirar de Operaciones para revisarlos.' AS Mensaje;
            RETURN;
        END

        -- Anulacion (mismo formato que el boton Anular: 'ANULADO: <motivo> | Por: <usuario> | Fecha: <fecha>')
        UPDATE dbo.LIQ_OperacionesDetalle
        SET TipoOperacion = 'Consumo Anulado',
            Motivo = LEFT('ANULADO: RETIRO DE OPERACIONES - ' + LTRIM(RTRIM(@Comentario))
                          + ' | Por: ' + ISNULL(@Usuario, '')
                          + ' | Fecha: ' + CONVERT(VARCHAR(20), GETDATE(), 120)
                          + CASE WHEN ISNULL(Motivo, '') <> '' THEN ' | Orig: ' + Motivo ELSE '' END, 250)
        WHERE IdFormula = @IdFormula AND TipoOperacion IN ('Consumo', 'Consumo Desarrollo');

        SET @Anulados = @@ROWCOUNT;

        IF @Anulados <> @Consumos
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'Los consumos cambiaron durante el retiro. No se aplicó ningún cambio; vuelva a intentarlo.' AS Mensaje;
            RETURN;
        END

        UPDATE dbo.LIQ_Formulas
        SET RetiradaOperacion = 1,
            UsuarioRetiro = @Usuario,
            FechaRetiro = GETDATE(),
            ComentarioRetiro = LEFT(@Comentario + CASE WHEN @Anulados > 0
                                    THEN ' [' + CAST(@Anulados AS VARCHAR(10)) + ' consumo(s) anulado(s)]' ELSE '' END, 500)
        WHERE IdFormula = @IdFormula;

        COMMIT TRANSACTION;

        IF @Anulados > 0
            SET @Mensaje = 'Liquidación retirada de Operaciones. Se anularon ' + CAST(@Anulados AS VARCHAR(10))
                         + ' consumo(s) y su stock volvió al NP-Item. Ahora puede eliminar la fórmula desde Fórmulas de Producción.';
        ELSE
            SET @Mensaje = 'Liquidación retirada de Operaciones. Ahora puede eliminar la fórmula desde Fórmulas de Producción.';

        SELECT 1 AS Resultado, @Mensaje AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, 'No se aplicó ningún cambio. Error: ' + ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
