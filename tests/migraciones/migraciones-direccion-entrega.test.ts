/**
 * Pruebas de integración de la migración V106 y la reversa R106 (direccion-entrega).
 *
 * Requieren PostgreSQL (>= 13, por gen_random_uuid) y la variable DATABASE_URL.
 * Sin DATABASE_URL las pruebas se omiten. Usar una base de datos desechable:
 * las pruebas trabajan en un esquema temporal propio (se elimina al terminar),
 * pero el enum tipo_asignacion de V103 se verifica por nombre en todo el catálogo.
 *
 * Validates: Requirements 3.1, 3.2, 3.8, 3.11, 5.1, 5.2, 5.3, 5.10, 12.1
 */
import * as fs from 'fs';
import * as path from 'path';
import { Client } from 'pg';

const DATABASE_URL = process.env.DATABASE_URL;
const describeDb = DATABASE_URL ? describe : describe.skip;

const DB_DIR = path.resolve(__dirname, '../../database');
const leerSql = (rel: string): string => fs.readFileSync(path.join(DB_DIR, rel), 'utf8');
const porPrefijo = (dir: 'migrations' | 'rollback', prefijo: string): string => {
  const archivo = fs.readdirSync(path.join(DB_DIR, dir)).find(n => n.startsWith(`${prefijo}__`));
  if (!archivo) throw new Error(`No se encontró ${prefijo} en ${dir}`);
  return leerSql(`${dir}/${archivo}`);
};

const SCHEMA = `test_dir_${process.pid}`;
const ORG_ID = '11111111-1111-1111-1111-111111111111';
const ROL_ID = '22222222-2222-2222-2222-222222222222';
const USER_ID = '33333333-3333-3333-3333-333333333333';

// Esquema mínimo de las tablas base que las migraciones asumen (facturas incluye solo lo que V106 usa).
const ESQUEMA_BASE = `
  CREATE TABLE organizaciones (id UUID PRIMARY KEY, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
  CREATE TABLE roles (id UUID PRIMARY KEY, nombre TEXT NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
  CREATE TABLE usuarios (
    id UUID PRIMARY KEY,
    organizacion_id UUID NOT NULL REFERENCES organizaciones(id),
    rol_id UUID NOT NULL REFERENCES roles(id),
    username TEXT NOT NULL UNIQUE,
    password TEXT NOT NULL,
    nombre TEXT NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    deleted_at TIMESTAMPTZ
  );
  CREATE TABLE empresas (id VARCHAR(50) PRIMARY KEY, centro_costo TEXT[] NOT NULL DEFAULT '{}');
  CREATE TABLE proveedores (id VARCHAR(50) PRIMARY KEY);
  CREATE TABLE facturas (
    id SERIAL PRIMARY KEY,
    empresa_id VARCHAR(50) NOT NULL REFERENCES empresas(id),
    proveedor_id VARCHAR(50) REFERENCES proveedores(id),
    cufe TEXT NOT NULL,
    grupo_codigo VARCHAR(2),
    deleted_at TIMESTAMPTZ
  );
`;

const COLUMNAS_FACTURAS = [
  'direccion_entrega_texto',
  'direccion_entrega_ciudad',
  'direccion_entrega_departamento',
  'direccion_entrega_origen',
  'direccion_entrega_clave',
];

