-- =====================================================
-- V108: Periodos de plan por organización
-- =====================================================
-- Cada vez que una organización activa un plan se abre un periodo
-- (fecha_inicio) y se cierra (fecha_fin) cuando el plan se cambia o se
-- retira. fecha_fin NULL = plan vigente.
--
-- El detalle de consumo de documentos se obtiene de las facturas cobradas
-- (facturas.cobrada_at) dentro del periodo; no requiere otra tabla.
--
-- El periodo se mantiene con un trigger sobre organizaciones.plan_id para que
-- cualquier camino que asigne o cambie el plan (crear/actualizar organización,
-- scripts, SQL manual) quede registrado en un solo lugar.
-- =====================================================
BEGIN;

CREATE TABLE IF NOT EXISTS organizacion_planes (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    organizacion_id UUID NOT NULL REFERENCES organizaciones(id) ON DELETE RESTRICT,
    plan_id         UUID NOT NULL REFERENCES planes(id),
    fecha_inicio    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    fecha_fin       TIMESTAMPTZ,
    CONSTRAINT chk_organizacion_planes_fechas CHECK (fecha_fin IS NULL OR fecha_fin >= fecha_inicio)
);

COMMENT ON TABLE organizacion_planes IS 'Historial de planes activados por organización. fecha_fin NULL = plan vigente.';
COMMENT ON COLUMN organizacion_planes.fecha_inicio IS 'Momento en que se activó el plan.';
COMMENT ON COLUMN organizacion_planes.fecha_fin IS 'Momento en que el plan dejó de estar activo (cambio o retiro). NULL si sigue vigente.';

-- Un solo periodo vigente por organización.
CREATE UNIQUE INDEX IF NOT EXISTS uq_organizacion_planes_vigente
    ON organizacion_planes(organizacion_id)
    WHERE fecha_fin IS NULL;

CREATE INDEX IF NOT EXISTS idx_organizacion_planes_org
    ON organizacion_planes(organizacion_id, fecha_inicio DESC);

-- Consulta de consumo: facturas cobradas por empresa y fecha de cobro.
CREATE INDEX IF NOT EXISTS idx_facturas_cobrada_at
    ON facturas(empresa_id, cobrada_at)
    WHERE cobrada = TRUE;

-- ─── Trigger: abrir/cerrar periodos al cambiar organizaciones.plan_id ────────
CREATE OR REPLACE FUNCTION fn_organizacion_planes_periodo() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF NEW.plan_id IS NOT DISTINCT FROM OLD.plan_id THEN
            RETURN NEW;
        END IF;
        UPDATE organizacion_planes
        SET fecha_fin = NOW()
        WHERE organizacion_id = NEW.id AND fecha_fin IS NULL;
    END IF;

    IF NEW.plan_id IS NOT NULL THEN
        INSERT INTO organizacion_planes (organizacion_id, plan_id)
        VALUES (NEW.id, NEW.plan_id);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_organizacion_planes_periodo ON organizaciones;
CREATE TRIGGER trg_organizacion_planes_periodo
    AFTER INSERT OR UPDATE OF plan_id ON organizaciones
    FOR EACH ROW EXECUTE FUNCTION fn_organizacion_planes_periodo();

-- ─── Backfill: periodo vigente de las organizaciones que ya tienen plan ──────
-- No se conoce el momento exacto de activación: se toma la primera recarga
-- (el crédito inicial se crea al asignar el plan) y, si no hay, la creación
-- de la organización.
-- Nunca antes del corte del cobro (2026-09-01, V72): las facturas anteriores
-- se marcaron cobradas sin descontar documentos, así que no son consumo del
-- plan. Esta es la única vez que se usa esa fecha; desde aquí, los planes
-- nuevos toman la fecha real de asignación (trigger) y no hay fecha fija en
-- el código.
INSERT INTO organizacion_planes (organizacion_id, plan_id, fecha_inicio)
SELECT o.id,
       o.plan_id,
       GREATEST(
           COALESCE(
               (SELECT MIN(c.created_at) FROM organizacion_creditos c WHERE c.organizacion_id = o.id),
               o.created_at
           ),
           TIMESTAMPTZ '2026-09-01 00:00:00-05'
       )
FROM organizaciones o
WHERE o.plan_id IS NOT NULL
  AND o.deleted_at IS NULL
  AND NOT EXISTS (
      SELECT 1 FROM organizacion_planes p WHERE p.organizacion_id = o.id AND p.fecha_fin IS NULL
  );

COMMIT;
