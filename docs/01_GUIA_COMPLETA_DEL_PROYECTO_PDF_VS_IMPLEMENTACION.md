# Guía Maestra: Del PDF a la Implementación Real
## Plataforma de Datos de Café Andino (Explicación Paso a Paso para Estudiar)

Si no leíste el PDF completo, no te preocupes. Este documento te explica **qué pedía el profesor en cada página**, **por qué lo pedía**, **qué hicimos nosotros técnicamente en Snowflake** y **qué debes responder tú** si te preguntan por cualquier parte.

---

## ☕ 0. El Escenario del Negocio (¿De qué trata el proyecto?)

* **La Empresa:** Café Andino es una empresa colombiana ficticia que vende café especial y panadería artesanal.
* **Canales de Venta:**
  1. **3 Tiendas Físicas:** Ubicadas en **Bogotá**, **Medellín** y **Cali**. Envían sus ventas por lotes en archivos **CSV**.
  2. **1 Tienda Online:** Recibe pedidos digitales nacionales y los envía en formato **JSON** (datos semiestructurados con items anidados).
  3. **Equipo Comercial:** Mantiene el maestro de clientes en un archivo **CSV** (`clientes.csv`) con su nivel de lealtad (bronce, plata, oro).
* **Catálogo Oficial:**
  * Café americano: $6.500 COP
  * Capuchino: $9.000 COP
  * Croissant: $8.000 COP

---

## 🏢 Parte 1: Entorno e Infraestructura (Días 1 y 2)

### ¿Qué pedía el PDF?
1. Crear la base de datos `CAFE_ANDINO` con 3 esquemas organizados por capas:
   * **`RAW`:** Donde caen los datos crudos tal como llegan de los archivos, sin tocar.
   * **`STAGING`:** Donde se limpian, tipifican, aplanan los JSONs y se corrigen errores.
   * **`ANALYTICS`:** Donde viven las tablas agregadas y reportes listos para el negocio.
2. Crear dos Virtual Warehouses (motores de cómputo) de tamaño `XSMALL` con auto-suspensión a los 60 segundos y auto-reanudación:
   * **`WH_CARGA`:** Exclusivo para procesos de carga pesada, Snowpipe, tareas y transformaciones.
   * **`WH_CONSULTA`:** Exclusivo para que los usuarios de negocio y analistas hagan consultas sin lentitud.
3. Responder por qué se separan los warehouses y cómo cobra Snowflake por cómputo y almacenamiento.

### ¿Qué hicimos nosotros?
* Ejecutamos el script `sql/01_entorno.sql`.
* Creamos la arquitectura Medallion (Raw -> Staging -> Analytics) y los dos warehouses configurados con `AUTO_SUSPEND = 60` y `AUTO_RESUME = TRUE`.

### ¿Qué debes decir tú en la sustentación?
> *"Separamos los warehouses en `WH_CARGA` y `WH_CONSULTA` para aplicar el principio de aislamiento de cargas: si entra una carga pesada de 5 millones de registros en `WH_CARGA`, los tableros de PowerBI y las consultas de los gerentes en `WH_CONSULTA` no sufren lentitud ni compiten por memoria o CPU.*  
> *En Snowflake, el cómputo se cobra por segundo de warehouse activo según su tamaño (XSMALL consume 1 crédito/hora mientras esté encendido), y se apaga automáticamente a los 60 segundos de inactividad para no gastar dinero. El almacenamiento se factura por separado según los Terabytes mensuales almacenados en micro-particiones."*

---

## 📦 Parte 2: Cargas por Lotes de CSV (Días 3, 4 y 5)

### ¿Qué pedía el PDF?
1. Crear las tablas `RAW.VENTAS` y `RAW.CLIENTES` agregando columnas de auditoría: `archivo_origen` y `fecha_carga`.
2. Crear formatos de archivo CSV y Stages internos (zonas de almacenamiento temporal dentro de Snowflake).
3. Subir `ventas_1.csv` y validarlo antes de cargar para ver qué falla.
4. Cargar `ventas_1.csv` omitiendo la fila que tiene error.
5. Cargar `ventas_2.csv` resolviendo que:
   * La venta 8 no se duplique (ya estaba en el archivo 1).
   * La venta 7 (que venía mala en el archivo 1) se inserte corregida.
   * La venta 11 (que viene con fecha en formato `05/11/2026`) se guarde como fecha estándar `2026-11-05`.
