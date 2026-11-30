/*
================================================================================
 Marcar la prueba de "envío para producción" (AGR_Insumos_Prueba.EsPrincipal)
 en los colores de recetas que tienen pruebas registradas pero ninguna marcada.

 Ejecutar fuera del horario de Desarrollo: si alguien tiene una receta abierta
 en pantalla y la guarda, su versión reemplaza las pruebas y quita la marca.

 Por qué: LIQ_SP_CrearFormulaDesdeReceta copia a la fórmula solo los gramos de la
 prueba con EsPrincipal = 1. Sin marca, la fórmula se crea con cantidades en 0.

 Criterio por color (se evalúa en este orden):
   A  Una sola prueba con gramos                         -> esa prueba.
   B  Varias pruebas con gramos y una sola coincide, insumo por insumo,
      con la columna STRIKE OFF (AGR_Insumos.Cantidad)   -> esa prueba.
   B  Una sola de ellas está marcada en otros colores
      de la misma receta                                 -> esa prueba.
   C  Varias pruebas y ninguna regla anterior la define  -> la última columna
      con gramos (la de más a la derecha en pantalla, misma regla que usa
      Fórmulas al cargar). Columna MismosGramos = 1: las candidatas tienen los
      mismos gramos, así que la elección no cambia la fórmula.
   D  Ninguna prueba tiene gramos                        -> NO se marca.

 Uso:
   1. Ejecutar tal cual (@Aplicar = 0): solo muestra el resumen y el detalle.
   2. Revisar, cambiar a @Aplicar = 1 y volver a ejecutar.
      @IncluirGrupoC = 0 deja el grupo C sin marcar.

 Idempotente: solo toma colores sin ninguna prueba marcada. Una segunda
 ejecución no encuentra nada que marcar en lo ya corregido.

 Respaldo: cada fila modificada se guarda en dbo.AGR_Insumos_Prueba_BkpPrincipal
 con su valor anterior y el lote (fecha y hora de ejecución). Para revertir un
 lote, ver el bloque comentado al final.

 Compatible con nivel 80: sin CTE ni funciones de ventana.
================================================================================
*/
SET NOCOUNT ON;

DECLARE @Aplicar BIT;        SET @Aplicar = 0;        -- 0 = vista previa, 1 = aplica los cambios
DECLARE @IncluirGrupoC BIT;  SET @IncluirGrupoC = 1;  -- 1 = marca también el grupo C

