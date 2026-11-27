-- ============================================================================
-- PARTE 4: PROCESAMIENTO INCREMENTAL (Día 8)
-- ============================================================================
USE DATABASE CAFE_ANDINO;
USE WAREHOUSE WH_CARGA;

-- 1. Crear Stream sobre RAW.PEDIDOS para capturar pedidos nuevos
CREATE OR REPLACE STREAM RAW.STREAM_PEDIDOS 
ON TABLE RAW.PEDIDOS
APPEND_ONLY = TRUE
COMMENT = 'Stream CDC para capturar nuevas inserciones en RAW.PEDIDOS';

-- 2. Crear Tarea TASK_PEDIDOS_DETALLE que use WH_CARGA y corra cada 5 minutos
-- Se ejecuta solo cuando el stream contiene datos. Si llega un pedido_id existente, 
-- sus filas se actualizan/insertan (MERGE) para reemplazar los valores sin sumarse.
CREATE OR REPLACE TASK STAGING.TASK_PEDIDOS_DETALLE
    WAREHOUSE = WH_CARGA
    SCHEDULE = '5 MINUTE'
    WHEN SYSTEM$STREAM_HAS_DATA('RAW.STREAM_PEDIDOS')
AS
MERGE INTO STAGING.PEDIDOS_DETALLE AS tgt
USING (
    SELECT 
        s.pedido_raw:pedido_id::NUMBER AS pedido_id,
        s.pedido_raw:fecha::DATE AS fecha,
        s.pedido_raw:id_cliente::NUMBER AS id_cliente,
        COALESCE(
            NULLIF(s.pedido_raw:cliente.ciudad::VARCHAR, ''),
            c.ciudad
        ) AS ciudad,
        item.value:producto::VARCHAR AS producto,
        TRY_TO_NUMBER(item.value:cantidad::VARCHAR) AS cantidad,
        item.value:precio::NUMBER(12,2) AS precio,
        (TRY_TO_NUMBER(item.value:cantidad::VARCHAR) * item.value:precio::NUMBER(12,2)) AS total_linea
    FROM RAW.STREAM_PEDIDOS s
    LEFT JOIN RAW.CLIENTES c 
        ON s.pedido_raw:id_cliente::NUMBER = c.id_cliente,
    LATERAL FLATTEN(input => s.pedido_raw:items) item
    WHERE ARRAY_SIZE(s.pedido_raw:items) > 0
) AS src
ON tgt.pedido_id = src.pedido_id AND tgt.producto = src.producto
WHEN MATCHED THEN
    UPDATE SET 
        tgt.fecha = src.fecha,
        tgt.id_cliente = src.id_cliente,
        tgt.ciudad = src.ciudad,
        tgt.cantidad = src.cantidad,
        tgt.precio = src.precio,
        tgt.total_linea = src.total_linea,
        tgt.fecha_carga = CURRENT_TIMESTAMP()
WHEN NOT MATCHED THEN
    INSERT (pedido_id, fecha, id_cliente, ciudad, producto, cantidad, precio, total_linea, fecha_carga)
    VALUES (src.pedido_id, src.fecha, src.id_cliente, src.ciudad, src.producto, src.cantidad, src.precio, src.total_linea, CURRENT_TIMESTAMP());

-- Activar la tarea
ALTER TASK STAGING.TASK_PEDIDOS_DETALLE RESUME;

-- 4. Crear Tabla Dinámica ANALYTICS.RESUMEN_DIARIO
/*
JUSTIFICACIÓN DE RETRASO OBJETIVO (Punto 4 - Máximo 2 líneas):
Se establece un TARGET_LAG de '10 MINUTES' porque equilibra la frescura requerida 
por los tomadores de decisiones diarias con el control de costos de computación continua.
*/
CREATE OR REPLACE DYNAMIC TABLE ANALYTICS.RESUMEN_DIARIO
    TARGET_LAG = '10 MINUTES'
    WAREHOUSE = WH_CARGA
AS
SELECT 
    fecha,
    ciudad,
    producto,
    SUM(cantidad) AS unidades,
    SUM(total_linea) AS ingresos
FROM STAGING.PEDIDOS_DETALLE
GROUP BY fecha, ciudad, producto;

-- 5. Ingesta de pedidos_3.json y verificación incremental
ALTER PIPE RAW.PIPE_PEDIDOS REFRESH;

-- Ejecutar manualmente la tarea si no se desea esperar la ventana de 5 minutos:
EXECUTE TASK STAGING.TASK_PEDIDOS_DETALLE;

-- Forzar refresco de la tabla dinámica para demostración inmediata:
ALTER DYNAMIC TABLE ANALYTICS.RESUMEN_DIARIO REFRESH;

-- Demostrar que el pedido 107 aparece:
SELECT * FROM STAGING.PEDIDOS_DETALLE WHERE pedido_id = 107;

-- Demostrar que el pedido 102 tiene únicamente la cantidad corregida (4 en lugar de 3):
SELECT * FROM STAGING.PEDIDOS_DETALLE WHERE pedido_id = 102;

-- Demostrar que ANALYTICS.RESUMEN_DIARIO refleja los cambios:
SELECT * FROM ANALYTICS.RESUMEN_DIARIO ORDER BY fecha, ciudad, producto;

-- 6. Consultar historial de la tarea
SELECT * 
FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY(
    TASK_NAME => 'STAGING.TASK_PEDIDOS_DETALLE'
))
ORDER BY SCHEDULED_TIME DESC;

-- 7. Suspender la tarea y la tabla dinámica al terminar la prueba
ALTER TASK STAGING.TASK_PEDIDOS_DETALLE SUSPEND;
ALTER DYNAMIC TABLE ANALYTICS.RESUMEN_DIARIO SUSPEND;
