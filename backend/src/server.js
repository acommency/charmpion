require('dotenv').config();
const app = require('./app');
const migrate = require('./scripts/migrate');
const port = process.env.PORT || 3000;
migrate().then(() => {
  app.listen(port, '0.0.0.0', () => console.log(`Charmpion API đang chạy tại http://localhost:${port}/api/v1`));
}).catch(error => { console.error('Database migration failed:', error.message); process.exit(1); });
