// Vietnamese wording for Zod's built-in validation messages. The app shows the
// first message of a 400 response to the customer, so English defaults such as
// "Array must contain at least 1 element(s)" must never reach them. Messages
// written in a schema (z.string().min(8, '...')) still take precedence.
const { z } = require('zod');

function vietnamese(issue, ctx) {
  switch (issue.code) {
    case 'invalid_type':
      return { message: issue.received === 'undefined' || issue.received === 'null' ? 'Thiếu thông tin bắt buộc.' : 'Dữ liệu không đúng định dạng.' };
    case 'too_small':
      if (issue.type === 'array') return { message: issue.minimum === 1 ? 'Danh sách đang trống.' : `Cần ít nhất ${issue.minimum} mục.` };
      if (issue.type === 'string') return { message: issue.minimum === 1 ? 'Không được để trống.' : `Cần ít nhất ${issue.minimum} ký tự.` };
      return { message: `Giá trị phải từ ${issue.minimum} trở lên.` };
    case 'too_big':
      if (issue.type === 'array') return { message: `Tối đa ${issue.maximum} mục.` };
      if (issue.type === 'string') return { message: `Tối đa ${issue.maximum} ký tự.` };
      return { message: `Giá trị tối đa là ${issue.maximum}.` };
    case 'invalid_string':
      return { message: issue.validation === 'email' ? 'Email không hợp lệ.' : 'Định dạng không hợp lệ.' };
    case 'invalid_enum_value':
    case 'invalid_literal':
    case 'invalid_union':
    case 'invalid_date':
      return { message: 'Giá trị không hợp lệ.' };
    case 'not_integer':
      return { message: 'Phải là số nguyên.' };
    case 'unrecognized_keys':
      return { message: 'Có thông tin không được hỗ trợ.' };
    default:
      return { message: ctx.defaultError && !/^(Invalid|Expected|Required)/.test(ctx.defaultError) ? ctx.defaultError : 'Dữ liệu không hợp lệ.' };
  }
}

z.setErrorMap(vietnamese);
module.exports = { vietnamese };
