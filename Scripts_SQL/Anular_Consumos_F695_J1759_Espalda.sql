-- =========================================================================================
-- CASO PUNTUAL: anular los 19 consumos de la espalda de la NP J1759 (fórmula 695)
--
-- Pedido de Matizados (correo "RE: REVISAR", 26/11/2026): "Podría eliminar el consumo de esta
-- NP para poder agregarlo de nuevo, ya que me confundí de producto en el consumo, solo la
-- espalda". Liquidación J1759-ES083063 · VANILLA ICE (fórmula 695, estado Activa).
--
-- Consumos: 19 líneas registradas el 25/11/2026 entre 18:07 y 18:12 por YOBANA ZENAIDA RAFAEL
-- ESPINOZA, 14,830.65 g en NAVY, TRINIDAD GREEN, CORAL HAZE y MORNING SKY, fuente Stock Inicial.
--
-- Se anulan (no se borran) con la misma regla del botón "Anular consumo": el stock vuelve solo
-- al Stock Inicial de J1759 y queda auditoría completa en LIQ_AnulacionesConsumo
-- (Origen = 'Script Sistemas').
--
-- REQUISITO: ejecutar antes Scripts_SQL/Anular_Consumo_Liquidacion.sql (crea la tabla).
--
-- Uso:
--   1. Ejecutar tal cual (@Aplicar = 0): solo muestra lo que se anularía y valida.
--   2. Cambiar @Aplicar = 1 y volver a ejecutar.
-- Validaciones: fórmula 695 Activa, no retirada ni eliminada, y exactamente 19 consumos que
-- suman 14,830.65 g. Si alguien registró o anuló algo desde el 25/11, no aplica nada.
-- Idempotente: una segunda ejecución no encuentra consumos que anular.
-- =========================================================================================
SET NOCOUNT ON;

DECLARE @Aplicar BIT;               SET @Aplicar = 0;   -- 0 = vista previa, 1 = anula
DECLARE @IdFormula INT;             SET @IdFormula = 695;
DECLARE @LineasEsperadas INT;       SET @LineasEsperadas = 19;
DECLARE @GramosEsperados DECIMAL(18,4); SET @GramosEsperados = 14830.65;
DECLARE @Motivo VARCHAR(200);
SET @Motivo = 'Pedido de Matizados (correo 26/11/2026): producto equivocado en el consumo de la espalda; se registra de nuevo';
DECLARE @Usuario VARCHAR(100);      SET @Usuario = 'Sistemas (' + SUSER_SNAME() + ')';

DECLARE @Estado VARCHAR(20), @Retirada BIT, @Eliminado BIT, @Lineas INT, @Gramos DECIMAL(18,4), @Error VARCHAR(400);

IF OBJECT_ID('dbo.LIQ_AnulacionesConsumo', 'U') IS NULL
BEGIN
    RAISERROR('Falta la tabla LIQ_AnulacionesConsumo: ejecute antes Scripts_SQL/Anular_Consumo_Liquidacion.sql.', 16, 1);
    RETURN;
END

SELECT @Estado = ISNULL(Estado, 'Activa'), @Retirada = ISNULL(RetiradaOperacion, 0), @Eliminado = ISNULL(Eliminado, 0)
FROM dbo.LIQ_Formulas WHERE IdFormula = @IdFormula;

SELECT @Lineas = COUNT(*), @Gramos = ISNULL(SUM(Cantidad), 0)
FROM dbo.LIQ_OperacionesDetalle
WHERE IdFormula = @IdFormula AND TipoOperacion = 'Consumo';

-- Vista previa
SELECT OD.IdOperacion, OD.NP, OD.Item, OD.NombreColor, OD.CodInsumo, OD.Cantidad, OD.FuenteConsumo,
       OD.UsuarioRegistro, OD.FechaRegistro, OD.Motivo
FROM dbo.LIQ_OperacionesDetalle OD
WHERE OD.IdFormula = @IdFormula AND OD.TipoOperacion = 'Consumo'
ORDER BY OD.FechaRegistro, OD.IdOperacion;

SELECT @IdFormula AS IdFormula, @Estado AS Estado, @Retirada AS Retirada, @Eliminado AS Eliminado,
       @Lineas AS Consumos, @Gramos AS Gramos, @LineasEsperadas AS ConsumosEsperados, @GramosEsperados AS GramosEsperados;

