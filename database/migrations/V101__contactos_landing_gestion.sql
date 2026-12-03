-- =============================================================================
-- V101: Gestión de contactos de la landing (estado, observaciones, soft delete)
-- =============================================================================
--
-- Extiende contactos_landing (V100) para que el equipo interno (superadmin y
-- usuarios de la allowlist) pueda dar seguimiento a cada contacto:
--   * estado         PENDIENTE (default) | CONTACTADO | AGENDADO | COMPLETADO
--   * observaciones  notas libres del seguimiento
--   * updated_at / updated_by    auditoría de la última edición
--   * deleted_at / deleted_by    eliminación lógica (soft delete)
--
-- Servicios: formalizesehub-auth / listar-contactos, listar-contacto-id,
--            actualizar-contacto, eliminar-contacto
-- =============================================================================

BEGIN;

ALTER TABLE contactos_landing
    ADD COLUMN IF NOT EXISTS estado        varchar(20) NOT NULL DEFAULT 'PENDIENTE',
    ADD COLUMN IF NOT EXISTS observaciones text,
    ADD COLUMN IF NOT EXISTS updated_at    timestamptz NOT NULL DEFAULT now(),
    ADD COLUMN IF NOT EXISTS updated_by    uuid REFERENCES usuarios(id),
    ADD COLUMN IF NOT EXISTS deleted_at    timestamptz,
    ADD COLUMN IF NOT EXISTS deleted_by    uuid REFERENCES usuarios(id);

ALTER TABLE contactos_landing
    DROP CONSTRAINT IF EXISTS chk_contactos_landing_estado;
ALTER TABLE contactos_landing
    ADD CONSTRAINT chk_contactos_landing_estado
        CHECK (estado IN ('PENDIENTE', 'CONTACTADO', 'AGENDADO', 'COMPLETADO'));

CREATE INDEX IF NOT EXISTS idx_contactos_landing_estado
    ON contactos_landing (estado)
    WHERE deleted_at IS NULL;

COMMIT;
