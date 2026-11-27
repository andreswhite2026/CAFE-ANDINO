-- ============================================================================
-- PARTE 2: CARGAS POR LOTES (Días 3, 4 y 5)
-- ============================================================================
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;
USE WAREHOUSE WH_CARGA;

-- 1. Crear Tablas RAW.VENTAS y RAW.CLIENTES
CREATE OR REPLACE TABLE RAW.VENTAS (
    id_venta       NUMBER(38,0),
    fecha          DATE,
    tienda         VARCHAR(50),
    producto       VARCHAR(100),
    cantidad       NUMBER(38,0),
    precio_unit    NUMBER(12,2),
    archivo_origen VARCHAR(255),
    fecha_carga    TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE RAW.CLIENTES (
    id_cliente     NUMBER(38,0),
    nombre         VARCHAR(150),
    correo         VARCHAR(150),
    ciudad         VARCHAR(50),
    nivel          VARCHAR(20),
    archivo_origen VARCHAR(255),
    fecha_carga    TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 2. Crear Formato de Archivo CSV y Stages Internos
CREATE OR REPLACE FILE FORMAT RAW.FF_CSV_COMAS
    TYPE = 'CSV'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('', 'NULL')
    EMPTY_FIELD_AS_NULL = TRUE
    DATE_FORMAT = 'YYYY-MM-DD';

CREATE OR REPLACE STAGE RAW.STAGE_VENTAS
    FILE_FORMAT = RAW.FF_CSV_COMAS;

CREATE OR REPLACE STAGE RAW.STAGE_CLIENTES
    FILE_FORMAT = RAW.FF_CSV_COMAS;

-- ----------------------------------------------------------------------------
-- NOTA OPERATIVA PARA SUBIR ARCHIVOS LOCALES:
-- Desde SnowSQL o script Python se ejecutan los comandos PUT:
-- PUT file://.../ventas_1.csv @RAW.STAGE_VENTAS AUTO_COMPRESS=FALSE;
-- PUT file://.../ventas_2.csv @RAW.STAGE_VENTAS AUTO_COMPRESS=FALSE;
-- PUT file://.../ventas_3.csv @RAW.STAGE_VENTAS AUTO_COMPRESS=FALSE;
-- PUT file://.../clientes.csv @RAW.STAGE_CLIENTES AUTO_COMPRESS=FALSE;
-- ----------------------------------------------------------------------------

-- 3. Validar ventas_1.csv sin cargarlo (Anotar fila que falla, columna y por qué)
/*
ANOTACIÓN DE VALIDACIÓN (Punto 3):
- Archivo: ventas_1.csv
- Fila con error: Fila 7 de datos (Línea 8 del archivo con header)
- Columna con error: cantidad
- Valor recibido: 'dos'
- Causa del error: La columna 'cantidad' espera un tipo numérico (INTEGER/NUMBER), 
  pero se envió la cadena literal de texto 'dos'.
*/
COPY INTO RAW.VENTAS
FROM @RAW.STAGE_VENTAS/ventas_1.csv
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_CSV_COMAS')
VALIDATION_MODE = 'RETURN_ERRORS';

-- 4. Cargar ventas_1.csv omitiendo las filas con error
-- Anotación: Se cargan 7 filas exitosas y se rechaza 1 fila (id_venta = 7).
COPY INTO RAW.VENTAS (id_venta, fecha, tienda, producto, cantidad, precio_unit, archivo_origen, fecha_carga)
FROM (
    SELECT 
        $1::NUMBER,
        $2::DATE,
        $3::VARCHAR,
        $4::VARCHAR,
        $5::NUMBER,
        $6::NUMBER(12,2),
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()
    FROM @RAW.STAGE_VENTAS/ventas_1.csv
)
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_CSV_COMAS')
ON_ERROR = 'CONTINUE';

-- Verificar carga de ventas_1
SELECT 'ventas_1' AS lote, COUNT(*) AS filas_cargadas FROM RAW.VENTAS;

-- 5. Subir y Cargar ventas_2.csv cumpliendo las condiciones:
-- - Venta 8 ya estaba cargada y no debe repetirse.
-- - Venta 7 estaba rechazada y aquí viene corregida, debe quedar una sola vez.
-- - Venta 11 trae fecha en formato DD/MM/YYYY y debe guardarse como 2026-11-05.
CREATE OR REPLACE TEMPORARY TABLE RAW.STG_VENTAS_2 (
    id_venta    VARCHAR(50),
    fecha_raw   VARCHAR(50),
    tienda      VARCHAR(50),
    producto    VARCHAR(100),
    cantidad    VARCHAR(50),
    precio_unit VARCHAR(50),
    archivo     VARCHAR(255)
);

COPY INTO RAW.STG_VENTAS_2
FROM (
    SELECT $1, $2, $3, $4, $5, $6, METADATA$FILENAME
    FROM @RAW.STAGE_VENTAS/ventas_2.csv
)
FILE_FORMAT = (TYPE = 'CSV', SKIP_HEADER = 1, FIELD_DELIMITER = ',');

MERGE INTO RAW.VENTAS AS tgt
USING (
    SELECT 
        id_venta::NUMBER AS id_venta,
        -- Manejar tanto formato YYYY-MM-DD como DD/MM/YYYY (ej. venta 11: 05/11/2026)
        COALESCE(
            TRY_TO_DATE(fecha_raw, 'YYYY-MM-DD'),
            TRY_TO_DATE(fecha_raw, 'DD/MM/YYYY')
        ) AS fecha,
        tienda,
        producto,
        cantidad::NUMBER AS cantidad,
        precio_unit::NUMBER(12,2) AS precio_unit,
        archivo AS archivo_origen
    FROM RAW.STG_VENTAS_2
) AS src
ON tgt.id_venta = src.id_venta
WHEN MATCHED THEN
    -- Si ya existía pero con datos viejos o erróneos (o re-intentos), actualiza
    UPDATE SET 
        tgt.fecha = src.fecha,
        tgt.tienda = src.tienda,
        tgt.producto = src.producto,
        tgt.cantidad = src.cantidad,
        tgt.precio_unit = src.precio_unit,
        tgt.archivo_origen = src.archivo_origen,
        tgt.fecha_carga = CURRENT_TIMESTAMP()
WHEN NOT MATCHED THEN
    -- Inserta las nuevas (como la venta 7 corregida, 9, 10, 11 normalizada, 12)
    INSERT (id_venta, fecha, tienda, producto, cantidad, precio_unit, archivo_origen, fecha_carga)
    VALUES (src.id_venta, src.fecha, src.tienda, src.producto, src.cantidad, src.precio_unit, src.archivo_origen, CURRENT_TIMESTAMP());

-- 6. Subir ventas_3.csv (no trae precio_unit) y completar el precio histórico del producto
CREATE OR REPLACE TEMPORARY TABLE RAW.STG_VENTAS_3 (
    id_venta    NUMBER,
    fecha       DATE,
    tienda      VARCHAR(50),
    producto    VARCHAR(100),
    cantidad    NUMBER,
    archivo     VARCHAR(255)
);

COPY INTO RAW.STG_VENTAS_3
FROM (
    SELECT $1::NUMBER, $2::DATE, $3::VARCHAR, $4::VARCHAR, $5::NUMBER, METADATA$FILENAME
    FROM @RAW.STAGE_VENTAS/ventas_3.csv
)
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_CSV_COMAS');

-- Catálogo de precios inferidos de las ventas ya cargadas
CREATE OR REPLACE TEMPORARY TABLE RAW.CATALOGO_PRECIOS AS
SELECT producto, MAX(precio_unit) AS precio_unit
FROM RAW.VENTAS
WHERE precio_unit IS NOT NULL
GROUP BY producto;

MERGE INTO RAW.VENTAS AS tgt
USING (
    SELECT 
        v.id_venta,
        v.fecha,
        v.tienda,
        v.producto,
        v.cantidad,
        p.precio_unit,
        v.archivo AS archivo_origen
    FROM RAW.STG_VENTAS_3 v
    LEFT JOIN RAW.CATALOGO_PRECIOS p ON v.producto = p.producto
) AS src
ON tgt.id_venta = src.id_venta
WHEN MATCHED THEN
    UPDATE SET 
        tgt.fecha = src.fecha,
        tgt.tienda = src.tienda,
        tgt.producto = src.producto,
        tgt.cantidad = src.cantidad,
        tgt.precio_unit = src.precio_unit,
        tgt.archivo_origen = src.archivo_origen
WHEN NOT MATCHED THEN
    INSERT (id_venta, fecha, tienda, producto, cantidad, precio_unit, archivo_origen, fecha_carga)
    VALUES (src.id_venta, src.fecha, src.tienda, src.producto, src.cantidad, src.precio_unit, src.archivo_origen, CURRENT_TIMESTAMP());

-- 7. Demostrar idempotencia: no se duplica ninguna fila (cada id_venta aparece una sola vez)
SELECT 
    id_venta, 
    COUNT(*) AS total_apariciones 
FROM RAW.VENTAS 
GROUP BY id_venta 
HAVING COUNT(*) > 1;
-- Retorna 0 registros duplicados.

-- Verificación completa de registros en RAW.VENTAS:
SELECT id_venta, fecha, tienda, producto, cantidad, precio_unit, archivo_origen 
FROM RAW.VENTAS 
ORDER BY id_venta;

-- 8. Cargar clientes.csv en RAW.CLIENTES
COPY INTO RAW.CLIENTES (id_cliente, nombre, correo, ciudad, nivel, archivo_origen, fecha_carga)
FROM (
    SELECT 
        $1::NUMBER,
        $2::VARCHAR,
        $3::VARCHAR,
        $4::VARCHAR,
        $5::VARCHAR,
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()
    FROM @RAW.STAGE_CLIENTES/clientes.csv
)
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_CSV_COMAS');

SELECT * FROM RAW.CLIENTES;