describeDb('Migración V106 y reversa R106 (PostgreSQL)', () => {
  let db: Client;
  let cc1: string;
  let cc2: string;

  const q = async <T = Record<string, unknown>>(sql: string, params?: unknown[]): Promise<T[]> =>
    (await db.query(sql, params)).rows as T[];
  const codigoError = async (sql: string, params?: unknown[]) => {
    try {
      await db.query(sql, params);
    } catch (e) {
      return (e as { code?: string }).code;
    }
    return undefined;
  };
  const v106 = () => porPrefijo('migrations', 'V106');
  const r106 = () => porPrefijo('rollback', 'R106');

  const columnas = async (tabla: string) =>
    (
      await q<{ column_name: string }>(
        `SELECT column_name FROM information_schema.columns
          WHERE table_schema = $1 AND table_name = $2`,
        [SCHEMA, tabla]
      )
    ).map(c => c.column_name);
  const indice = async (nombre: string) =>
    (
      await q<{ indexdef: string }>(
        `SELECT indexdef FROM pg_indexes WHERE schemaname = $1 AND indexname = $2`,
        [SCHEMA, nombre]
      )
    )[0];
  const restriccion = async (nombre: string) =>
    (
      await q<{ def: string; convalidated: boolean }>(
        `SELECT pg_get_constraintdef(oid) AS def, convalidated FROM pg_constraint WHERE conname = $1
            AND connamespace = $2::regnamespace`,
        [nombre, SCHEMA]
      )
    )[0];

  // Snapshot de las columnas que existían antes de V106 (las nuevas no cuentan como cambio).
  const snapshotFacturas = () =>
    q(`SELECT id, empresa_id, proveedor_id, cufe, grupo_codigo, deleted_at FROM facturas ORDER BY id`);
  const snapshotPcc = () =>
    q(
      `SELECT id, empresa_id, proveedor_id, centro_costo_id, tipo_asignacion, porcentaje,
              direccion_entrega, deleted_at
         FROM proveedor_centro_costo ORDER BY id`
    );

  const insertCentro = async (empresa: string, codigo: string) =>
    (
      await q<{ id: string }>(
        `INSERT INTO centros_costo (empresa_id, codigo) VALUES ($1, $2) RETURNING id`,
        [empresa, codigo]
      )
    )[0].id;

  // Asignación DIRECCION_ENTREGA con las columnas de V106 (ciudad y clave nulas = por ciudad).
  const insDir = (
    proveedor: string,
    cc: string,
    ciudad: string | null,
    clave: string | null,
    texto: string | null = clave ? 'texto' : null
  ) =>
    codigoError(
      `INSERT INTO proveedor_centro_costo
         (empresa_id, proveedor_id, centro_costo_id, tipo_asignacion,
          direccion_entrega, direccion_entrega_ciudad, direccion_entrega_clave)
       VALUES ('E2', $1, $2, 'DIRECCION_ENTREGA', $3, $4, $5)`,
      [proveedor, cc, texto, ciudad, clave]
    );

  beforeAll(async () => {
    db = new Client({ connectionString: DATABASE_URL });
    await db.connect();
    const tipoExistente = await q(
      `SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE t.typname = 'tipo_asignacion' AND n.nspname <> $1`,
      [SCHEMA]
    );
    if (tipoExistente.length > 0) {
      throw new Error(
        'El tipo tipo_asignacion ya existe fuera del esquema de prueba; use una base de datos desechable.'
      );
    }
    await db.query(`DROP SCHEMA IF EXISTS ${SCHEMA} CASCADE`);
    await db.query(`CREATE SCHEMA ${SCHEMA}`);
    await db.query(`SET search_path TO ${SCHEMA}`);
    await db.query(ESQUEMA_BASE);
    await q(`INSERT INTO organizaciones (id) VALUES ($1)`, [ORG_ID]);
    await q(`INSERT INTO roles (id, nombre) VALUES ($1, 'admin')`, [ROL_ID]);
    await q(
      `INSERT INTO usuarios (id, organizacion_id, rol_id, username, password, nombre)
       VALUES ($1, $2, $3, 'u1', 'x', 'U1')`,
      [USER_ID, ORG_ID, ROL_ID]
    );
    await q(`INSERT INTO empresas (id) VALUES ('E1'), ('E2')`);
    await q(`INSERT INTO proveedores (id) VALUES ('P1'), ('P2')`);
    for (const prefijo of ['V102', 'V103', 'V104']) {
      await db.query(porPrefijo('migrations', prefijo));
    }
    // Filas existentes antes de V106: facturas y asignaciones (incluida una DIRECCION_ENTREGA legada).
    await q(
      `INSERT INTO facturas (empresa_id, proveedor_id, cufe, grupo_codigo, deleted_at) VALUES
         ('E2','P1','c1','2',NULL), ('E2','P1','c2','1',NULL), ('E2','P2','c3','2', NOW())`
    );
    cc1 = await insertCentro('E2', 'T1');
    cc2 = await insertCentro('E2', 'T2');
    await q(
      `INSERT INTO proveedor_centro_costo
         (empresa_id, proveedor_id, centro_costo_id, tipo_asignacion, direccion_entrega)
       VALUES ('E2','P1',$1,'PROVEEDOR',NULL), ('E2','P2',$1,'DIRECCION_ENTREGA','Calle legada 1')`,
      [cc1]
    );
  });

  afterAll(async () => {
    if (!db) return;
    await db.query(`SET search_path TO public`);
    await db.query(`DROP SCHEMA IF EXISTS ${SCHEMA} CASCADE`);
    await db.end();
  });

  describe('V106 aplicada sobre datos existentes', () => {
    let facturasAntes: Record<string, unknown>[];
    let pccAntes: Record<string, unknown>[];

    beforeAll(async () => {
      facturasAntes = await snapshotFacturas();
      pccAntes = await snapshotPcc();
      await db.query(v106());
    });

    it('agrega las cinco columnas a facturas, nulas en las filas existentes (Req 3.1, 3.2, 12.1)', async () => {
      const cols = await columnas('facturas');
      expect(cols).toEqual(expect.arrayContaining(COLUMNAS_FACTURAS));
      const filas = await q<Record<string, unknown>>(`SELECT * FROM facturas`);
      expect(filas).toHaveLength(3);
      for (const f of filas) {
        for (const c of COLUMNAS_FACTURAS) expect(f[c]).toBeNull();
      }
    });

    it('define los tipos de las columnas de facturas (Req 3.1)', async () => {
      const cols = await q<{ column_name: string; data_type: string; character_maximum_length: number | null }>(
        `SELECT column_name, data_type, character_maximum_length FROM information_schema.columns
          WHERE table_schema = $1 AND table_name = 'facturas' AND column_name LIKE 'direccion_entrega_%'`,
        [SCHEMA]
      );
      const por = Object.fromEntries(cols.map(c => [c.column_name, c]));
      expect(por.direccion_entrega_texto.data_type).toBe('text');
      expect(por.direccion_entrega_clave.data_type).toBe('text');
      for (const c of ['ciudad', 'departamento', 'origen']) {
        expect(por[`direccion_entrega_${c}`]).toMatchObject({
          data_type: 'character varying',
          character_maximum_length: 10,
        });
      }
    });

    it('agrega ciudad y clave a proveedor_centro_costo (Req 5.1)', async () => {
      expect(await columnas('proveedor_centro_costo')).toEqual(
        expect.arrayContaining(['direccion_entrega_ciudad', 'direccion_entrega_clave'])
      );
    });

    it('no cambia las filas existentes de facturas ni de proveedor_centro_costo (Req 12.1)', async () => {
      expect(await snapshotFacturas()).toEqual(facturasAntes);
      expect(await snapshotPcc()).toEqual(pccAntes);
    });

    it('CHECK chk_facturas_direccion_origen solo admite NULL, ENTREGA o RECEPTOR (Req 3.2, 3.8)', async () => {
      expect(await restriccion('chk_facturas_direccion_origen')).toBeDefined();
      const upd = (origen: string | null) =>
        codigoError(`UPDATE facturas SET direccion_entrega_origen = $1 WHERE cufe = 'c1'`, [origen]);
      expect(await upd('OTRO')).toBe('23514');
      expect(await upd('entrega')).toBe('23514');
      expect(await upd('ENTREGA')).toBeUndefined();
      expect(await upd('RECEPTOR')).toBeUndefined();
      expect(await upd(null)).toBeUndefined();
    });

    it('crea los índices parciales de derivación y de direcciones sin clave (Req 3.11)', async () => {
      const ent = await indice('idx_facturas_direccion_entrega');
      expect(ent.indexdef).not.toMatch(/UNIQUE/);
      expect(ent.indexdef).toMatch(
        /\(empresa_id, proveedor_id, direccion_entrega_ciudad, direccion_entrega_clave\)/
      );
      expect(ent.indexdef).toMatch(/direccion_entrega_clave IS NOT NULL/);
      expect(ent.indexdef).toMatch(/deleted_at IS NULL/);
      const sin = await indice('idx_facturas_direccion_sin_clave');
      expect(sin.indexdef).toMatch(/\(empresa_id, proveedor_id\)/);
      expect(sin.indexdef).toMatch(/direccion_entrega_texto IS NOT NULL/);
      expect(sin.indexdef).toMatch(/direccion_entrega_clave IS NULL/);
      expect(sin.indexdef).toMatch(/deleted_at IS NULL/);
    });

    it('reemplaza ux_pcc_direccion por los dos índices únicos parciales (Req 5.2, 5.3)', async () => {
      expect(await indice('ux_pcc_direccion')).toBeUndefined();
      const ciudad = await indice('ux_pcc_direccion_ciudad');
      const clave = await indice('ux_pcc_direccion_clave');
      for (const i of [ciudad, clave]) {
        expect(i.indexdef).toMatch(/UNIQUE/);
        expect(i.indexdef).toMatch(/deleted_at IS NULL/);
        expect(i.indexdef).toMatch(/DIRECCION_ENTREGA/);
      }
      expect(ciudad.indexdef).toMatch(/direccion_entrega_clave IS NULL/);
      expect(clave.indexdef).toMatch(/direccion_entrega_clave IS NOT NULL/);
    });

    it('chk_pcc_direccion_ciudad exige ciudad en nuevas DIRECCION_ENTREGA y no invalida las existentes (Req 5.1)', async () => {
      const chk = await restriccion('chk_pcc_direccion_ciudad');
      expect(chk).toBeDefined();
      expect(chk.convalidated).toBe(false);
      expect(await insDir('P1', cc1, null, null)).toBe('23514');
      expect(await insDir('P1', cc1, '11001', 'CARRERA 7')).toBeUndefined();
      await q(`DELETE FROM proveedor_centro_costo WHERE proveedor_id = 'P1' AND tipo_asignacion <> 'PROVEEDOR'`);
      // PROVEEDOR sigue sin requerir ciudad
      expect(
        await codigoError(
          `INSERT INTO proveedor_centro_costo (empresa_id, proveedor_id, centro_costo_id, tipo_asignacion)
           VALUES ('E2','P2',$1,'PROVEEDOR')`,
          [cc2]
        )
      ).toBeUndefined();
      await q(`DELETE FROM proveedor_centro_costo WHERE proveedor_id = 'P2' AND tipo_asignacion = 'PROVEEDOR'`);
    });

    it('Asignacion_Ciudad y Asignacion_Direccion de la misma ciudad coexisten; duplicados fallan con 23505 (Req 5.2, 5.3, 5.10)', async () => {
      await q(`DELETE FROM proveedor_centro_costo WHERE tipo_asignacion = 'DIRECCION_ENTREGA'`);
      // Ciudad y dirección de la misma ciudad coexisten, con centros iguales o distintos
      expect(await insDir('P1', cc1, '11001', null)).toBeUndefined();
      expect(await insDir('P1', cc1, '11001', 'CARRERA 7 NUMERO 45 10')).toBeUndefined();
      // Varias direcciones de la misma ciudad
      expect(await insDir('P1', cc2, '11001', 'CALLE 10 NUMERO 5 20')).toBeUndefined();
      // Duplicados: ciudad repetida (aunque cambie el centro) y clave repetida en la misma ciudad
      expect(await insDir('P1', cc2, '11001', null)).toBe('23505');
      expect(await insDir('P1', cc2, '11001', 'CARRERA 7 NUMERO 45 10')).toBe('23505');
      // Otra ciudad, otro proveedor u otra empresa no chocan
      expect(await insDir('P1', cc1, '05001', null)).toBeUndefined();
      expect(await insDir('P1', cc1, '05001', 'CARRERA 7 NUMERO 45 10')).toBeUndefined();
      expect(await insDir('P2', cc1, '11001', null)).toBeUndefined();
      expect(await insDir('P2', cc1, '11001', 'CARRERA 7 NUMERO 45 10')).toBeUndefined();
      // El borrado lógico libera la clave
      await q(
        `UPDATE proveedor_centro_costo SET deleted_at = NOW()
          WHERE proveedor_id = 'P1' AND direccion_entrega_ciudad = '11001' AND direccion_entrega_clave IS NULL`
      );
      expect(await insDir('P1', cc2, '11001', null)).toBeUndefined();
      await q(`DELETE FROM proveedor_centro_costo WHERE tipo_asignacion = 'DIRECCION_ENTREGA'`);
    });

    it('es idempotente: una segunda aplicación no falla ni cambia los datos (Req 12.1)', async () => {
      const facturas = await q(`SELECT * FROM facturas ORDER BY id`);
      const pcc = await q(`SELECT * FROM proveedor_centro_costo ORDER BY id`);
      await expect(db.query(v106())).resolves.toBeDefined();
      expect(await q(`SELECT * FROM facturas ORDER BY id`)).toEqual(facturas);
      expect(await q(`SELECT * FROM proveedor_centro_costo ORDER BY id`)).toEqual(pcc);
      expect(await indice('ux_pcc_direccion_ciudad')).toBeDefined();
      expect(await indice('ux_pcc_direccion_clave')).toBeDefined();
      expect(await restriccion('chk_facturas_direccion_origen')).toBeDefined();
      expect(await restriccion('chk_pcc_direccion_ciudad')).toBeDefined();
    });
  });

  describe('Reversa R106 y reaplicación de V106', () => {
    it('R106 elimina columnas, CHECK e índices, restituye ux_pcc_direccion y borra lógicamente las DIRECCION_ENTREGA (Req 12.1)', async () => {
      await insDir('P1', cc1, '11001', 'CARRERA 7 NUMERO 45 10');
      const facturasAntes = await snapshotFacturas();

      await db.query(r106());

      const colsF = await columnas('facturas');
      for (const c of COLUMNAS_FACTURAS) expect(colsF).not.toContain(c);
      const colsP = await columnas('proveedor_centro_costo');
      expect(colsP).not.toContain('direccion_entrega_ciudad');
      expect(colsP).not.toContain('direccion_entrega_clave');
      for (const i of [
        'idx_facturas_direccion_entrega',
        'idx_facturas_direccion_sin_clave',
        'ux_pcc_direccion_ciudad',
        'ux_pcc_direccion_clave',
      ]) {
        expect(await indice(i)).toBeUndefined();
      }
      expect(await restriccion('chk_facturas_direccion_origen')).toBeUndefined();
      expect(await restriccion('chk_pcc_direccion_ciudad')).toBeUndefined();
      expect((await indice('ux_pcc_direccion')).indexdef).toMatch(/UNIQUE/);

      const activas = await q(
        `SELECT 1 FROM proveedor_centro_costo
          WHERE tipo_asignacion = 'DIRECCION_ENTREGA' AND deleted_at IS NULL`
      );
      expect(activas).toHaveLength(0);
      expect(await q(`SELECT 1 FROM proveedor_centro_costo WHERE tipo_asignacion = 'PROVEEDOR'`)).toHaveLength(1);
      expect(await snapshotFacturas()).toEqual(facturasAntes);
    });

    it('R106 puede ejecutarse dos veces (Req 12.1)', async () => {
      await expect(db.query(r106())).resolves.toBeDefined();
    });

    it('V106 puede volver a aplicarse tras la reversa y restablece el esquema (Req 12.1)', async () => {
      await db.query(v106());
      expect(await columnas('facturas')).toEqual(expect.arrayContaining(COLUMNAS_FACTURAS));
      expect(await columnas('proveedor_centro_costo')).toEqual(
        expect.arrayContaining(['direccion_entrega_ciudad', 'direccion_entrega_clave'])
      );
      expect(await indice('ux_pcc_direccion')).toBeUndefined();
      for (const i of [
        'idx_facturas_direccion_entrega',
        'idx_facturas_direccion_sin_clave',
        'ux_pcc_direccion_ciudad',
        'ux_pcc_direccion_clave',
      ]) {
        expect(await indice(i)).toBeDefined();
      }
      expect(await restriccion('chk_facturas_direccion_origen')).toBeDefined();
      expect(await restriccion('chk_pcc_direccion_ciudad')).toBeDefined();
      expect(await insDir('P1', cc1, '11001', null)).toBeUndefined();
      expect(await insDir('P1', cc1, '11001', 'X')).toBeUndefined();
      expect(await insDir('P1', cc2, '11001', 'X')).toBe('23505');
    });
  });
});
