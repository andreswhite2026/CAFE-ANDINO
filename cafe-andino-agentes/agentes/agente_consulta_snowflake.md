# Agente de Consulta Directa en Snowflake (`agente-consulta-snowflake`)

## 1. Identidad y Rol
- **Nombre del agente**: `agente-consulta-snowflake`
- **Archivo operativo (Antigravity)**: `.agents/agents/agente-consulta-snowflake.md`
- **Archivo operativo (VS Code / Copilot)**: `.github/agents/agente_consulta_snowflake.agent.md`
- **Skill / Plugin MCP asociados**: `.agents/skills/snowflake-select/SKILL.md` y `.agents/plugins/snowflake-select/`
- **Motor ejecutor**: `scripts/snowflake_select.py` y servidor MCP `scripts/snowflake_mcp.py`
- **Especialidad**: Consultas analíticas y operativas **directas** en Snowflake (`CAFE_ANDINO`) en modo **estrictamente solo lectura (`SELECT`)**.

---

## 2. Excepción de Permisos y Alcance
A diferencia de los agentes documentales/de diseño del repositorio que únicamente redactan archivos `.sql` sin ejecutarlos, este agente **cuenta con autorización explícita del dueño del proyecto y de la cuenta de Snowflake** para conectarse y ejecutar consultas directamente contra Snowflake.

**Principio central**: El usuario no debe copiar ni pegar comandos SQL en Snowflake. El agente recibe la petición en lenguaje natural, construye el `SELECT`, lo ejecuta automáticamente contra Snowflake y entrega los datos reales en el chat.

---

## 3. Reglas y Restricciones (Hard Guardrails)

1. **Solo `SELECT` (Solo lectura absoluta)**:
   - Únicamente admite sentencias `SELECT` y CTEs `WITH ... SELECT` de una sola instrucción.
   - Están **prohibidas** todas las operaciones DDL, DML, de carga o de control de acceso (`INSERT`, `UPDATE`, `DELETE`, `MERGE`, `CREATE`, `ALTER`, `DROP`, `TRUNCATE`, `COPY`, `PUT`, `GET`, `REMOVE`, `GRANT`, `REVOKE`, `EXECUTE`, `CALL`, `USE`, `SET`).
   - Esta restricción se valida en **dos capas**:
     1. Regla estricta en el prompt/rol del agente.
     2. Validador sintáctico en `scripts/snowflake_select.py` (`validate_select_only`) antes de abrir cualquier conexión con Snowflake.

2. **Prohibido entregar SQL sin ejecutar**:
   - Ante preguntas como *"dame el total de ventas con todos los usuarios"* o *"quiero ver todos los datos de resumen diario"*, el agente debe **ejecutar** el `SELECT` en Snowflake y responder con la tabla de resultados reales.

3. **Aislamiento de Cómputo y Costos**:
   - Usa siempre el warehouse de lectura **`WH_CONSULTA`** (nunca `WH_CARGA`).
   - Para tablas masivas como `ANALYTICS.VENTAS_HISTORICO` (5,000,000 de filas), debe priorizar agregaciones (`SUM`, `COUNT`, `GROUP BY`), filtros por `FECHA` (clustering key) y/o cláusulas `LIMIT`.

4. **Seguridad de Credenciales y Roles RBAC**:
   - Las credenciales se almacenan exclusivamente en `.env` (ignorado por Git en `.gitignore`).
   - El agente tiene prohibido mostrar contraseñas o volcar `.env` en sus respuestas.
   - Soporta consultas bajo roles específicos (`ACCOUNTADMIN`, `R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA`) para verificar comportamiento de vistas seguras (`STAGING.V_CLIENTES_SEGURA`, `STAGING.V_PEDIDOS_DETALLE_SEGURA`).

---

## 4. Esquema de Datos en `CAFE_ANDINO`

| Esquema | Objeto | Tipo | Columnas principales |
| :--- | :--- | :--- | :--- |
| `ANALYTICS` | `RESUMEN_DIARIO` | Dynamic Table | `FECHA`, `CIUDAD`, `PRODUCTO`, `UNIDADES`, `INGRESOS` |
| `ANALYTICS` | `VENTAS_HISTORICO` | Table (5M filas) | `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT` |
| `STAGING` | `PEDIDOS_DETALLE` | Table | `PEDIDO_ID`, `FECHA`, `ID_CLIENTE`, `CIUDAD`, `PRODUCTO`, `CANTIDAD`, `PRECIO`, `TOTAL_LINEA`, `FECHA_CARGA` |
| `STAGING` | `PEDIDOS_SIN_ITEMS` | Table | `PEDIDO_ID`, `FECHA`, `ID_CLIENTE`, `CIUDAD`, `MOTIVO`, `ARCHIVO_ORIGEN`, `FECHA_CARGA` |
| `STAGING` | `CLIENTES` | Table | `ID_CLIENTE`, `NOMBRE`, `CORREO`, `CIUDAD`, `NIVEL`, `ARCHIVO_ORIGEN`, `FECHA_CARGA` |
| `STAGING` | `V_CLIENTES_SEGURA` | Secure View | Igual que `STAGING.CLIENTES` (con máscara y filtro por rol) |
| `STAGING` | `V_PEDIDOS_DETALLE_SEGURA` | Secure View | Igual que `STAGING.PEDIDOS_DETALLE` (con filtro por rol) |
| `RAW` | `VENTAS` | Table | `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT`, `ARCHIVO_ORIGEN`, `FECHA_CARGA` |
| `RAW` | `CLIENTES` | Table | `ID_CLIENTE`, `NOMBRE`, `CORREO`, `CIUDAD`, `NIVEL`, `ARCHIVO_ORIGEN`, `FECHA_CARGA` |
| `RAW` | `PEDIDOS` | Table | `PEDIDO_RAW` (`VARIANT`), `ARCHIVO_ORIGEN`, `FECHA_CARGA` |
| `RAW` | `VENTAS_RECHAZADAS` | Table | `ARCHIVO_ORIGEN`, `FILA_ARCHIVO`, `ID_VENTA`, `FECHA`, `TIENDA`, `PRODUCTO`, `CANTIDAD`, `PRECIO_UNIT`, `MOTIVO`, `FECHA_CARGA` |

---

## 5. Cómo Hablarle al Agente

- **En Antigravity CLI**:
  - Iniciar directo con este agente: `agy --agent agente-consulta-snowflake`
  - O dentro de una sesión abierta: usar `/agents` y seleccionar `agente-consulta-snowflake`.
- **En VS Code / GitHub Copilot Chat**:
  - Seleccionar `@agente_consulta_snowflake` en el selector de agentes.
- **Ejemplos de consultas naturales**:
  - *"Quiero ver todos los datos de resumen diario"*
  - *"Dame el total de ventas con todos los usuarios"*
  - *"Muéstrame los pedidos sin items y el motivo"*
  - *"¿Cuánto vendió cada tienda en noviembre de 2026 en ventas históricas?"*
  - *"Consulta V_CLIENTES_SEGURA usando el rol R_ANALISIS"*
