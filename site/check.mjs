import { chromium } from "playwright";
import { createServer } from "node:http";
import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { pipeline } from "node:stream/promises";
import { extname, resolve, sep } from "node:path";
import assert from "node:assert/strict";

const base = resolve('dist');
function byteRange(value, size) {
  const match = /^bytes=(\d*)-(\d*)$/i.exec(value);
  if (!match || (!match[1] && !match[2])) return null;
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]));
  const end = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1;
  return start <= end ? {start, end} : null;
}

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url,'http://localhost');
    if (!url.pathname.startsWith('/farol/')) throw Error();
    const file = resolve(base,url.pathname.slice(7) + (url.pathname.endsWith('/')?'index.html':''));
    if (!file.startsWith(base+sep)) throw Error();
    const type = {'.js':'text/javascript','.css':'text/css','.html':'text/html; charset=utf-8','.vtt':'text/vtt','.mp4':'video/mp4','.webp':'image/webp','.svg':'image/svg+xml','.woff2':'font/woff2'}[extname(file)];
    const info = await stat(file);
    if (!info.isFile()) throw Error();
    const {size} = info;
    const headers = {'Content-Type':type||'application/octet-stream','Accept-Ranges':'bytes'};
    let range;
    if (req.method === 'GET' && req.headers.range !== undefined) {
      range = byteRange(req.headers.range, size);
      if (!range) return res.writeHead(416,{'Content-Range':'bytes */'+size}).end();
      headers['Content-Range'] = `bytes ${range.start}-${range.end}/${size}`;
    }
    if (res.destroyed) return;
    headers['Content-Length'] = range ? range.end - range.start + 1 : size;
    res.writeHead(range ? 206 : 200, headers);
    if (req.method === 'HEAD') return res.end();
    await pipeline(createReadStream(file, range), res);
  } catch {
    if (res.destroyed) return;
    if (res.headersSent) return res.destroy();
    res.writeHead(404).end();
  }
});
await stat(resolve(base,'index.html'));
await new Promise(done=>server.listen(0,'127.0.0.1',done));
const root = `http://127.0.0.1:${server.address().port}/farol/`;
const browser = await chromium.launch({chromiumSandbox:true, channel:process.env.BROWSER_CHANNEL});
const issues = [];
try {
  for(const lang of ['pt-BR','en-US']) for(const width of [360,768,1440]) for(const theme of ['dark','light']){
    const page = await browser.newPage({viewport:{width,height:900},colorScheme:theme,reducedMotion:'reduce', permissions:['clipboard-write','clipboard-read']});
    page.on('pageerror',e=>issues.push(e.message));
    page.on('console',m=>{if(m.type()==='error')issues.push(m.text())});
    page.on('response',r=>{if(r.status()>=400)issues.push(r.url())});
    await page.goto(root+(lang==='pt-BR'?'':'en/'));
    await page.evaluate(()=>document.fonts.ready);
    assert.equal(await page.locator('html').getAttribute('lang'),lang);
    assert.equal(await page.locator('html').getAttribute('data-theme'),theme);
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
    if(process.env.SHOTS) await page.screenshot({path:`${process.env.SHOTS}/${lang}-${width}-${theme}.png`,fullPage:true});
    await page.locator('#theme').click();
    assert.notEqual(await page.locator('html').getAttribute('data-theme'),theme);
    await page.reload();
    assert.notEqual(await page.locator('html').getAttribute('data-theme'),theme);
    const tabs=page.getByRole('tab');
    await tabs.first().focus();
    await page.keyboard.press("ArrowRight");
    await page.keyboard.press("Enter");
    assert.equal(await tabs.nth(1).getAttribute('aria-selected'),'true');
    assert.equal(await page.getByRole('tabpanel').count(),1);
    const copy=page.locator('button.copy');
    await copy.click();
    assert.match(await page.evaluate(()=>navigator.clipboard.readText()),/git clone https:\/\/github.com\/mneves75\/farol/);
    if(width===360 && theme==='dark'){
      await page.evaluate(()=>Object.defineProperty(navigator,'clipboard',{value:undefined}));
      await copy.click();
      assert.match(await page.evaluate(()=>String(getSelection())),/swift build -c release/);
      assert.match(await page.locator('#copy-status').innerText(),/Copie a seleção|Copy selection/);
      await page.locator('summary').click();
      assert.equal(await page.locator('article:visible').count(),16);
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
    }
    const trigger = page.locator('ui-accordion-trigger button').first();
    await trigger.click();
    assert.equal(await trigger.getAttribute('aria-expanded'),'true');
    assert.equal(await page.locator('.chapter').count(),16);
    if(width===1440 && theme==='light'){
      const video=page.locator('.lesson video');
      const button=page.locator('.chapter').nth(5);
      const start=Number(await button.getAttribute('data-time'));
      await video.evaluate(v=>{ v.textTracks[0].mode='hidden'; });
      await button.click();
      await page.waitForFunction(start=>{
        const v=document.querySelector('.lesson video');
        return !v.paused && !v.seeking && v.readyState>=2 && v.currentTime>start+.25
          && v.currentTime<start+10 && v.textTracks[0].cues?.length>48;
      },start,{timeout:10000});
      assert.equal(await button.getAttribute('aria-current'),'true');
      assert(await video.evaluate(v=>v.duration>180 && v.textTracks.length>=1));
      await page.locator('.preview').click();
      await page.waitForFunction(()=>document.querySelector('dialog video').currentTime>.25);
      assert(await video.evaluate(v=>v.paused));
      assert(await page.locator('dialog video').evaluate(v=>Math.abs(v.duration-20)<.1));
      await page.keyboard.press('Escape');
      await page.waitForFunction(()=>!document.querySelector('dialog').open && document.querySelector('dialog video').paused);
    }
    await page.locator('#locale').click();
    assert.notEqual(await page.locator('html').getAttribute('lang'),lang);
    await page.close();
  }
  assert.deepEqual(issues,[]);
  console.log("PASS 12 viewport/locale/theme cases, persistence, keyboard, copy, FAQ and video seek");
} finally { await browser.close(); server.close(); }
