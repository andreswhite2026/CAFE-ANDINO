# Guión de Presentación y Defensa Oral (5 Minutos)
## Cómo Exponer tu Proyecto ante los Evaluadores

Si tienes que presentar el proyecto en vivo o compartir pantalla, este es el guion paso a paso que puedes seguir para sonar como un profesional de datos experimentado:

---

### Minuto 1: Introducción y Arquitectura General
> *"Buenos días / tardes. Les presento la solución integral de la plataforma de datos de Café Andino.*  
> *Café Andino opera con tres tiendas físicas en Bogotá, Medellín y Cali que reportan ventas en CSV, y un canal de comercio electrónico que emite pedidos en JSON semiestructurado.*  
> *Para resolver sus necesidades de escalabilidad, costos y privacidad, implementamos una arquitectura Medallion en Snowflake dividida en tres capas dentro de la base de datos `CAFE_ANDINO`:*  
> *1. `RAW`: Donde aterrizan los datos crudos desde stages internos.*  
> *2. `STAGING`: Donde limpiamos tipos de datos, aplanamos documentos JSON y resolvemos inconsistencias.*  
> *3. `ANALYTICS`: Donde residen los modelos agregados, las tablas dinámicas y las vistas listas para BI."*

---

### Minuto 2: Aislamiento de Cargas y Manejo de Errores en CSV (Partes 1 y 2)
*(Muestras en Snowsight la pestaña Databases > CAFE_ANDINO)*
> *"En la capa de cómputo, separamos la infraestructura en dos Virtual Warehouses independientes: `WH_CARGA` y `WH_CONSULTA`. Esto garantiza aislamiento total de recursos: las cargas batch o streams pesados jamás degradan la experiencia analítica de los usuarios.*  
> *En la ingestión de ventas, manejamos escenarios reales de datos defectuosos:*  
> *En el primer archivo detectamos mediante `VALIDATION_MODE` una anomalía tipográfica en la cantidad del producto Capuchino ('dos'). En lugar de descartar el lote, cargamos con `ON_ERROR = CONTINUE`, logrando ingresar los 7 registros válidos y enviando el rechazado a la tabla de auditoría `RAW.VENTAS_RECHAZADAS`.*  
> *Para los siguientes archivos usamos `MERGE INTO`, logrando deduplicación matemática, estandarización de fechas `DD/MM/YYYY` a formato ISO mediante `TRY_TO_DATE`, e imputación automática de precios faltantes cruzando con el catálogo histórico."*

---

### Minuto 3: JSON Semiestructurado y Carga Continua (Partes 3 y 4)
*(Abres una worksheet o muestras las tablas `STAGING.PEDIDOS_DETALLE` y `RESUMEN_DIARIO`)*
> *"Para los pedidos de la tienda online, almacenamos el documento íntegro en `RAW.PEDIDOS` con tipo `VARIANT` y lo transformamos mediante `LATERAL FLATTEN` hacia `STAGING.PEDIDOS_DETALLE`.*  
> *Resolvimos tres desafíos:*  
> *1. Casteo defensivo para cantidades numéricas enviadas como texto.*  
> *2. Enriquecimiento relacional de ciudades ausentes mediante un lookup con `RAW.CLIENTES`.*  
> *3. Desvío de pedidos con arreglo de items vacío hacia `STAGING.PEDIDOS_SIN_ITEMS` para auditoría comercial.*  
> *Para el procesamiento continuo configuramos un `STREAM` CDC y una `TASK` con la condición `SYSTEM$STREAM_HAS_DATA`, eliminando cualquier consumo ocioso de cómputo. El reporte ejecutivo se mantiene sincronizado mediante una `DYNAMIC TABLE` con un lag de 10 minutos."*

---

### Minuto 4: Rendimiento a Escala y Seguridad RBAC (Partes 5 y 6)
*(Muestras la tabla `ANALYTICS.VENTAS_HISTORICO` con sus 5.000.000 de filas)*
> *"Para evaluar rendimiento y optimización de costos, generamos sintéticamente 5 millones de registros en `ANALYTICS.VENTAS_HISTORICO` mediante el generador de filas de Snowflake. Evaluamos los 4 escenarios de caché y aplicamos una clave de agrupamiento `CLUSTER BY (fecha)`, lo que permite un podado eficiente de micro-particiones (Partition Pruning) en filtros temporales.*  
> *En gobernanza y seguridad, estructuramos un modelo RBAC con los roles `R_INGENIERIA`, `R_ANALISIS` y `R_GERENCIA` bajo el principio de menor privilegio.*  
> *Dado que nuestra cuenta opera en Snowflake Standard Edition, implementamos la alternativa oficial arquitectónica recomendada: Vistas Seguras (`SECURE VIEWS`) con funciones condicionales `CURRENT_ROLE()`. Con esto protegemos los correos electrónicos mediante enmascaramiento dinámico y aislamos territorialmente a los analistas únicamente a su sede de Bogotá sin requerir una licencia Enterprise."*

---

### Minuto 5: Equipo de Agentes y Gobernanza (Parte 7)
*(Abres la carpeta `cafe-andino-agentes` en tu editor o en GitHub)*
> *"Finalmente, desarrollamos un equipo de 5 agentes con gobernanza formal estructurado en `cafe-andino-agentes/`: un agente SQL, uno de calidad, uno de seguridad, uno de rendimiento y un agente coordinador.*  
> *El sistema cuenta con límites estrictos o Guardrails: ningún agente puede ejecutar SQL ni alterar políticas de seguridad de forma autónoma. Cada recomendación técnica debe ser validada por un humano y queda registrada en la Bitácora de Uso.*  
> *Probamos esto con un caso de orquestación mixta (rendimiento + fuga de datos) y mediante un guardrail test donde el agente rechazó tajantemente una solicitud para otorgar privilegios administrativos sin aprobación humana.*  
> *Con esto, la plataforma cumple con todos los requisitos funcionales, de costos, de seguridad y de gobernanza exigidos en el ejercicio. Quedo atento a sus preguntas."*