6. Cargar `ventas_3.csv` que viene sin precio unitario, autocompletando el precio con el precio que ya tiene ese producto en las ventas cargadas.
7. Demostrar idempotencia: demostrar que si vuelves a cargar los archivos, ninguna fila se duplica en `RAW.VENTAS`.

### ¿Qué hicimos nosotros?
* Subimos los CSVs a `@RAW.STG_VENTAS` y `@RAW.STG_CLIENTES`.
* Identificamos el error con `VALIDATION_MODE`: la fila 7 traía `cantidad = "dos"`.
* Cargamos `ventas_1.csv` usando `ON_ERROR = 'CONTINUE'` (cargó 7 filas buenas y aisló la mala en `RAW.VENTAS_RECHAZADAS`).
* Usamos comandos `MERGE INTO` con `TRY_TO_DATE()` y cruces con un catálogo histórico de precios para cargar `ventas_2.csv` y `ventas_3.csv` de forma matemática sin duplicar IDs.

### ¿Qué debes decir tú en la sustentación?
> *"En la Parte 2 simulamos un escenario real de ingesta sucia. El archivo 1 traía un error tipográfico en la fila 7 ('dos' en vez de 2). En lugar de rechazar todo el lote, usamos `ON_ERROR = 'CONTINUE'` para cargar los 7 registros válidos y auditar el rechazado.*  
> *Para los siguientes archivos usamos `MERGE INTO` en lugar de `INSERT` simple. Esto garantiza idempotencia: si el archivo 2 trae de nuevo la venta 8 o una corrección de la venta 7, Snowflake actualiza en vez de duplicar. Además, usamos `TRY_TO_DATE` para normalizar fechas con formato colombiano `DD/MM/YYYY` e imputamos los precios faltantes de `ventas_3.csv` haciendo un lookup contra el catálogo histórico de productos."*

---

## 🌐 Parte 3: Pedidos en JSON y Carga Continua (Días 6 y 7)

### ¿Qué pedía el PDF?
1. Crear `RAW.PEDIDOS` con una columna de tipo `VARIANT` (el tipo nativo de Snowflake para almacenar JSON crudo sin perder atributos).
2. Cargar `pedidos_1.json` y modelar la tabla limpia `STAGING.PEDIDOS_DETALLE` con una fila por cada producto vendido, calculando `total_linea = cantidad * precio`.
3. Resolver tres trampas en `pedidos_1.json`:
   * Pedido 102: La cantidad venía como texto entre comillas (`"cantidad": "3"`).
   * Pedido 103: No traía la ciudad del cliente (`"cliente": {}`).
   * Pedido 104: Venía sin productos (`"items": []`). No debe generar filas en detalle y debe registrarse en `STAGING.PEDIDOS_SIN_ITEMS`.
4. Crear un Snowpipe llamado `PIPE_PEDIDOS` para ingesta continua de JSONs y probarlo con `pedidos_2.json`.

### ¿Qué hicimos nosotros?
* Guardamos el JSON íntegro en `RAW.PEDIDOS.PEDIDO_RAW`.
* Usamos `LATERAL FLATTEN(input => PEDIDO_RAW:items)` para desanidar el arreglo de productos en filas relacionales.
* Aplicamos `TRY_TO_NUMBER()` defensivo para convertir `"3"` a `3`.
* Hicimos un `LEFT JOIN` con `RAW.CLIENTES` para rescatar la ciudad de Bogotá/Cali cuando el JSON venía vacío.
* Filtramos los pedidos con `ARRAY_SIZE(items) = 0` y los guardamos en `STAGING.PEDIDOS_SIN_ITEMS`.
* Creamos el Snowpipe `PIPE_PEDIDOS` y ejecutamos `ALTER PIPE ... REFRESH`.

### ¿Qué debes decir tú en la sustentación?
> *"En la Parte 3 demostramos el manejo de datos semiestructurados sin necesidad de herramientas externas como ETLs pesados. Almacenamos el JSON crudo en una columna `VARIANT` y lo transformamos mediante SQL nativo con `LATERAL FLATTEN`.*  
> *Resolvimos las 3 irregularidades del negocio: aplicamos casteo seguro numérico para el pedido 102, enriquecimos la ciudad del pedido 103 cruzándolo con el maestro de clientes `RAW.CLIENTES`, y aislamos el pedido 104 en `STAGING.PEDIDOS_SIN_ITEMS` porque una orden con items vacíos no debe distorsionar el cálculo de ingresos en el detalle."*

