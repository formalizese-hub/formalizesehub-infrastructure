-- =====================================================
-- V111: Marcar como agotadas las recargas que llegaron a su tope
-- =====================================================
-- Desde este cambio el cobro (redistribuciones/shared/cobrar-factura.ts) no
-- sobregira: si ninguna recarga tiene cupo, bloquea la generación con 402, y
-- la recarga que llega a su tope queda agotado = TRUE con agotado_at.
--
-- Antes, el sobregiro dejaba la recarga más reciente con
-- documentos_consumidos > documentos_comprados y agotado = FALSE, y algunos
-- contadores ajustados a mano quedaron en su tope sin la bandera. Aquí se
-- corrigen. No se tocan los contadores: un sobregiro anterior sigue restando
-- del saldo (el saldo suma todas las recargas, agotadas o no).
-- =====================================================
BEGIN;

UPDATE organizacion_creditos
SET agotado    = TRUE,
    agotado_at = COALESCE(agotado_at, NOW())
WHERE documentos_consumidos >= documentos_comprados
  AND agotado = FALSE;

COMMIT;
