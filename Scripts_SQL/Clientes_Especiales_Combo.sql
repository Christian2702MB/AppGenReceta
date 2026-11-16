-- =========================================================================================
-- CLIENTES ESPECIALES PARA EL COMBO (Home/Visita, modo "Busqueda por Item")
--   El combo se llena por dos rutas:
--     Ruta 1: presentaciones del estilo propio en el ERP (ES_ESTPROPRE.DES_PRESENT).
--     Ruta 2 (respaldo): combinaciones de arte del item (LG_ITEMCOMB.DES_COMB).
--   Para los clientes de esta tabla (Activo = 1) NO se usa la ruta 2: si la ruta 1 no trae
--   nada, el combo queda vacio y el usuario lo escribe a mano.
--   Los demas clientes siguen exactamente igual que antes.
-- Clave: codigo de cliente del ERP (TG_CLIENTE.COD_CLIENTE / LG_ITEMTEMCLI.COD_CLIENTE).
-- Para agregar un cliente:   INSERT INTO dbo.AGR_ClientesEspecialesCombo (CodCliente, NombreCliente, Motivo, Usuario) VALUES ('99999', 'NOMBRE', 'motivo', 'usuario');
-- Para desactivarlo:         UPDATE dbo.AGR_ClientesEspecialesCombo SET Activo = 0 WHERE CodCliente = '99999';
-- Script idempotente. No modifica ni borra datos existentes. No contiene procedimientos.
-- Si la tabla no existe, el aplicativo se comporta como hasta ahora.
-- =========================================================================================

IF OBJECT_ID('dbo.AGR_ClientesEspecialesCombo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AGR_ClientesEspecialesCombo (
        CodCliente     VARCHAR(10)  NOT NULL CONSTRAINT PK_AGR_ClientesEspecialesCombo PRIMARY KEY,
        NombreCliente  VARCHAR(100) NULL,
        Motivo         VARCHAR(200) NULL,
        Activo         BIT          NOT NULL CONSTRAINT DF_AGR_ClientesEspecialesCombo_Activo DEFAULT 1,
        Usuario        VARCHAR(100) NULL,
        FechaRegistro  DATETIME     NOT NULL CONSTRAINT DF_AGR_ClientesEspecialesCombo_Fecha DEFAULT GETDATE()
    );
END
GO

-- Datos iniciales (cada cliente se agrega solo si aun no esta en la tabla).
-- Nota: la base esta en compatibilidad 80, por eso se usa UNION ALL y no VALUES con varias filas.
--   10734 VINEYARD VINES (caso estilo B4488 sin presentacion en el ERP)
--   10425 TOMMY BAHAMA, 10277 LIFE IS GOOD, 10783 ROLLER RABBIT, 10785 SUN DAY RED (solicitados 02/11/2026)
--   10395 TOMMY BAHAMA DENIM, 10786 TOMMY BAHAMA WOMENS, 10207 TOMMY BAHAMAS (variantes, solicitadas 02/11/2026)
IF OBJECT_ID('dbo.AGR_ClientesEspecialesCombo', 'U') IS NOT NULL
BEGIN
    INSERT INTO dbo.AGR_ClientesEspecialesCombo (CodCliente, NombreCliente, Motivo, Usuario)
    SELECT S.CodCliente,
           ISNULL((SELECT TOP 1 LTRIM(RTRIM(C.nom_cliente)) FROM dbo.tg_cliente C WHERE LTRIM(RTRIM(C.COD_CLIENTE)) = S.CodCliente), S.NombreRef),
           'Sin respaldo de combinaciones de arte: el combo se escribe a mano si el estilo no tiene presentacion en el ERP',
           'cmendez'
    FROM (
        SELECT '10734' AS CodCliente, 'VINEYARD VINES' AS NombreRef
        UNION ALL SELECT '10425', 'TOMMY BAHAMA'
        UNION ALL SELECT '10277', 'LIFE IS GOOD'
        UNION ALL SELECT '10783', 'ROLLER RABBIT'
        UNION ALL SELECT '10785', 'SUN DAY RED'
        UNION ALL SELECT '10395', 'TOMMY BAHAMA DENIM'
        UNION ALL SELECT '10786', 'TOMMY BAHAMA WOMENS'
        UNION ALL SELECT '10207', 'TOMMY BAHAMAS'
    ) S
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AGR_ClientesEspecialesCombo E WHERE E.CodCliente = S.CodCliente);
END
GO