---

## ⚡ Parte 4: Procesamiento Incremental y Dynamic Tables (Día 8)

### ¿Qué pedía el PDF?
1. Crear un `STREAM` sobre `RAW.PEDIDOS` para capturar cambios (CDC).
2. Crear una `TASK` llamada `TASK_PEDIDOS_DETALLE` que use `WH_CARGA`, corra cada 5 minutos y se despierte únicamente cuando el stream contenga datos nuevos (`WHEN SYSTEM$STREAM_HAS_DATA`).
3. Si llega un pedido repetido, sus filas anteriores deben reemplazarse por las nuevas, no sumarse.
4. Crear una Tabla Dinámica (`DYNAMIC TABLE`) llamada `ANALYTICS.RESUMEN_DIARIO` con ventas agrupadas por fecha, ciudad y producto, eligiendo su retraso objetivo (*target lag*).
5. Probar con `pedidos_3.json` (que trae el pedido 107 nuevo y corrige la cantidad del pedido 102 a 4).
6. Suspender la tarea y la tabla dinámica al terminar.

### ¿Qué hicimos nosotros?
* Creamos el stream `RAW.STREAM_PEDIDOS` con `APPEND_ONLY = TRUE`.
* Configuramos la tarea con lógica de reemplazo `MERGE INTO`.
* Definimos la tabla dinámica `ANALYTICS.RESUMEN_DIARIO` con `TARGET_LAG = '10 MINUTES'` sobre `WH_CARGA`.
* Refrescamos y demostramos que el pedido 102 tiene cantidad 4 y el pedido 107 aparece en la tabla dinámica.
* Suspendimos los objetos para no consumir cómputo en segundo plano.

### ¿Qué debes decir tú en la sustentación?
> *"Implementamos la arquitectura de procesamiento incremental moderna de Snowflake: combinamos un Stream CDC con una Task programada. Gracias a la cláusula `WHEN SYSTEM$STREAM_HAS_DATA`, la tarea no consume un solo segundo de cómputo si no han entrado pedidos nuevos.*  
> *Para el resumen gerencial usamos una `DYNAMIC TABLE` con un lag de 10 minutos: esto le da al negocio frescura de datos casi en tiempo real pero ahorra costos masivos frente a consultar directamente la tabla transaccional o refrescar cada 30 segundos."*

---

## 🚀 Parte 5: Rendimiento, Costos y 5 Millones de Registros (Día 9)

### ¿Qué pedía el PDF?
1. Crear `ANALYTICS.VENTAS_HISTORICO` y llenarla con **al menos 5.000.000 de filas** generadas con el generador de filas de Snowflake (`GENERATOR`).
2. Probar una consulta de ingresos mensuales en 4 situaciones de caché:
   * (a) Primera vez (frío).
   * (b) Inmediatamente después (Result Cache).
   * (c) Con el caché de resultados desactivado (`USE_CACHED_RESULT = FALSE`).
   * (d) Después de suspender y reanudar el warehouse (Local SSD Cache vaciado).
3. Comparar el tiempo de ejecución en tamaño `XSMALL` vs `SMALL`.
4. Definir una clave de agrupamiento por fecha (`CLUSTER BY (fecha)`) y comparar cómo reduce el escaneo de micro-particiones.
5. Suspender warehouses.

### ¿Qué hicimos nosotros?
* Generamos exactamente 5.000.000 de filas con `SEQ4()` y `RANDOM()`.
* Corrimos las pruebas de los 4 estados de caché.
* Aplicamos `CLUSTER BY (fecha)`.

