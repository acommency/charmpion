require('dotenv').config();
const express = require('express'); const helmet = require('helmet'); const cors = require('cors'); const morgan = require('morgan'); const rateLimit = require('express-rate-limit');
const api = require('./routes/api');
const app = express();
app.use(helmet()); app.use(cors({ origin: process.env.CLIENT_ORIGIN === '*' ? '*' : process.env.CLIENT_ORIGIN?.split(',') })); app.use(express.json({limit:'2mb'})); app.use(morgan('dev'));
app.use('/uploads', require('./services/uploads').serve()); app.use('/api/v1', rateLimit({windowMs:15*60*1000,limit:300}), api);
app.use((err,_req,res,_next)=>{ console.error(err); if(err.name==='ZodError') return res.status(400).json({message:'Dữ liệu không hợp lệ.',errors:err.errors}); res.status(err.status||500).json({message:err.status?err.message:'Lỗi máy chủ.'}); });
module.exports = app;
