'use strict';

const path = require('node:path');
const fs = require('node:fs');
const express = require('../backend/node_modules/express');

const webRoot = path.resolve(__dirname, '../frontend/build/web');
if (!fs.existsSync(path.join(webRoot, 'index.html'))) {
  throw new Error('Build the Flutter web app before starting the web server.');
}

const app = express();
app.get('/__charmpion_health', (_req, res) => {
  res.json({ status: 'ok', app: 'charmpion-web' });
});
app.use(express.static(webRoot));
app.get('*', (_req, res) => res.sendFile(path.join(webRoot, 'index.html')));
app.listen(8080, '127.0.0.1', () => {
  console.log('Charmpion: http://localhost:8080');
}).on('error', error => {
  console.error(error.message);
  process.exitCode = 1;
});
