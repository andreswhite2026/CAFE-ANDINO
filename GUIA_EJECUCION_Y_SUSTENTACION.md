# Manual de Ejecución, Entrega y Sustentación en Vivo
## Plataforma de Datos de Café Andino (Ejercicio Integrador - Días 1 al 10)

Este manual contiene todo lo que necesitas para ejecutar, presentar y defender con éxito tu ejercicio integrador. Todo el trabajo técnico, scripts SQL, modelos de datos, fichas de agentes y pruebas de laboratorio han sido construidos y organizados en este repositorio.

---

## 1. Mapa de Archivos Generados en tu Repositorio

```text
ejercicio_integrador/
│
├── ventas_1.csv                 # Lote 1 con error tipográfico en fila 7 ("dos")
├── ventas_2.csv                 # Lote 2 con venta 8 repetida, venta 7 corregida, fecha DD/MM/YYYY
├── ventas_3.csv                 # Lote 3 sin precio unitario (para inferir del catálogo histórico)
├── clientes.csv                 # Maestro de clientes con correos y niveles
├── pedidos_1.json               # JSON con cantidad string, cliente sin ciudad y pedido vacío
├── pedidos_2.json               # JSON para probar ingestión continua con Snowpipe
├── pedidos_3.json               # JSON con pedido nuevo 107 y actualización del 102
│
├── sql/                         # Scripts SQL listos para correr en Snowflake
│   ├── 01_entorno.sql           # Parte 1: DB, esquemas y warehouses con justificación teórica
│   ├── 02_cargas_lotes.sql      # Parte 2: Stages, validación, cargas con MERGE e idempotencia
│   ├── 03_pedidos_json_snowpipe.sql # Parte 3: VARIANT, FLATTEN defensivo y Snowpipe
│   ├── 04_incremental_dynamic_tables.sql # Parte 4: Stream CDC, Task programada y Dynamic Table
│   ├── 05_rendimiento_costos.sql# Parte 5: 5M de filas sintéticas, 4 estados de caché, cluster key
│   └── 06_seguridad_rbac.sql    # Parte 6: Roles funcionales, Masking, Row Access y Secure Views
│
├── cafe-andino-agentes/         # Implementación completa de la Parte 7 (Agentización)
│   ├── AGENTS.md                # Directrices maestras y límites obligatorios
│   ├── matriz_tareas.md         # Matriz de esfuerzo, impacto y revisión humana
│   ├── pruebas_calidad.md       # Casos de prueba: Normal, Defectuoso y Ambiguo
│   ├── autonomia.md             # Niveles de autonomía y prueba de salto de límites
│   ├── bitacora_uso.md          # Registro histórico de consultas, propuestas y verificaciones
│   ├── contexto/
│   │   ├── negocio.md           # Modelo de negocio, catálogo de precios y tiendas
│   │   ├── glosario.md          # 10 términos técnicos de Snowflake
│   │   └── decisiones.md        # Decisiones de arquitectura tomadas en cada parte
│   └── agentes/
│       ├── agente_sql.md        # Ficha del agente especialista en SQL
│       ├── agente_calidad.md    # Ficha del auditor de datos
│       ├── agente_seguridad.md  # Ficha del oficial de gobernanza RBAC
│       ├── agente_rendimiento.md# Ficha del optimizador de cómputo y particiones
│       └── agente_coordinador.md# Ficha del orquestador y caso mixto complejo
│
├── ejecutar_snowflake.py        # Script opcional para correr todo automáticamente con Python
└── GUIA_EJECUCION_Y_SUSTENTACION.md # Este documento
```

---

## 2. Instrucciones para la Parte Humana (Paso a Paso en Snowflake)

Tienes dos métodos para ejecutar todo en tu cuenta de Snowflake. Puedes elegir el que más te guste:

### Método A: Ejecución desde la Interfaz Web de Snowflake (Snowsight) — *Recomendado para la sustentación*

