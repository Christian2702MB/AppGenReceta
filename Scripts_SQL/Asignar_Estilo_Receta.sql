-- =========================================================================================
-- Asignar estilo a recetas que no lo tienen (Home/MantenimientoVisitas -> "Asignar estilo")
--
-- Contexto: hay recetas creadas en modo ITEM cuyo Estilo y EstiloPropio quedaron vacíos
-- porque el ERP no devolvió estilos al crearlas. Sin EstiloPropio no se les puede asignar
-- NP (AGR_SP_CandidatasNPReceta y AGR_SP_GuardarGrupoNPReceta parten de ese campo).
--
-- Contenido:
--   1. Tabla de auditoría AGR_RecetasCambiosEstilo.
--   2. AGR_SP_SugerirEstiloReceta: estilos candidatos del ERP, ordenados por coincidencia.
--   3. AGR_SP_AsignarEstiloReceta: asigna Estilo y EstiloPropio (solo a recetas sin estilo).
--
-- Ejecutar en SSMS con un login autorizado (trigger DDL Audit_Principal_Objects).
-- Idempotente. Compatible con nivel de compatibilidad 80: tablas temporales,
-- sin CTE ni funciones de ventana.
-- =========================================================================================

-- 1. AUDITORIA DE CAMBIOS -------------------------------------------------------------------
IF OBJECT_ID('dbo.AGR_RecetasCambiosEstilo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AGR_RecetasCambiosEstilo (
        Id                   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AGR_RecetasCambiosEstilo PRIMARY KEY,
        IdRecetas            INT          NOT NULL,
        EstiloAnterior       VARCHAR(100) NULL,
        EstiloPropioAnterior VARCHAR(100) NULL,
        EstiloNuevo          VARCHAR(100) NULL,
        EstiloPropioNuevo    VARCHAR(100) NULL,
        Usuario              VARCHAR(100) NULL,
        FechaCambio          DATETIME     NOT NULL CONSTRAINT DF_AGR_RecetasCambiosEstilo_Fecha DEFAULT GETDATE()
    );
END
GO

