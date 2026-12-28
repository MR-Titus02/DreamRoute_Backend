import mysql from 'mysql2/promise';

const requiredEnv = [
  'DB_USER',
  'DB_PASSWORD',
  'DB_NAME',
];

for (const key of requiredEnv) {
  if (!process.env[key]) {
    throw new Error(
      `Missing required database environment variable: ${key}`
    );
  }
}

const pool = mysql.createPool({
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,

  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,

  enableKeepAlive: true,
  keepAliveInitialDelay: 0,
});

export const testConnection = async () => {
  const connection = await pool.getConnection();

  try {
    await connection.ping();
    console.log('MySQL database connected successfully');
  } finally {
    connection.release();
  }
};

export default pool;