-- V104__add_usar_centros_costo_empresas.sql
-- Flag por empresa que habilita la gestión de centros de costo por proveedor.
-- La columna empresas.centro_costo (TEXT[]) se conserva sin cambios pero queda obsoleta.

ALTER TABLE empresas
    ADD COLUMN IF NOT EXISTS usar_centros_costo BOOLEAN NOT NULL DEFAULT FALSE;

COMMENT ON COLUMN empresas.usar_centros_costo IS 'true = la empresa gestiona centros de costo por proveedor; false = no los usa';

COMMENT ON COLUMN empresas.centro_costo IS 'OBSOLETA: reemplazada por la gestión de centros de costo por proveedor (ver usar_centros_costo). Se conserva solo por compatibilidad; no usar en código nuevo.';
