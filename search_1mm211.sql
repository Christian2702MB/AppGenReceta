SET NOCOUNT ON;
DECLARE @TableName NVARCHAR(256), @ColumnName NVARCHAR(256);
DECLARE @SQL NVARCHAR(MAX);
DECLARE @Results TABLE (TableName NVARCHAR(256), ColumnName NVARCHAR(256), MatchValue NVARCHAR(MAX));

DECLARE col_cursor CURSOR FOR
SELECT t.name, c.name
FROM sys.tables t
JOIN sys.columns c ON t.object_id = c.object_id
JOIN sys.types ty ON c.user_type_id = ty.user_type_id
WHERE ty.name IN ('varchar', 'nvarchar', 'char', 'nchar')
  AND t.is_ms_shipped = 0
  AND t.name NOT IN ('AGR_Recetas', 'AGR_RecetasEliminadas');

OPEN col_cursor;
FETCH NEXT FROM col_cursor INTO @TableName, @ColumnName;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @SQL = 'IF EXISTS (SELECT 1 FROM [' + @TableName + '] (NOLOCK) WHERE [' + @ColumnName + '] LIKE ''%1MM211%'') ' +
               'SELECT ''' + @TableName + ''', ''' + @ColumnName + ''', CAST([' + @ColumnName + '] AS NVARCHAR(MAX)) ' +
               'FROM [' + @TableName + '] (NOLOCK) WHERE [' + @ColumnName + '] LIKE ''%1MM211%''';
    
    BEGIN TRY
        INSERT INTO @Results (TableName, ColumnName, MatchValue)
        EXEC sp_executesql @SQL;
    END TRY
    BEGIN CATCH
        -- Ignore errors
    END CATCH

    FETCH NEXT FROM col_cursor INTO @TableName, @ColumnName;
END

CLOSE col_cursor;
DEALLOCATE col_cursor;

SELECT DISTINCT TableName, ColumnName FROM @Results;
