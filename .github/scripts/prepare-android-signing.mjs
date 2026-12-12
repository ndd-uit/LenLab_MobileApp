import { mkdir, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { homedir } from 'node:os';
import { join } from 'node:path';

const encoded = process.env.ANDROID_TEST_KEYSTORE_B64;
if (!encoded || !/^[A-Za-z0-9+/=\r\n]+$/.test(encoded)) {
  throw new Error('Missing or invalid ANDROID_TEST_KEYSTORE_B64 repository secret.');
}
const directory = join(homedir(), '.android');
const path = join(directory, 'debug.keystore');
await mkdir(directory, { recursive: true });
await writeFile(path, Buffer.from(encoded, 'base64'), { mode: 0o600 });
const certificate = execFileSync('keytool', [
  '-list', '-keystore', path, '-alias', 'androiddebugkey',
  '-storepass', 'android', '-J-Duser.language=en', '-J-Duser.country=US',
], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const expected = '4D:F4:32:DB:3F:D7:F0:15:D8:16:E2:CD:0A:8F:0E:C7:FB:2D:3A:52:1D:12:0F:E9:74:24:BE:81:70:2E:80:0D';
if (!certificate.includes(expected)) {
  throw new Error('Signing certificate differs from the installed LENLAB test APKs.');
}
console.log('Verified the existing LENLAB internal test signing certificate.');
