-- Las asignaciones DIRECCION_ENTREGA no son representables en el índice original ux_pcc_direccion
-- (dependen de ciudad). Se eliminan lógicamente antes de restituir el esquema anterior.
-- Elimina datos (direcciones guardadas): ejecutar solo después de retirar el código que las escribe.
UPDATE proveedor_centro_costo
   SET deleted_at = COALESCE(deleted_at, NOW())
 WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL;

DROP INDEX IF EXISTS ux_pcc_direccion_clave;
DROP INDEX IF EXISTS ux_pcc_direccion_ciudad;
ALTER TABLE proveedor_centro_costo DROP CONSTRAINT IF EXISTS chk_pcc_direccion_ciudad;
ALTER TABLE proveedor_centro_costo
    DROP COLUMN IF EXISTS direccion_entrega_clave,
    DROP COLUMN IF EXISTS direccion_entrega_ciudad;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_direccion
    ON proveedor_centro_costo (empresa_id, proveedor_id, direccion_entrega)
    WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL;

DROP INDEX IF EXISTS idx_facturas_direccion_sin_clave;
DROP INDEX IF EXISTS idx_facturas_direccion_entrega;
ALTER TABLE facturas DROP CONSTRAINT IF EXISTS chk_facturas_direccion_origen;
ALTER TABLE facturas
    DROP COLUMN IF EXISTS direccion_entrega_clave,
    DROP COLUMN IF EXISTS direccion_entrega_origen,
    DROP COLUMN IF EXISTS direccion_entrega_departamento,
    DROP COLUMN IF EXISTS direccion_entrega_ciudad,
    DROP COLUMN IF EXISTS direccion_entrega_texto;
