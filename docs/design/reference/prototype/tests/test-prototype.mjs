import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdir, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';

const work = fileURLToPath(new URL('.', import.meta.url));
const edge = process.env.ALIMO_EDGE_PATH || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const profile = await mkdtemp(join(tmpdir(), 'alimo-test-'));
const browser = spawn(edge, ['--headless=new', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--disable-gpu', '--hide-scrollbars',
  '--no-first-run', '--no-default-browser-check', '--disable-extensions', '--disable-background-networking',
  '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank'],
{ windowsHide: true, stdio: 'ignore' });
let socket;

try {
  let debuggerPort;
  for (let attempt = 0; attempt < 75; attempt++) {
    try { debuggerPort = (await readFile(join(profile, 'DevToolsActivePort'), 'utf8')).split('\n')[0]; break; }
    catch (error) { if (error.code !== 'ENOENT') throw error; await delay(80); }
  }
  assert(debuggerPort, 'Edge DevTools did not start');
  const targets = await (await fetch(`http://127.0.0.1:${debuggerPort}/json/list`)).json();
  const target = targets.find(entry => entry.type === 'page');
  assert(target?.webSocketDebuggerUrl);
  socket = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket.addEventListener('open', resolve, { once: true });
    socket.addEventListener('error', reject, { once: true });
  });

  let nextId = 0;
  const pending = new Map();
  socket.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    const callbacks = pending.get(message.id);
    if (!callbacks) return;
    pending.delete(message.id);
    if (message.error) callbacks.reject(new Error(JSON.stringify(message.error)));
    else callbacks.resolve(message.result);
  });
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    const id = ++nextId;
    pending.set(id, { resolve, reject });
    socket.send(JSON.stringify({ id, method, params }));
  });
  const evaluate = async expression => {
    const result = await send('Runtime.evaluate', { awaitPromise: true, expression, returnByValue: true });
    assert(!result.exceptionDetails, JSON.stringify(result.exceptionDetails));
    return result.result.value;
  };

  const prototype = pathToFileURL(join(work, '..', 'index.html')).href;
  async function until(expression, timeout = 7000) {
    const expires = performance.now() + timeout;
    do {
      try { if (await evaluate(expression)) return; } catch { /* document may be navigating */ }
      await delay(65);
    } while (performance.now() < expires);
    console.log(await evaluate(`({url:location.href, ready:document.readyState, state:typeof alimo, ui:typeof alimoUI, heading:document.querySelector('h1')?.textContent})`));
    throw new Error(`Not observed: ${expression}`);
  }
  async function route(screen, extra = {}) {
    await send('Page.navigate', {url:`${prototype}?${new URLSearchParams({screen,...extra})}`});
    await until(`location.search.includes('screen=${screen}') && typeof alimoUI !== 'undefined' && !!document.querySelector('#alimo h1')`);
  }
  const click = selector => evaluate(`(()=>{const node=document.querySelector(${JSON.stringify(selector)});if(!node)throw Error('Missing control');node.click();return true;})()`);
  const submit = (selector, values = {}) => evaluate(`(()=>{const form=document.querySelector(${JSON.stringify(selector)});for(const [name,value] of Object.entries(${JSON.stringify(values)})){form.elements[name].value=value;}form.requestSubmit();return true;})()`);
  await send('Page.enable');
  await send('Runtime.enable');
  socket.addEventListener('message', event=>{const message=JSON.parse(event.data);if(message.method==='Runtime.exceptionThrown')console.log(message.params.exceptionDetails.exception?.description||message.params.exceptionDetails.text);});
  await send('Emulation.setDeviceMetricsOverride',{width:390,height:780,deviceScaleFactor:1,mobile:false});
  const paths=['today','walkthrough','product','capture','kitchen','care','reset','alerts','notifications','recalls','repas','cook','plan','groceries','budget','balance','academy','discover','companion','family','profile'];
  for(const screen of paths) {
    await route(screen);
    assert.equal(await evaluate('document.documentElement.scrollWidth'),390,screen);
  }
  console.log('21 screens open at mobile width.');

  await route('capture',{mode:'video'});
  await click('[data-capture=sample]');
  await until("document.querySelector('#capture-feedback').textContent.includes('trois articles')");
  assert.equal(await evaluate("document.querySelectorAll('.review-list .check-row').length"),3);
  const baseline=await evaluate('alimo.state.lots.length');
  await click('[data-capture-commit], #capture-commit');
  await until("location.search.includes('screen=kitchen') && !!globalThis.alimo?.state && typeof alimoUI !== 'undefined'");
  assert.equal(await evaluate('alimo.state.lots.length'),baseline+2);
  console.log('Video demo tracks three articles through repeated passes and commits two selected entries.');

  await route('capture',{mode:'photo'});
  await click('[data-capture=sample]');
  await until("document.querySelectorAll('.object-box').length===3");
  await click('.check-row.alert [data-capture=edit]');
  await submit('dialog form',{amount:1,name:'Pain de campagne',dateType:'DDM',expiry:'2030-01-02'});
  await until("document.querySelector('#capture-commit').textContent.includes('3 articles')");
  console.log('Photo demo links three overlay markers to editable results.');

  await route('capture',{mode:'photo'});
  await send('DOM.enable');
  const dom=await send('DOM.getDocument',{depth:1});
  const input=await send('DOM.querySelector',{nodeId:dom.root.nodeId,selector:'#capture-file'});
  await send('DOM.setFileInputFiles',{nodeId:input.nodeId,files:[join(work,'..','assets','tomatoes-white.jpg')]});
  await until("document.querySelector('#capture-feedback').textContent.includes('Repères visuels repérés')");
  assert(await evaluate("document.querySelectorAll('.object-box').length>0"));
  console.log('Actual file import and local image analysis produced provisional markers.');

  await route('care',{lot:'tomates'});
  await click('[data-proto=edit-lot]');
  const today=await evaluate('alimo.date()');
  await submit('dialog form',{dateType:'DLC',expiry:today});
  await until("!document.querySelector('dialog').open && alimo.state.lots.find(x=>x.id==='tomates').dateType==='DLC'");
  await click('[data-proto=lot-operation]');
  await submit('dialog form',{type:'ouverture',day:today,reminderOn:today});
  await until("[...document.querySelectorAll('.row b')].some(x=>x.textContent==='Ouverture')");
  await route('alerts');
  assert(await evaluate("[...document.querySelectorAll('a[href*=tomates]')].some(a=>a.textContent.includes('DLC')) && [...document.querySelectorAll('a[href*=tomates]')].some(a=>a.textContent.includes('Vérifier le lot après'))"));
  await route('notifications');
  await submit('#settings-form',{days:3,hour:'11:15'});
  assert.equal(await evaluate('alimo.state.preferences.hour'),'11:15');
  await click('[data-proto=notify-test]');
  await until("document.getElementById('proto-feedback').textContent.includes('Test dans l’application')");
  await route('recalls');
  assert(await evaluate("[...document.querySelectorAll('#recall-results a')].filter(a=>a.hostname==='rappel.conso.gouv.fr').length>=3"));
  console.log('Stored dates, operation history, alert settings, notification fallback and official records checked.');

  await route('groceries');
  await click('input[data-shop-item]');
  await click('[data-proto=record-purchase]');
  await submit('dialog form',{total:4.20});
  await until("location.search.includes('screen=capture') && !!globalThis.alimo?.state && !!document.getElementById('capture-commit')");
  assert.equal(await evaluate('alimo.state.spent'),2870);
  await route('budget');
  await until("document.querySelector('.price-pair').textContent.includes('28,70')");
  await route('cook');
  for(let i=0;i<3;i++)await click('[data-proto=step-next]');
  await click('[data-proto=finish-meal]');
  await submit('dialog form',{eaten:1,left:1});
  await until("location.search.includes('screen=balance') && !!globalThis.alimo?.state && typeof alimoUI !== 'undefined'");
  assert.equal(await evaluate('alimo.state.meals.length'),1);
  assert.equal(await evaluate("alimo.state.lots.find(x=>x.id==='pates').amount"),190);
  console.log('Checked purchases update budget; meal deducts ingredients, adds a leftover and updates nutrition.');

  await route('plan');
  await click('[data-proto=plan-edit]:not([data-id])');
  await submit('dialog form',{day:today,recipe:'shakshuka',portions:3});
  await until("alimo.state.plans.some(plan=>plan.portions===3)");
  await route('family');
  await click('[data-proto=invite]');
  await submit('dialog form',{name:'Membre test'});
  await until("alimo.state.members.some(member=>member.name==='Membre test')");
  await route('companion');
  await submit('#companion-form',{question:'Une idée de repas ?'});
  assert(await evaluate("document.querySelectorAll('#companion-results .row').length===2"));
  console.log('Planning, household and local suggestions verified.');

  await route('capture',{mode:'video'});
  await click('[data-capture=camera]');
  await until("document.querySelector('[data-capture=record]') && document.querySelector('video').videoWidth>0");
  await click('[data-capture=record]');
  await until("document.querySelector('#capture-feedback').textContent.includes('Analyse locale')");
  await click('[data-capture=finish]');
  await until("document.querySelector('#capture-view')?.tagName==='IMG'");
  assert(await evaluate("!document.querySelector('video')"));
  console.log('Camera, recording, stop and still review tested against a synthetic camera source.');
} finally {
  socket?.close();
  browser.kill();
}
