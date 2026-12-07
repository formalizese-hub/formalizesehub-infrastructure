-- V102: Tabla centros_costo — catálogo normalizado de centros de costo por empresa
-- (reemplaza el arreglo legado empresas.centro_costo TEXT[]).
--
-- Notas de esquema:
--   * empresas.id es VARCHAR (ids de aplicación, NO uuid; ver V26/V51/V88), por eso
--     empresa_id es VARCHAR(50). El id propio del centro de costo sí es UUID.
--   * usuarios.id es UUID (V16): created_by / updated_by / deleted_by son UUID con FK.
--   * Borrado lógico vía deleted_at: la unicidad (empresa_id, codigo) aplica solo
--     a registros no eliminados.

CREATE TABLE IF NOT EXISTS centros_costo (
    id          UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id  VARCHAR(50)   NOT NULL REFERENCES empresas(id),
    codigo      VARCHAR(50)   NOT NULL,
    descripcion TEXT,
    activo      BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_by  UUID          REFERENCES usuarios(id) ON DELETE SET NULL,
    updated_by  UUID          REFERENCES usuarios(id) ON DELETE SET NULL,
    deleted_at  TIMESTAMPTZ,
    deleted_by  UUID          REFERENCES usuarios(id) ON DELETE SET NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_centros_costo_empresa_codigo
    ON centros_costo (empresa_id, codigo)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_centros_costo_empresa
    ON centros_costo (empresa_id);

CREATE INDEX IF NOT EXISTS idx_centros_costo_created_by
    ON centros_costo (created_by);

CREATE INDEX IF NOT EXISTS idx_centros_costo_updated_by
    ON centros_costo (updated_by);

CREATE INDEX IF NOT EXISTS idx_centros_costo_deleted_by
    ON centros_costo (deleted_by);

COMMENT ON TABLE  centros_costo             IS 'Catálogo normalizado de centros de costo por empresa (reemplaza empresas.centro_costo)';
COMMENT ON COLUMN centros_costo.codigo      IS 'Código del centro de costo, único por empresa entre registros no eliminados';
COMMENT ON COLUMN centros_costo.descripcion IS 'Descripción del centro de costo';
COMMENT ON COLUMN centros_costo.activo      IS 'Indica si el centro de costo está disponible para asignación';
COMMENT ON COLUMN centros_costo.created_by  IS 'Usuario que creó el registro';
COMMENT ON COLUMN centros_costo.updated_by  IS 'Último usuario que modificó el registro';
COMMENT ON COLUMN centros_costo.deleted_at  IS 'Marca de borrado lógico';
COMMENT ON COLUMN centros_costo.deleted_by  IS 'Usuario que eliminó lógicamente el registro';
