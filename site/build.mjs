import { build, transform } from 'esbuild';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { join, relative } from 'node:path';
import { readFile, mkdir, writeFile, copyFile, readdir } from 'node:fs/promises';
import { page } from './page.mjs';

const read = async file => JSON.parse(await readFile(file, 'utf8'));
const lessons = await read('../tutorial/lessons.json');
const timing = await read('media/timing.json');
const {version} = await read('package.json');
const commit = execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8'}).trim();
// Both pages share the same small, render-blocking styles and theme initializer.
const css = (await transform(await readFile('style.css','utf8'),{loader:'css',minify:true})).code;
const theme = await readFile('theme.js','utf8');
const integrity = text => 'sha256-' + createHash('sha256').update(text).digest('base64');
const assets = {css, theme, commit, styleHash:integrity(css), scriptHash:integrity(theme)};
const files = {
  'ui-sdk-license.txt':'node_modules/@ui-sdk/web/LICENSE',
  'mark.svg':'assets/mark.svg','mini.svg':'assets/mini.svg',
};
for (const lang of ['pt','en']) {
  const starts = timing[lang];
  if (!Array.isArray(starts) || starts.length !== lessons.length || starts[0] !== 0 ||
      starts.some((t,i) => !Number.isFinite(t) || (i > 0 && t <= starts[i-1]))) {
    throw Error(`Invalid chapter timing for ${lang}`);
  }
  for (const ext of ['mp4','vtt','webp']) files[`farol-${lang}.${ext}`] = `media/farol-${lang}.${ext}`;
  files[`launch-${lang}.mp4`] = `media/launch-${lang}.mp4`;
}
await mkdir('dist/en',{recursive:true});
const allowed = new Set([...Object.keys(files), 'en', 'index.html', 'en/index.html',
  'main.js', '.nojekyll', 'version.json', 'sitemap.xml']);
for (const entry of await readdir('dist',{recursive:true,withFileTypes:true})) {
  const name = relative('dist',join(entry.parentPath,entry.name));
  if (entry.isSymbolicLink() || !allowed.has(name)) throw Error(`Unexpected file in dist: ${name}`);
}
for (const [out,src] of Object.entries(files)) await copyFile(src,`dist/${out}`);
await build({entryPoints:['main.js'],bundle:true,minify:true,format:'esm',target:'es2022',outfile:'dist/main.js'});
for (const lang of ['pt','en']) {
  await writeFile(lang==='pt'?'dist/index.html':'dist/en/index.html',page(lang,lessons,timing[lang],assets));
}
await writeFile('dist/.nojekyll','');
await writeFile('dist/version.json',JSON.stringify({name:'farol-site',version,commit})+'\n');
await writeFile('dist/sitemap.xml','<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>https://mneves75.github.io/farol/</loc></url><url><loc>https://mneves75.github.io/farol/en/</loc></url></urlset>');
