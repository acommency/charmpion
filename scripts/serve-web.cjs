'use strict';

// Serves the two Flutter web apps on this machine: the shop on port 8080 and
// the admin app on port 8081 (when it has been built).

const path = require('node:path');
const fs = require('node:fs');
const express = require('../backend/node_modules/express');

const sites = [
  { name: 'charmpion-web', label: 'Charmpion', port: 8080, root: '../frontend/build/web', required: true },
  { name: 'charmpion-admin', label: 'Charmpion quản trị', port: 8081, root: '../frontend/build/web_admin', required: false },
];

for (const site of sites) {
  const webRoot = path.resolve(__dirname, site.root);
  if (!fs.existsSync(path.join(webRoot, 'index.html'))) {
    if (site.required) throw new Error(`Build the Flutter web app (${site.root}) before starting the web server.`);
    console.warn(`${site.label}: ${site.root} has not been built, skipped.`);
    continue;
  }
  const app = express();
  app.get('/__charmpion_health', (_req, res) => {
    res.json({ status: 'ok', app: site.name });
  });
  app.use(express.static(webRoot));
  app.get('*', (_req, res) => res.sendFile(path.join(webRoot, 'index.html')));
  app.listen(site.port, '127.0.0.1', () => {
    console.log(`${site.label}: http://localhost:${site.port}`);
  }).on('error', error => {
    console.error(`${site.label}: ${error.message}`);
    process.exitCode = 1;
  });
}
