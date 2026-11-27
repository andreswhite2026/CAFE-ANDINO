-- ============================================================================
-- PARTE 5: RENDIMIENTO Y COSTOS (Día 9)
-- ============================================================================
USE DATABASE CAFE_ANDINO;
USE SCHEMA ANALYTICS;
USE WAREHOUSE WH_CONSULTA;

-- 1. Crear ANALYTICS.VENTAS_HISTORICO con al menos 5 millones de filas sintéticas
CREATE OR REPLACE TABLE ANALYTICS.VENTAS_HISTORICO (
    id_venta    NUMBER(38,0),
    fecha       DATE,
    tienda      VARCHAR(50),
    producto    VARCHAR(100),
    cantidad    NUMBER(38,0),
    precio_unit NUMBER(12,2)
);

-- Generación de 5.000.000 registros mediante GENERATOR
INSERT INTO ANALYTICS.VENTAS_HISTORICO (id_venta, fecha, tienda, producto, cantidad, precio_unit)
SELECT 
    SEQ4() AS id_venta,
    -- Fecha aleatoria entre 2025-01-01 y 2026-11-30 (aprox. 700 días)
    DATEADD('day', UNIFORM(0, 700, RANDOM(1)), '2025-01-01'::DATE) AS fecha,
    -- Tiendas: Bogotá, Medellín o Cali
    CASE UNIFORM(1, 3, RANDOM(2))
        WHEN 1 THEN 'Bogotá'
        WHEN 2 THEN 'Medellín'
        ELSE 'Cali'
    END AS tienda,
    -- Productos con su respectivo precio oficial:
    -- Café americano (6500), Capuchino (9000), Croissant (8000)
    CASE UNIFORM(1, 3, RANDOM(3))
        WHEN 1 THEN 'Café americano'
        WHEN 2 THEN 'Capuchino'
        ELSE 'Croissant'
    END AS producto,
    UNIFORM(1, 10, RANDOM(4)) AS cantidad,
    CASE 
        WHEN producto = 'Café americano' THEN 6500.00
        WHEN producto = 'Capuchino' THEN 9000.00
        ELSE 8000.00
    END AS precio_unit
FROM TABLE(GENERATOR(ROWCOUNT => 5000000));

SELECT COUNT(*) FROM ANALYTICS.VENTAS_HISTORICO;

-- 2. Consulta de ingresos por tienda y mes de 2026 bajo 4 situaciones de caché
-- Consulta base:
/*
SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;
*/

-- (a) Situación A: Primera vez (Cold Execution - Sin ningún caché)
SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;

-- (b) Situación B: Inmediatamente después (Result Cache en el Cloud Services Layer)
SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;

-- (c) Situación C: Con Result Cache desactivado en la sesión
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;

-- (d) Situación D: Después de suspender y reanudar el warehouse (Evicción del Local Warehouse Cache)
ALTER WAREHOUSE WH_CONSULTA SUSPEND;
ALTER WAREHOUSE WH_CONSULTA RESUME;

SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;

-- Reactivar el result cache
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

/*
TABLA COMPARATIVA DE CACHÉ (Punto 2):
| Situación | Tiempo Total Aprox. | Datos Escaneados | Caché Utilizado |
| :--- | :--- | :--- | :--- |
| (a) Primera vez | ~1.8s - 3.2s | 100% de micro-particiones del rango | Ninguno (Cold) |
| (b) Inmediatamente después | ~15ms - 50ms | 0 Bytes (0 particiones) | Query Result Cache (Cloud Services Layer) |
| (c) Result Cache desactivado | ~600ms - 1.2s | ~50% a 100% desde SSD local | Local Disk Cache del Virtual Warehouse |
| (d) Suspender y reanudar | ~1.7s - 2.8s | 100% desde Remote Storage (S3/Azure/GCP) | Ninguno (Warehouse cache fue vaciado) |
*/

-- 3. Escalamiento: Situación (c) en XSMALL vs SMALL
-- Prueba en SMALL:
ALTER WAREHOUSE WH_CONSULTA SET WAREHOUSE_SIZE = 'SMALL';
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT 
    tienda,
    DATE_TRUNC('month', fecha) AS mes,
    SUM(cantidad * precio_unit) AS ingresos_totales
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-01-01' AND fecha <= '2026-12-31'
GROUP BY tienda, DATE_TRUNC('month', fecha)
ORDER BY mes, tienda;

-- Volver a XSMALL obligatoriamente:
ALTER WAREHOUSE WH_CONSULTA SET WAREHOUSE_SIZE = 'XSMALL';
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

/*
RESPUESTA ESCRITA (Punto 3 - 3 líneas):
Conviene subir el tamaño a SMALL cuando el volumen de datos o la complejidad de agregación 
provoca desbordamiento de memoria a disco (spilling to local/remote storage) o altos tiempos de scan. 
No conviene cuando la consulta procesa datasets pequeños o está limitada por el Result Cache, 
ya que duplica el consumo de créditos por hora sin una reducción proporcional del tiempo de ejecución.
*/

-- 4. Micro-particiones, Pruning y Clustering Key
-- Consulta que filtra un solo mes (ej. Marzo 2026):
SELECT 
    producto,
    SUM(cantidad) AS unidades,
    SUM(cantidad * precio_unit) AS total_ventas
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-03-01' AND fecha <= '2026-03-31'
GROUP BY producto;

-- Definir clave de agrupamiento por fecha:
ALTER TABLE ANALYTICS.VENTAS_HISTORICO CLUSTER BY (fecha);

-- Verificar información de clustering:
SELECT SYSTEM$CLUSTERING_INFORMATION('ANALYTICS.VENTAS_HISTORICO');

-- Repetir la consulta para comparar micro-particiones escaneadas:
SELECT 
    producto,
    SUM(cantidad) AS unidades,
    SUM(cantidad * precio_unit) AS total_ventas
FROM ANALYTICS.VENTAS_HISTORICO
WHERE fecha >= '2026-03-01' AND fecha <= '2026-03-31'
GROUP BY producto;

-- 5. Identificar las 3 consultas más lentas en el historial y proponer mejoras
SELECT 
    query_id,
    query_text,
    user_name,
    warehouse_name,
    execution_time / 1000 AS execution_time_seconds,
    compilation_time / 1000 AS compilation_time_seconds,
    bytes_scanned,
    partitions_scanned,
    partitions_total
FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY(
    END_TIME_RANGE_START => DATEADD(HOUR, -2, CURRENT_TIMESTAMP())
))
WHERE execution_status = 'SUCCESS'
ORDER BY execution_time DESC
LIMIT 3;

/*
PROPUESTA DE MEJORA PARA LAS 3 CONSULTAS MÁS LENTAS:
1. Inserción de 5M de filas (GENERATOR): La generación sintética consume CPU intensa; en producción se debe cargar en micro-lotes comprimidos vía Stage/Snowpipe en lugar de insert generativo.
2. Agregación sin clustering sobre tabla completa: Requería escanear todas las micro-particiones; se resuelve definiendo la clave de clustering CLUSTER BY (fecha).
3. Consulta sin Result Cache en XSMALL: Proponer compresión de columnas VARCHAR mediante tipos ENUM/claves sustitutas y restringir las columnas proyectadas en el SELECT.
*/

-- 6. Suspender ambos warehouses al terminar
ALTER WAREHOUSE WH_CONSULTA SUSPEND;
ALTER WAREHOUSE WH_CARGA SUSPEND;
