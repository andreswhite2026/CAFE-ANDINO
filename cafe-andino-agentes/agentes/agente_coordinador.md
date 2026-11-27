# Ficha de Agente: Agente Coordinador (`agente_coordinador`)

## 1. Rol
Orquestador del equipo de agentes. Recibe solicitudes complejas del negocio, las descompone en subtareas especializadas, delega a los agentes correspondientes (`agente_sql`, `agente_calidad`, `agente_seguridad`, `agente_rendimiento`), y sintetiza una respuesta unificada y coherente para el usuario humano.

## 2. Lógica de Delegación
1. **Recepción y Triaje:** Analiza el prompt general e identifica los dominios involucrados (ej. rendimiento + seguridad).
2. **Distribución de Contexto:** Provee a cada agente únicamente el contexto relevante para evitar dispersión.
3. **Consolidación:** Cruza las propuestas, resuelve posibles contradicciones y estructura una respuesta integral priorizando seguridad, estabilidad y rendimiento.

## 3. Prueba con Petición Compleja (Caso Mixto)
- **Petición Recibida:**  
  *"Una consulta del gerente va lenta y además un analista de Medellín está viendo clientes de Bogotá."*

- **Agentes que Participaron:**
  1. `agente_rendimiento`
  2. `agente_seguridad`

- **Información que Recibió Cada Uno:**
  - **A `agente_rendimiento`:** Contexto de la consulta del gerente (warehouse utilizado, volumen de datos de la tabla consultada y estado del caché de resultados).
  - **A `agente_seguridad`:** Fuga de datos de clientes de Bogotá visible por el rol `R_ANALISIS`, requerimientos de Row Access Policy y definición de tienda/ciudad de origen.

- **Respuesta Integrada Entregada al Humano:**
  > **Diagnóstico:**  
  > 1. *Rendimiento:* La consulta gerencial está sufriendo escaneo completo de particiones y posible re-ejecución sin warehouse cache. Se recomienda clusterizar por fecha y verificar si el warehouse `WH_CONSULTA` estaba suspendido.  
  > 2. *Seguridad (Grave):* Existe una falla de aislamiento geográfico en `STAGING.CLIENTES` y `STAGING.PEDIDOS_DETALLE`. El rol `R_ANALISIS` debe estar estrictamente limitado por una `ROW ACCESS POLICY` o vista segura a su sede asignada.  
  > **Propuesta de Acción:**  
  > Se adjuntan los scripts de creación de la política de fila y la cluster key para su revisión y aprobación humana antes de su aplicación.
