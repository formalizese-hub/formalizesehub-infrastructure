-- facturas: dirección efectiva guardada al ingerir (solo recibidas; nulas en facturas anteriores)
ALTER TABLE facturas
    ADD COLUMN IF NOT EXISTS direccion_entrega_texto         TEXT,
    ADD COLUMN IF NOT EXISTS direccion_entrega_ciudad        VARCHAR(10),
    ADD COLUMN IF NOT EXISTS direccion_entrega_departamento  VARCHAR(10),
    ADD COLUMN IF NOT EXISTS direccion_entrega_origen        VARCHAR(10),
    ADD COLUMN IF NOT EXISTS direccion_entrega_clave         TEXT;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_facturas_direccion_origen') THEN
        ALTER TABLE facturas ADD CONSTRAINT chk_facturas_direccion_origen
            CHECK (direccion_entrega_origen IS NULL OR direccion_entrega_origen IN ('ENTREGA', 'RECEPTOR'));
    END IF;
END $$;

-- Derivación y resolución: empresa y proveedor primero, luego ciudad y clave.
CREATE INDEX IF NOT EXISTS idx_facturas_direccion_entrega
    ON facturas (empresa_id, proveedor_id, direccion_entrega_ciudad, direccion_entrega_clave)
    WHERE direccion_entrega_clave IS NOT NULL AND deleted_at IS NULL;

-- Direcciones con texto que no se pudo normalizar (clave nula): advertencia del modal.
CREATE INDEX IF NOT EXISTS idx_facturas_direccion_sin_clave
    ON facturas (empresa_id, proveedor_id)
    WHERE direccion_entrega_texto IS NOT NULL AND direccion_entrega_clave IS NULL AND deleted_at IS NULL;

-- proveedor_centro_costo: ciudad y clave de la asignación DIRECCION_ENTREGA
ALTER TABLE proveedor_centro_costo
    ADD COLUMN IF NOT EXISTS direccion_entrega_ciudad VARCHAR(10),
    ADD COLUMN IF NOT EXISTS direccion_entrega_clave  TEXT;

-- Reemplazo del índice único: un índice por granularidad
DROP INDEX IF EXISTS ux_pcc_direccion;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_direccion_ciudad
    ON proveedor_centro_costo (empresa_id, proveedor_id, direccion_entrega_ciudad)
    WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL
      AND direccion_entrega_clave IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_direccion_clave
    ON proveedor_centro_costo (empresa_id, proveedor_id, direccion_entrega_ciudad, direccion_entrega_clave)
    WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL
      AND direccion_entrega_clave IS NOT NULL;

-- Ciudad obligatoria para DIRECCION_ENTREGA, sin invalidar filas existentes
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_pcc_direccion_ciudad') THEN
        ALTER TABLE proveedor_centro_costo ADD CONSTRAINT chk_pcc_direccion_ciudad
            CHECK (tipo_asignacion <> 'DIRECCION_ENTREGA' OR direccion_entrega_ciudad IS NOT NULL)
            NOT VALID;
    END IF;
END $$;

COMMENT ON COLUMN facturas.direccion_entrega_clave IS 'Clave_Normalizada de la dirección efectiva; sin país, departamento ni ciudad. Calculada en la ingesta con normalizador-direccion.ts. Nula con texto no nulo = dirección no normalizable';
COMMENT ON COLUMN proveedor_centro_costo.direccion_entrega_clave IS 'Nula = asignación por ciudad; no nula = asignación por dirección exacta dentro de la ciudad';
