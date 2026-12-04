-- V99: Separar la configuración y el resultado de inventario de los snapshots
-- de tesorería/contabilidad.

ALTER TABLE homologacion_productos
    ADD COLUMN IF NOT EXISTS inventario_json JSONB;

COMMENT ON COLUMN homologacion_productos.inventario_json IS
    'Configuración propia de inventario. Incluye retenciones por producto cuando la empresa usa Epsilon.';

ALTER TABLE causacion_detalle_item
    ADD COLUMN IF NOT EXISTS inventario_json_snapshot JSONB;

COMMENT ON COLUMN causacion_detalle_item.inventario_json_snapshot IS
    'Snapshot de inventario por ítem: impuestos, otros impuestos y retenciones calculadas; contrato para la futura salida Epsilon.';
