# Glosario Técnico de Términos (Snowflake & Data Platform)

1. **Virtual Warehouse:** Clúster de cómputo independiente en Snowflake (tamaños XSMALL, SMALL, etc.) que ejecuta consultas y cargas sin competir por CPU o RAM con otros warehouses, cobrado por segundo con suspensión y reanudación automática.
2. **Micro-partición:** Unidad interna e inmutable de almacenamiento columnar en Snowflake (entre 50 MB y 500 MB comprimidos) donde se calcula automáticamente metadata como valores mínimos y máximos para el podado (*partition pruning*).
3. **Stage (Interno / Externo):** Ubicación de almacenamiento puente utilizada para cargar (`PUT`) y descargar (`GET`) archivos hacia o desde tablas de Snowflake.
4. **Snowpipe:** Servicio serverless de ingestión continua de datos que carga micro-lotes tan pronto como los archivos aterrizan en un stage, evitando la necesidad de un warehouse activo permanente.
5. **Stream (Change Data Capture - CDC):** Objeto de Snowflake que registra los cambios (inserciones, actualizaciones y eliminaciones) ocurridos en una tabla de origen para permitir su procesamiento incremental downstream.
6. **Task:** Objeto programado para ejecutar declaraciones SQL en un horario fijo o condicionado a la llegada de datos (`WHEN SYSTEM$STREAM_HAS_DATA()`).
7. **Dynamic Table:** Tabla declarativa basada en una consulta SQL cuyo contenido se actualiza automáticamente según un desfase de tiempo objetivo (*target lag*), orquestando pipelines continuos de forma declarativa.
8. **Dynamic Data Masking (Política de Enmascaramiento):** Función de seguridad a nivel de columna que utiliza expresiones condicionales para ofuscar selectivamente datos sensibles (como correos electrónicos) en tiempo de consulta según el rol del usuario.
9. **Row Access Policy (Política de Acceso por Fila):** Regla de seguridad a nivel de fila que filtra de manera transparente los registros visibles para un usuario o rol sin necesidad de duplicar tablas ni crear vistas manuales.
10. **Clustering Key:** Columna o conjunto de columnas elegidas para ordenar físicamente los datos en las micro-particiones, reduciendo drásticamente las particiones escaneadas en filtros por rangos o fechas.
