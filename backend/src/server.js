require('dotenv').config();
const app = require('./app'); const port = process.env.PORT || 3000;
app.listen(port, '0.0.0.0', () => console.log(`Charmpion API đang chạy tại http://localhost:${port}/api/v1`));
