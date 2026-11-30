/*
================================================================================
 Revierte el marcado masivo de "envío para producción" hecho por
 Fix_Marcar_Prueba_Principal_Recetas.sql.

 Devuelve AGR_Insumos_Prueba.EsPrincipal a su valor anterior (0) en las filas
 guardadas en dbo.AGR_Insumos_Prueba_BkpPrincipal para el lote indicado.

 Uso:
   1. @Aplicar = 0: muestra cuántas filas se revertirían (por grupo).
   2. @Aplicar = 1: revierte. @Lote = NULL toma todos los lotes del respaldo.

 Límites:
   - Solo toca filas que siguen existiendo con el mismo IdPrueba. Si una receta
     se volvió a guardar, sus pruebas tienen IdPrueba nuevos y no se tocan
     (el guardado ya reemplazó la marca).
   - Una fila marcada a mano después del lote, sobre una prueba del respaldo,
     también se revierte: el respaldo no distingue quién la marcó.
   - La tabla de respaldo no se borra.

 Idempotente: solo actualiza filas cuyo valor actual difiere del anterior.
 Compatible con nivel 80.
================================================================================
*/
SET NOCOUNT ON;

DECLARE @Aplicar BIT;     SET @Aplicar = 0;       -- 0 = vista previa, 1 = revierte
DECLARE @Lote DATETIME;   SET @Lote = NULL;       -- NULL = todos los lotes

IF OBJECT_ID('dbo.AGR_Insumos_Prueba_BkpPrincipal', 'U') IS NULL
BEGIN
    RAISERROR('No existe dbo.AGR_Insumos_Prueba_BkpPrincipal: no hay nada que revertir.', 16, 1);
    RETURN;
END

SELECT B.Grupo, COUNT(*) AS FilasARevertir, COUNT(DISTINCT P.IdRecetas) AS Recetas
FROM dbo.AGR_Insumos_Prueba P
INNER JOIN dbo.AGR_Insumos_Prueba_BkpPrincipal B ON B.IdPrueba = P.IdPrueba
WHERE (@Lote IS NULL OR B.Lote = @Lote)
  AND P.EsPrincipal <> B.EsPrincipalAnterior
GROUP BY B.Grupo
ORDER BY B.Grupo;

IF @Aplicar = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE P SET EsPrincipal = B.EsPrincipalAnterior
        FROM dbo.AGR_Insumos_Prueba P
        INNER JOIN dbo.AGR_Insumos_Prueba_BkpPrincipal B ON B.IdPrueba = P.IdPrueba
        WHERE (@Lote IS NULL OR B.Lote = @Lote)
          AND P.EsPrincipal <> B.EsPrincipalAnterior;

        PRINT 'Filas revertidas: ' + CAST(@@ROWCOUNT AS VARCHAR(20));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Err NVARCHAR(4000); SET @Err = ERROR_MESSAGE();
        RAISERROR(@Err, 16, 1);
    END CATCH
END
ELSE
    PRINT 'Vista previa: no se modificó nada. Cambie @Aplicar = 1 para revertir.';
