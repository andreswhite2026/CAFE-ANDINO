-- ============================================================================
-- PARTE 3: PEDIDOS EN JSON Y CARGA CONTINUA (Días 6 y 7)
-- ============================================================================
USE DATABASE CAFE_ANDINO;
USE WAREHOUSE WH_CARGA;

-- 1. Crear RAW.PEDIDOS con columna VARIANT
CREATE OR REPLACE TABLE RAW.PEDIDOS (
    pedido_raw     VARIANT,
    archivo_origen VARCHAR(255),
    fecha_carga    TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Formato de archivo JSON
CREATE OR REPLACE FILE FORMAT RAW.FF_JSON
    TYPE = 'JSON'
    STRIP_OUTER_ARRAY = FALSE;

-- 2. Stage interno para pedidos y carga de pedidos_1.json
CREATE OR REPLACE STAGE RAW.STAGE_PEDIDOS
    FILE_FORMAT = RAW.FF_JSON;

-- PUT file://.../pedidos_1.json @RAW.STAGE_PEDIDOS AUTO_COMPRESS=FALSE;

COPY INTO RAW.PEDIDOS (pedido_raw, archivo_origen, fecha_carga)
FROM (
    SELECT 
        $1,
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()
    FROM @RAW.STAGE_PEDIDOS/pedidos_1.json
)
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_JSON');

-- 3. Crear STAGING.PEDIDOS_DETALLE y STAGING.PEDIDOS_SIN_ITEMS
CREATE OR REPLACE TABLE STAGING.PEDIDOS_DETALLE (
    pedido_id   NUMBER(38,0),
    fecha       DATE,
    id_cliente  NUMBER(38,0),
    ciudad      VARCHAR(50),
    producto    VARCHAR(100),
    cantidad    NUMBER(38,0),
    precio      NUMBER(12,2),
    total_linea NUMBER(12,2),
    fecha_carga TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE STAGING.PEDIDOS_SIN_ITEMS (
    pedido_id      NUMBER(38,0),
    fecha          DATE,
    id_cliente     NUMBER(38,0),
    ciudad         VARCHAR(50),
    motivo         VARCHAR(255),
    archivo_origen VARCHAR(255),
    fecha_carga    TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 4. Resolver las tres irregularidades de pedidos_1.json e insertar en STAGING:
-- - Pedido 102: cantidad viene como texto "3", se castea con TRY_TO_NUMBER().
-- - Pedido 103: no trae ciudad, se toma de RAW.CLIENTES cruzando por id_cliente.
-- - Pedido 104: items vacíos [], no genera detalle y se desvía a STAGING.PEDIDOS_SIN_ITEMS.

-- A) Insertar pedidos con items a STAGING.PEDIDOS_DETALLE
INSERT INTO STAGING.PEDIDOS_DETALLE (
    pedido_id, fecha, id_cliente, ciudad, producto, cantidad, precio, total_linea, fecha_carga
)
SELECT 
    p.pedido_raw:pedido_id::NUMBER AS pedido_id,
    p.pedido_raw:fecha::DATE AS fecha,
    p.pedido_raw:id_cliente::NUMBER AS id_cliente,
    -- Si la ciudad en el JSON viene nula o vacía, tomarla de RAW.CLIENTES
    COALESCE(
        NULLIF(p.pedido_raw:cliente.ciudad::VARCHAR, ''),
        c.ciudad
    ) AS ciudad,
    item.value:producto::VARCHAR AS producto,
    -- Casteo defensivo para cantidades numéricas o strings (ej. "3")
    TRY_TO_NUMBER(item.value:cantidad::VARCHAR) AS cantidad,
    item.value:precio::NUMBER(12,2) AS precio,
    (TRY_TO_NUMBER(item.value:cantidad::VARCHAR) * item.value:precio::NUMBER(12,2)) AS total_linea,
    CURRENT_TIMESTAMP()
FROM RAW.PEDIDOS p
LEFT JOIN RAW.CLIENTES c 
    ON p.pedido_raw:id_cliente::NUMBER = c.id_cliente,
LATERAL FLATTEN(input => p.pedido_raw:items) item
WHERE ARRAY_SIZE(p.pedido_raw:items) > 0;

-- B) Registrar pedidos sin items en STAGING.PEDIDOS_SIN_ITEMS (ej. pedido 104)
INSERT INTO STAGING.PEDIDOS_SIN_ITEMS (
    pedido_id, fecha, id_cliente, ciudad, motivo, archivo_origen, fecha_carga
)
SELECT 
    p.pedido_raw:pedido_id::NUMBER AS pedido_id,
    p.pedido_raw:fecha::DATE AS fecha,
    p.pedido_raw:id_cliente::NUMBER AS id_cliente,
    COALESCE(
        NULLIF(p.pedido_raw:cliente.ciudad::VARCHAR, ''),
        c.ciudad
    ) AS ciudad,
    'El pedido no contiene productos en su lista de items (items=[])' AS motivo,
    p.archivo_origen,
    CURRENT_TIMESTAMP()
FROM RAW.PEDIDOS p
LEFT JOIN RAW.CLIENTES c 
    ON p.pedido_raw:id_cliente::NUMBER = c.id_cliente
WHERE ARRAY_SIZE(p.pedido_raw:items) = 0 OR p.pedido_raw:items IS NULL;

-- Verificaciones de la Parte 3
SELECT * FROM STAGING.PEDIDOS_DETALLE ORDER BY pedido_id;
SELECT * FROM STAGING.PEDIDOS_SIN_ITEMS;

-- 5. Crear Stage nuevo y Snowpipe llamado PIPE_PEDIDOS para ingesta continua
CREATE OR REPLACE STAGE RAW.STAGE_SNOWPIPE_PEDIDOS
    FILE_FORMAT = RAW.FF_JSON;

-- PUT file://.../pedidos_2.json @RAW.STAGE_SNOWPIPE_PEDIDOS AUTO_COMPRESS=FALSE;

CREATE OR REPLACE PIPE RAW.PIPE_PEDIDOS
    AUTO_INGEST = FALSE
AS
COPY INTO RAW.PEDIDOS (pedido_raw, archivo_origen, fecha_carga)
FROM (
    SELECT 
        $1,
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()
    FROM @RAW.STAGE_SNOWPIPE_PEDIDOS
)
FILE_FORMAT = (FORMAT_NAME = 'RAW.FF_JSON');

-- En stages internos se ejecuta el refresh para procesar los archivos disponibles en el stage:
ALTER PIPE RAW.PIPE_PEDIDOS REFRESH;

-- 6. Consultar estado del pipe e historial de cargas
SELECT SYSTEM$PIPE_STATUS('RAW.PIPE_PEDIDOS');

SELECT * 
FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'RAW.PEDIDOS', 
    START_TIME => DATEADD(HOUR, -2, CURRENT_TIMESTAMP())
))
ORDER BY LAST_LOAD_TIME DESC;
