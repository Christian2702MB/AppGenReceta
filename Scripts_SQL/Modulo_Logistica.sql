-- =========================================================================================
-- MODULO LOGISTICA: PERFIL "Logistica" + HORIZONTE DE STOCK DE INSUMOS DE ESTAMPADO (nov. 2026)
--
-- Conceptos (validados con el area usuaria y con datos de HIALPESA103):
--   * La "Cantidad" de recetas (AGR_Insumos) y formulas (LIQ_FormulaInsumos) es PROPORCION de
--     mezcla, no gramos por prenda. Por eso la demanda se proyecta con el CONSUMO REAL por prenda
--     del historial (LIQ_OperacionesDetalle) y la receta solo reparte ese consumo entre insumos.
--   * Demanda futura = NP pendientes del ERP (ES_ORDPRO fab. 001, sin cancelar, liquidar ni cerrar
--     produccion), fecha de estampado = fec_despachoact - anticipacion (parametro).
--   * Perfil por estilo propio:
--       Alta  = formulas terminadas del mismo estilo con consumos (g/prenda real por insumo).
--       Media = ultima receta activa por estilo y ubicacion x g/prenda historico de su tecnica
--               (o el valor por defecto) x participacion del insumo en la receta.
--       Sin receta ni formula = "demanda no estimable" (se lista aparte).
--   * Stock ERP: almacenes configurables (por defecto 60 Ins. Estampados y 90 Continuo QyC),
--     LG_STOCKSITEM + Lg_StocksItem_Lote; precio de ultima compra de LG_ITEM.
--
-- Base en compatibilidad 80: tablas temporales, sin MERGE, PIVOT ni VALUES multi-fila.
-- Ejecutar en SSMS con un login con permiso DDL. Script idempotente; no modifica datos existentes.
-- =========================================================================================

-- 1. PERFIL: agregar el rol 8 "Logistica" ---------------------------------------------------
ALTER PROCEDURE [dbo].[SP_ActualizarRolUsuario]
    @IdUsuario INT,
    @IdRol INT
AS
DECLARE @NombreRol AS VARCHAR(100);

SET @NombreRol = (SELECT CASE @IdRol
                            WHEN 1 THEN 'Visualizador'
                            WHEN 2 THEN 'Editor'
                            WHEN 3 THEN 'Administrador'
                            WHEN 4 THEN 'Estampado'
                            WHEN 5 THEN 'Liquidador'
                            WHEN 6 THEN 'Aprobador Insumos'
                            WHEN 7 THEN 'Aprobador Mermas'
                            WHEN 8 THEN 'Logistica'
                            ELSE 'Visualizador' -- Por seguridad, si hay un valor raro, le damos el menor privilegio
                         END AS NombreRol);

UPDATE dbo.AGR_RolesUsuarioReceta
SET IdRol = @IdRol,
    NombreRol = @NombreRol
WHERE Usuario IN (SELECT S.COD_USUARIO FROM SEGURIDAD.dbo.SEG_USUARIOS S WHERE S.id = @IdUsuario);
GO

