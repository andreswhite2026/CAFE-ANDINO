# Matriz de Tareas del Ejercicio Integrador (Partes 1 a 6)

| Parte | Tarea | Esfuerzo | Impacto | Quién la hace | Requiere Revisión Humana |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **P1** | Creación de base de datos, esquemas (`RAW`, `STAGING`, `ANALYTICS`) y warehouses | Bajo | Alto | Agente propone / Persona ejecuta | Sí (creación de infraestructura) |
| **P1** | Justificación teórica de warehouses y modelos de facturación | Bajo | Medio | Agente redacta / Persona valida | Sí |
| **P2** | Creación de tablas base `RAW.VENTAS` y `RAW.CLIENTES` | Bajo | Medio | Agente propone / Persona ejecuta | Sí |
| **P2** | Stages internos y File Formats CSV | Bajo | Medio | Agente propone / Persona ejecuta | Sí |
| **P2** | Validación y carga con omisión de errores en `ventas_1.csv` | Medio | Alto | Ambos (Agente analiza errores, Persona aprueba) | Sí |
| **P2** | Carga con deduplicación y casteo de fechas de `ventas_2.csv` | Medio | Alto | Ambos | Sí |
| **P2** | Carga de `ventas_3.csv` con imputación de precios históricos | Medio | Medio | Ambos | Sí |
| **P2** | Demostración de idempotencia en cargas sucesivas | Bajo | Alto | Agente propone query / Persona verifica | Sí |
| **P2** | Carga de `clientes.csv` | Bajo | Bajo | Agente propone / Persona ejecuta | Sí |
| **P3** | Creación de `RAW.PEDIDOS` con columna `VARIANT` | Bajo | Medio | Agente propone / Persona ejecuta | Sí |
| **P3** | Transformación con `FLATTEN` hacia `STAGING.PEDIDOS_DETALLE` | Alto | Alto | Ambos (Agente diseña JSON path, Persona prueba) | Sí |
| **P3** | Desvío de pedidos vacíos a `STAGING.PEDIDOS_SIN_ITEMS` | Medio | Medio | Ambos | Sí |
| **P3** | Configuración de Snowpipe `PIPE_PEDIDOS` y verificación | Medio | Alto | Agente propone DDL / Persona ejecuta | Sí |
| **P4** | Creación de Stream `RAW.STREAM_PEDIDOS` | Bajo | Alto | Agente propone / Persona ejecuta | Sí |
| **P4** | Configuración de Task `TASK_PEDIDOS_DETALLE` incremental | Alto | Alto | Ambos (Agente diseña MERGE, Persona aprueba) | Sí |
| **P4** | Creación de Dynamic Table `ANALYTICS.RESUMEN_DIARIO` | Medio | Alto | Agente propone DDL / Persona valida lag | Sí |
| **P4** | Validación con `pedidos_3.json` y suspensión de tareas | Medio | Medio | Agente formula queries / Persona ejecuta | Sí |
| **P5** | Generación de 5M filas en `VENTAS_HISTORICO` | Medio | Medio | Agente propone query generadora / Persona corre | Sí |
| **P5** | Medición de 4 estados de caché y comparación de sizing | Alto | Alto | Persona mide en Snowsight / Agente analiza | Sí |
| **P5** | Implementación de `CLUSTER BY (fecha)` y métricas de pruning | Alto | Alto | Ambos | Sí |
| **P5** | Análisis de las 3 consultas más lentas y propuestas de tuning | Medio | Alto | Agente propone / Persona revisa | Sí |
| **P6** | Jerarquía de roles (`R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA`) | Medio | Crítico | Agente propone / Persona aprueba | Sí (Seguridad crítica) |
| **P6** | Matriz de 3 acciones permitidas y 3 rechazadas por rol | Medio | Alto | Ambos | Sí |
| **P6** | Implementación de `MASKING POLICY` en columna de correo | Alto | Crítico | Agente propone / Persona aprueba | Sí |
| **P6** | Implementación de `ROW ACCESS POLICY` por ciudad | Alto | Crítico | Agente propone / Persona aprueba | Sí |
| **P6** | Auditoría y evaluación de edición (Standard vs Enterprise) | Medio | Alto | Agente audita vistas / Persona define | Sí |
