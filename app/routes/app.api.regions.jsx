import pool from "../pg.server.js";

export async function loader() {
  const result = await pool.query('SELECT * FROM regions;');
  return result.rows;
}
export async function action({ request }) {
  const body = await request.json();

  await pool.query(
    'INSERT INTO regions (code, name, shop_domain, status) VALUES ($1, $2, $3, $4)',
    [body.code, body.name, body.shop_domain, true]
  );

  return { success: true };
}