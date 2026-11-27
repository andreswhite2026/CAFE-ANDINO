-- ============================================================================
-- PARTE 1: ENTORNO (Días 1 y 2) - PLATAFORMA DE DATOS CAFÉ ANDINO
-- ============================================================================

-- 1. Crear Base de Datos y Esquemas
CREATE DATABASE IF NOT EXISTS CAFE_ANDINO;
USE DATABASE CAFE_ANDINO;

CREATE SCHEMA IF NOT EXISTS RAW 
    COMMENT = 'Datos crudos tal como llegan desde las fuentes';

CREATE SCHEMA IF NOT EXISTS STAGING 
    COMMENT = 'Datos limpios, normalizados y transformados';

CREATE SCHEMA IF NOT EXISTS ANALYTICS 
    COMMENT = 'Modelos dimensionales y datos listos para reportes y BI';

-- 2. Crear Virtual Warehouses
-- WH_CARGA: Dedicado a ingestión, tareas de Snowpipe, Streams y transformaciones pesadas
CREATE WAREHOUSE IF NOT EXISTS WH_CARGA
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Warehouse exclusivo para cargas y pipelines ELT';

-- WH_CONSULTA: Dedicado a analistas de negocio, consultas de usuarios y herramientas de visualización
CREATE WAREHOUSE IF NOT EXISTS WH_CONSULTA
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Warehouse exclusivo para consultas de usuarios y dashboards';

-- ============================================================================
-- 3. RESPUESTA ESCRITA OBLIGATORIA (Máximo 5 líneas)
-- ============================================================================
/*
RESPUESTA TEÓRICA - PARTE 1, PUNTO 3:
Se separan en WH_CARGA y WH_CONSULTA para aislar cargas y evitar contención de 
recursos: una ingesta pesada jamás ralentizará las consultas analíticas de los usuarios. 
En Snowflake, el cómputo se cobra por segundo de warehouse activo según su tamaño en 
créditos, mientras que el almacenamiento se factura por los Terabytes promedio mensuales 
de datos comprimidos en micro-particiones, Time Travel y Fail-safe.
*/