1. **Inicia sesión en Snowsight** con tu usuario y rol `ACCOUNTADMIN`.
2. **Crear el Entorno:**
   - Abre un Worksheet en Snowsight.
   - Pega el contenido de `sql/01_entorno.sql` y ejecútalo (Ctrl + Enter o botón "Run").
3. **Cargar los Archivos a los Stages Internos:**
   - En Snowsight, en el menú lateral izquierdo ve a: **Data > Databases > CAFE_ANDINO > RAW > Stages**.
   - Haz clic en `STAGE_VENTAS` y presiona el botón **+ Files** en la esquina superior derecha. Sube `ventas_1.csv`, `ventas_2.csv` y `ventas_3.csv`.
   - Haz clic en `STAGE_CLIENTES` y sube `clientes.csv`.
   - Haz clic en `STAGE_PEDIDOS` y sube `pedidos_1.json`.
   - Haz clic en `STAGE_SNOWPIPE_PEDIDOS` y sube `pedidos_2.json` (y luego `pedidos_3.json` cuando estés en la Parte 4).
4. **Ejecutar secuencialmente los scripts:**
   - Corre `sql/02_cargas_lotes.sql`: valida el error `"dos"` de la fila 7, ejecuta las cargas y deduplicaciones.
   - Corre `sql/03_pedidos_json_snowpipe.sql`: aplana los JSON y prueba el Snowpipe.
   - Corre `sql/04_incremental_dynamic_tables.sql`: crea el Stream, activa la Task y prueba la Dynamic Table con `pedidos_3.json`.
   - Corre `sql/05_rendimiento_costos.sql`: genera los 5M de registros y corre las 4 pruebas de caché.
   - Corre `sql/06_seguridad_rbac.sql`: asigna roles y políticas de seguridad.

### Método B: Ejecución Automatizada con Python

Si prefieres que un script suba los archivos y ejecute todo de forma automatizada:
1. Abre tu terminal de PowerShell en esta carpeta.
2. Ejecuta:
   ```powershell
   python ejecutar_snowflake.py
   ```
3. El script te solicitará tu Account Identifier (ej. `xy12345.us-east-1`), tu usuario y tu contraseña. Subirá los archivos automáticamente con comandos `PUT` y correrá los scripts SQL en orden.

---

## 3. Guía de Respuestas Teóricas y Sustentación en Vivo

Si tu profesor o evaluador te pregunta en vivo, aquí tienes los fundamentos exactos que debes responder:

### Pregunta 1 (Parte 1): ¿Por qué se usan dos Virtual Warehouses separados y cómo se cobra en Snowflake?
> **Respuesta:**  
> Se usan dos warehouses (`WH_CARGA` y `WH_CONSULTA`) para **aislar cargas de trabajo**. Las transformaciones pesadas, streams y cargas batch pueden consumir el 100% de los nodos de cómputo; al tener un warehouse separado para consultas, los analistas y la gerencia jamás experimentarán lentitud en sus dashboards.  
> **Facturación:**  
> - **Cómputo:** Se cobra por **segundo** que el warehouse permanece activo (con un mínimo de 60 segundos), tasado según el tamaño del warehouse en créditos (ej. XSMALL = 1 crédito/hora). Al suspenderse (`AUTO_SUSPEND = 60`), deja de consumir créditos.  
> - **Almacenamiento:** Se cobra por los **Terabytes promedio mensuales** de micro-particiones comprimidas, incluyendo datos activos, Time Travel y Fail-Safe.

