import { query } from './db';

export const audit = (adminId: string, action: string, target: string, details?: object) =>
  query('INSERT INTO admin_audit_log (admin_id, action, target, details) VALUES ($1, $2, $3, $4)', [
    adminId, action, target, details ? JSON.stringify(details) : null,
  ]);