SET @Error = NULL;
IF @Estado IS NULL SET @Error = 'La fórmula ' + CAST(@IdFormula AS VARCHAR(10)) + ' no existe.';
ELSE IF @Eliminado = 1 SET @Error = 'La fórmula fue eliminada.';
ELSE IF @Retirada = 1 SET @Error = 'La liquidación fue retirada de Operaciones.';
ELSE IF @Estado NOT IN ('Activa', 'Creada') SET @Error = 'La liquidación ya no está Activa (estado: ' + @Estado + '). Consultar antes de anular.';
ELSE IF @Lineas = 0 SET @Error = 'No hay consumos activos: ya fueron anulados.';
ELSE IF @Lineas <> @LineasEsperadas OR ABS(@Gramos - @GramosEsperados) > 0.001
    SET @Error = 'Los consumos cambiaron desde el 25/11 (ahora ' + CAST(@Lineas AS VARCHAR(10)) + ' líneas, '
               + CAST(@Gramos AS VARCHAR(30)) + ' g). Revisar con Matizados antes de anular.';

IF @Error IS NOT NULL
BEGIN
    PRINT 'NO SE APLICA: ' + @Error;
    RETURN;
END

IF @Aplicar = 0
BEGIN
    PRINT 'Vista previa correcta: se anularían ' + CAST(@Lineas AS VARCHAR(10)) + ' consumos (' + CAST(@Gramos AS VARCHAR(30)) + ' g). Cambie @Aplicar = 1 para aplicar.';
    RETURN;
END

BEGIN TRY
    BEGIN TRANSACTION;

    UPDATE dbo.LIQ_Formulas SET Estado = Estado WHERE IdFormula = @IdFormula;  -- bloqueo de la fila

    INSERT INTO dbo.LIQ_AnulacionesConsumo
        (IdOperacion, IdFormula, NP, Item, CodInsumo, NombreColor, Cantidad, FuenteConsumo, TipoOperacionAnterior, MotivoAnterior,
         UsuarioRegistroOrig, FechaRegistroOrig, MotivoAnulacion, Usuario, CodUsuario, Origen)
    SELECT OD.IdOperacion, OD.IdFormula, OD.NP, OD.Item, OD.CodInsumo, OD.NombreColor, OD.Cantidad, OD.FuenteConsumo, OD.TipoOperacion, OD.Motivo,
           OD.UsuarioRegistro, OD.FechaRegistro, @Motivo, @Usuario, NULL, 'Script Sistemas'
    FROM dbo.LIQ_OperacionesDetalle OD
    WHERE OD.IdFormula = @IdFormula AND OD.TipoOperacion = 'Consumo';

    UPDATE dbo.LIQ_OperacionesDetalle
    SET TipoOperacion = 'Consumo Anulado',
        Motivo = LEFT('ANULADO: ' + @Motivo + ' | Por: ' + @Usuario + ' | Fecha: ' + CONVERT(VARCHAR(20), GETDATE(), 120)
                      + CASE WHEN ISNULL(Motivo, '') <> '' THEN ' | Orig: ' + Motivo ELSE '' END, 250)
    WHERE IdFormula = @IdFormula AND TipoOperacion = 'Consumo';

    IF @@ROWCOUNT <> @LineasEsperadas
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'NO SE APLICÓ: la cantidad de consumos cambió durante la anulación.';
        RETURN;
    END

    COMMIT TRANSACTION;
    PRINT 'Anulados ' + CAST(@LineasEsperadas AS VARCHAR(10)) + ' consumos de la fórmula ' + CAST(@IdFormula AS VARCHAR(10)) + '. Su stock volvió al Stock Inicial de J1759.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    DECLARE @Msg NVARCHAR(2000); SET @Msg = 'NO SE APLICÓ NINGÚN CAMBIO: ' + ERROR_MESSAGE();
    RAISERROR(@Msg, 16, 1);
END CATCH

/*
-- REVERSIÓN (solo si se anuló por error): restaura tipo y motivo originales desde la auditoría.
BEGIN TRAN;
UPDATE OD SET TipoOperacion = A.TipoOperacionAnterior, Motivo = A.MotivoAnterior
FROM dbo.LIQ_OperacionesDetalle OD
INNER JOIN dbo.LIQ_AnulacionesConsumo A ON A.IdOperacion = OD.IdOperacion
WHERE A.IdFormula = 695 AND A.Origen = 'Script Sistemas' AND OD.TipoOperacion = 'Consumo Anulado';
-- Verificar que sean 19 filas antes de confirmar:
-- COMMIT;  /  ROLLBACK;
*/
