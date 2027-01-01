'use strict';
const AuraSchedule=(()=>{
 const DAILY={
  'minute-meditate':'05:10','meal-breakfast':'06:45',
  'pixel-1-edit':'07:30','pixel-1-thumb':'09:15','pixel-1-post':'09:30',
  'pixel-2-edit':'09:45','pixel-2-thumb':'11:15','pixel-2-post':'11:30',
  'meal-lunch':'11:45','rmr-1-edit':'13:00','rmr-1-thumb':'14:30','rmr-1-post':'14:45',
  'meal-snack':'15:00','black-1-shoot':'15:15','black-1-edit':'15:45','black-1-post':'16:55',
  'meal-dinner':'18:30','minute-read':'20:45'
 };
 const TIME=/^(?:[01]\d|2[0-3]):[0-5]\d$/;
 const hm=n=>String(Math.floor(n/60)%24).padStart(2,'0')+':'+String(n%60).padStart(2,'0');
 const plan=()=>state.reminderPlan&&typeof state.reminderPlan==='object'?state.reminderPlan:{};
 const pref=k=>plan().tasks?.[k]||{};
 function ensure(){if(!state.reminderPlan||typeof state.reminderPlan!=='object'||Array.isArray(state.reminderPlan))state.reminderPlan={};state.reminderPlan.tasks??={};return state.reminderPlan}
 function item(t,i,def,kind,mins){const key=kind==='workout'?'workout-'+i+'-'+t.id:t.id,p=pref(key);return {id:t.id,key,day:i,kind,title:t.name,detail:t.detail||'',time:TIME.test(p.time||'')?p.time:def,enabled:p.enabled!==false,minutes:mins||5,task:t}}
 function items(i=weekday()){
  let start=5*60+25;
  const workouts=workoutTasks(i).map(t=>{
   const duration=/30 phút/.test(t.detail)?30:/5–10 phút/.test(t.detail)?10:8;
   const v=item(t,i,t.startAt||hm(Math.min(start,6*60+35)),'workout',t.session==='run'?25:duration);start+=duration;return v;
  });
  const meals=mealTasks(i).map(t=>item(t,i,DAILY[t.id],'meal',t.optional?10:20));
  const videos=videoTasks().map(t=>item(t,i,DAILY[t.id],'video',t.stage==='edit'?60:t.stage==='shoot'?30:10));
  const mindset=aura.map(a=>item({...a,id:'minute-'+a.id,cat:'aura',detail:a.goal+' phút'},i,DAILY['minute-'+a.id],'aura',a.goal));
  return [...workouts,...meals,...videos,...mindset].sort((a,b)=>a.time.localeCompare(b.time));
 }
 function label(id,i=weekday()){const t=items(i).find(t=>t.id===id);return t?(t.enabled?t.time:t.time+' · Tắt'):''}
 function badge(id,i=weekday()){const t=items(i).find(t=>t.id===id);if(!t)return '';return '<span class="schedule-badge '+(t.enabled?'':'muted')+'">'+glyph('clock')+esc(t.time)+(t.enabled?'':' · Tắt')+'</span>'}
 function shortcut(){const now=clock(),next=items().find(t=>t.enabled&&t.time>=now&&!done(t));return '<button class="schedule-shortcut" data-schedule-open><span class="schedule-shortcut-icon">'+glyph('clock')+'</span><span><strong>Lịch nhiệm vụ</strong><small>'+(next?'Tiếp theo '+esc(next.time)+' · '+esc(next.title):'Xem và chỉnh giờ từng hoạt động')+'</small></span><span class="schedule-link">Xem lịch</span></button>'}
 function clock(){return new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Ho_Chi_Minh',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date())}
 function done(t){return (t.kind==='workout'&&Boolean(day().legacyWorkout))||isDone(t.task)}
 let chosen=0;
 function renderDialog(){const p=plan(),list=items(chosen),all=list.filter(t=>t.enabled).length;
  $('#scheduleBody').innerHTML='<div class="schedule-intro"><span class="schedule-tz">Giờ Việt Nam · GMT+7</span><span>'+all+'/'+list.length+' nhắc bật</span></div><div class="day-picker">'+DAYS.map((d,i)=>'<button data-schedule-day="'+i+'" class="'+(chosen===i?'selected ':'')+(weekday()===i?'today':'')+'" aria-pressed="'+(chosen===i)+'">'+d+'</button>').join('')+'</div><div class="schedule-date">'+FULL[chosen]+'</div><div class="schedule-list">'+list.map(t=>{
   const kind=t.kind==='workout'?'looks':t.kind==='meal'?'meal':t.kind==='video'?(t.task.stage||'wealth'):t.id==='minute-read'?'read':'meditate';
   return '<div class="schedule-row"><span class="schedule-row-icon">'+glyph(kind)+'</span><div class="schedule-row-copy"><strong>'+esc(t.title)+'</strong><small>'+esc(({workout:'Workout · theo ngày',meal:'Ăn uống · hằng ngày',video:'Video · hằng ngày',aura:'Thần thái · hằng ngày'})[t.kind])+'</small></div><input type="time" aria-label="Giờ '+esc(t.title)+'" value="'+t.time+'" data-schedule-time="'+esc(t.key)+'"><label class="schedule-check" title="Bật nhắc"><input type="checkbox" aria-label="Nhắc '+esc(t.title)+'" data-schedule-enabled="'+esc(t.key)+'" '+(t.enabled?'checked':'')+'><span></span></label></div>'
  }).join('')+'</div>'+AuraNative.markup()
 }
 function open(){chosen=weekday();renderDialog();$('#scheduleDialog').showModal()}
 function change(e){const el=e.target,key=el.dataset.scheduleTime||el.dataset.scheduleEnabled;if(key){
   const t=items(chosen).find(t=>t.key===key);if(!t)return;const p=ensure(),r=p.tasks[key]||{};
   if(el.dataset.scheduleTime){if(!TIME.test(el.value)){el.value=t.time;return}r.time=el.value}else r.enabled=el.checked;
   p.tasks[key]=r;save();render();renderDialog();
  }else if(el.id==='scheduleForeground'){ensure().foreground=el.checked;save()}
 }
 const iEsc=s=>String(s).replace(/\\/g,'\\\\').replace(/\r?\n/g,'\\n').replace(/,/g,'\\,').replace(/;/g,'\\;');
 const stamp=d=>d.toISOString().replace(/[-:]/g,'').replace(/\.\d{3}/,'');
 // Calendar uses UTC instants corresponding exactly to UTC+7, with weekly
 // repetition for workout days and daily repetition for the other activities.
 function calendar(now=new Date()){
  const today=dateKey(now),dow=weekday(today),weekly=t=>t.kind==='workout'||(t.kind==='meal'&&t.id!=='meal-snack'),all=Array.from({length:7},(_,d)=>items(d).filter(t=>t.enabled&&(weekly(t)||d===dow))).flat();
  const lines=['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//AURA+//Task Schedule//VI','CALSCALE:GREGORIAN','X-WR-CALNAME:AURA+ - Nhiem vu'];
  for(const t of all){
   const dayOffset=weekly(t)?(t.day-dow+7)%7:0;
   let dt=new Date(today+'T'+t.time+':00+07:00');dt=new Date(dt.getTime()+dayOffset*86400000);
   if(dt.getTime()<=now.getTime())dt=new Date(dt.getTime()+(weekly(t)?7:1)*86400000);
   const slot=MEAL_SLOTS.findIndex(([key])=>'meal-'+key===t.id);const name=slot>=0?MEAL_SLOTS[slot][1]+' · '+(MEAL_PLAN[t.day][slot]||'Chuối, sữa, sữa chua hoặc đậu phộng'):t.title;
   lines.push('BEGIN:VEVENT','UID:'+t.key+(t.kind==='meal'&&weekly(t)?'-'+t.day:'')+'@aura-plus.local','DTSTAMP:'+stamp(now),'DTSTART:'+stamp(dt),'DURATION:PT'+t.minutes+'M','RRULE:FREQ='+(weekly(t)?'WEEKLY':'DAILY'),'SUMMARY:'+iEsc('AURA+ · '+name),'DESCRIPTION:'+iEsc('Đến giờ thực hiện '+name+'. Mở AURA+ để ghi nhận tiến độ.'),'URL:'+location.origin+'/','BEGIN:VALARM','TRIGGER:PT0S','ACTION:DISPLAY','DESCRIPTION:'+iEsc('AURA+ · '+name),'END:VALARM','END:VEVENT');
  }
  lines.push('END:VCALENDAR','');return lines.map(foldLine).join('\r\n')
 }
 function foldLine(line){const out=[];let cur='',size=0;for(const ch of line){const n=new TextEncoder().encode(ch).length;if(size+n>74){out.push(cur);cur=' ';size=1}cur+=ch;size+=n}out.push(cur);return out.join('\r\n')}
 async function exportCalendar(){
  const text=calendar(),file=new File([text],'AURA-plus-lich-nhiem-vu.ics',{type:'text/calendar'});
  if(navigator.canShare?.({files:[file]})){try{await navigator.share({files:[file],title:'Lịch nhiệm vụ AURA+'});return}catch(e){if(e.name==='AbortError')return}}
  const url=URL.createObjectURL(file),a=document.createElement('a');a.href=url;a.download=file.name;a.click();setTimeout(()=>URL.revokeObjectURL(url),3000);toast('Mở tệp .ics và thêm vào Lịch iPhone')
 }
 let lastKey='',seen=new Set();
 function tick(){
  return; /* Native system calendar triggers handle foreground and background. */
  if(document.hidden||plan().foreground===false)return;
  const key=dateKey();if(key!==lastKey){lastKey=key;try{seen=new Set(JSON.parse(localStorage.getItem('aura-schedule-notified-'+key)||'[]'))}catch{seen=new Set()}}
  const now=clock(),due=items().filter(t=>t.enabled&&t.time===now&&!seen.has(t.key)&&!done(t));if(!due.length)return;
  due.forEach(t=>seen.add(t.key));try{localStorage.setItem('aura-schedule-notified-'+key,JSON.stringify([...seen]))}catch{}
  const body=due.map(t=>t.title).join(' · ');LifeFX.emit('reminder');toast('Đến giờ: '+body);
  if('Notification'in window&&Notification.permission==='granted'&&'serviceWorker'in navigator)navigator.serviceWorker.ready.then(r=>r.showNotification('AURA+ · Đến giờ nhiệm vụ',{body,icon:'./icon-192.png',tag:'aura-task-'+key+'-'+now})).catch(()=>{})
 }
 document.addEventListener('click',e=>{if(e.target.closest('[data-schedule-open]'))open();const d=e.target.closest('[data-schedule-day]');if(d){chosen=Number(d.dataset.scheduleDay);renderDialog()}if(e.target.closest('#scheduleExport'))exportCalendar()});
 document.addEventListener('change',change);
 setInterval(tick,10000);document.addEventListener('visibilitychange',()=>{if(!document.hidden)tick()});
 return {items,label,badge,shortcut,open,calendar,tick};
})();
