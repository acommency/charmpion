require('dotenv').config();
require('./lib/zod-vi');
const express = require('express'); const helmet = require('helmet'); const cors = require('cors'); const morgan = require('morgan'); const rateLimit = require('express-rate-limit');
const api = require('./routes/api');
const app = express();
// Behind a reverse proxy (nginx, Cloudflare, ngrok) set TRUST_PROXY to the
// number of proxies in front of the API, so rate limits see each customer's
// own address instead of counting everyone as the proxy.
const trustProxy = process.env.TRUST_PROXY?.trim();
if (trustProxy) app.set('trust proxy', /^\d+$/.test(trustProxy) ? Number(trustProxy) : trustProxy === 'true' || trustProxy);
// Mobile networks put many customers behind one address, so the general limit
// is generous; sign-in, sign-up and password reset have their own tight limits.
const apiLimit = Number(process.env.API_RATE_LIMIT) || 1000;
app.use(helmet()); app.use(cors({ origin: process.env.CLIENT_ORIGIN === '*' ? '*' : process.env.CLIENT_ORIGIN?.split(',') })); app.use(express.json({limit:'2mb'})); app.use(morgan('dev'));
app.use('/uploads', require('./services/uploads').serve()); app.use('/api/v1', rateLimit({windowMs:15*60*1000,limit:apiLimit,standardHeaders:'draft-7',legacyHeaders:false,message:{message:'Bạn thao tác quá nhanh. Vui lòng thử lại sau ít phút.'}}), api);
app.use((err,_req,res,_next)=>{ console.error(err); if(err.name==='ZodError') return res.status(400).json({message:'Dữ liệu không hợp lệ.',errors:err.errors}); res.status(err.status||500).json({message:err.status?err.message:'Lỗi máy chủ.'}); });
module.exports = app;
