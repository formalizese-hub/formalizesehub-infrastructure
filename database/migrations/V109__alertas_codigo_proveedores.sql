-- V109: Alertas informativas de código de producto por proveedor
-- Solo informan en la UI (etiquetas). No afectan match_por_descripcion ni el procesamiento.
ALTER TABLE proveedores
    ADD COLUMN IF NOT EXISTS alerta_codigo_duplicado BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS alerta_sin_codigo BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS alerta_codigo_calculada_at TIMESTAMP NULL;

COMMENT ON COLUMN proveedores.alerta_codigo_duplicado
    IS 'true si algún código de producto del proveedor aparece con 2 o más descripciones distintas (ventana de 12 meses). Solo informativo.';
COMMENT ON COLUMN proveedores.alerta_sin_codigo
    IS 'true si el proveedor tiene al menos una línea de producto sin código (ventana de 12 meses). Solo informativo.';
COMMENT ON COLUMN proveedores.alerta_codigo_calculada_at
    IS 'Última vez que se recalcularon las alertas de código (ingesta o sincronización de productos).';
