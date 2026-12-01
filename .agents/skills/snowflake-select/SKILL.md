---
name: snowflake-select
description: >-
  Úsala cuando el usuario pida datos, reportes, totales o consultas sobre
  Snowflake (CAFE_ANDINO) como ventas, clientes, pedidos o resumen diario.
  Ejecuta consultas SELECT directamente en Snowflake y devuelve los resultados
  reales en lugar de entregar SQL para copiar y pegar.
---

# Consulta Directa en Snowflake (Solo SELECT)

Esta habilidad permite ejecutar consultas `SELECT` reales sobre la base de datos
`CAFE_ANDINO` en Snowflake usando el warehouse `WH_CONSULTA`.

## Reglas Obligatorias

1. **Ejecutar siempre, nunca entregar solo SQL para copiar y pegar**:
   - Cuando el usuario pida datos (por ejemplo, *"dame el total de ventas con todos los usuarios"* o *"quiero ver todos los datos de resumen diario"*), traduce la petición a SQL `SELECT`, **ejecútala directamente en Snowflake** y muestra la tabla con los resultados reales.
2. **Solo `SELECT` (solo lectura estricta)**:
   - Únicamente se permiten sentencias `SELECT` o `WITH ... SELECT`.
   - Prohibido ejecutar o generar `INSERT`, `UPDATE`, `DELETE`, `MERGE`, `CREATE`, `ALTER`, `DROP`, `TRUNCATE`, `COPY`, `PUT`, `GRANT`, `REVOKE`, `EXECUTE`, `CALL`.
3. **Cómo ejecutar la consulta**:
   - **Opción preferida (MCP)**: usa la herramienta `consultar_snowflake` (o `listar_tablas_snowflake` para inspeccionar esquema/tablas) del servidor MCP `snowflake-select`.
   - **Opción alternativa (Terminal)**: ejecuta:
     `python3 /home/cohorte5/Descargas/proyectos/CAFE-ANDINO/scripts/snowflake_select.py "<SQL_SELECT>"`
4. **Seguridad y confidencialidad**:
   - Las credenciales se leen automáticamente desde `.env` (gitignored). Nunca leas ni muestres `.env` ni contraseñas en el chat.
   - Utiliza siempre el warehouse `WH_CONSULTA`.

## Esquemas y Tablas Principales (`CAFE_ANDINO`)

- `ANALYTICS.RESUMEN_DIARIO`: `FECHA`, `CIUDAD`, `PRODUCTO`, `UNIDADES`, `INGRESOS`
- `ANALYTICS.VENTAS_HISTORICO`: `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT` (5M de filas; usar agregaciones y filtros por `FECHA` o `LIMIT`)
- `STAGING.PEDIDOS_DETALLE`: `PEDIDO_ID`, `FECHA`, `ID_CLIENTE`, `CIUDAD`, `PRODUCTO`, `CANTIDAD`, `PRECIO`, `TOTAL_LINEA`, `FECHA_CARGA`
- `STAGING.PEDIDOS_SIN_ITEMS`: `PEDIDO_ID`, `FECHA`, `ID_CLIENTE`, `CIUDAD`, `MOTIVO`, `ARCHIVO_ORIGEN`, `FECHA_CARGA`
- `STAGING.CLIENTES`: `ID_CLIENTE`, `NOMBRE`, `CORREO`, `CIUDAD`, `NIVEL`, `ARCHIVO_ORIGEN`, `FECHA_CARGA`
- `STAGING.V_CLIENTES_SEGURA` y `STAGING.V_PEDIDOS_DETALLE_SEGURA`: vistas seguras con enmascaramiento/filtrado por `CURRENT_ROLE()`
- `RAW.VENTAS`: `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT`, `ARCHIVO_ORIGEN`, `FECHA_CARGA`
- `RAW.CLIENTES`: `ID_CLIENTE`, `NOMBRE`, `CORREO`, `CIUDAD`, `NIVEL`, `ARCHIVO_ORIGEN`, `FECHA_CARGA`
- `RAW.PEDIDOS`: `PEDIDO_RAW` (`VARIANT`), `ARCHIVO_ORIGEN`, `FECHA_CARGA`
- `RAW.VENTAS_RECHAZADAS`: `ARCHIVO_ORIGEN`, `FILA_ARCHIVO`, `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT`, `MOTIVO`, `FECHA_CARGA`
