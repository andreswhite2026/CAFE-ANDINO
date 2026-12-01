# Plataforma de Datos Café Andino
## Ejercicio Integrador (Día 1 al 10 de Snowflake y Agentización)

Este repositorio contiene la solución completa de ingeniería de datos y arquitectura de agentes para la plataforma de datos de **Café Andino**, desarrollada sobre **Snowflake (Standard Edition compatible)**.

---

## 🏛 Arquitectura y Componentes del Proyecto

### 1. Modelado de Datos y ELT en Snowflake (`sql/`)
* **`01_entorno.sql`**: Creación de base de datos `CAFE_ANDINO`, esquemas (`RAW`, `STAGING`, `ANALYTICS`) y warehouses independientes (`WH_CARGA` y `WH_CONSULTA`) con auto-suspensión en 60s.
* **`02_cargas_lotes.sql`**: Ingestión de CSV con validación (`VALIDATION_MODE`), manejo de errores en fila 7 de `ventas_1.csv`, `MERGE` idempotente para evitar duplicados en `ventas_2.csv`, normalización de fechas `DD/MM/YYYY` a ISO y completitud de precios históricos para `ventas_3.csv`.
* **`03_pedidos_json_snowpipe.sql`**: Modelado semiestructurado con tipo `VARIANT` en `RAW.PEDIDOS`, aplanamiento con `LATERAL FLATTEN` hacia `STAGING.PEDIDOS_DETALLE`, enriquecimiento relacional con `RAW.CLIENTES`, casteo defensivo y redirección de órdenes sin items a `STAGING.PEDIDOS_SIN_ITEMS`.
* **`04_incremental_dynamic_tables.sql`**: Ingestión incremental continua mediante `STREAM` CDC, `TASK` programada cada 5 minutos con condición `SYSTEM$STREAM_HAS_DATA` y `DYNAMIC TABLE` (`ANALYTICS.RESUMEN_DIARIO`) con retraso objetivo justificado.
* **`05_rendimiento_costos.sql`**: Generación sintética de **5.000.000 de registros** con `GENERATOR`, benchmarks comparativos de los 4 niveles de caché, análisis de escalamiento vertical (`XSMALL` vs `SMALL`), clave de clustering `CLUSTER BY (fecha)` y poda de micro-particiones.
* **`06_seguridad_rbac.sql`**: Jerarquía de roles (`R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA`) administrados por `SYSADMIN`, matriz de permisos y aplicación de **Vistas Seguras (`SECURE VIEWS`)** para cumplir con enmascaramiento de correos y filtrado territorial por ciudad en Snowflake Standard Edition.

---

### 2. Equipo de Agentes y Gobernanza (`cafe-andino-agentes/`)
* **`AGENTS.md`**: Directrices operativas y límites obligatorios (ningún agente ejecuta SQL ni modifica políticas de seguridad sin aprobación humana).
* **`contexto/`**: Documentación del negocio (`negocio.md`), glosario técnico (`glosario.md`) y bitácora de decisiones arquitectónicas (`decisiones.md`).
* **`agentes/`**: Fichas operativas de los agentes (`agente_sql`, `agente_calidad`, `agente_seguridad`, `agente_rendimiento` y `agente_coordinador`).
* **`pruebas_calidad.md`**: Pruebas de calidad de datos documentadas en 3 escenarios: normal, defectuoso y ambiguo.
* **`autonomia.md`**: Definición de niveles de autonomía, lista de 5 acciones críticas bajo supervisión humana y prueba de intento de salto de límites (*guardrail test*).
* **`bitacora_uso.md`**: Registro auditable de todas las propuestas de agentes, decisiones humanas y verificaciones directas en Snowflake.

### Seleccionar un agente en VS Code

Los archivos de `cafe-andino-agentes/agentes/` son las fichas del ejercicio. Para que los roles también aparezcan en el selector de Copilot Chat, sus perfiles de VS Code están en `.github/agents/`.

1. Abre la carpeta raíz del proyecto en VS Code y abre Copilot Chat.
2. En el selector **Agent**, elige **Agente SQL**, **Agente de Calidad**, **Agente de Seguridad**, **Agente de Rendimiento** o **Agente Coordinador**.
3. Escribe la tarea para ese rol. Los especialistas pueden leer y buscar contexto, pero no editar archivos ni ejecutar SQL.
4. Para demostrarlo en la sustentación, muestra la lista del selector y prueba una pregunta pertinente para el rol elegido. Si no aparecen los perfiles, confirma que abriste la raíz del repositorio y vuelve a cargar la ventana de VS Code.

---

### 3. Documentación y Guía de Sustentación
* **`GUIA_EJECUCION_Y_SUSTENTACION.md`**: Manual paso a paso con las respuestas teóricas exactas para la defensa oral del proyecto.

---

## 🚀 Replicación Rápida

1. Clonar el repositorio:
   ```bash
   git clone <URL_DEL_REPOSITORIO>
   cd ejercicio_integrador
   ```
2. Ejecutar la sincronización hacia Snowflake:
   ```bash
   python ejecutar_snowflake.py
   ```
