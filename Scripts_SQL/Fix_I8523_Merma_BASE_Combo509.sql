-- =========================================================================================
-- CORRECCION DE DATOS: NP I8523, combo 509 (En Proceso), color BASE sin merma declarada
--   Caso Matizados (02/11/2026): "Faltan 1 color(es) sin merma registrada".
--   El unico NO_MERMA de BASE era el del combo 385 (07/10, NP 'I8523-ES083046', IdFormula NULL).
--   El combo 509 no tenia merma propia para BASE. El area usuaria confirmo que debe quedar
--   como "No existe merma" (0 g).
-- Script idempotente: solo inserta si el combo 509 no tiene aun registro para BASE.
-- No modifica ni borra datos existentes. No contiene procedimientos.
-- =========================================================================================

IF EXISTS (SELECT 1 FROM dbo.LIQ_Formulas WHERE IdFormula = 509 AND NP = 'I8523' AND Eliminado = 0)
   AND NOT EXISTS (SELECT 1 FROM dbo.LIQ_MER_MermasColor WHERE IdFormula = 509 AND NombreColor = 'BASE')
BEGIN
    INSERT INTO dbo.LIQ_MER_MermasColor (IdFormulaColor, NP, NombreColor, Gramos, FechaVencimiento, CodigoMerma, FechaRegistro, UsuarioRegistro, IdFormula)
    SELECT FC.IdFormulaColor, F.NP, FC.NombreColor, 0, NULL, 'NO_MERMA', GETDATE(), 'cmendez (script de correccion)', F.IdFormula
    FROM dbo.LIQ_FormulaColores FC
    INNER JOIN dbo.LIQ_Formulas F ON F.IdFormula = FC.IdFormula
    WHERE F.IdFormula = 509 AND FC.NombreColor = 'BASE';
END
GO