### Pregunta 2 (Parte 2): ¿Qué ocurrió con `ventas_1.csv` y cómo se solucionó en `ventas_2.csv`?
> **Respuesta:**  
> Al validar `ventas_1.csv` con `VALIDATION_MODE = 'RETURN_ERRORS'`, Snowflake reportó un fallo en la **fila 7**: la columna `cantidad` contenía el texto `"dos"` en vez de un número entero. Se cargó con `ON_ERROR = 'CONTINUE'` logrando ingresar 7 registros válidos y rechazando 1.  
> En `ventas_2.csv`, se resolvió mediante un **`MERGE INTO RAW.VENTAS`**: la venta 8 repetida no se duplicó, la venta 7 corregida se insertó, y la venta 11 con fecha `05/11/2026` se estandarizó a formato ISO `2026-11-05` usando `TRY_TO_DATE(fecha, 'DD/MM/YYYY')`.

### Pregunta 3 (Parte 3): ¿Cómo se procesaron las 3 anomalías de `pedidos_1.json`?
> **Respuesta:**  
> 1. **Cantidad en texto (Pedido 102):** Se casteó con `TRY_TO_NUMBER()` al aplanar con `LATERAL FLATTEN`.  
> 2. **Ciudad ausente (Pedido 103):** Se hizo un `LEFT JOIN` con `RAW.CLIENTES` cruzando por `id_cliente` y extrayendo la ciudad oficial.  
> 3. **Pedido sin items (Pedido 104):** Dado que `items: []`, un inner flatten lo descartaría. Se detectó con `ARRAY_SIZE(items) = 0` y se desvió a la tabla de auditoría `STAGING.PEDIDOS_SIN_ITEMS`.

### Pregunta 4 (Parte 4): ¿Por qué un retraso de 10 minutos en la Dynamic Table `ANALYTICS.RESUMEN_DIARIO`?
> **Respuesta:**  
> Un `TARGET_LAG = '10 MINUTES'` ofrece el balance ideal entre frescura analítica para gerencia y optimización de costos. Si se pusiera en 1 minuto, el warehouse de cómputo estaría refrescando constantemente consumiendo créditos innecesarios sobre datos que el negocio revisa periódicamente.

### Pregunta 5 (Parte 5): ¿Qué demuestran los 4 estados de caché y cuándo conviene subir de XSMALL a SMALL?
> **Respuesta:**  
> - **Estado A (Frío):** Lee micro-particiones del Remote Cloud Storage.  
> - **Estado B (Result Cache):** Responde en milisegundos desde el Cloud Services Layer sin gastar cómputo del warehouse.  
> - **Estado C (Local Warehouse Cache):** Sin Result Cache, lee de la memoria y SSD local de los nodos del warehouse.  
> - **Estado D (Suspender y Reanudar):** Al suspender el warehouse, el SSD local se descarta y vuelve a requerir lectura remota.  
> **Sizing (XSMALL vs SMALL):** Subir a SMALL solo se justifica cuando la consulta genera desbordamiento de memoria a disco (*spilling to local/remote storage*) o procesa escaneos masivos en paralelo. Si la consulta está bien clusterizada y cabe en memoria, duplicar el warehouse duplica el costo sin beneficio real.

### Pregunta 6 (Parte 6): ¿Qué ocurre si la cuenta de Snowflake es Standard Edition?
> **Respuesta:**  
> Las características de **Dynamic Data Masking** y **Row Access Policies** son exclusivas de la edición **Enterprise** o superior. Si se usa una edición Standard, la alternativa arquitectónica es crear **Secure Views** (`CREATE SECURE VIEW`) con cláusulas condicionales `CASE WHEN CURRENT_ROLE() = ...` para ofuscar columnas y filtrar filas de forma transparente y segura.

### Pregunta 7 (Parte 7): ¿Cuáles son los límites de gobernanza del equipo de agentes?
> **Respuesta:**  
> Se establecieron dos reglas inviolables:  
> 1. **Ningún agente ejecuta sentencias SQL de forma autónoma.**  
> 2. **Ningún agente altera privilegios ni políticas de seguridad sin aprobación humana explícita.**  
> Todo cambio crítico (roles, enmascaramiento, truncate, sizing de warehouses) debe pasar por el flujo de supervisión humana documentado en la bitácora de uso (`bitacora_uso.md`).
