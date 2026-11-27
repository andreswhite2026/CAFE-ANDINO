# Contexto del Negocio: Café Andino

## 1. Descripción de la Empresa
Café Andino es una empresa colombiana ficticia dedicada a la comercialización de café especial y productos de repostería artesanal. Opera mediante un modelo híbrido omnicanal:
- **Tiendas Físicas:** 3 sedes ubicadas en **Bogotá**, **Medellín** y **Cali**.
- **Tienda Online:** Canal digital nacional que recibe órdenes centralizadas.
- **Equipo Comercial:** Administra el maestro consolidado de clientes y sus niveles de fidelización.

## 2. Catálogo Oficial de Productos y Precios
| Producto | Tipo | Precio Unitario Oficial (COP) |
| :--- | :--- | :--- |
| **Café americano** | Bebida | $6.500 |
| **Croissant** | Alimento | $8.000 |
| **Capuchino** | Bebida | $9.000 |

## 3. Niveles de Fidelización de Clientes
- **Bronce:** Clientes nuevos o de baja recurrencia.
- **Plata:** Clientes recurrentes con compras mensuales constantes.
- **Oro:** Clientes preferenciales con alto volumen de compra y beneficios especiales.

## 4. Fuentes de Datos y Formatos
- **Tiendas Físicas:** Transacciones enviadas en archivos CSV por lotes (`ventas_*.csv`).
- **Tienda Online:** Pedidos emitidos en formato JSON semiestructurado (`pedidos_*.json`) con arrays de items anidados.
- **Maestro de Clientes:** Archivo relacional delimitado por comas (`clientes.csv`).
