-- V105: Migración de datos del arreglo legado empresas.centro_costo (TEXT[]) hacia centros_costo.
--
-- Reglas:
--   * unnest(centro_costo) WITH ORDINALITY: cada elemento conserva su posición (ordinal) en el arreglo.
--   * Se descartan elementos NULL o vacíos tras trim().
--   * Duplicados (misma empresa, mismo valor recortado): se conserva la primera posición.
--   * codigo = descripcion = valor recortado; activo = TRUE.
--   * created_at = NOW() + ordinal * 1 ms, para que el orden de creación refleje el orden del arreglo.
--   * Idempotente: no inserta si la empresa ya tiene un centro no eliminado con ese codigo.
--     No modifica ni elimina centros existentes.
--   * empresas.id es VARCHAR (no UUID); centros_costo.empresa_id es VARCHAR(50).
--
-- Usuario de sistema:
--   created_by / updated_by tienen FK a usuarios(id), por lo que un UUID arbitrario fallaría.
--   Se crea (si no existe) el usuario técnico fijo
--     00000000-0000-0000-0000-000000000099  (username 'sistema-migracion-centros-costo')
--   deshabilitado: activo = FALSE, deleted_at establecido y password '!' (no es un hash bcrypt
--   válido, no permite autenticación). Su organización y rol se toman de filas existentes
--   (son NOT NULL); al estar inactivo y borrado lógicamente no participa en listados ni login.
--   Este UUID identifica los centros creados por esta migración; la reversa
--   (database/rollback/R105__revertir_migrar_centro_costo_legado.sql) se basa en él.

DO $$
DECLARE
    v_sistema_id CONSTANT UUID := '00000000-0000-0000-0000-000000000099';
    v_org_id  UUID;
    v_rol_id  UUID;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM usuarios WHERE id = v_sistema_id) THEN
        SELECT id INTO v_org_id FROM organizaciones ORDER BY created_at, id LIMIT 1;
        SELECT id INTO v_rol_id FROM roles
         ORDER BY (lower(nombre) = 'admin'), created_at, id LIMIT 1;

        IF v_org_id IS NULL OR v_rol_id IS NULL THEN
            -- Sin organización o rol no se puede crear el usuario de sistema (columnas NOT NULL).
            -- Si además hay datos por migrar, la migración debe fallar en lugar de dejar filas sin marca.
            IF EXISTS (SELECT 1 FROM empresas WHERE cardinality(centro_costo) > 0) THEN
                RAISE EXCEPTION 'V105: no hay organizaciones/roles para crear el usuario de sistema % requerido por la migración', v_sistema_id;
            END IF;
        ELSE
            INSERT INTO usuarios (id, organizacion_id, rol_id, username, password, nombre, activo, deleted_at)
            VALUES (v_sistema_id, v_org_id, v_rol_id, 'sistema-migracion-centros-costo', '!',
                    'Sistema (migración centros de costo)', FALSE, NOW())
            ON CONFLICT DO NOTHING;
        END IF;
    END IF;
END $$;

INSERT INTO centros_costo (empresa_id, codigo, descripcion, activo, created_at, updated_at, created_by, updated_by)
SELECT f.empresa_id,
       f.valor,
       f.valor,
       TRUE,
       NOW() + (f.ordinal * INTERVAL '1 millisecond'),
       NOW() + (f.ordinal * INTERVAL '1 millisecond'),
       '00000000-0000-0000-0000-000000000099'::uuid,
       '00000000-0000-0000-0000-000000000099'::uuid
FROM (
    SELECT DISTINCT ON (x.empresa_id, x.valor)
           x.empresa_id, x.valor, x.ordinal
    FROM (
        SELECT e.id AS empresa_id,
               btrim(u.valor) AS valor,
               u.ordinal
        FROM empresas e
        CROSS JOIN LATERAL unnest(e.centro_costo) WITH ORDINALITY AS u(valor, ordinal)
        WHERE u.valor IS NOT NULL
          AND btrim(u.valor) <> ''
    ) x
    ORDER BY x.empresa_id, x.valor, x.ordinal
) f
WHERE EXISTS (SELECT 1 FROM usuarios WHERE id = '00000000-0000-0000-0000-000000000099')
  AND NOT EXISTS (
        SELECT 1
        FROM centros_costo cc
        WHERE cc.empresa_id = f.empresa_id
          AND cc.codigo = f.valor
          AND cc.deleted_at IS NULL
  )
ON CONFLICT DO NOTHING;