-- ----------------------------------------------------------------------------
-- 1. Tabla de respaldo
-- ----------------------------------------------------------------------------
IF OBJECT_ID('dbo.AGR_Insumos_Prueba_BkpPrincipal', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AGR_Insumos_Prueba_BkpPrincipal (
        IdBkp               INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        Lote                DATETIME      NOT NULL,
        IdPrueba            INT           NOT NULL,
        IdRecetas           INT           NOT NULL,
        NombreColor         VARCHAR(100)  NOT NULL,
        NombrePrueba        VARCHAR(100)  NULL,
        EsPrincipalAnterior BIT           NOT NULL,
        Grupo               CHAR(1)       NOT NULL,
        Criterio            VARCHAR(200)  NOT NULL,
        Usuario             VARCHAR(128)  NOT NULL
    );
END

-- ----------------------------------------------------------------------------
-- 2. Clasificación
-- ----------------------------------------------------------------------------
DECLARE @Col TABLE (
    IdRecetas    INT,
    NombreColor  VARCHAR(100),
    NumCand      INT NULL,
    Grupo        CHAR(1) NULL,
    Prueba       VARCHAR(100) NULL,
    Criterio     VARCHAR(200) NULL,
    MismosGramos BIT NULL
);
DECLARE @Cand TABLE (
    IdRecetas       INT,
    NombreColor     VARCHAR(100),
    NombrePrueba    VARCHAR(100),
    OrdenColumna    INT,
    CoincideSO      BIT,
    MarcadaEnReceta BIT
);
DECLARE @SO TABLE (IdRecetas INT, NombreColor VARCHAR(100), CodigoInsumo VARCHAR(100), Cant DECIMAL(18,4));
DECLARE @PR TABLE (IdRecetas INT, NombreColor VARCHAR(100), NombrePrueba VARCHAR(100), CodigoInsumo VARCHAR(100), Gr DECIMAL(18,4));

-- Colores sin ninguna prueba marcada (solo recetas que existen; las pruebas huérfanas se ignoran)
INSERT INTO @Col (IdRecetas, NombreColor)
SELECT DISTINCT P.IdRecetas, P.NombreColor
FROM dbo.AGR_Insumos_Prueba P
INNER JOIN dbo.AGR_Recetas R ON R.IdRecetas = P.IdRecetas
WHERE NOT EXISTS (SELECT 1 FROM dbo.AGR_Insumos_Prueba X
                  WHERE X.IdRecetas = P.IdRecetas AND X.NombreColor = P.NombreColor AND X.EsPrincipal = 1);

-- Pruebas candidatas: las que tienen gramos. OrdenColumna = orden de la columna en pantalla
INSERT INTO @Cand (IdRecetas, NombreColor, NombrePrueba, OrdenColumna, CoincideSO, MarcadaEnReceta)
SELECT P.IdRecetas, P.NombreColor, ISNULL(P.NombrePrueba, ''),
       (SELECT MIN(O.IdPrueba) FROM dbo.AGR_Insumos_Prueba O
        WHERE O.IdRecetas = P.IdRecetas AND ISNULL(O.NombrePrueba, '') = ISNULL(P.NombrePrueba, '')),
       0, 0
FROM dbo.AGR_Insumos_Prueba P
INNER JOIN @Col C ON C.IdRecetas = P.IdRecetas AND C.NombreColor = P.NombreColor
GROUP BY P.IdRecetas, P.NombreColor, ISNULL(P.NombrePrueba, '')
HAVING SUM(P.GramosUDP) > 0;

UPDATE C SET NumCand = (SELECT COUNT(*) FROM @Cand K WHERE K.IdRecetas = C.IdRecetas AND K.NombreColor = C.NombreColor)
FROM @Col C;

-- Gramos por insumo: STRIKE OFF y cada prueba (solo colores con más de una candidata)
INSERT INTO @SO (IdRecetas, NombreColor, CodigoInsumo, Cant)
SELECT CO.IdRecetas, CO.NombreColor, I.CodigoInsumo, SUM(I.Cantidad)
FROM dbo.AGR_Colores CO
INNER JOIN dbo.AGR_Insumos I ON I.IdColor = CO.IdColor
INNER JOIN @Col C ON C.IdRecetas = CO.IdRecetas AND C.NombreColor = CO.NombreColor
WHERE C.NumCand > 1
GROUP BY CO.IdRecetas, CO.NombreColor, I.CodigoInsumo
HAVING SUM(I.Cantidad) <> 0;

INSERT INTO @PR (IdRecetas, NombreColor, NombrePrueba, CodigoInsumo, Gr)
SELECT P.IdRecetas, P.NombreColor, ISNULL(P.NombrePrueba, ''), P.CodigoInsumo, SUM(P.GramosUDP)
FROM dbo.AGR_Insumos_Prueba P
INNER JOIN @Col C ON C.IdRecetas = P.IdRecetas AND C.NombreColor = P.NombreColor
WHERE C.NumCand > 1
GROUP BY P.IdRecetas, P.NombreColor, ISNULL(P.NombrePrueba, ''), P.CodigoInsumo
HAVING SUM(P.GramosUDP) <> 0;

-- La prueba coincide con STRIKE OFF si tiene los mismos insumos con los mismos gramos
UPDATE K SET CoincideSO = 1
FROM @Cand K
WHERE EXISTS (SELECT 1 FROM @SO S WHERE S.IdRecetas = K.IdRecetas AND S.NombreColor = K.NombreColor)
  AND NOT EXISTS (SELECT 1 FROM @PR R
                  WHERE R.IdRecetas = K.IdRecetas AND R.NombreColor = K.NombreColor AND R.NombrePrueba = K.NombrePrueba
                    AND NOT EXISTS (SELECT 1 FROM @SO S
                                    WHERE S.IdRecetas = R.IdRecetas AND S.NombreColor = R.NombreColor
                                      AND S.CodigoInsumo = R.CodigoInsumo AND ABS(S.Cant - R.Gr) < 0.0001))
  AND NOT EXISTS (SELECT 1 FROM @SO S
                  WHERE S.IdRecetas = K.IdRecetas AND S.NombreColor = K.NombreColor
                    AND NOT EXISTS (SELECT 1 FROM @PR R
                                    WHERE R.IdRecetas = S.IdRecetas AND R.NombreColor = S.NombreColor
                                      AND R.NombrePrueba = K.NombrePrueba AND R.CodigoInsumo = S.CodigoInsumo
                                      AND ABS(S.Cant - R.Gr) < 0.0001));

-- La prueba ya está marcada en otros colores de la misma receta
UPDATE K SET MarcadaEnReceta = 1
FROM @Cand K
WHERE EXISTS (SELECT 1 FROM dbo.AGR_Insumos_Prueba X
              WHERE X.IdRecetas = K.IdRecetas AND X.EsPrincipal = 1
                AND ISNULL(X.NombrePrueba, '') = K.NombrePrueba);

-- A
UPDATE C SET Grupo = 'A', Prueba = K.NombrePrueba, Criterio = 'Única prueba con gramos'
FROM @Col C
INNER JOIN @Cand K ON K.IdRecetas = C.IdRecetas AND K.NombreColor = C.NombreColor
WHERE C.NumCand = 1;

-- B (STRIKE OFF)
UPDATE C SET Grupo = 'B', Prueba = K.NombrePrueba, Criterio = 'Coincide con STRIKE OFF'
FROM @Col C
INNER JOIN @Cand K ON K.IdRecetas = C.IdRecetas AND K.NombreColor = C.NombreColor AND K.CoincideSO = 1
WHERE C.NumCand > 1
  AND (SELECT COUNT(*) FROM @Cand Z
       WHERE Z.IdRecetas = C.IdRecetas AND Z.NombreColor = C.NombreColor AND Z.CoincideSO = 1) = 1;

-- B (marcada en otros colores)
UPDATE C SET Grupo = 'B', Prueba = K.NombrePrueba, Criterio = 'Misma prueba marcada en otros colores de la receta'
FROM @Col C
INNER JOIN @Cand K ON K.IdRecetas = C.IdRecetas AND K.NombreColor = C.NombreColor AND K.MarcadaEnReceta = 1
WHERE C.NumCand > 1 AND C.Grupo IS NULL
  AND (SELECT COUNT(*) FROM @Cand Z
       WHERE Z.IdRecetas = C.IdRecetas AND Z.NombreColor = C.NombreColor AND Z.MarcadaEnReceta = 1) = 1;

-- C (última columna con gramos)
UPDATE C SET Grupo = 'C', Prueba = K.NombrePrueba, Criterio = 'Última prueba con gramos (columna de la derecha)'
FROM @Col C
INNER JOIN @Cand K ON K.IdRecetas = C.IdRecetas AND K.NombreColor = C.NombreColor
WHERE C.NumCand > 1 AND C.Grupo IS NULL
  AND K.OrdenColumna = (SELECT MAX(Z.OrdenColumna) FROM @Cand Z
                        WHERE Z.IdRecetas = C.IdRecetas AND Z.NombreColor = C.NombreColor);

-- En C: ¿todas las candidatas tienen los mismos gramos que la elegida?
UPDATE C SET MismosGramos =
    CASE WHEN EXISTS (
        SELECT 1 FROM @PR A
        INNER JOIN @Cand K ON K.IdRecetas = A.IdRecetas AND K.NombreColor = A.NombreColor AND K.NombrePrueba = A.NombrePrueba
        WHERE A.IdRecetas = C.IdRecetas AND A.NombreColor = C.NombreColor
          AND NOT EXISTS (SELECT 1 FROM @PR B
                          WHERE B.IdRecetas = A.IdRecetas AND B.NombreColor = A.NombreColor AND B.NombrePrueba = C.Prueba
                            AND B.CodigoInsumo = A.CodigoInsumo AND ABS(B.Gr - A.Gr) < 0.0001))
      OR EXISTS (
        SELECT 1 FROM @PR B
        INNER JOIN @Cand K ON K.IdRecetas = B.IdRecetas AND K.NombreColor = B.NombreColor
        WHERE B.IdRecetas = C.IdRecetas AND B.NombreColor = C.NombreColor AND B.NombrePrueba = C.Prueba
          AND NOT EXISTS (SELECT 1 FROM @PR A
                          WHERE A.IdRecetas = B.IdRecetas AND A.NombreColor = B.NombreColor AND A.NombrePrueba = K.NombrePrueba
                            AND A.CodigoInsumo = B.CodigoInsumo AND ABS(B.Gr - A.Gr) < 0.0001))
    THEN 0 ELSE 1 END
FROM @Col C
WHERE C.Grupo = 'C';

UPDATE @Col SET Grupo = 'D', Criterio = 'Ninguna prueba tiene gramos: no se marca' WHERE NumCand = 0;

-- ----------------------------------------------------------------------------
-- 3. Vista previa
-- ----------------------------------------------------------------------------
SELECT Grupo,
       COUNT(*) AS Colores,
       COUNT(DISTINCT IdRecetas) AS Recetas,
       CASE WHEN Grupo IN ('A', 'B') OR (Grupo = 'C' AND @IncluirGrupoC = 1) THEN 'Se marca' ELSE 'No se marca' END AS Accion
FROM @Col
GROUP BY Grupo
ORDER BY Grupo;

SELECT C.Grupo, C.IdRecetas, R.Cliente, R.Item, R.NP, C.NombreColor, C.Prueba AS PruebaAMarcar, C.Criterio,
       C.MismosGramos, C.NumCand AS PruebasConGramos
FROM @Col C
INNER JOIN dbo.AGR_Recetas R ON R.IdRecetas = C.IdRecetas
ORDER BY C.Grupo, C.IdRecetas, C.NombreColor;

-- ----------------------------------------------------------------------------
-- 4. Aplicación (solo con @Aplicar = 1)
-- ----------------------------------------------------------------------------
IF @Aplicar = 1
BEGIN
    DECLARE @Lote DATETIME; SET @Lote = GETDATE();
    DECLARE @Filas INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.AGR_Insumos_Prueba_BkpPrincipal
            (Lote, IdPrueba, IdRecetas, NombreColor, NombrePrueba, EsPrincipalAnterior, Grupo, Criterio, Usuario)
        SELECT @Lote, P.IdPrueba, P.IdRecetas, P.NombreColor, P.NombrePrueba, P.EsPrincipal, C.Grupo, C.Criterio, SUSER_SNAME()
        FROM dbo.AGR_Insumos_Prueba P
        INNER JOIN @Col C ON C.IdRecetas = P.IdRecetas AND C.NombreColor = P.NombreColor
                         AND ISNULL(P.NombrePrueba, '') = C.Prueba
        WHERE (C.Grupo IN ('A', 'B') OR (C.Grupo = 'C' AND @IncluirGrupoC = 1))
          AND P.EsPrincipal = 0;

        UPDATE P SET EsPrincipal = 1
        FROM dbo.AGR_Insumos_Prueba P
        INNER JOIN @Col C ON C.IdRecetas = P.IdRecetas AND C.NombreColor = P.NombreColor
                         AND ISNULL(P.NombrePrueba, '') = C.Prueba
        WHERE (C.Grupo IN ('A', 'B') OR (C.Grupo = 'C' AND @IncluirGrupoC = 1))
          AND P.EsPrincipal = 0;
        SET @Filas = @@ROWCOUNT;

        COMMIT TRANSACTION;

        PRINT 'Filas marcadas como prueba principal: ' + CAST(@Filas AS VARCHAR(20));
        PRINT 'Lote de respaldo: ' + CONVERT(VARCHAR(23), @Lote, 121);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Err NVARCHAR(4000); SET @Err = ERROR_MESSAGE();
        RAISERROR(@Err, 16, 1);
    END CATCH
END
ELSE
    PRINT 'Vista previa: no se modificó nada. Cambie @Aplicar = 1 para aplicar.';

/*
-- Revertir un lote (reemplazar la fecha por la que imprimió la ejecución):
DECLARE @LoteRevertir DATETIME; SET @LoteRevertir = '2026-11-17 00:00:00.000';
UPDATE P SET EsPrincipal = B.EsPrincipalAnterior
FROM dbo.AGR_Insumos_Prueba P
INNER JOIN dbo.AGR_Insumos_Prueba_BkpPrincipal B ON B.IdPrueba = P.IdPrueba
WHERE B.Lote = @LoteRevertir;
*/
