-- V103: Enum tipo_asignacion y tabla proveedor_centro_costo (enlace proveedor <-> centro de costo).
--
-- Notas de esquema:
--   * empresas.id y proveedores.id son VARCHAR (ids de aplicación, NO uuid; ver V36/V38/V53),
--     por eso empresa_id y proveedor_id son VARCHAR(50), igual que en V102.
--   * centros_costo.id y usuarios.id son UUID.
--   * Solo el tipo PROVEEDOR tiene lógica en esta entrega; DIRECCION_ENTREGA y PORCENTAJE
--     quedan como estructura de datos.

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'tipo_asignacion') THEN
        CREATE TYPE tipo_asignacion AS ENUM ('PROVEEDOR', 'DIRECCION_ENTREGA', 'PORCENTAJE');
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS proveedor_centro_costo (
    id                UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id        VARCHAR(50)      NOT NULL REFERENCES empresas(id),
    proveedor_id      VARCHAR(50)      NOT NULL REFERENCES proveedores(id),
    centro_costo_id   UUID             NOT NULL REFERENCES centros_costo(id),
    tipo_asignacion   tipo_asignacion  NOT NULL,
    porcentaje        NUMERIC(5,2),
    direccion_entrega TEXT,
    created_at        TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    created_by        UUID             REFERENCES usuarios(id) ON DELETE SET NULL,
    updated_by        UUID             REFERENCES usuarios(id) ON DELETE SET NULL,
    deleted_at        TIMESTAMPTZ,
    deleted_by        UUID             REFERENCES usuarios(id) ON DELETE SET NULL,
    CONSTRAINT chk_porcentaje_por_tipo CHECK (
        (tipo_asignacion = 'PORCENTAJE' AND porcentaje IS NOT NULL AND porcentaje > 0 AND porcentaje <= 100)
        OR (tipo_asignacion = 'PROVEEDOR' AND (porcentaje IS NULL OR porcentaje = 100))
        OR (tipo_asignacion = 'DIRECCION_ENTREGA')
    )
);

-- Unicidad parcial por tipo (solo registros no eliminados)
CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_proveedor
    ON proveedor_centro_costo (empresa_id, proveedor_id)
    WHERE tipo_asignacion = 'PROVEEDOR' AND deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_porcentaje
    ON proveedor_centro_costo (empresa_id, proveedor_id, centro_costo_id)
    WHERE tipo_asignacion = 'PORCENTAJE' AND deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pcc_direccion
    ON proveedor_centro_costo (empresa_id, proveedor_id, direccion_entrega)
    WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL;

-- Índices de búsqueda sobre FK
CREATE INDEX IF NOT EXISTS idx_pcc_empresa_proveedor
    ON proveedor_centro_costo (empresa_id, proveedor_id);

CREATE INDEX IF NOT EXISTS idx_pcc_proveedor
    ON proveedor_centro_costo (proveedor_id);

CREATE INDEX IF NOT EXISTS idx_pcc_centro_costo
    ON proveedor_centro_costo (centro_costo_id);

CREATE INDEX IF NOT EXISTS idx_pcc_created_by
    ON proveedor_centro_costo (created_by);

CREATE INDEX IF NOT EXISTS idx_pcc_updated_by
    ON proveedor_centro_costo (updated_by);

CREATE INDEX IF NOT EXISTS idx_pcc_deleted_by
    ON proveedor_centro_costo (deleted_by);

COMMENT ON TABLE  proveedor_centro_costo                   IS 'Asignaciones de centro de costo por proveedor y empresa';
COMMENT ON COLUMN proveedor_centro_costo.tipo_asignacion   IS 'PROVEEDOR activo; DIRECCION_ENTREGA y PORCENTAJE sin lógica en esta entrega';
COMMENT ON COLUMN proveedor_centro_costo.porcentaje        IS 'Nulo salvo PORCENTAJE (PROVEEDOR admite 100)';
COMMENT ON COLUMN proveedor_centro_costo.direccion_entrega IS 'Texto libre sin normalizar; solo para DIRECCION_ENTREGA';