-- 2. SP: SUGERIR ESTILO PARA UNA RECETA -----------------------------------------------------
--   * Candidatos por ítem: ES_ESTPROCOMP (ítem -> estilo propio) + TG_ESTCLIEST (estilo cliente).
--   * Si el ítem no da ninguno: estilos del cliente y la temporada de la receta cuya presentación
--     (ES_ESTPROPRE.DES_PRESENT) coincide con el combo.
--   * Combo normalizado: sin espacios, guiones ni apóstrofes, en mayúsculas.
--   * Confianza: Alta = combo y temporada coinciden; Media = coincide uno de los dos; Baja = solo el ítem.
IF OBJECT_ID('dbo.AGR_SP_SugerirEstiloReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_SugerirEstiloReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_SugerirEstiloReceta
    @IdRecetas INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Cliente VARCHAR(200), @Temporada VARCHAR(200), @Item VARCHAR(50), @ComboNorm VARCHAR(200), @TemCod VARCHAR(50);

    SELECT @Cliente   = LTRIM(RTRIM(ISNULL(Cliente, ''))),
           @Temporada = LTRIM(RTRIM(ISNULL(Temporada, ''))),
           @Item      = LTRIM(RTRIM(ISNULL(Item, ''))),
           @ComboNorm = UPPER(REPLACE(REPLACE(REPLACE(ISNULL(Combo, ''), ' ', ''), '-', ''), '''', ''))
    FROM dbo.AGR_Recetas
    WHERE IdRecetas = @IdRecetas;

    -- Código de temporada: lo que va antes de " - " ("27F - FALL 27" -> "27F")
    SET @TemCod = LTRIM(RTRIM(CASE WHEN CHARINDEX(' - ', @Temporada) > 0
                                   THEN LEFT(@Temporada, CHARINDEX(' - ', @Temporada) - 1)
                                   ELSE @Temporada END));

    -- Códigos del cliente (un mismo nombre puede tener varios códigos)
    CREATE TABLE #Cli (COD_CLIENTE VARCHAR(50));
    INSERT INTO #Cli (COD_CLIENTE)
    SELECT DISTINCT LTRIM(RTRIM(COD_CLIENTE)) FROM tg_cliente WHERE LTRIM(RTRIM(nom_cliente)) = @Cliente;

    CREATE TABLE #Cand (
        CodEstiloCliente   VARCHAR(100),
        CodEstiloPropio    VARCHAR(100),
        Origen             VARCHAR(20),
        CoincideCombo      INT,
        CoincideTemporada  INT,
        CoincideCliente    INT
    );

    -- Candidatos por ítem
    IF @Item <> ''
        INSERT INTO #Cand (CodEstiloCliente, CodEstiloPropio, Origen, CoincideCombo, CoincideTemporada, CoincideCliente)
        SELECT DISTINCT LTRIM(RTRIM(T.COD_ESTCLI)), LTRIM(RTRIM(T.Cod_EstPro)), 'ITEM', 0,
               CASE WHEN LTRIM(RTRIM(T.COD_TEMCLI)) = @TemCod THEN 1 ELSE 0 END,
               CASE WHEN EXISTS (SELECT 1 FROM #Cli C WHERE C.COD_CLIENTE = LTRIM(RTRIM(T.COD_CLIENTE))) THEN 1 ELSE 0 END
        FROM ES_ESTPROCOMP A
        INNER JOIN TG_ESTCLIEST T ON T.Cod_EstPro = A.COD_ESTPRO
        WHERE LTRIM(RTRIM(A.COD_ITEM)) = @Item
          AND T.COD_ESTCLI IS NOT NULL AND T.Cod_EstPro IS NOT NULL;

    -- Respaldo: cliente + temporada + combo, solo si el ítem no dio ningún candidato
    IF NOT EXISTS (SELECT 1 FROM #Cand) AND @TemCod <> '' AND @ComboNorm <> ''
        INSERT INTO #Cand (CodEstiloCliente, CodEstiloPropio, Origen, CoincideCombo, CoincideTemporada, CoincideCliente)
        SELECT DISTINCT LTRIM(RTRIM(T.COD_ESTCLI)), LTRIM(RTRIM(T.Cod_EstPro)), 'CLIENTE-TEMPORADA', 0, 1, 1
        FROM TG_ESTCLIEST T
        WHERE LTRIM(RTRIM(T.COD_TEMCLI)) = @TemCod
          AND T.COD_ESTCLI IS NOT NULL AND T.Cod_EstPro IS NOT NULL
          AND EXISTS (SELECT 1 FROM #Cli C WHERE C.COD_CLIENTE = LTRIM(RTRIM(T.COD_CLIENTE)))
          AND EXISTS (SELECT 1 FROM ES_ESTPROPRE P
                      WHERE P.COD_ESTPRO = T.Cod_EstPro
                        AND UPPER(REPLACE(REPLACE(REPLACE(ISNULL(P.DES_PRESENT, ''), ' ', ''), '-', ''), '''', '')) = @ComboNorm);

    -- Coincidencia del combo con alguna presentación del estilo propio
    IF @ComboNorm <> ''
        UPDATE #Cand SET CoincideCombo = 1
        WHERE EXISTS (SELECT 1 FROM ES_ESTPROPRE P
                      WHERE P.COD_ESTPRO = #Cand.CodEstiloPropio
                        AND UPPER(REPLACE(REPLACE(REPLACE(ISNULL(P.DES_PRESENT, ''), ' ', ''), '-', ''), '''', '')) = @ComboNorm);

    -- Un mismo par puede venir de varias filas de TG_ESTCLIEST (otra temporada u otro código de cliente)
    SELECT TOP 30
           CodEstiloCliente,
           CodEstiloPropio,
           MIN(Origen)                                   AS Origen,
           CAST(MAX(CoincideCombo) AS BIT)               AS CoincideCombo,
           CAST(MAX(CoincideTemporada) AS BIT)           AS CoincideTemporada,
           CAST(MAX(CoincideCliente) AS BIT)             AS CoincideCliente,
           MAX(CoincideCombo) * 4 + MAX(CoincideTemporada) * 2 + MAX(CoincideCliente) AS Puntaje,
           CASE WHEN MAX(CoincideCombo) = 1 AND MAX(CoincideTemporada) = 1 THEN 'Alta'
                WHEN MAX(CoincideCombo) = 1 OR  MAX(CoincideTemporada) = 1 THEN 'Media'
                ELSE 'Baja' END                          AS Confianza
    FROM #Cand
    GROUP BY CodEstiloCliente, CodEstiloPropio
    ORDER BY MAX(CoincideCombo) * 4 + MAX(CoincideTemporada) * 2 + MAX(CoincideCliente) DESC, CodEstiloPropio;

    DROP TABLE #Cand;
    DROP TABLE #Cli;
END
GO

-- 3. SP: ASIGNAR ESTILO A UNA RECETA --------------------------------------------------------
--   * Solo si la receta existe, no está cerrada y sigue sin estilo propio.
--   * El par (estilo cliente, estilo propio) debe existir en TG_ESTCLIEST.
--   * Actualiza únicamente Estilo, EstiloPropio y FechaUpdate; deja auditoría en la misma transacción.
IF OBJECT_ID('dbo.AGR_SP_AsignarEstiloReceta', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.AGR_SP_AsignarEstiloReceta AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.AGR_SP_AsignarEstiloReceta
    @IdRecetas    INT,
    @Estilo       VARCHAR(100),
    @EstiloPropio VARCHAR(100),
    @Usuario      VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    SET @Estilo       = LTRIM(RTRIM(ISNULL(@Estilo, '')));
    SET @EstiloPropio = LTRIM(RTRIM(ISNULL(@EstiloPropio, '')));

    IF NOT EXISTS (SELECT 1 FROM dbo.AGR_Recetas WHERE IdRecetas = @IdRecetas)
    BEGIN
        SELECT 0 AS Resultado, 'La receta no existe.' AS Mensaje;
        RETURN;
    END

    DECLARE @EstiloAnterior VARCHAR(100), @EstiloPropioAnterior VARCHAR(100), @FechaCierre VARCHAR(50);
    SELECT @EstiloAnterior = Estilo, @EstiloPropioAnterior = EstiloPropio, @FechaCierre = FechaCierre
    FROM dbo.AGR_Recetas WHERE IdRecetas = @IdRecetas;

    IF @Estilo = '' OR @EstiloPropio = ''
    BEGIN
        SELECT 0 AS Resultado, 'Debe indicar el estilo cliente y el estilo propio.' AS Mensaje;
        RETURN;
    END

    IF LTRIM(RTRIM(ISNULL(@EstiloPropioAnterior, ''))) <> ''
    BEGIN
        SELECT 0 AS Resultado, 'La receta ya tiene estilo asignado (' + LTRIM(RTRIM(@EstiloPropioAnterior)) + ').' AS Mensaje;
        RETURN;
    END

    IF LTRIM(RTRIM(ISNULL(@FechaCierre, ''))) <> ''
    BEGIN
        SELECT 0 AS Resultado, 'La receta está cerrada. Ábrala para poder asignar el estilo.' AS Mensaje;
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM TG_ESTCLIEST
                   WHERE LTRIM(RTRIM(COD_ESTCLI)) = @Estilo AND LTRIM(RTRIM(Cod_EstPro)) = @EstiloPropio)
    BEGIN
        SELECT 0 AS Resultado, 'El estilo cliente ' + @Estilo + ' y el estilo propio ' + @EstiloPropio + ' no están relacionados en el ERP.' AS Mensaje;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        -- La condición protege contra otro usuario que haya asignado el estilo entre la lectura y la escritura
        UPDATE dbo.AGR_Recetas
        SET Estilo = @Estilo,
            EstiloPropio = @EstiloPropio,
            FechaUpdate = GETDATE()
        WHERE IdRecetas = @IdRecetas
          AND LTRIM(RTRIM(ISNULL(EstiloPropio, ''))) = '';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Resultado, 'La receta cambió mientras se asignaba el estilo. Actualice la pantalla.' AS Mensaje;
            RETURN;
        END

        INSERT INTO dbo.AGR_RecetasCambiosEstilo (IdRecetas, EstiloAnterior, EstiloPropioAnterior, EstiloNuevo, EstiloPropioNuevo, Usuario)
        VALUES (@IdRecetas, @EstiloAnterior, @EstiloPropioAnterior, @Estilo, @EstiloPropio, @Usuario);

        COMMIT TRANSACTION;
        SELECT 1 AS Resultado, 'Estilo asignado.' AS Mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS Resultado, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
