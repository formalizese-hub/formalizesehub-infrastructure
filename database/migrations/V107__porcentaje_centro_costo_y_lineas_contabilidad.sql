-- V107: Estrategia por proveedor (DIRECCION_ENTREGA vs PORCENTAJE), centro de costo por
-- línea en detalle_redistribucion, y tabla causacion_detalle_linea para contabilidad.

-- 1. Preferencia_Tipo por proveedor -------------------------------------------------
CREATE TABLE IF NOT EXISTS proveedor_estrategia_centro_costo (
    id              UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id      VARCHAR(50)      NOT NULL REFERENCES empresas(id),
    proveedor_id    VARCHAR(50)      NOT NULL REFERENCES proveedores(id),
    tipo_asignacion tipo_asignacion  NOT NULL,
    created_at      TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    created_by      UUID             REFERENCES usuarios(id) ON DELETE SET NULL,
    updated_by      UUID             REFERENCES usuarios(id) ON DELETE SET NULL,
    deleted_at      TIMESTAMPTZ,
    deleted_by      UUID             REFERENCES usuarios(id) ON DELETE SET NULL
);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_pecc_tipo_alternativo') THEN
        ALTER TABLE proveedor_estrategia_centro_costo ADD CONSTRAINT chk_pecc_tipo_alternativo
            CHECK (tipo_asignacion IN ('DIRECCION_ENTREGA', 'PORCENTAJE'));
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS ux_pecc_proveedor
    ON proveedor_estrategia_centro_costo (empresa_id, proveedor_id)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_pecc_created_by ON proveedor_estrategia_centro_costo (created_by);
CREATE INDEX IF NOT EXISTS idx_pecc_updated_by ON proveedor_estrategia_centro_costo (updated_by);
CREATE INDEX IF NOT EXISTS idx_pecc_deleted_by ON proveedor_estrategia_centro_costo (deleted_by);

COMMENT ON TABLE proveedor_estrategia_centro_costo IS
    'Tipo_Alternativo (DIRECCION_ENTREGA o PORCENTAJE) elegido por proveedor cuando ambos están habilitados';

-- 2. Centro de costo por línea en redistribución contable ---------------------------
ALTER TABLE detalle_redistribucion
    ADD COLUMN IF NOT EXISTS centro_costo VARCHAR(50);

COMMENT ON COLUMN detalle_redistribucion.centro_costo IS
    'Centro de costo de esta línea. Nulo en filas históricas o sin asignación: el exporte usa el centro de la cabecera';

-- 3. Líneas de asiento de causación a detalle (solo tipo_proceso = contabilidad) -----
CREATE TABLE IF NOT EXISTS causacion_detalle_linea (
    id                   UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
    causacion_detalle_id VARCHAR(36)   NOT NULL REFERENCES causacion_detalle(id) ON DELETE CASCADE,
    empresa_id           VARCHAR(50)   NOT NULL REFERENCES empresas(id),
    orden                INTEGER       NOT NULL,
    linea_numero         INTEGER,                      -- nulo en líneas de grupo (retención, valor a pagar)
    factura_producto_id  VARCHAR(36)   REFERENCES factura_productos(id),
    tipo_linea           VARCHAR(20)   NOT NULL,        -- 'subtotal' | 'iva' | 'retencion' | 'reteiva' |
                                                         -- 'reteica' | 'retencion_asumida' | 'valor_pagar' | 'otro'
    concepto             VARCHAR(200),
    cuenta_contable_id   VARCHAR(36)   NOT NULL REFERENCES cuentas_contables(id),
    tipo_movimiento      VARCHAR(1)    NOT NULL CHECK (tipo_movimiento IN ('D', 'C')),
    valor                NUMERIC(15,2) NOT NULL,
    base_imponible       NUMERIC(15,2),
    porcentaje           NUMERIC(7,4),
    iva_mayor_item       BOOLEAN       DEFAULT FALSE,
    centro_costo         VARCHAR(50),                  -- nulo: sin asignación o centro inactivo
    created_at           TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    created_by           UUID          REFERENCES usuarios(id) ON DELETE SET NULL,
    updated_by           UUID          REFERENCES usuarios(id) ON DELETE SET NULL,
    deleted_at           TIMESTAMPTZ,
    deleted_by           UUID          REFERENCES usuarios(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_cdl_causacion
    ON causacion_detalle_linea (causacion_detalle_id)
    WHERE deleted_at IS NULL;

COMMENT ON TABLE causacion_detalle_linea IS
    'Línea del asiento contable de una causación de contabilidad, con su centro de costo. Se arma y persiste al procesar (auto-causacion-detalle); el exporte la lee. Causaciones sin filas aquí (históricas) arman las líneas al exportar, con el centro de la cabecera';

-- ROLLBACK (referencia; este repositorio no versiona scripts de reversa aparte):
-- DROP TABLE IF EXISTS causacion_detalle_linea;
-- ALTER TABLE detalle_redistribucion DROP COLUMN IF EXISTS centro_costo;
-- DROP TABLE IF EXISTS proveedor_estrategia_centro_costo;
