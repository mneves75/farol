#!/bin/sh
set -eu
cd "$(dirname "$0")/../site"
if [ "$#" -gt 1 ]; then
  echo "Usage: scripts/verify-live.sh [BASE_URL]" >&2
  exit 2
fi

exec node --input-type=module - "${1-https://mneves75.github.io/farol/}" <<'JS'
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {createReadStream} from 'node:fs';
import {lstat, readFile, readdir} from 'node:fs/promises';
import {extname} from 'node:path';

const base = new URL(process.argv[2]);
assert(base.protocol === 'https:' ||
  (base.protocol === 'http:' && ['localhost','127.0.0.1','[::1]'].includes(base.hostname)),
  'Use HTTPS or a loopback preview');
if (!base.pathname.endsWith('/')) base.pathname += '/';

const {name, version} = JSON.parse(await readFile('package.json', 'utf8'));
assert.equal(name, 'farol-site');
assert.match(version, /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/);
const commit = execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.deepEqual(JSON.parse(await readFile('dist/version.json', 'utf8')), {name, version, commit});
for (const page of ['index.html','en/index.html']) {
  assert((await readFile('dist/' + page,'utf8')).includes(`<meta name="app-commit" content="${commit}">`));
}

const types = {
  '.json':['application/json'], '.html':['text/html'], '.css':['text/css'],
  '.js':['text/javascript','application/javascript'], '.svg':['image/svg+xml'],
  '.txt':['text/plain'], '.xml':['text/xml','application/xml'],
  '.mp4':['video/mp4'], '.vtt':['text/vtt'], '.webp':['image/webp']
};
async function sha256(stream) {
  const hash = createHash('sha256');
  for await (const chunk of stream) hash.update(chunk);
  return hash.digest('hex');
}

const files = new Set(['version.json','index.html','en/index.html','main.js','mark.svg','mini.svg','sitemap.xml',
  'ui-sdk-license.txt']);
for (const lang of ['pt','en']) {
  for (const ext of ['mp4','webp','vtt']) files.add(`farol-${lang}.${ext}`);
  files.add(`launch-${lang}.mp4`);
}
// .nojekyll controls Pages processing and is not a public asset.
assert.deepEqual(new Set(await readdir('dist',{recursive:true})), new Set([...files,'en','.nojekyll']));
for (const file of files) {
  const path = 'dist/' + file;
  const info = await lstat(path);
  assert(info.isFile() && info.size > 0, path);
  const url = new URL(file.replace(/index\.html$/, ''), base);
  const response = await fetch(url, {redirect:'error', cache:'no-store', signal:AbortSignal.timeout(120000)});
  assert.equal(response.status, 200, `${file} returned HTTP ${response.status}`);
  const type = response.headers.get('content-type')?.split(';')[0].trim().toLowerCase();
  assert(types[extname(file)].includes(type), `${file} returned ${type}`);
  const digest = await sha256(response.body);
  assert.equal(digest, await sha256(createReadStream(path)), `SHA-256 mismatch for ${file}`);
  console.log(digest, file);
}
console.log(`Verified ${name} ${version} at ${base.href} (${files.size} files)`);
JS
