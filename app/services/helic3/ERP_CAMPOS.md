# Only Home — ERP Siesa · Campos requeridos por consulta (ERP-07)

Documento que define **exactamente qué se le pide al ERP** en cada consulta (entrada) y **qué
campos se esperan de vuelta** (salida). Es el insumo para que el área negocie el plan de consumo
del API con el proveedor (Siesa).

> Fuente de verdad: los objetos de valor del contrato (`Helic3::Erp::Customer`, `Invoice`,
> `AccountStatement`). Una prueba (`erp/campos_spec.rb`) verifica que esta tabla coincide con el código.

## Consultas

### 1. Identificar cliente por cédula — `find_customer(cedula:)`
- **Entrada:** `cedula` (texto)
- **Salida:** un `Customer` (o nada si no existe)

| Campo | Tipo | Descripción |
|---|---|---|
| `cedula` | texto | Documento del cliente |
| `nombre` | texto | Nombre completo |
| `email` | texto | Correo (opcional) |
| `telefono` | texto | Teléfono (opcional) |
| `ciudad` | texto | Ciudad del cliente (opcional); decide si la garantía va a visita técnica |
| `direccion` | texto | Dirección del cliente (opcional); a donde se visita o se recoge |
| `municipio_id` | número | Municipio del catálogo DANE que respalda a `ciudad` (CIU-02, opcional); lo usa la cobertura (CIU-05) |

### 2. Facturas del cliente — `invoices(cedula:)`
- **Entrada:** `cedula` (texto)
- **Salida:** lista de `Invoice` (campos de la tabla de abajo)

### 3. Detalle de una factura — `invoice(number:)`
- **Entrada:** `number` (texto, número de factura)
- **Salida:** un `Invoice` (o nada si no existe)

| Campo | Tipo | Descripción |
|---|---|---|
| `numero` | texto | Número de factura (prefijo + consecutivo, formato del Dash CX) |
| `fecha` | fecha | Fecha de emisión |
| `total` | número | Valor total (COP) |
| `saldo` | número | Saldo pendiente (COP) |
| `estado` | texto | `pagada` / `pendiente` / `vencida` |
| `centro_operacion` | texto | Id de la tienda (C.O.) donde se facturó (opcional); cruza con `helic3_facturas_venta` (IND-08) |
| `centro_operacion_compania` | número | Compañía de la factura (ERP-18b); el mismo id de C.O. es otra tienda según la compañía, por eso el nombre se resuelve por compañía + id |
| `centro_operacion_nombre` | texto | Nombre de la tienda (C.O.), resuelto desde la lista de centros de Siesa por compañía + id (ERP-18b) |
| `items` | lista | Detalle de líneas (`InvoiceItem`, opcional) — ver tabla abajo |

#### Ítem de factura (`InvoiceItem`)

| Campo | Tipo | Descripción |
|---|---|---|
| `referencia` | texto | Código del producto en el ERP (va a la ficha como `producto_referencia`) |
| `descripcion` | texto | Nombre del producto |
| `cantidad` | número | Unidades |
| `valor` | número | Valor de la línea (COP) |

### 4. Estado de cuenta — `account_statement(cedula:)`
- **Entrada:** `cedula` (texto)
- **Salida:** un `AccountStatement` (o nada si no existe)

| Campo | Tipo | Descripción |
|---|---|---|
| `cedula` | texto | Documento del cliente |
| `saldo_total` | número | Suma de saldos pendientes (COP) |
| `facturas_pendientes` | número | Cantidad de facturas sin pagar |
| `al_dia` | booleano | `true` si no tiene facturas vencidas |

## Resumen para negociar con el proveedor

El API de Siesa debe permitir, como mínimo:
1. **Buscar un cliente por cédula** y devolver: cédula, nombre, email, teléfono, ciudad, dirección.
2. **Listar las facturas de un cliente** con: número, fecha, total, saldo, estado, centro de operación (tienda).
3. **Consultar una factura** por número, con su detalle de líneas (referencia, descripción, cantidad, valor).
4. **Obtener el estado de cuenta** (saldo total, número de pendientes, si está al día).

Campos clave de identificación/entrada: **cédula** (cliente) y **número de factura**.
