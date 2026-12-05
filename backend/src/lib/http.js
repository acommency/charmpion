const db = require('../config/db');
const { z } = require('zod');

const idSchema = z.coerce.number().int().positive().safe();
const route = handler => (req, res, next) => Promise.resolve(handler(req, res)).catch(next);
const httpError = (status, message) => Object.assign(new Error(message), { status });

async function transaction(work) {
  const connection = await db.getConnection();
  try {
    await connection.beginTransaction();
    const result = await work(connection);
    await connection.commit();
    return result;
  } catch (error) {
    await connection.rollback();
    throw error;
  } finally {
    connection.release();
  }
}

module.exports = { idSchema, route, httpError, transaction };
