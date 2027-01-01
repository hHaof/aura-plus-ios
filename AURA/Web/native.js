'use strict';
const AuraNative=(()=>{
 const post=(action,data={})=>window.webkit.messageHandlers.aura.postMessage({action,...data});
 const saved=window.__auraSaved||{};
 function load(key){if(typeof saved[key]==='string')return saved[key];try{return localStorage.getItem(key)}catch{return null}}
 function persist(key,value){saved[key]=value;try{localStorage.setItem(key,value)}catch{};post('save',{key,value})}
 function prefs(){try{return JSON.parse(load('life-rpg-notifications-v1')||'{}')}catch{return {}}}
 let enabled=window.__auraEnabled===true, status='Chưa bật thông báo iPhone', last='', timer;
 const prioritySupported=Number(window.__auraNativeBuild)>=3;
 function events(){
  const all=[];for(let i=0;i<7;i++)for(const t of AuraSchedule.items(i)){
   if(!t.enabled)continue;
   const weekly=t.kind==='workout'||(t.kind==='meal'&&t.id!=='meal-snack');
   if(!weekly&&i!==0)continue;
   const slot=MEAL_SLOTS.findIndex(([key])=>'meal-'+key===t.id);
   const name=slot>=0?MEAL_SLOTS[slot][1]+' · '+(MEAL_PLAN[i][slot]||'Chuối, sữa, sữa chua hoặc đậu phộng'):t.title;
   const priority=t.id==='black-1-shoot';
   const title=priority?'ƯU TIÊN SỐ 1 · BLACK T — QUAY VIDEO NGAY. Bắt đầu nhiệm vụ quan trọng nhất hôm nay.':name;
   all.push({id:t.key+(weekly&&t.kind==='meal'?'-'+i:''),title,time:t.time,priority,weekday:weekly?(i+1)%7+1:null});
  }
  // Same-minute reminders for the same cadence share one notification.
  const groups=new Map();for(const t of all){const key=(t.weekday||0)+'-'+t.time;if(groups.has(key)){const g=groups.get(key);g.title=t.priority?t.title+' · '+g.title:g.title+' · '+t.title;g.priority=g.priority||t.priority}else groups.set(key,{...t,id:'aura-'+key})}
  return [...groups.values()].sort((a,b)=>a.id.localeCompare(b.id))
 }
 function sync(force=false){if(!enabled||typeof AuraSchedule==='undefined'||typeof state==='undefined')return;const p=prefs(),data={events:events(),seconds:[5,10,20].includes(+p.reminderSeconds)?+p.reminderSeconds:10,sound:p.enabled!==false&&p.kinds?.reminder!==false};const sig=JSON.stringify(data);if(!force&&last===sig)return;last=sig;post('schedule',data)}
 function queue(){clearTimeout(timer);timer=setTimeout(()=>sync(),200)}
 function update(v){enabled=!!v.enabled;status=v.message||status;const e=document.getElementById('native-status');if(e)e.textContent=status;const a=document.getElementById('native-enable'),b=document.getElementById('native-disable'),t=document.getElementById('native-test'),u=document.getElementById('native-priority-test');if(a)a.hidden=enabled;if(b)b.hidden=!enabled;if(t)t.hidden=!enabled;if(u)u.hidden=!enabled;if(v.sync)sync(true)}
 window.auraNativeStatus=update;
 let ota={revision:1,pending:false,busy:false,message:'Đang kiểm tra cập nhật…'};
 window.auraOTAStatus=v=>{ota=v;document.querySelectorAll('[data-ota-status]').forEach(e=>e.textContent=ota.message);document.querySelectorAll('[data-ota-apply]').forEach(e=>e.hidden=!ota.pending);document.querySelectorAll('[data-ota-check]').forEach(e=>e.disabled=ota.busy)};
 function otaMarkup(){return '<div class="schedule-calendar" style="margin-top:12px"><strong>Cập nhật AURA+ '+(prioritySupported?'1.2':'1.1')+'</strong><p class="hint" data-ota-status>'+String(ota.message).replace(/[<>&]/g,'')+'</p><button class="primary" type="button" data-ota-check '+(ota.busy?'disabled':'')+'>Kiểm tra cập nhật</button><button class="secondary" type="button" data-ota-apply '+(ota.pending?'':'hidden')+'>Áp dụng bản đã tải</button><button class="secondary" type="button" data-ota-rollback>Khôi phục giao diện gốc</button><p class="hint">Cập nhật giao diện và nội dung qua Internet; dữ liệu vẫn lưu trên iPhone.</p></div>'}
 document.addEventListener('click',e=>{if(e.target.closest('[data-ota-check]'))post('otaCheck');if(e.target.closest('[data-ota-apply]'))post('otaApply');if(e.target.closest('[data-ota-rollback]')&&confirm('Quay về giao diện đi kèm? Tiến độ được giữ nguyên.'))post('otaRollback')});

 window.auraNativeNotification=()=>{if(typeof navigate==='function')navigate('quests')};
 function markup(){return '<div class="schedule-calendar"><strong>Thông báo iPhone</strong><p class="hint" id="native-status">'+status+'</p><button type="button" class="primary" id="native-enable" '+(enabled?'hidden':'')+'>Bật thông báo nhiệm vụ</button><button type="button" class="secondary" id="native-test" '+(enabled?'':'hidden')+'>Thử chuông sau 5 giây</button>'+(prioritySupported?'<button type="button" class="secondary" id="native-priority-test" '+(enabled?'':'hidden')+'>Thử chuông Quay Video sau 5 giây</button>':'<p class="hint">Quay Video có nội dung ưu tiên. Chuông riêng 20 giây cần IPA 1.2.</p>')+'<button type="button" class="secondary" id="native-disable" '+(enabled?'':'hidden')+'>Tắt thông báo nhiệm vụ</button><p class="hint">Thông báo được đặt trực tiếp trong iOS, không cần Internet hay Lịch iPhone. Âm báo tùy chỉnh theo Cài đặt AURA+.</p></div>'}
 document.addEventListener('click',e=>{if(e.target.closest('#native-enable'))post('enable');if(e.target.closest('#native-disable'))post('disable');if(e.target.closest('#native-test,#native-priority-test')){const p=prefs();post('test',{priority:!!e.target.closest('#native-priority-test'),seconds:[5,10,20].includes(+p.reminderSeconds)?+p.reminderSeconds:10,sound:p.enabled!==false&&p.kinds?.reminder!==false})}});
 function share(name,value){post('export',{name,value})}
 function init(){post('status');if(enabled)sync(true);if(document.getElementById('main')?.children.length)post('webReady')}
 document.addEventListener('DOMContentLoaded',init);document.addEventListener('change',queue);document.addEventListener('visibilitychange',()=>{if(!document.hidden)post('status')});
 return {load,persist,queue,sync,markup,otaMarkup,share,events}
})();
