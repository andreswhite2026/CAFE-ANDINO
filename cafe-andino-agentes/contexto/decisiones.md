# Registro de Decisiones de Arquitectura (Partes 1 a 6)

## Decisión 1 (Parte 1 - Infraestructura de Cómputo)
- **Separación de Warehouses:** Se crearon dos warehouses separados: `WH_CARGA` (para transformaciones y tareas pesadas) y `WH_CONSULTA` (para analistas y dashboards de usuarios). 
- **Justificación:** Aislar cargas evita la contención de recursos. El cobro de cómputo se basa en los segundos de ejecución del warehouse activo, mientras que el almacenamiento se factura por los terabytes mensuales almacenados en micro-particiones de Snowflake. Se definió auto-suspend a los 60 segundos para minimizar créditos ociosos.

## Decisión 2 (Parte 2 - Resiliencia e Idempotencia en Cargas por Lotes)
- **Manejo de Errores y Calidad:** Para `ventas_1.csv` se utilizó `VALIDATION_MODE = 'RETURN_ERRORS'` para aislar el error tipográfico (`"dos"` en cantidad) sin detener la operación, seguido de `ON_ERROR = 'CONTINUE'`.
- **Deduplicación:** Para `ventas_2.csv` y cargas posteriores, se implementó una tabla intermedia de staging con `MERGE INTO RAW.VENTAS` basada en `id_venta` para garantizar idempotencia: las filas repetidas no se insertan, las fechas con formato local (`05/11/2026`) se normalizan con `TRY_TO_DATE()`, y las ventas sin precio (`ventas_3.csv`) se autocompletan mediante una subconsulta al histórico previo.

## Decisión 3 (Parte 3 - Ingesta Semi-Estructurada)
- **Modelado JSON:** Se preserva el archivo crudo original en `RAW.PEDIDOS` con tipo `VARIANT`, `METADATA$FILENAME` y `CURRENT_TIMESTAMP()`.
- **Aplanamiento:** Se utiliza `LATERAL FLATTEN(input => raw_json:items)` en `STAGING.PEDIDOS_DETALLE`. 
- **Anomalías:** Si la cantidad viene en texto (`"3"`), se castea con `TRY_TO_NUMBER()`. Si el JSON no tiene ciudad, se hace `LEFT JOIN` con `RAW.CLIENTES`. Si el array de items viene vacío (`pedido 104`), se registra en `STAGING.PEDIDOS_SIN_ITEMS`.

## Decisión 4 (Parte 4 - Procesamiento Incremental y Dynamic Tables)
- **CDC:** Stream `RAW.STREAM_PEDIDOS` sobre `RAW.PEDIDOS`.
- **Task con Condición:** `TASK_PEDIDOS_DETALLE` corre cada 5 minutos bajo la cláusula `WHEN SYSTEM$STREAM_HAS_DATA('RAW.STREAM_PEDIDOS')` para no consumir créditos si no hay nuevos eventos.
- **Dynamic Table:** `ANALYTICS.RESUMEN_DIARIO` se define con `TARGET_LAG = '10 MINUTES'`. Justificación: Proporciona balance óptimo entre frescura para toma de decisiones y control de costos de computación continua.

## Decisión 5 (Parte 5 - Rendimiento a Gran Escala)
- **Datos Masivos:** Generación de 5.000.000 de filas en `ANALYTICS.VENTAS_HISTORICO` usando funciones de Snowflake (`SEQ4()`, `UNIFORM()`).
- **Particionamiento y Clustering:** Se estableció `CLUSTER BY (fecha)` ya que las consultas analíticas filtran por rangos mensuales, logrando reducir el escaneo de micro-particiones de forma drástica.
- **Política de Warehouses:** XSMALL es suficiente para consultas bien podadas por micro-particiones; SMALL solo se justifica si la agregación genera *spilling* a disco local.

## Decisión 6 (Parte 6 - Gobernanza y Seguridad RBAC)
- **Principio de Menor Privilegio:** SYSADMIN gestiona los roles funcionales (`R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA`). Se aplicaron permisos futuros (`ON FUTURE TABLES IN SCHEMA`).
- **Privacidad:** `MASKING POLICY` para ocultar correos electrónicos a analistas y directores según su rol. `ROW ACCESS POLICY` para restringir a `R_ANALISIS` a ver únicamente clientes y transacciones de Bogotá.
- **Alternativa Standard:** Si la cuenta no cuenta con edición Enterprise, se documentó el reemplazo mediante `SECURE VIEW` con `CURRENT_ROLE()`.
