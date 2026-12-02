import { createInterface } from 'node:readline/promises';
import { stdin, stdout } from 'node:process';
import { createClient } from '@supabase/supabase-js';
import bcrypt from 'bcrypt';

async function secret() {
  if (!stdin.isTTY)
    throw new Error(
      'Chạy trong terminal hoặc cung cấp LENLAB_ADMIN_PASSWORD qua biến môi trường.',
    );
  stdout.write('Mật khẩu admin (tối thiểu 8 ký tự): ');
  stdin.setRawMode(true);
  stdin.resume();
  return new Promise((resolve, reject) => {
    let value = '';
    const finish = (error) => {
      stdin.off('data', read);
      stdin.setRawMode(false);
      stdin.pause();
      stdout.write('\n');
      if (error) reject(error);
      else resolve(value);
    };
    const read = (buffer) => {
      for (const character of buffer.toString()) {
        if (character === '\u0003') {
          finish(new Error('Đã hủy.'));
          return;
        }
        if (character === '\r' || character === '\n') {
          finish();
          return;
        }
        if (character === '\u007f' || character === '\b') {
          value = value.slice(0, -1);
        } else if (character >= ' ') value += character;
      }
    };
    stdin.on('data', read);
  });
}
try {
  const terminal = createInterface({ input: stdin, output: stdout });
  const email = (
    process.env.LENLAB_ADMIN_EMAIL ||
    (await terminal.question('Email admin mới: '))
  )
    .trim()
    .toLowerCase();
  const name = (
    process.env.LENLAB_ADMIN_NAME ||
    (await terminal.question('Tên quản trị viên: '))
  ).trim();
  terminal.close();
  const password = process.env.LENLAB_ADMIN_PASSWORD || (await secret());
  if (
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    !name ||
    password.length < 8 ||
    password.length > 128
  )
    throw new Error('Email, tên hoặc mật khẩu không hợp lệ.');
  if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY)
    throw new Error('Thiếu cấu hình Supabase backend.');
  const db = createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY,
  );
  const { error } = await db
    .from('users')
    .insert({
      email,
      full_name: name,
      password: await bcrypt.hash(password, 12),
      role: 'admin',
      status: 'active',
    });
  if (error)
    throw new Error(
      error.code === '23505'
        ? 'Email đã tồn tại. Script không ghi đè hoặc tự nâng quyền tài khoản cũ.'
        : 'Không tạo được tài khoản quản trị.',
    );
  console.log(
    'Đã tạo tài khoản admin. Dùng email và mật khẩu vừa nhập để đăng nhập Admin Web.',
  );
} catch (error) {
  console.error(
    error instanceof Error ? error.message : 'Không tạo được tài khoản.',
  );
  process.exitCode = 1;
}
