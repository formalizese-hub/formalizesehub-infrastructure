-- V110: Tipo de asignación por factura (override manual de DIRECCION_ENTREGA vs PORCENTAJE).
-- Nulo = la factura usa la estrategia resuelta por proveedor/empresa.
ALTER TABLE facturas
    ADD COLUMN IF NOT EXISTS tipo_asignacion_override tipo_asignacion;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_facturas_tipo_asignacion_override') THEN
        ALTER TABLE facturas ADD CONSTRAINT chk_facturas_tipo_asignacion_override
            CHECK (tipo_asignacion_override IS NULL
                   OR tipo_asignacion_override IN ('DIRECCION_ENTREGA', 'PORCENTAJE'));
    END IF;
END $$;

COMMENT ON COLUMN facturas.tipo_asignacion_override IS
    'Tipo de asignación de centro de costo elegido manualmente para esta factura (DIRECCION_ENTREGA o PORCENTAJE). Nulo: se usa la estrategia del proveedor o de la empresa';

-- ROLLBACK (referencia; este repositorio no versiona scripts de reversa aparte):
-- ALTER TABLE facturas DROP CONSTRAINT IF EXISTS chk_facturas_tipo_asignacion_override;
-- ALTER TABLE facturas DROP COLUMN IF EXISTS tipo_asignacion_override;
