import pg from 'pg';
import { required } from './env';

pg.types.setTypeParser(20, (v) => Number(v)); // int8 -> number

const globalForPool = globalThis as unknown as { pool?: pg.Pool };

function pool(): pg.Pool {
  globalForPool.pool ??= new pg.Pool({
    connectionString: required('DATABASE_URL'),
    max: 5,
    idleTimeoutMillis: 10_000,
  });
  return globalForPool.pool;
}

// Rows are shaped by the SQL at each call site.
export async function query<T = any>(sql: string, params: unknown[] = []): Promise<T[]> {
  return (await pool().query(sql, params)).rows as T[];
}

export async function one<T = any>(sql: string, params: unknown[] = []): Promise<T | undefined> {
  return (await query<T>(sql, params))[0];
}

export async function transaction<T>(fn: (c: pg.PoolClient) => Promise<T>): Promise<T> {
  const client = await pool().connect();
  try {
    await client.query('BEGIN');
    const out = await fn(client);
    await client.query('COMMIT');
    return out;
  } catch (e) {
    await client.query('ROLLBACK');
    throw e;
  } finally {
    client.release();
  }
}
