// Images uploaded by administrators are stored on the API server and served
// from /uploads. Files are named randomly and their type is taken from the
// file contents, never from the name or the header the client sent.
const fs = require('node:fs/promises');
const path = require('node:path');
const { randomBytes } = require('node:crypto');
const multer = require('multer');
const express = require('express');
const { z } = require('zod');
const { httpError } = require('../lib/http');

const MAX_BYTES = 5 * 1024 * 1024;
const PUBLIC_PATH = /^\/uploads\/[a-f0-9]{32}\.(jpg|png|webp)$/;

// An image is either a file uploaded here or an external https address
// (release builds of the Android app refuse plain http).
const imageUrl = z.string().trim().max(500).refine(
  value => PUBLIC_PATH.test(value) || (/^https:\/\/\S+$/i.test(value) && URL.canParse(value)),
  'Ảnh phải là ảnh đã tải lên hoặc đường dẫn bắt đầu bằng https://');

const directory = () => path.resolve(process.env.UPLOAD_DIR || path.join(__dirname, '../../uploads'));

function imageType(buffer) {
  if (buffer.length > 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) return 'jpg';
  if (buffer.length > 8 && buffer.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'png';
  if (buffer.length > 12 && buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP') return 'webp';
  return null;
}

const parser = multer({ storage: multer.memoryStorage(), limits: { fileSize: MAX_BYTES, files: 1, fields: 0 } }).single('image');

function receive(req, res) {
  return new Promise((resolve, reject) => parser(req, res, error => {
    if (!error) return resolve(req.file);
    if (error.code === 'LIMIT_FILE_SIZE') return reject(httpError(413, 'Ảnh tối đa 5 MB.'));
    reject(httpError(400, 'Không đọc được ảnh tải lên.'));
  }));
}

async function saveImage(req, res) {
  const file = await receive(req, res);
  if (!file) throw httpError(400, 'Hãy chọn một ảnh.');
  const type = imageType(file.buffer);
  if (!type) throw httpError(415, 'Chỉ nhận ảnh JPG, PNG hoặc WebP.');
  const name = `${randomBytes(16).toString('hex')}.${type}`;
  await fs.mkdir(directory(), { recursive: true });
  await fs.writeFile(path.join(directory(), name), file.buffer, { flag: 'wx' });
  return `/uploads/${name}`;
}

// Deletes a file uploaded here (a customer's old avatar). Other addresses and
// files that are already gone are ignored.
async function removeImage(url) {
  if (!url || !PUBLIC_PATH.test(url)) return;
  await fs.unlink(path.join(directory(), path.basename(url))).catch(() => {});
}

// Images are loaded by the web app from another origin, so they must allow
// cross-origin use; uploaded names are unique, so they can be cached for long.
function serve() {
  return express.static(directory(), {
    immutable: true, maxAge: '365d', index: false, dotfiles: 'deny',
    setHeaders: res => res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin'),
  });
}

module.exports = { saveImage, removeImage, serve, imageType, imageUrl, MAX_BYTES };