-- 2. TABLAS DE PARAMETROS -------------------------------------------------------------------
IF OBJECT_ID('dbo.LOG_ParametrosGenerales', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LOG_ParametrosGenerales (
        Clave              VARCHAR(50)  NOT NULL CONSTRAINT PK_LOG_ParametrosGenerales PRIMARY KEY,
        Valor              VARCHAR(200) NOT NULL,
        Descripcion        VARCHAR(300) NULL,
        Usuario            VARCHAR(100) NULL,
        FechaActualizacion DATETIME     NOT NULL CONSTRAINT DF_LOG_ParametrosGenerales_Fecha DEFAULT GETDATE()
    );
END
GO

INSERT INTO dbo.LOG_ParametrosGenerales (Clave, Valor, Descripcion, Usuario)
SELECT S.Clave, S.Valor, S.Descripcion, 'sistema'
FROM (
    SELECT 'LeadTimeDias' AS Clave, '30' AS Valor, 'Dias de reposicion por defecto (desde que se pide hasta que llega).' AS Descripcion
    UNION ALL SELECT 'StockSeguridadDias', '7', 'Dias de consumo que se mantienen como colchon por defecto.'
    UNION ALL SELECT 'AnticipacionEstampadoDias', '21', 'Dias antes del despacho de la NP en que se estampa.'
    UNION ALL SELECT 'GramosPrendaDefecto', '8', 'Gramos de pasta por prenda cuando la tecnica no tiene historial.'
    UNION ALL SELECT 'AlmacenesERP', '60,90', 'Almacenes del ERP que se suman como stock (separados por coma).'
) S
WHERE NOT EXISTS (SELECT 1 FROM dbo.LOG_ParametrosGenerales P WHERE P.Clave = S.Clave);
GO

IF OBJECT_ID('dbo.LOG_ParametrosInsumo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LOG_ParametrosInsumo (
        CodInsumo          VARCHAR(50)   NOT NULL CONSTRAINT PK_LOG_ParametrosInsumo PRIMARY KEY,
        LeadTimeDias       INT           NULL,      -- NULL = usa el valor general
        StockSeguridadDias INT           NULL,      -- NULL = usa el valor general
        LoteMinimoKg       DECIMAL(18,3) NULL,      -- NULL o 0 = sin redondeo
        Activo             BIT           NOT NULL CONSTRAINT DF_LOG_ParametrosInsumo_Activo DEFAULT 1,
        Usuario            VARCHAR(100)  NULL,
        FechaActualizacion DATETIME      NOT NULL CONSTRAINT DF_LOG_ParametrosInsumo_Fecha DEFAULT GETDATE()
    );
END
GO

-- 3. PARAMETROS: LISTAR Y GUARDAR -----------------------------------------------------------
IF OBJECT_ID('dbo.LOG_SP_ParametrosGenerales_Listar', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_ParametrosGenerales_Listar AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_ParametrosGenerales_Listar
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Clave, Valor, ISNULL(Descripcion, '') AS Descripcion, ISNULL(Usuario, '') AS Usuario, FechaActualizacion
    FROM dbo.LOG_ParametrosGenerales
    ORDER BY Clave;
END
GO

IF OBJECT_ID('dbo.LOG_SP_ParametroGeneral_Guardar', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_ParametroGeneral_Guardar AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_ParametroGeneral_Guardar
    @Clave   VARCHAR(50),
    @Valor   VARCHAR(200),
    @Usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.LOG_ParametrosGenerales WHERE Clave = @Clave)
    BEGIN
        SELECT 0 AS Resultado, 'El parámetro no existe.' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.LOG_ParametrosGenerales
    SET Valor = LTRIM(RTRIM(@Valor)), Usuario = @Usuario, FechaActualizacion = GETDATE()
    WHERE Clave = @Clave;

    SELECT 1 AS Resultado, 'Parámetro actualizado.' AS Mensaje;
END
GO

IF OBJECT_ID('dbo.LOG_SP_ParametrosInsumo_Listar', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_ParametrosInsumo_Listar AS BEGIN SET NOCOUNT ON; END');
GO
-- Insumos de estampado conocidos por el aplicativo (stock, formulas y recetas) con sus parametros.
-- Los valores NULL se muestran con el valor general en la pantalla.
ALTER PROCEDURE dbo.LOG_SP_ParametrosInsumo_Listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT DISTINCT CodInsumo = LTRIM(RTRIM(X.Cod))
    INTO #Ins
    FROM (
        SELECT CodInsumo AS Cod FROM dbo.LIQ_STK_StockInsumos
        UNION SELECT CodigoInsumo FROM dbo.LIQ_FormulaInsumos
        UNION SELECT CodigoInsumo FROM dbo.AGR_Insumos
    ) X
    WHERE ISNULL(X.Cod, '') <> '';

    SELECT I.CodInsumo,
           ISNULL(RTRIM(L.DES_ITEM), '') AS Descripcion,
           ISNULL(RTRIM(L.COD_UNIMED), '') AS Unidad,
           ISNULL(RTRIM(L.COD_FAMITEM), '') AS Familia,
           P.LeadTimeDias, P.StockSeguridadDias, P.LoteMinimoKg,
           CAST(ISNULL(P.Activo, 1) AS BIT) AS Activo,
           ISNULL(P.Usuario, '') AS Usuario,
           P.FechaActualizacion
    FROM #Ins I
    LEFT JOIN dbo.LG_ITEM L ON L.COD_ITEM = I.CodInsumo
    LEFT JOIN dbo.LOG_ParametrosInsumo P ON P.CodInsumo = I.CodInsumo
    ORDER BY I.CodInsumo;
END
GO

IF OBJECT_ID('dbo.LOG_SP_ParametroInsumo_Guardar', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_ParametroInsumo_Guardar AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_ParametroInsumo_Guardar
    @CodInsumo          VARCHAR(50),
    @LeadTimeDias       INT = NULL,
    @StockSeguridadDias INT = NULL,
    @LoteMinimoKg       DECIMAL(18,3) = NULL,
    @Activo             BIT = 1,
    @Usuario            VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@LeadTimeDias IS NOT NULL AND (@LeadTimeDias < 0 OR @LeadTimeDias > 365))
       OR (@StockSeguridadDias IS NOT NULL AND (@StockSeguridadDias < 0 OR @StockSeguridadDias > 365))
       OR (@LoteMinimoKg IS NOT NULL AND @LoteMinimoKg < 0)
    BEGIN
        SELECT 0 AS Resultado, 'Valores fuera de rango: días entre 0 y 365 y lote mínimo mayor o igual a 0.' AS Mensaje;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.LOG_ParametrosInsumo WHERE CodInsumo = @CodInsumo)
        UPDATE dbo.LOG_ParametrosInsumo
        SET LeadTimeDias = @LeadTimeDias, StockSeguridadDias = @StockSeguridadDias, LoteMinimoKg = @LoteMinimoKg,
            Activo = ISNULL(@Activo, 1), Usuario = @Usuario, FechaActualizacion = GETDATE()
        WHERE CodInsumo = @CodInsumo;
    ELSE
        INSERT INTO dbo.LOG_ParametrosInsumo (CodInsumo, LeadTimeDias, StockSeguridadDias, LoteMinimoKg, Activo, Usuario)
        VALUES (@CodInsumo, @LeadTimeDias, @StockSeguridadDias, @LoteMinimoKg, ISNULL(@Activo, 1), @Usuario);

    SELECT 1 AS Resultado, 'Parámetros de ' + @CodInsumo + ' guardados.' AS Mensaje;
END
GO

-- 4. DEMANDA PROYECTADA (NP x insumo) + NP NO ESTIMABLES -------------------------------------
IF OBJECT_ID('dbo.LOG_SP_DemandaProyectada', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_DemandaProyectada AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_DemandaProyectada
    @Desde DATETIME,   -- inicio del horizonte (normalmente hoy)
    @Hasta DATETIME    -- fin del horizonte (exclusivo)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Antic INT, @GxPDef DECIMAL(18,4);
    SELECT @Antic = CAST(Valor AS INT) FROM dbo.LOG_ParametrosGenerales WHERE Clave = 'AnticipacionEstampadoDias';
    SELECT @GxPDef = CAST(Valor AS DECIMAL(18,4)) FROM dbo.LOG_ParametrosGenerales WHERE Clave = 'GramosPrendaDefecto';
    SET @Antic = ISNULL(@Antic, 21);
    SET @GxPDef = ISNULL(@GxPDef, 8);

    -- NP pendientes cuyo estampado cae antes del fin del horizonte y aun no se despachan
    SELECT NP = RTRIM(O.cod_ordpro), CodCliente = RTRIM(O.cod_cliente), EstPro = RTRIM(O.cod_estpro),
           EstCli = RTRIM(ISNULL(O.cod_estcli, '')),
           Prendas = CASE WHEN ISNULL(O.num_prenpro, 0) > 0 THEN O.num_prenpro ELSE ISNULL(O.num_prenreq, 0) END,
           FechaDespacho = O.fec_despachoact,
           FechaEstampado = DATEADD(DAY, -@Antic, O.fec_despachoact)
    INTO #NP
    FROM dbo.ES_ORDPRO O
    WHERE O.cod_fabrica = '001' AND O.fec_cancelacion IS NULL AND O.fec_liquidacion IS NULL AND O.Fec_Cierre_Productivo IS NULL
      AND O.fec_despachoact >= @Desde AND DATEADD(DAY, -@Antic, O.fec_despachoact) < @Hasta
      AND NOT EXISTS (SELECT 1 FROM dbo.LIQ_Formulas F WHERE F.NP = O.cod_ordpro AND F.Eliminado = 0 AND F.Estado = 'Terminado');

    -- Historial: formulas terminadas con consumos propios
    -- Prendas es VARCHAR: solo se toman las que son un entero (CASE evita errores de conversion)
    SELECT X.IdFormula, X.Est, X.Tec, X.Prendas
    INTO #FH
    FROM (
        SELECT F.IdFormula, Est = LTRIM(RTRIM(F.EstiloPropio)), Tec = LTRIM(RTRIM(ISNULL(F.Tecnica, ''))),
               Prendas = CASE WHEN LTRIM(RTRIM(ISNULL(F.Prendas, ''))) <> '' AND LTRIM(RTRIM(F.Prendas)) NOT LIKE '%[^0-9]%'
                              THEN CAST(LTRIM(RTRIM(F.Prendas)) AS DECIMAL(18,2)) END
        FROM dbo.LIQ_Formulas F
        WHERE F.Eliminado = 0 AND F.Estado = 'Terminado'
          AND EXISTS (SELECT 1 FROM dbo.LIQ_OperacionesDetalle OD WHERE OD.IdFormula = F.IdFormula AND OD.TipoOperacion = 'Consumo')
    ) X
    WHERE X.Prendas > 0;

    SELECT OD.IdFormula, OD.CodInsumo, G = SUM(OD.Cantidad)
    INTO #FC
    FROM dbo.LIQ_OperacionesDetalle OD
    WHERE OD.TipoOperacion = 'Consumo' AND OD.IdFormula IN (SELECT IdFormula FROM #FH)
    GROUP BY OD.IdFormula, OD.CodInsumo;

    SELECT Est, Prendas = SUM(Prendas) INTO #FHT FROM #FH GROUP BY Est;

    -- Perfil ALTA: g/prenda real por estilo e insumo
    SELECT H.Est, C.CodInsumo, GxP = SUM(C.G) / MAX(T.Prendas)
    INTO #PA
    FROM #FH H
    INNER JOIN #FC C ON C.IdFormula = H.IdFormula
    INNER JOIN #FHT T ON T.Est = H.Est
    GROUP BY H.Est, C.CodInsumo;

    -- g/prenda historico por tecnica
    SELECT H.Tec, GxP = SUM(C.G) / SUM(H.Prendas)
    INTO #TEC
    FROM #FH H
    INNER JOIN (SELECT IdFormula, G = SUM(G) FROM #FC GROUP BY IdFormula) C ON C.IdFormula = H.IdFormula
    GROUP BY H.Tec;

    -- Perfil MEDIA: ultima receta activa por estilo y ubicacion (estilos sin perfil ALTA)
    SELECT Est = LTRIM(RTRIM(R.EstiloPropio)), Ubi = LTRIM(RTRIM(ISNULL(R.Ubicacion, ''))), IdRecetas = MAX(R.IdRecetas)
    INTO #RU
    FROM dbo.AGR_Recetas R
    WHERE R.intEstado = 1 AND ISNULL(R.EstiloPropio, '') <> ''
      AND LTRIM(RTRIM(R.EstiloPropio)) NOT IN (SELECT Est FROM #PA)
    GROUP BY LTRIM(RTRIM(R.EstiloPropio)), LTRIM(RTRIM(ISNULL(R.Ubicacion, '')));

    SELECT U.Est, U.IdRecetas, Tec = LTRIM(RTRIM(ISNULL(R.Tecnica, ''))), I.CodigoInsumo, Cant = SUM(I.Cantidad)
    INTO #RI
    FROM #RU U
    INNER JOIN dbo.AGR_Recetas R ON R.IdRecetas = U.IdRecetas
    INNER JOIN dbo.AGR_Colores C ON C.IdRecetas = R.IdRecetas
    INNER JOIN dbo.AGR_Insumos I ON I.IdColor = C.IdColor
    WHERE I.Cantidad > 0
    GROUP BY U.Est, U.IdRecetas, R.Tecnica, I.CodigoInsumo;

    SELECT IdRecetas, Cant = SUM(Cant) INTO #RIT FROM #RI GROUP BY IdRecetas;

    SELECT RI.Est, CodInsumo = RI.CodigoInsumo, GxP = SUM(ISNULL(T.GxP, @GxPDef) * RI.Cant / RT.Cant)
    INTO #PM
    FROM #RI RI
    INNER JOIN #RIT RT ON RT.IdRecetas = RI.IdRecetas
    LEFT JOIN #TEC T ON T.Tec = RI.Tec
    WHERE RT.Cant > 0
    GROUP BY RI.Est, RI.CodigoInsumo;

    -- Lo ya consumido por NP (liquidaciones en curso) se descuenta de la demanda
    SELECT OD.NP, OD.CodInsumo, G = SUM(OD.Cantidad)
    INTO #Cons
    FROM dbo.LIQ_OperacionesDetalle OD
    WHERE OD.TipoOperacion = 'Consumo' AND OD.NP IN (SELECT NP FROM #NP)
    GROUP BY OD.NP, OD.CodInsumo;

    -- 1) Demanda por NP e insumo (gramos)
    SELECT N.NP, N.CodCliente, Cliente = ISNULL(RTRIM(C.nom_cliente), N.CodCliente), N.EstPro, N.EstCli, N.Prendas,
           N.FechaDespacho, N.FechaEstampado, D.CodInsumo,
           Gramos = CASE WHEN N.Prendas * D.GxP - ISNULL(K.G, 0) > 0 THEN N.Prendas * D.GxP - ISNULL(K.G, 0) ELSE 0 END,
           GramosPorPrenda = D.GxP,
           ConsumidoG = ISNULL(K.G, 0),
           D.Confianza
    FROM #NP N
    INNER JOIN (
        SELECT Est, CodInsumo, GxP, Confianza = 'Alta' FROM #PA
        UNION ALL
        SELECT Est, CodInsumo, GxP, Confianza = 'Media' FROM #PM
    ) D ON D.Est = N.EstPro
    LEFT JOIN #Cons K ON K.NP = N.NP AND K.CodInsumo = D.CodInsumo
    LEFT JOIN dbo.tg_cliente C ON LTRIM(RTRIM(C.COD_CLIENTE)) = N.CodCliente
    ORDER BY N.FechaEstampado, N.NP, D.CodInsumo;

    -- 2) NP pendientes sin receta ni formula (no estimables)
    SELECT N.NP, N.CodCliente, Cliente = ISNULL(RTRIM(C.nom_cliente), N.CodCliente), N.EstPro, N.EstCli, N.Prendas,
           N.FechaDespacho, N.FechaEstampado
    FROM #NP N
    LEFT JOIN dbo.tg_cliente C ON LTRIM(RTRIM(C.COD_CLIENTE)) = N.CodCliente
    WHERE N.EstPro NOT IN (SELECT Est FROM #PA) AND N.EstPro NOT IN (SELECT Est FROM #PM)
    ORDER BY N.FechaEstampado, N.NP;
END
GO

-- 5. STOCK ERP + PRECIO POR INSUMO -----------------------------------------------------------
IF OBJECT_ID('dbo.LOG_SP_StockInsumosERP', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_StockInsumosERP AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_StockInsumosERP
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Alm VARCHAR(200);
    SELECT @Alm = Valor FROM dbo.LOG_ParametrosGenerales WHERE Clave = 'AlmacenesERP';
    SET @Alm = ',' + REPLACE(ISNULL(@Alm, '60,90'), ' ', '') + ',';

    SELECT DISTINCT CodInsumo = LTRIM(RTRIM(X.Cod))
    INTO #Ins
    FROM (
        SELECT CodInsumo AS Cod FROM dbo.LIQ_STK_StockInsumos
        UNION SELECT CodigoInsumo FROM dbo.LIQ_FormulaInsumos
        UNION SELECT CodigoInsumo FROM dbo.AGR_Insumos
    ) X
    WHERE ISNULL(X.Cod, '') <> '';

    SELECT A.COD_ITEM, Stock = SUM(ISNULL(A.CAN_STOCK, 0))
    INTO #S1
    FROM dbo.LG_STOCKSITEM A
    WHERE A.COD_ITEM IN (SELECT CodInsumo FROM #Ins)
      AND CHARINDEX(',' + RTRIM(A.COD_ALMACEN) + ',', @Alm) > 0
    GROUP BY A.COD_ITEM;

    SELECT A.COD_ITEM, Stock = SUM(ISNULL(A.CAN_STOCK, 0))
    INTO #S2
    FROM dbo.Lg_StocksItem_Lote A
    WHERE A.COD_ITEM IN (SELECT CodInsumo FROM #Ins)
      AND CHARINDEX(',' + RTRIM(A.COD_ALMACEN) + ',', @Alm) > 0
    GROUP BY A.COD_ITEM;

    SELECT I.CodInsumo,
           Descripcion = ISNULL(RTRIM(L.DES_ITEM), ''),
           Unidad = ISNULL(RTRIM(L.COD_UNIMED), ''),
           Familia = ISNULL(RTRIM(L.COD_FAMITEM), ''),
           StockERP = CASE WHEN ISNULL(F.flg_trabaja_por_lotes, 'N') = 'S' THEN ISNULL(S2.Stock, 0) ELSE ISNULL(S1.Stock, 0) END,
           PrecioUltCompra = ISNULL(L.Pre_UltComp, 0),
           Moneda = ISNULL(RTRIM(L.Cod_MonUltComp), '')
    FROM #Ins I
    LEFT JOIN dbo.LG_ITEM L ON L.COD_ITEM = I.CodInsumo
    LEFT JOIN dbo.LG_FAMITE F ON F.COD_FAMITEM = L.COD_FAMITEM
    LEFT JOIN #S1 S1 ON S1.COD_ITEM = I.CodInsumo
    LEFT JOIN #S2 S2 ON S2.COD_ITEM = I.CodInsumo
    ORDER BY I.CodInsumo;
END
GO

-- 6. CONSUMO REAL (kg, valorizado, g/prenda) -------------------------------------------------
IF OBJECT_ID('dbo.LOG_SP_ConsumoReal', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_ConsumoReal AS BEGIN SET NOCOUNT ON; END');
GO
ALTER PROCEDURE dbo.LOG_SP_ConsumoReal
    @Desde DATETIME,
    @Hasta DATETIME   -- exclusivo
AS
BEGIN
    SET NOCOUNT ON;

    -- 1) Por mes e insumo (consumos vigentes; los anulados no cuentan)
    SELECT Mes = CONVERT(VARCHAR(7), OD.FechaRegistro, 120),
           OD.CodInsumo,
           Descripcion = ISNULL(RTRIM(L.DES_ITEM), OD.CodInsumo),
           KgProduccion = SUM(CASE WHEN OD.TipoOperacion = 'Consumo' THEN OD.Cantidad ELSE 0 END) / 1000.0,
           KgDesarrollo = SUM(CASE WHEN OD.TipoOperacion = 'Consumo Desarrollo' THEN OD.Cantidad ELSE 0 END) / 1000.0,
           PrecioUltCompra = MAX(ISNULL(L.Pre_UltComp, 0)),
           Moneda = MAX(ISNULL(RTRIM(L.Cod_MonUltComp), ''))
    FROM dbo.LIQ_OperacionesDetalle OD
    LEFT JOIN dbo.LG_ITEM L ON L.COD_ITEM = OD.CodInsumo
    WHERE OD.TipoOperacion IN ('Consumo', 'Consumo Desarrollo')
      AND OD.FechaRegistro >= @Desde AND OD.FechaRegistro < @Hasta
    GROUP BY CONVERT(VARCHAR(7), OD.FechaRegistro, 120), OD.CodInsumo, L.DES_ITEM
    ORDER BY 1, 2;

    -- Formulas terminadas con consumos en el periodo (base para g/prenda)
    SELECT X.IdFormula, X.Tec, X.Cliente, X.Prendas, X.G
    INTO #FP
    FROM (
        SELECT F.IdFormula, Tec = LTRIM(RTRIM(ISNULL(F.Tecnica, ''))), Cliente = LTRIM(RTRIM(ISNULL(F.Cliente, ''))),
               Prendas = CASE WHEN LTRIM(RTRIM(ISNULL(F.Prendas, ''))) <> '' AND LTRIM(RTRIM(F.Prendas)) NOT LIKE '%[^0-9]%'
                              THEN CAST(LTRIM(RTRIM(F.Prendas)) AS DECIMAL(18,2)) END,
               G = C.G
        FROM dbo.LIQ_Formulas F
        INNER JOIN (SELECT IdFormula, G = SUM(Cantidad) FROM dbo.LIQ_OperacionesDetalle
                    WHERE TipoOperacion = 'Consumo' AND IdFormula IS NOT NULL
                      AND FechaRegistro >= @Desde AND FechaRegistro < @Hasta
                    GROUP BY IdFormula) C ON C.IdFormula = F.IdFormula
        WHERE F.Eliminado = 0 AND F.Estado = 'Terminado'
    ) X
    WHERE X.Prendas > 0;

    -- 2) g/prenda por tecnica
    SELECT Tecnica = Tec, Formulas = COUNT(*), Prendas = SUM(Prendas), Kg = SUM(G) / 1000.0, GramosPorPrenda = SUM(G) / SUM(Prendas)
    FROM #FP GROUP BY Tec ORDER BY COUNT(*) DESC;

    -- 3) g/prenda por cliente
    SELECT Cliente, Formulas = COUNT(*), Prendas = SUM(Prendas), Kg = SUM(G) / 1000.0, GramosPorPrenda = SUM(G) / SUM(Prendas)
    FROM #FP GROUP BY Cliente ORDER BY SUM(G) DESC;
END
GO

-- 7. RECETA VS FORMULA ----------------------------------------------------------------------
IF OBJECT_ID('dbo.LOG_SP_RecetaVsFormula', 'P') IS NULL
    EXEC('CREATE PROCEDURE dbo.LOG_SP_RecetaVsFormula AS BEGIN SET NOCOUNT ON; END');
GO
-- Empareja cada formula con la ultima receta activa: por Item + Combo normalizado y, si no hay,
-- por Estilo Propio + Combo normalizado. Compara la composicion (% de cada insumo en la mezcla
-- total de la formula/receta).
ALTER PROCEDURE dbo.LOG_SP_RecetaVsFormula
    @Desde DATETIME,
    @Hasta DATETIME   -- exclusivo (sobre la fecha de creacion de la formula)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT F.IdFormula, F.NP, F.Cliente, F.EstiloPropio, F.Item, F.Combo, F.Tecnica, F.FechaCreacion,
           ItemN = UPPER(LTRIM(RTRIM(ISNULL(F.Item, '')))),
           EstN = UPPER(LTRIM(RTRIM(ISNULL(F.EstiloPropio, '')))),
           ComboN = UPPER(REPLACE(REPLACE(REPLACE(ISNULL(F.Combo, ''), ' ', ''), '-', ''), '''', '')),
           IdRecetas = CAST(NULL AS INT), Criterio = CAST('' AS VARCHAR(30))
    INTO #F
    FROM dbo.LIQ_Formulas F
    WHERE F.Eliminado = 0 AND F.FechaCreacion >= @Desde AND F.FechaCreacion < @Hasta;

    SELECT R.IdRecetas,
           ItemN = UPPER(LTRIM(RTRIM(ISNULL(R.Item, '')))),
           EstN = UPPER(LTRIM(RTRIM(ISNULL(R.EstiloPropio, '')))),
           ComboN = UPPER(REPLACE(REPLACE(REPLACE(ISNULL(R.Combo, ''), ' ', ''), '-', ''), '''', ''))
    INTO #R
    FROM dbo.AGR_Recetas R
    WHERE R.intEstado = 1;

    UPDATE F SET IdRecetas = X.IdRecetas, Criterio = 'Item + Combo'
    FROM #F F
    INNER JOIN (SELECT ItemN, ComboN, IdRecetas = MAX(IdRecetas) FROM #R WHERE ItemN <> '' GROUP BY ItemN, ComboN) X
        ON X.ItemN = F.ItemN AND X.ComboN = F.ComboN;

    UPDATE F SET IdRecetas = X.IdRecetas, Criterio = 'Estilo + Combo'
    FROM #F F
    INNER JOIN (SELECT EstN, ComboN, IdRecetas = MAX(IdRecetas) FROM #R WHERE EstN <> '' GROUP BY EstN, ComboN) X
        ON X.EstN = F.EstN AND X.ComboN = F.ComboN
    WHERE F.IdRecetas IS NULL;

    -- 1) Indicadores
    SELECT TotalFormulas = (SELECT COUNT(*) FROM #F),
           FormulasConReceta = (SELECT COUNT(*) FROM #F WHERE IdRecetas IS NOT NULL),
           TotalRecetas = (SELECT COUNT(*) FROM dbo.AGR_Recetas WHERE intEstado = 1 AND FechaRegistro >= @Desde AND FechaRegistro < @Hasta),
           RecetasConFormula = (SELECT COUNT(DISTINCT IdRecetas) FROM #F WHERE IdRecetas IN
                                   (SELECT IdRecetas FROM dbo.AGR_Recetas WHERE intEstado = 1 AND FechaRegistro >= @Desde AND FechaRegistro < @Hasta));

    -- Composicion de formula y receta (% sobre la mezcla total)
    SELECT FI.IdFormula, Cod = FI.CodigoInsumo, Cant = SUM(FI.Cantidad), Descr = MAX(FI.Descripcion)
    INTO #CF
    FROM (SELECT C.IdFormula, I.CodigoInsumo, I.Cantidad, I.Descripcion
          FROM dbo.LIQ_FormulaColores C INNER JOIN dbo.LIQ_FormulaInsumos I ON I.IdFormulaColor = C.IdFormulaColor
          WHERE C.IdFormula IN (SELECT IdFormula FROM #F WHERE IdRecetas IS NOT NULL) AND I.Cantidad > 0) FI
    GROUP BY FI.IdFormula, FI.CodigoInsumo;

    SELECT RI.IdRecetas, Cod = RI.CodigoInsumo, Cant = SUM(RI.Cantidad), Descr = MAX(RI.Descripcion)
    INTO #CR
    FROM (SELECT C.IdRecetas, I.CodigoInsumo, I.Cantidad, I.Descripcion
          FROM dbo.AGR_Colores C INNER JOIN dbo.AGR_Insumos I ON I.IdColor = C.IdColor
          WHERE C.IdRecetas IN (SELECT IdRecetas FROM #F WHERE IdRecetas IS NOT NULL) AND I.Cantidad > 0) RI
    GROUP BY RI.IdRecetas, RI.CodigoInsumo;

    SELECT IdFormula, T = SUM(Cant) INTO #CFT FROM #CF GROUP BY IdFormula;
    SELECT IdRecetas, T = SUM(Cant) INTO #CRT FROM #CR GROUP BY IdRecetas;

    -- 2) Detalle por par e insumo
    SELECT F.IdFormula, F.NP, F.Cliente, F.EstiloPropio, F.Item, F.Combo, F.Tecnica, F.FechaCreacion, F.IdRecetas, F.Criterio,
           CodInsumo = ISNULL(CF.Cod, CR.Cod),
           Descripcion = ISNULL(CF.Descr, CR.Descr),
           PctFormula = CASE WHEN CF.Cod IS NULL THEN 0 ELSE 100.0 * CF.Cant / NULLIF(FT.T, 0) END,
           PctReceta = CASE WHEN CR.Cod IS NULL THEN 0 ELSE 100.0 * CR.Cant / NULLIF(RT.T, 0) END,
           EnFormula = CAST(CASE WHEN CF.Cod IS NULL THEN 0 ELSE 1 END AS BIT),
           EnReceta = CAST(CASE WHEN CR.Cod IS NULL THEN 0 ELSE 1 END AS BIT)
    FROM #F F
    INNER JOIN #CFT FT ON FT.IdFormula = F.IdFormula
    INNER JOIN #CRT RT ON RT.IdRecetas = F.IdRecetas
    INNER JOIN (
        SELECT DISTINCT P.IdFormula, P.IdRecetas, X.Cod
        FROM #F P
        INNER JOIN (SELECT IdFormula, IdRecetas = NULL, Cod FROM #CF
                    UNION ALL SELECT NULL, IdRecetas, Cod FROM #CR) X
            ON X.IdFormula = P.IdFormula OR X.IdRecetas = P.IdRecetas
        WHERE P.IdRecetas IS NOT NULL
    ) K ON K.IdFormula = F.IdFormula
    LEFT JOIN #CF CF ON CF.IdFormula = F.IdFormula AND CF.Cod = K.Cod
    LEFT JOIN #CR CR ON CR.IdRecetas = F.IdRecetas AND CR.Cod = K.Cod
    ORDER BY F.FechaCreacion DESC, F.IdFormula, ISNULL(CF.Cod, CR.Cod);
END
GO
