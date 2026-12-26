-- V111: Valor de la UVT por año y por organización
-- La UVT cambia cada año y las retenciones deben calcularse con la UVT del año de la
-- factura (fecha_emision). Cada organización registra sus valores desde
-- Configuración Contable → Valor UVT. Reemplaza la lectura del parámetro único
-- 'valor uvt' de parametros_sistema. La migración no carga datos.
BEGIN;
CREATE TABLE IF NOT EXISTS uvt_anual (
    organizacion_id UUID          NOT NULL REFERENCES organizaciones(id) ON DELETE CASCADE,
    anio            SMALLINT      NOT NULL CHECK (anio BETWEEN 2000 AND 2100),
    valor           NUMERIC(12,2) NOT NULL CHECK (valor > 0),
    created_at      TIMESTAMP     NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP     NOT NULL DEFAULT NOW(),
    created_by      UUID REFERENCES usuarios(id) ON DELETE SET NULL,
    updated_by      UUID REFERENCES usuarios(id) ON DELETE SET NULL,
    PRIMARY KEY (organizacion_id, anio)
);
COMMENT ON TABLE  uvt_anual       IS 'Valor de la UVT (Unidad de Valor Tributario) por organización y año calendario.';
COMMENT ON COLUMN uvt_anual.anio  IS 'Año al que aplica la UVT; se compara con el año de facturas.fecha_emision.';
COMMENT ON COLUMN uvt_anual.valor IS 'Valor de la UVT en pesos colombianos.';
COMMIT;
