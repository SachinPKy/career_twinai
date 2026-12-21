// Run with node --test test/browser_alerts.test.cjs. No permission changes or real pushes.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const origin = 'https://twin.example/';
const read = name => fs.readFileSync('web/'+name+'.js','utf8');

test('worker hides private details and opens only the same application', async () => {
  const events={}, posted=[], shown=[], opened=[];
  let windows=[];
  const self = {
    location:{href:origin+'careertwin-push.js'},
    addEventListener:(type,func)=>events[type]=func,
    registration:{showNotification:(title,data)=>shown.push({title,...data})},
    clients:{matchAll:async()=>windows,openWindow:async url=>opened.push(url)}
  };
  vm.runInNewContext(read('careertwin-push'),{self,URL});
  let done;
  const waitUntil=p=>{done=p};
  const notification={close:()=>{}};
  events.push({waitUntil,data:{json:()=>({topic:'external',count:3,title:'Private',url:'https://example.org'})}});
  await done;
  assert.equal(shown[0].body,'3 new opportunities are available.');
  assert.equal(JSON.stringify(shown).includes('Private'),false);
  events.notificationclick({waitUntil,notification});
  await done;
  assert.deepEqual(opened,[origin+'?alerts=1']);
  windows=[{url:origin+'?review=faculty',focus:async()=>{},postMessage:msg=>posted.push(msg.careerTwin)}];
  events.notificationclick({waitUntil,notification});
  await done;
  assert.deepEqual(posted,['open']);
});

test('status never requests permission, opt-in subscribes, sign-out revokes',async()=>{
  let registerCount=0,requests=0,unsubscribed=0,closed=0,sub;
  const Notification={permission:'default',requestPermission:async()=>{
    requests++;
    return Notification.permission='granted';
  }};
  const reg={scope:origin+'_alerts/',active:{state:'activated'},getNotifications:async()=>[{close:()=>closed++}],
    pushManager:{
      getSubscription:async()=>sub,
      subscribe:async opts=>{
        assert.equal(opts.userVisibleOnly,true);
        assert.equal(opts.applicationServerKey.length,65);
        return sub={toJSON:()=>({endpoint:'https://example.org/push'}),unsubscribe:async()=>{unsubscribed++;sub=null;}};
      }
    }};
  const window={Notification,PushManager:{},isSecureContext:true};
  const navigator={serviceWorker:{addEventListener:()=>{},getRegistration:async()=>registerCount?reg:null,
    register:async(name,opts)=>{registerCount++;assert.equal(opts.scope,reg.scope);return reg;}}};
  vm.runInNewContext(read('browser-alerts'),{window,Notification,navigator,document:{baseURI:origin},
    URL,location:{href:origin},atob,Uint8Array,queueMicrotask});
  const alerts=window.careerAlerts;
  await alerts.call('status','');
  assert.equal(requests,0);
  assert.equal(registerCount,0);
  const response=JSON.parse(await alerts.call('subscribe',Buffer.alloc(65).toString('base64url')));
  assert.equal(response.device.endpoint,'https://example.org/push');
  assert.equal(requests,1);
  await alerts.call('unsubscribe','');
  assert.equal(unsubscribed,1);
  assert.equal(closed,1);
});
