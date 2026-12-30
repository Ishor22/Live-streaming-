// Promotes an existing account to admin: npm run create-admin -- user@example.com
import pg from 'pg';

const email = process.argv[2];
if (!email || !process.env.DATABASE_URL) {
  console.error('Usage: DATABASE_URL=... npm run create-admin -- <email>');
  process.exit(1);
}
const client = new pg.Client({ connectionString: process.env.DATABASE_URL });
await client.connect();
const res = await client.query("UPDATE users SET role = 'admin' WHERE lower(email) = lower($1)", [email]);
console.log(res.rowCount ? 'Promoted to admin.' : 'No account with that email. Register in the app first.');
await client.end();
process.exit(res.rowCount ? 0 : 1);