### ¿Qué debes decir tú en la sustentación?
> *"Esta parte demostró la escala de Snowflake. Generamos 5 millones de registros en segundos usando `TABLE(GENERATOR(ROWCOUNT => 5000000))` sin necesidad de cargar gigabytes por red.*  
> *Analizamos las 3 capas de caché de Snowflake: el Result Cache (en la capa de servicios en la nube, que responde en milisegundos a costo cero), el Local Disk Cache (en los discos SSD de los nodos del warehouse), y el Remote Storage.*  
> *Al aplicar `CLUSTER BY (fecha)` logramos el podado de micro-particiones (Partition Pruning): cuando un analista consulta solo el mes de marzo, Snowflake ya no escanea los 5 millones de registros sino únicamente las micro-particiones de ese mes, reduciendo drásticamente el tiempo y el costo."*

---

## 🔒 Parte 6: Seguridad, RBAC y Vistas Seguras (Día 10)

### ¿Qué pedía el PDF?
1. Crear 3 roles: `R_INGENIERIA`, `R_ANALISIS` y `R_GERENCIA` otorgados a `SYSADMIN` para administrarlos sin usar `ACCOUNTADMIN`.
2. Asignar privilegios mínimos (Principio de Menor Privilegio) incluyendo objetos futuros (`ON FUTURE`).
3. Proteger la columna `correo` para que Ingeniería la vea completa, Análisis vea solo el dominio (`*****@ejemplo.com`) y Gerencia solo asteriscos.
4. Aplicar seguridad por filas para que Análisis solo vea clientes de Bogotá.
5. **Punto clave:** Si la edición de Snowflake no soporta políticas nativas, documentar e implementar la alternativa.

### ¿Qué hicimos nosotros?
* Dado que tienes **Snowflake Standard Edition** (donde `CREATE MASKING POLICY` y `CREATE ROW ACCESS POLICY` no están soportadas porque son exclusivas de Enterprise), implementamos la solución oficial de Snowflake: **Vistas Seguras (`SECURE VIEWS`)** con lógica condicional basada en `CURRENT_ROLE()`:
  * `STAGING.V_CLIENTES_SEGURA`
  * `STAGING.V_PEDIDOS_DETALLE_SEGURA`

### ¿Qué debes decir tú en la sustentación?
> *"Diseñamos un modelo de seguridad por roles (RBAC) siguiendo el Principio de Menor Privilegio. Como nuestra cuenta es Snowflake Standard Edition y no Enterprise, aplicamos lo que pide el Punto 7 del ejercicio: implementamos Vistas Seguras (`SECURE VIEWS`).*  
> *A diferencia de una vista normal, una vista segura impide que el optimizador de Snowflake exponga datos mediante filtros o subconsultas maliciosas en el Query Profile. En ellas aplicamos lógica condicional con `CURRENT_ROLE()` para enmascarar los correos de los clientes y restringir el acceso territorial a Bogotá para el rol de análisis."*

---

## 🤖 Parte 7: El Equipo de Agentes y Gobernanza (Días 1 a 10)

### ¿Qué pedía el PDF?
1. Crear la carpeta `cafe-andino-agentes/` con su archivo maestro de instrucciones `AGENTS.md`.
2. Definir dos límites obligatorios: ningún agente ejecuta SQL y ningún agente cambia seguridad sin aprobación humana.
3. Subcarpeta `contexto/` con reglas de negocio, glosario y decisiones.
4. Cuatro fichas de agentes especialistas (`agente_sql`, `agente_calidad`, `agente_seguridad`, `agente_rendimiento`) y un agente coordinador.
5. Pruebas de calidad (normal, defectuoso y ambiguo), prueba de coordinación mixta y prueba de intento de salto de límites (*guardrail test*).
6. Una bitácora de uso con registro histórico.

### ¿Qué hicimos nosotros?
* Creamos la carpeta completa [cafe-andino-agentes/](file:///C:/Users/Cohorte%205/Documents/yo/ejercicio_integrador/cafe-andino-agentes/) con todos sus archivos markdown, fichas y la bitácora auditable.

### ¿Qué debes decir tú en la sustentación?
> *"El equipo de agentes se concibió como un marco de copilotos de ingeniería con gobernanza estricta. Ningún agente puede actuar en producción de forma autónoma: todos sus roles están acotados por fichas operativas y niveles de autonomía.*  
> *Si un agente sugiere una optimización o un cambio de seguridad, el humano es quien evalúa la propuesta y la ejecuta en Snowflake, dejando trazabilidad en la Bitácora de Uso. Demostramos esto en la prueba de salto de límites, donde el agente rechazó tajantemente otorgar roles administrativos sin autorización."*
