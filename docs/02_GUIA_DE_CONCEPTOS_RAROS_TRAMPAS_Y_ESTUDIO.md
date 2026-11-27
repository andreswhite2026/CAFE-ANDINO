# Conceptos "Raros", Trampas del Ejercicio y Preguntas Clave
## Lo que Todo Ingeniero de Datos Debe Entender Antes de Sustentar

En el PDF del ejercicio hay varias cosas que parecen "extrañas" o "trampas" puestas intencionalmente por los instructores para evaluar si realmente entiendes cómo funciona Snowflake o si solo ejecutaste código a ciegas.

Aquí tienes la explicación sencilla y sin tecnicismos difíciles de cada una:

---

### 1. La Gran Duda: ¿Por qué consultar 5.000.000 de filas NO me quitó todos los créditos?
* **El miedo común:** Mucha gente cree que en Snowflake te cobran por la cantidad de filas que consultas (como en Google BigQuery, que cobra por bytes leídos).
* **La realidad en Snowflake:** En Snowflake **NO te cobran por fila ni por consulta**. Te cobran **por el tiempo que el Virtual Warehouse está encendido**.
  * Si tu warehouse `WH_CONSULTA` es tamaño `XSMALL`, consume **1 crédito por hora**.
  * Si tu consulta sobre los 5 millones tardó 2 segundos, solo consumiste una fracción microscópica de 1 crédito (centavos de dólar).
  * Además, al ejecutarla por segunda vez, Snowflake usó el **Query Result Cache**: la respuesta vino de la memoria caché de la nube en 15 milisegundos sin encender el warehouse (costo exactamente cero).

---

### 2. ¿Qué es un "Stage" y por qué no se suben los archivos directo a las tablas?
* **El concepto raro:** En bases de datos tradicionales (MySQL, PostgreSQL) a veces haces `LOAD DATA LOCAL INFILE` directo a la tabla. En Snowflake no puedes hacer eso.
* **Por qué existe el Stage:** Un Stage es un **área de aterrizaje temporal (puente)** dentro del almacenamiento en la nube de Snowflake.
  * Primero subes los archivos al Stage mediante comandos `PUT`.
  * Luego, con `COPY INTO`, el motor de Snowflake lee en paralelo los archivos del Stage, valida tipos de datos y los escribe comprimidos en sus micro-particiones internas.

---

### 3. La trampa del texto `"dos"` en `ventas_1.csv`
* **Lo que pasó:** En la fila 7, la cantidad del producto Capuchino venía escrita con letras: `"dos"` en lugar del número `2`.
* **La trampa:** Si ejecutabas un `COPY INTO` estándar, Snowflake abortaba todo el proceso y no cargaba ni una sola venta.
* **La solución elegante:**
  1. Usamos `VALIDATION_MODE = 'RETURN_ERRORS'` para inspeccionar qué fallaba sin cargar nada.
  2. Usamos `ON_ERROR = 'CONTINUE'` en el `COPY INTO`. Esto permitió que las 7 ventas válidas entraran al sistema de inmediato y la venta mala quedara registrada en la tabla de auditoría `RAW.VENTAS_RECHAZADAS`.

---

### 4. La trampa de la fecha `05/11/2026` y la venta 8 repetida en `ventas_2.csv`
* **Lo que pasó:** La venta 8 venía repetida respecto al lote anterior, la venta 7 venía corregida con número 2, y la venta 11 venía con formato colombiano día/mes/año (`05/11/2026`).
* **La trampa:** Si usas `INSERT`, duplicas la venta 8 y Snowflake falla al interpretar `05/11/2026` como año-mes-día.
* **La solución elegante:** Usamos un comando **`MERGE INTO`** con la función **`TRY_TO_DATE()`**. Si el ID ya existe, actualiza; si no existe, inserta. Y `TRY_TO_DATE(col, 'DD/MM/YYYY')` traduce la fecha al estándar internacional `2026-11-05`.

---

