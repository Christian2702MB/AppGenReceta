-- =========================================================================================
-- SINCRONIZACION DE NP / PRENDAS DE RECETAS (AGR_Recetas) DESDE EL ERP
-- Pantalla: Home/SincronizarNPRecetas (solo perfil Administrador).
--   * Candidatas: NP vigentes del ERP (ES_ORDPRO, fábrica 001, no canceladas) del mismo
--     Estilo Propio cuyo combo (ES_ESTPROPRE.DES_PRESENT) coincide con el combo de la receta.
--   * Prendas propuestas = prendas del COMBO dentro de la NP (ES_ORDPROCOLTAL_NUM_PREPRO).
--   * La actualización solo toca NP, Prendas y FechaUpdate, y queda auditada.
-- Script idempotente. No modifica datos existentes.
-- =========================================================================================

-- 1. AUDITORIA DE CAMBIOS -------------------------------------------------------------------
IF OBJECT_ID('dbo.AGR_RecetasCambiosNP', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AGR_RecetasCambiosNP (
        Id              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AGR_RecetasCambiosNP PRIMARY KEY,
        IdRecetas       INT          NOT NULL,
        NPAnterior      VARCHAR(50)  NULL,
        NPNuevo         VARCHAR(50)  NULL,
        PrendasAnterior VARCHAR(10)  NULL,
        PrendasNueva    VARCHAR(10)  NULL,
        Usuario         VARCHAR(100) NULL,
        FechaCambio     DATETIME     NOT NULL CONSTRAINT DF_AGR_RecetasCambiosNP_Fecha DEFAULT GETDATE()
    );
END
GO

-- 1.b GRUPO DE NP POR RECETA (principal + secundarias) -----------------------------------------
-- La principal también queda en AGR_Recetas.NP; AGR_Recetas.Prendas = suma de prendas del grupo.
IF OBJECT_ID('dbo.AGR_RecetasNP', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AGR_RecetasNP (
        IdRecetas     INT          NOT NULL,
        NP            VARCHAR(50)  NOT NULL,
        Version       VARCHAR(10)  NULL,
        PrendasCombo  INT          NOT NULL CONSTRAINT DF_AGR_RecetasNP_Prendas DEFAULT 0,
        EsPrincipal   BIT          NOT NULL CONSTRAINT DF_AGR_RecetasNP_Principal DEFAULT 0,
        Activo        BIT          NOT NULL CONSTRAINT DF_AGR_RecetasNP_Activo DEFAULT 1,
        Usuario       VARCHAR(100) NULL,
        FechaRegistro DATETIME     NOT NULL CONSTRAINT DF_AGR_RecetasNP_Fecha DEFAULT GETDATE(),
        CONSTRAINT PK_AGR_RecetasNP PRIMARY KEY (IdRecetas, NP)
    );
    CREATE INDEX IX_AGR_RecetasNP_NP ON dbo.AGR_RecetasNP (NP) INCLUDE (IdRecetas, EsPrincipal, Activo);
END
GO

-- 2. SP: NP CANDIDATAS POR RECETA ------------------------------------------------------------
IF OBJECT_ID('dbo.AGR_SP_CandidatasNPReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_CandidatasNPReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_CandidatasNPReceta
    @FechaInicio DATE = NULL,
    @FechaFin    DATE = NULL,
    @IdRecetas   INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH R AS (
        SELECT IdRecetas, NP, Prendas, Cliente, Temporada, Estilo, EstiloPropio, Combo, Item,
               FechaRegistro,
               CAST(CASE WHEN LTRIM(RTRIM(ISNULL(FechaCierre, ''))) <> '' THEN 1 ELSE 0 END AS BIT) AS Cerrada,
               LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(Combo, ''), '-', ''), '''', ''))) AS ComboNorm
        FROM dbo.AGR_Recetas
        WHERE (@IdRecetas IS NOT NULL AND IdRecetas = @IdRecetas)
           OR (@IdRecetas IS NULL
               AND (@FechaInicio IS NULL OR FechaRegistro >= @FechaInicio)
               AND (@FechaFin IS NULL OR FechaRegistro < DATEADD(DAY, 1, @FechaFin)))
    )
    SELECT R.IdRecetas, R.NP, R.Prendas, R.Cliente, R.Temporada, R.Estilo, R.EstiloPropio, R.Combo, R.Item,
           R.FechaRegistro, R.Cerrada,
           C.NPCandidata, C.Version, C.PrendasCombo, C.PrendasTotalNP, C.FechaNP, C.TieneItem,
           -- Estado actual del grupo aprobado y fórmula propia (una NP con fórmula propia no puede ser secundaria)
           CAST(CASE WHEN G.NP IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS EnGrupo,
           CAST(ISNULL(G.EsPrincipal, 0) AS BIT) AS EsPrincipalGrupo,
           (SELECT TOP 1 F.IdFormula FROM dbo.LIQ_Formulas F
            WHERE F.NP = C.NPCandidata AND ISNULL(F.Eliminado, 0) = 0
              AND ISNULL(F.Item, '') = ISNULL(R.Item, '')
              AND LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(F.Combo, ''), '-', ''), '''', ''))) = R.ComboNorm) AS FormulaPropia
    FROM R
    OUTER APPLY (
        SELECT NPCandidata, Version, PrendasCombo, PrendasTotalNP, FechaNP, TieneItem
        FROM (
            SELECT LTRIM(RTRIM(O.COD_ORDPRO)) AS NPCandidata,
                   LTRIM(RTRIM(O.COD_VERSION)) AS Version,       -- M = muestra, C = counter, P = producción
                   CAST(dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', O.COD_ORDPRO, P.COD_PRESENT) AS INT) AS PrendasCombo, -- programadas del combo
                   O.NUM_PRENREQ AS PrendasTotalNP,                -- requeridas por el cliente (toda la NP)
                   O.FEC_CREACION AS FechaNP,
                   CAST(CASE WHEN EXISTS (
                        SELECT 1 FROM ES_ESTPROCOMP A
                        WHERE A.COD_ESTPRO = O.COD_ESTPRO AND A.COD_VERSION = O.COD_VERSION AND A.COD_ITEM = R.Item
                   ) THEN 1 ELSE 0 END AS BIT) AS TieneItem
            FROM ES_ORDPRO O
            INNER JOIN ES_ESTPROPRE P ON P.COD_ESTPRO = O.COD_ESTPRO
            WHERE O.COD_ESTPRO = R.EstiloPropio
              AND O.COD_FABRICA = '001'
              AND O.FEC_CANCELACION IS NULL
              AND LTRIM(RTRIM(REPLACE(REPLACE(P.DES_PRESENT, '-', ''), '''', ''))) = R.ComboNorm
        ) X
        WHERE ISNULL(X.PrendasCombo, 0) > 0 -- la NP debe tener ese combo programado
    ) C
    LEFT JOIN dbo.AGR_RecetasNP G ON G.IdRecetas = R.IdRecetas AND G.NP = C.NPCandidata AND G.Activo = 1
    -- Orden de candidatas = orden de preselección de la principal: con item, más prendas, producción (P), más reciente
    ORDER BY R.FechaRegistro DESC, R.IdRecetas DESC,
             C.TieneItem DESC,
             C.PrendasCombo DESC,
             CASE WHEN LEFT(C.Version, 1) = 'P' THEN 0 ELSE 1 END,
             C.FechaNP DESC;
END
GO

-- 3. SP: APROBAR NP / PRENDAS EN UNA RECETA ---------------------------------------------------
IF OBJECT_ID('dbo.AGR_SP_ActualizarNPPrendasReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_ActualizarNPPrendasReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_ActualizarNPPrendasReceta
    @IdRecetas INT,
    @NP        VARCHAR(50),
    @Usuario   VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NPAnterior VARCHAR(50), @PrendasAnterior VARCHAR(10), @EstiloPropio VARCHAR(100), @ComboNorm VARCHAR(100);
    SELECT @NPAnterior = NP, @PrendasAnterior = Prendas, @EstiloPropio = EstiloPropio,
           @ComboNorm = LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(Combo, ''), '-', ''), '''', '')))
    FROM dbo.AGR_Recetas WHERE IdRecetas = @IdRecetas;

    IF @EstiloPropio IS NULL
    BEGIN
        SELECT 0 AS Resultado, 'La receta no existe.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    -- Las prendas se recalculan aquí desde el ERP (no se confía en el valor enviado por la pantalla)
    DECLARE @PrendasNueva INT = NULL;
    SELECT TOP 1 @PrendasNueva = CAST(dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', O.COD_ORDPRO, P.COD_PRESENT) AS INT)
    FROM ES_ORDPRO O
    INNER JOIN ES_ESTPROPRE P ON P.COD_ESTPRO = O.COD_ESTPRO
    WHERE LTRIM(RTRIM(O.COD_ORDPRO)) = LTRIM(RTRIM(@NP))
      AND O.COD_ESTPRO = @EstiloPropio
      AND O.COD_FABRICA = '001'
      AND O.FEC_CANCELACION IS NULL
      AND LTRIM(RTRIM(REPLACE(REPLACE(P.DES_PRESENT, '-', ''), '''', ''))) = @ComboNorm;

    IF ISNULL(@PrendasNueva, 0) <= 0
    BEGIN
        SELECT 0 AS Resultado, 'La NP ' + ISNULL(@NP, '') + ' no es válida para el estilo y combo de la receta, o no tiene ese combo programado.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.AGR_Recetas
        SET NP = LTRIM(RTRIM(@NP)),
            Prendas = CAST(@PrendasNueva AS VARCHAR(10)),
            FechaUpdate = GETDATE()
        WHERE IdRecetas = @IdRecetas;

        INSERT INTO dbo.AGR_RecetasCambiosNP (IdRecetas, NPAnterior, NPNuevo, PrendasAnterior, PrendasNueva, Usuario)
        VALUES (@IdRecetas, @NPAnterior, LTRIM(RTRIM(@NP)), @PrendasAnterior, CAST(@PrendasNueva AS VARCHAR(10)), @Usuario);

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado, 'Receta actualizada.' AS Mensaje, CAST(@PrendasNueva AS VARCHAR(10)) AS Prendas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
    END CATCH
END
GO

-- 4. SP: GUARDAR GRUPO DE NP DE UNA RECETA (principal + secundarias) --------------------------
--   * Valida cada NP contra el ERP (mismo estilo y combo programado).
--   * Una NP secundaria con fórmula propia activa no se puede incluir (debe retirarse/eliminarse antes).
--   * AGR_Recetas.NP = principal; AGR_Recetas.Prendas = suma de prendas programadas del grupo.
IF OBJECT_ID('dbo.AGR_SP_GuardarGrupoNPReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_GuardarGrupoNPReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_GuardarGrupoNPReceta
    @IdRecetas      INT,
    @NPPrincipal    VARCHAR(50),
    @NPsSecundarias VARCHAR(MAX) = NULL,  -- separadas por coma
    @Usuario        VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NPAnterior VARCHAR(50), @PrendasAnterior VARCHAR(10), @EstiloPropio VARCHAR(100),
            @ComboNorm VARCHAR(100), @Item VARCHAR(100);
    SELECT @NPAnterior = NP, @PrendasAnterior = Prendas, @EstiloPropio = EstiloPropio, @Item = Item,
           @ComboNorm = LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(Combo, ''), '-', ''), '''', '')))
    FROM dbo.AGR_Recetas WHERE IdRecetas = @IdRecetas;

    IF @EstiloPropio IS NULL
    BEGIN
        SELECT 0 AS Resultado, 'La receta no existe.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    -- Lista de NP solicitadas (principal + secundarias)
    DECLARE @Lista TABLE (NP VARCHAR(50) PRIMARY KEY, EsPrincipal BIT);
    INSERT INTO @Lista VALUES (LTRIM(RTRIM(@NPPrincipal)), 1);

    DECLARE @Resto VARCHAR(MAX) = ISNULL(@NPsSecundarias, '') + ',', @Pos INT, @Valor VARCHAR(50);
    WHILE LEN(@Resto) > 0
    BEGIN
        SET @Pos = CHARINDEX(',', @Resto);
        SET @Valor = LTRIM(RTRIM(LEFT(@Resto, @Pos - 1)));
        SET @Resto = SUBSTRING(@Resto, @Pos + 1, LEN(@Resto));
        IF @Valor <> '' AND NOT EXISTS (SELECT 1 FROM @Lista WHERE NP = @Valor)
            INSERT INTO @Lista VALUES (@Valor, 0);
    END

    -- Datos del ERP de cada NP (solo las válidas para el estilo + combo con prendas programadas)
    DECLARE @Grupo TABLE (NP VARCHAR(50) PRIMARY KEY, EsPrincipal BIT, Version VARCHAR(10), Prendas INT);
    INSERT INTO @Grupo (NP, EsPrincipal, Version, Prendas)
    SELECT L.NP, L.EsPrincipal, MAX(LTRIM(RTRIM(O.COD_VERSION))),
           MAX(CAST(dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', O.COD_ORDPRO, P.COD_PRESENT) AS INT))
    FROM @Lista L
    INNER JOIN ES_ORDPRO O ON LTRIM(RTRIM(O.COD_ORDPRO)) = L.NP
    INNER JOIN ES_ESTPROPRE P ON P.COD_ESTPRO = O.COD_ESTPRO
    WHERE O.COD_ESTPRO = @EstiloPropio AND O.COD_FABRICA = '001' AND O.FEC_CANCELACION IS NULL
      AND LTRIM(RTRIM(REPLACE(REPLACE(P.DES_PRESENT, '-', ''), '''', ''))) = @ComboNorm
    GROUP BY L.NP, L.EsPrincipal
    HAVING ISNULL(MAX(CAST(dbo.ES_ORDPROCOLTAL_NUM_PREPRO('001', O.COD_ORDPRO, P.COD_PRESENT) AS INT)), 0) > 0;

    IF NOT EXISTS (SELECT 1 FROM @Grupo WHERE EsPrincipal = 1)
    BEGIN
        SELECT 0 AS Resultado, 'La NP principal ' + ISNULL(@NPPrincipal, '') + ' no es válida para el estilo y combo de la receta.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    DECLARE @Invalidas VARCHAR(500) = NULL;
    SELECT @Invalidas = ISNULL(@Invalidas + ', ', '') + L.NP FROM @Lista L WHERE NOT EXISTS (SELECT 1 FROM @Grupo G WHERE G.NP = L.NP);
    IF @Invalidas IS NOT NULL
    BEGIN
        SELECT 0 AS Resultado, 'NP no válidas para el estilo y combo de la receta: ' + @Invalidas + '.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    DECLARE @ConFormula VARCHAR(500) = NULL;
    SELECT @ConFormula = ISNULL(@ConFormula + ', ', '') + G.NP
    FROM @Grupo G
    WHERE G.EsPrincipal = 0
      AND EXISTS (SELECT 1 FROM dbo.LIQ_Formulas F
                  WHERE F.NP = G.NP AND ISNULL(F.Eliminado, 0) = 0
                    AND ISNULL(F.Item, '') = ISNULL(@Item, '')
                    AND LTRIM(RTRIM(REPLACE(REPLACE(ISNULL(F.Combo, ''), '-', ''), '''', ''))) = @ComboNorm);
    IF @ConFormula IS NOT NULL
    BEGIN
        SELECT 0 AS Resultado, 'Estas NP tienen fórmula propia y no pueden ser secundarias: ' + @ConFormula + '. Retírelas o elimínelas primero.' AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
        RETURN;
    END

    DECLARE @Total INT = (SELECT SUM(Prendas) FROM @Grupo);
    DECLARE @Principal VARCHAR(50) = (SELECT NP FROM @Grupo WHERE EsPrincipal = 1);

    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM dbo.AGR_RecetasNP WHERE IdRecetas = @IdRecetas;
        INSERT INTO dbo.AGR_RecetasNP (IdRecetas, NP, Version, PrendasCombo, EsPrincipal, Activo, Usuario)
        SELECT @IdRecetas, NP, Version, Prendas, EsPrincipal, 1, @Usuario FROM @Grupo;

        UPDATE dbo.AGR_Recetas
        SET NP = @Principal, Prendas = CAST(@Total AS VARCHAR(10)), FechaUpdate = GETDATE()
        WHERE IdRecetas = @IdRecetas;

        INSERT INTO dbo.AGR_RecetasCambiosNP (IdRecetas, NPAnterior, NPNuevo, PrendasAnterior, PrendasNueva, Usuario)
        VALUES (@IdRecetas, @NPAnterior, @Principal, @PrendasAnterior, CAST(@Total AS VARCHAR(10)), @Usuario);

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado,
               'Grupo guardado: ' + @Principal + ' (principal)' +
               CASE WHEN (SELECT COUNT(*) FROM @Grupo) > 1 THEN ' + ' + CAST((SELECT COUNT(*) FROM @Grupo) - 1 AS VARCHAR(5)) + ' NP secundaria(s)' ELSE '' END + '.' AS Mensaje,
               CAST(@Total AS VARCHAR(10)) AS Prendas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje, CAST(NULL AS VARCHAR(10)) AS Prendas;
    END CATCH
END
GO
