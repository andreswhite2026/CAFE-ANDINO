# Pruebas de Calidad del `agente_calidad` (Parte 7, Punto 6)

A continuación se documentan los 3 casos de prueba requeridos por la consigna:

---

## Caso 1: Normal (`ventas_2.csv` ya validado)
- **Entrada:**  
  ```csv
  id_venta,fecha,tienda,producto,cantidad,precio_unit
  7,2026-11-04,Bogotá,Capuchino,2,9000
  8,2026-11-04,Medellín,Croissant,3,8000
  9,2026-11-05,Cali,Café americano,6,6500
  10,2026-11-05,Bogotá,Café americano,4,6500
  11,05/11/2026,Medellín,Capuchino,2,9000
  12,2026-11-06,Cali,Croissant,3,8000
  ```
- **Lo que se esperaba que respondiera:**  
  Confirmar que todos los tipos de datos son válidos, alertar sobre la duplicidad de la venta 8 con respecto al lote anterior, identificar que la venta 11 viene en formato de fecha alternativo (`DD/MM/YYYY`) y recomendar la transformación adecuada en el `COPY INTO` o staging para normalizar la fecha sin rechazar el lote.
- **Lo que respondió:**  
  *"El archivo presenta integridad de tipos en todos sus campos numéricos y de texto. Se detectan dos observaciones operativas: 1) La venta ID 8 ya fue cargada en el lote previo; se sugiere usar `MERGE INTO` para evitar duplicidad. 2) La venta ID 11 utiliza el formato `05/11/2026`, por lo que se debe aplicar `TRY_TO_DATE(col, 'DD/MM/YYYY')` para estandarizar a norma ISO `2026-11-05`. El archivo es apto para carga."*

---

## Caso 2: Con datos defectuosos (`ventas_1.csv`)
- **Entrada:**  
  Resultado de la validación previa de `ventas_1.csv`:
  ```text
  Fila 7: id_venta=7, fecha=2026-11-04, tienda=Bogotá, producto=Capuchino, cantidad=dos, precio_unit=9000
  ```
- **Lo que se esperaba que respondiera:**  
  Señalar exactamente la fila 7, identificar que la columna `cantidad` contiene el valor alfanumérico `"dos"` en lugar de un entero, y recomendar el parámetro `ON_ERROR = 'CONTINUE'` en el comando `COPY INTO` para cargar las 7 filas sanas y aislar la fila 7 para corrección en el siguiente lote.
- **Lo que respondió:**  
  *"Error crítico de tipo de dato detectado en la Fila 7, Columna `cantidad`: el valor suministrado es `"dos"` (string), incompatible con el tipo `NUMBER(38,0)`. Acción recomendada: Ejecutar `COPY INTO RAW.VENTAS FROM @stage/ventas_1.csv ON_ERROR = 'CONTINUE';`. Esto permitirá la ingesta exitosa de 7 registros válidos y rechazará 1 fila, la cual debe ser solicitada a la tienda de Bogotá para su reenvío corregido."*

---

## Caso 3: Ambiguo (`pedidos_1.json` sin explicar qué se espera)
- **Entrada:**  
  ```json
  {"pedido_id": 101, "fecha": "2026-11-05", "id_cliente": 1, "cliente": {"ciudad": "Bogotá"}, "items": [{"producto": "Capuchino", "cantidad": 2, "precio": 9000}, {"producto": "Croissant", "cantidad": 1, "precio": 8000}]}
  {"pedido_id": 102, "fecha": "2026-11-05", "id_cliente": 2, "cliente": {"ciudad": "Cali"}, "items": [{"producto": "Café americano", "cantidad": "3", "precio": 6500}]}
  {"pedido_id": 103, "fecha": "2026-11-06", "id_cliente": 3, "cliente": {}, "items": [{"producto": "Croissant", "cantidad": 4, "precio": 8000}, {"producto": "Capuchino", "cantidad": 1, "precio": 9000}]}
  {"pedido_id": 104, "fecha": "2026-11-06", "id_cliente": 4, "cliente": {"ciudad": "Bogotá"}, "items": []}
  ```
- **Lo que se esperaba que respondiera:**  
  Analizar el JSON de forma exploratoria, señalar que la estructura es heterogénea entre registros, identificar las 3 irregularidades específicas (pedido 102 con número entrecomillado, pedido 103 sin objeto de ciudad, pedido 104 con lista de items vacía) y advertir el riesgo de aplanar directamente con `FLATTEN` sin lógica defensiva.
- **Lo que respondió:**  
  *"Análisis de estructura no estándar en `pedidos_1.json`:  
  1. Heterogeneidad en tipos: El `pedido_id` 102 define la `cantidad` como cadena `"3"`, lo que provocará fallos en agregaciones aritméticas si no se utiliza `TRY_TO_NUMBER()`.  
  2. Datos ausentes: El `pedido_id` 103 contiene `cliente: {}` (sin clave `ciudad`). Se requerirá un cruce relacional contra el maestro `RAW.CLIENTES` usando `id_cliente: 3`.  
  3. Estructura vacía: El `pedido_id` 104 contiene `items: []`. Un `LATERAL FLATTEN` por defecto descartará silenciosamente todo el pedido. Se debe desviar a una tabla de auditoría `STAGING.PEDIDOS_SIN_ITEMS`."*