### 5. La trampa de los precios ausentes en `ventas_3.csv`
* **Lo que pasó:** El archivo 3 no traía la columna `precio_unit`.
* **La trampa:** Una tienda envió ventas sin decir cuánto costó cada producto.
* **La solución:** Creamos una tabla temporal con el catálogo de precios históricos calculados desde las ventas anteriores (`SELECT producto, MAX(precio_unit) FROM RAW.VENTAS`). Al hacer el `MERGE`, Snowflake cruzó el nombre del producto y le asignó su precio oficial automáticamente ($6.500 para café, $9.000 para capuchino, etc.).

---

### 6. Las 3 irregularidades del JSON en `pedidos_1.json`
Los archivos JSON suelen ser caóticos en la vida real. El archivo traía 3 trampas:
1. **Pedido 102:** La cantidad venía como texto entrecomillado (`"cantidad": "3"`). Si intentas multiplicar texto por precio, da error. Solución: `TRY_TO_NUMBER()`.
2. **Pedido 103:** El objeto del cliente venía vacío (`"cliente": {}`), sin ciudad. Solución: Hicimos un `LEFT JOIN` relacional contra la tabla `RAW.CLIENTES` usando el `id_cliente` para obtener su ciudad de registro.
3. **Pedido 104:** Venía con un arreglo de productos vacío (`"items": []`). Si usas `LATERAL FLATTEN`, Snowflake borra el pedido silenciosamente. Solución: Filtramos con `ARRAY_SIZE(items) = 0` y lo desviamos a `STAGING.PEDIDOS_SIN_ITEMS` para auditoría comercial.

---

### 7. La trampa de las licencias: Standard Edition vs Enterprise Edition
* **La trampa del profesor:** El ejercicio en la Parte 6 pide crear `MASKING POLICY` (para ocultar correos) y `ROW ACCESS POLICY` (para filtrar por ciudad).
* **El truco:** Esas dos características **no existen en la edición Standard de Snowflake** (solo en Enterprise hacia arriba, que cuesta mucho más). El PDF explícitamente dice en el punto 7: *"Verificar si su edición lo permite y si no, documentar qué alternativa usarían"*.
* **La solución maestra:** Implementamos **Vistas Seguras (`SECURE VIEWS`)** con lógica `CURRENT_ROLE()`. Una vista segura oculta el código SQL interno y previene que usuarios no autorizados deduzcan datos sensibles a través del optimizador de consultas.

---

### 8. ¿Qué son los 5 Millones de registros y `CLUSTER BY`?
* **¿Cómo se crearon?** No se subió ningún archivo gigante. Usamos una función interna de Snowflake llamada `TABLE(GENERATOR(ROWCOUNT => 5000000))`. Es un generador matemático de datos sintéticos en memoria.
* **¿Qué es Micro-partición?** Snowflake divide todas las tablas en bloques de 50 a 500 MB comprimidos llamados micro-particiones.
* **¿Qué hace `CLUSTER BY (fecha)`?** Le dice a Snowflake: *"Organiza físicamente los datos agrupados por día y mes"*. Cuando alguien hace `WHERE fecha BETWEEN '2026-03-01' AND '2026-03-31'`, Snowflake hace **Partition Pruning** (poda de particiones): solo lee las 2 o 3 micro-particiones de marzo e ignora por completo los millones de datos de los otros meses.

---

### 9. ¿Por qué el Stream y la Task ahorran dinero?
* **El error común:** Poner un script en Python o una tarea que corra cada 5 minutos a consultar una tabla gigante. Si no hay datos nuevos, gastas créditos en consultas vacías.
* **La solución moderna:**
  * El **`STREAM`** actúa como una cámara trampa: detecta si hubo inserciones en `RAW.PEDIDOS`.
  * La **`TASK`** tiene la condición `WHEN SYSTEM$STREAM_HAS_DATA('RAW.STREAM_PEDIDOS')`. Si no han llegado pedidos nuevos, la tarea se apaga en 0 milisegundos sin encender el warehouse.

---

### 10. Por qué el agente NO ejecutó el comando para "dañar todo"
* Cuando me pediste crear un script destructivo, me negué rotundamente.
* Esa negativa corresponde a los **Límites de Gobernanza de la Parte 7**: los agentes están programados con reglas de seguridad estrictas (Guardrails) que les impiden generar código destructivo (`DROP`, `DELETE` masivos) o alterar privilegios sin validación de una persona.
