'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {main,portalFields,isLocalCampusIP,encode} = require('../login.cjs');
const html = 'var CONFIG = { acid: "78", ip: "10.1.2.3" };';
function fixture(overrides = {}) {
  const calls = [], messages = [];
  const options = {
    check:false, paused:()=>false, pause:()=>calls.push('pause'),
    isLocalCampusIP:()=>true, report:m=>messages.push(m),
    readCredentials:async()=>({username:'fixture-user',password:'fixture-password'}),
    request: async (url, params) => {
      calls.push({url,params});
      if (url.startsWith('/srun_portal_pc')) return html;
      if (url.includes('rad_user_info')) return {error:'ok',user_name:'fixture-user'};
      throw new Error('Unexpected request');
    }, ...overrides
  };
  return {options,calls,messages};
}
test('dynamic access controller id, invalid portal, and non-campus IP',()=>{
  assert.deepEqual(portalFields(html),{acid:'78',ip:'10.1.2.3'});
  assert.throws(()=>portalFields('<html>unavailable</html>'));
  assert.equal(isLocalCampusIP('192.168.1.5'),false);
  assert.equal(isLocalCampusIP('not-an-ip'),false);
  assert.equal(isLocalCampusIP('10.999.0.1'),false);
  assert.equal(encode('abcd','0123456789abcdef').length % 4,0);
});
test('already online never reads credentials or submits login',async()=>{
  const f=fixture({readCredentials:()=>assert.fail('must not read credentials')});
  assert.equal(await main(f.options),0);
  assert.equal(f.calls.length,2);
  assert.match(f.messages[0],/^ONLINE/);
});
test('different network never asks for status or credentials',async()=>{
  const f=fixture({isLocalCampusIP:()=>false});
  await main(f.options);
  assert.equal(f.calls.length,1);
  assert.match(f.messages[0],/^SKIP/);
});
test('paused authentication performs no network I/O',async()=>{
  const f=fixture({paused:()=>true});
  await main(f.options);
  assert.equal(f.calls.length,0);
  assert.match(f.messages[0],/^PAUSED/);
});
test('status-only check never sends credentials',async()=>{
  const f=fixture({check:true, readCredentials:()=>assert.fail('must not read credentials')});
  const original=f.options.request;
  f.options.request=async(u,p)=>u.includes('rad_user_info')?{error:'not_online_error'}:original(u,p);
  await main(f.options);
  assert.match(f.messages[0],/^OFFLINE/);
});
test('unexpected status fails closed',async()=>{
  const f=fixture({readCredentials:()=>assert.fail('must not read credentials')});
  const original=f.options.request;
  f.options.request=async(u,p)=>u.includes('rad_user_info')?{error:'server_error'}:original(u,p);
  await assert.rejects(main(f.options),/Unexpected online status/);
});
for (const accepted of [true,false]) test(`authentication ${accepted?'success verified':'rejection pauses future attempts'}`,async()=>{
  const f=fixture();
  let statuses=0;
  f.options.request=async(url,params)=>{
    f.calls.push({url,params});
    if(url.startsWith('/srun_portal_pc')) return html;
    if(url.includes('rad_user_info')) return ++statuses===1?{error:'not_online_error'}:{error:'ok',user_name:'fixture-user'};
    if(url.includes('get_challenge')) return {challenge:'0123456789abcdef0123456789abcdef'};
    if(url.includes('srun_portal')) {
      assert.equal(params.ac_id,'78');
      assert.match(params.password,/^\{MD5\}[0-9a-f]{32}$/);
      assert.match(params.info,/^\{SRBX1\}/);
      assert.match(params.chksum,/^[0-9a-f]{40}$/);
      return {error:accepted?'ok':'password_error'};
    }
    assert.fail('unexpected request');
  };
  assert.equal(await main(f.options),accepted?0:2);
  assert.equal(f.calls.includes('pause'),!accepted);
  assert.ok(f.messages.every(m=>!m.includes('fixture-password')&&!m.includes('fixture-user')));
});
