'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const ORIGIN = 'https://gw.buaa.edu.cn';
const alpha = 'LVoJPiCN2R8G90yg+hmFHuacZ1OWMnrsSTXkYpUq/3dlbfKwv6xztjI7DeBE45QA';
const standard = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const dataDir = process.env.BUAA_AUTOLOGIN_DATA || path.join(process.env.LOCALAPPDATA || os.homedir(), 'BUAA-AutoLogin');
const pauseFile = path.join(dataDir, 'auth-paused.txt');

// Same 32-bit encoding as the university's current Portal.js.
function encode(str, key) {
  if (!str) return '';
  function words(a, length) {
    const v = [];
    for (let i = 0; i < a.length; i += 4)
      v[i >> 2] = a.charCodeAt(i) | a.charCodeAt(i+1)<<8 | a.charCodeAt(i+2)<<16 | a.charCodeAt(i+3)<<24;
    if (length) v.push(a.length);
    return v;
  }
  const v = words(str, true), k = words(key, false);
  while (k.length < 4) k.push(0);
  const n = v.length-1;
  let z = v[n], y = v[0], sum = 0, q = Math.floor(6+52/(n+1));
  while (q-- > 0) {
    sum = (sum + 0x9e3779b9) | 0;
    const e = sum >>> 2 & 3;
    let p;
    for (p = 0; p < n; p++) {
      y = v[p+1];
      let m = z>>>5 ^ y<<2;
      m += y>>>3 ^ z<<4 ^ (sum ^ y);
      m += k[(p&3)^e] ^ z;
      z = v[p] = (v[p]+m)|0;
    }
    y = v[0];
    let m = z>>>5 ^ y<<2;
    m += y>>>3 ^ z<<4 ^ (sum ^ y);
    m += k[(p&3)^e] ^ z;
    z = v[n] = (v[n]+m)|0;
  }
  const bytes = Buffer.alloc(v.length*4);
  v.forEach((w,i)=>bytes.writeUInt32LE(w>>>0,i*4));
  return bytes;
}
function userInfo(info, token) {
  return '{SRBX1}'+encode(JSON.stringify(info),token).toString('base64')
    .replace(/[A-Za-z0-9+/]/g,c=>alpha[standard.indexOf(c)]);
}
async function request(endpoint, params, json = true) {
  const url = new URL(endpoint, ORIGIN);
  if (params) for (const [k,v] of Object.entries(params)) url.searchParams.set(k,v);
  if (json) { url.searchParams.set('callback','buaaCallback'); url.searchParams.set('_',Date.now()); }
  // No redirects or certificate bypass: credentials may only go to this HTTPS host.
  const r = await fetch(url, {redirect:'error', signal:AbortSignal.timeout(12000)});
  if (!r.ok) throw new Error('HTTP request failed');
  const text = await r.text();
  if (!json) return text;
  const match = text.match(/^\s*buaaCallback\(([\s\S]*)\);?\s*$/);
  return JSON.parse(match ? match[1] : text);
}
function portalFields(html) {
  const acid = html.match(/\bacid\s*:\s*["'](\d+)["']/)?.[1];
  const ip = html.match(/\bip\s*:\s*["']([\d.]+)["']/)?.[1];
  if (!acid || !ip) throw new Error('Portal format changed');
  return {acid, ip};
}
function isLocalCampusIP(ip) {
  if (!/^10\./.test(ip)) return false;
  return Object.values(os.networkInterfaces()).flat().some(a=>a && !a.internal && a.address===ip);
}
async function main(options = {}) {
  // Injectable I/O keeps authentication-flow tests offline and credential-free.
  const api = options.request || request;
  const local = options.isLocalCampusIP || isLocalCampusIP;
  const check = options.check ?? process.argv.includes('--check');
  const paused = options.paused || (() => fs.existsSync(pauseFile));
  const pause = options.pause || (() => {
    fs.mkdirSync(dataDir, {recursive:true});
    fs.writeFileSync(pauseFile,'Authentication rejected. Check the official portal, then rerun Setup.cmd.\n');
  });
  const report = options.report || console.log;
  const readCredentials = options.readCredentials || (async () => {
    let raw = '';
    for await (const chunk of process.stdin) raw += chunk;
    return JSON.parse(raw);
  });
  if (!check && paused()) {
    report('PAUSED: previous authentication failed. Run Setup.cmd after checking the account.');
    return 0;
  }
  const html = await api('/srun_portal_pc?theme=buaa',null,false);
  const {acid,ip} = portalFields(html);
  // Do not authenticate a public/remote address, VPN exit, or unrelated private address.
  if (!local(ip)) { report('SKIP: portal address does not match a local campus address.'); return 0; }
  const status = await api('/cgi-bin/rad_user_info');
  if (status.error === 'ok' && status.user_name) { report('ONLINE: no login request sent.'); return 0; }
  if (check) { report('OFFLINE: portal reachable; authentication required. No login request sent.'); return 0; }
  // An unexpected server error must not be treated as an invitation to submit credentials.
  if (status.error !== 'not_online_error') throw new Error('Unexpected online status');
  const {username,password} = await readCredentials();
  if (!username || !password) throw new Error('Missing local credentials');
  const challenge = await api('/cgi-bin/get_challenge',{username,ip});
  const token = challenge.challenge;
  if (typeof token !== 'string' || !token) throw new Error('Challenge unavailable');
  const hmd5 = crypto.createHmac('md5',token).update(password).digest('hex');
  const info = userInfo({username,password,ip,acid,enc_ver:'srun_bx1'},token);
  const str = [username,hmd5,acid,ip,'200','1',info].map(v=>token+v).join('');
  const chksum = crypto.createHash('sha1').update(str).digest('hex');
  const result = await api('/cgi-bin/srun_portal',{
    action:'login',username,password:'{MD5}'+hmd5,os:'Windows',name:'Windows',
    double_stack:'0',chksum,info,ac_id:acid,ip,n:'200',type:'1'
  });
  if (result.error !== 'ok') {
    pause();
    report('AUTH_FAILED: automatic authentication paused; check account in the official portal.');
    return 2;
  }
  const verified = await api('/cgi-bin/rad_user_info');
  if (verified.error !== 'ok' || !verified.user_name) throw new Error('Login not confirmed');
  report('LOGIN_OK: authenticated.');
  return 0;
}
module.exports = {encode,userInfo,portalFields,isLocalCampusIP,main};
if (require.main === module) main().then(code => { process.exitCode = code; }).catch(()=>{
  // Never log request URLs, response bodies, usernames, passwords or challenge data.
  console.log('CHECK_FAILED: network, HTTPS, or portal unavailable/changed. Retry on the next scheduled run.');
  process.exitCode = 1;
});
