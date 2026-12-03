-- =============================================================================
-- V100: Contactos de la landing (formulario público)
-- =============================================================================
--
-- Guarda los datos que los visitantes envían desde el formulario de contacto
-- de la landing (reemplaza el contacto por WhatsApp). Es una tabla de
-- prospectos sin sesión: no lleva organizacion_id ni empresa_id.
--
-- Servicio: formalizesehub-auth / crear-contacto (POST /contacto, público)
-- =============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS contactos_landing (
    id                       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre_completo          varchar(150) NOT NULL,
    telefono                 varchar(30)  NOT NULL,
    correo                   varchar(150),
    ciudad                   varchar(100),
    software_contable        varchar(20)  NOT NULL,
    software_otro            varchar(150),
    acepta_tratamiento_datos boolean      NOT NULL,
    fecha_aceptacion         timestamptz  NOT NULL,
    ip_origen                varchar(45),
    user_agent               varchar(300),
    created_at               timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT chk_contactos_landing_software
        CHECK (software_contable IN ('TNS_VISUAL', 'TNS_NUBE', 'SIIGO', 'EPSILON', 'OTROS')),
    -- software_otro es obligatorio (no vacío) solo cuando el software es OTROS
    CONSTRAINT chk_contactos_landing_software_otro
        CHECK (
            (software_contable = 'OTROS' AND software_otro IS NOT NULL AND btrim(software_otro) <> '')
            OR
            (software_contable <> 'OTROS' AND software_otro IS NULL)
        ),
    CONSTRAINT chk_contactos_landing_acepta_datos
        CHECK (acepta_tratamiento_datos = true)
);

CREATE INDEX IF NOT EXISTS idx_contactos_landing_created_at
    ON contactos_landing (created_at DESC);

COMMIT;
