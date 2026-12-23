// GPL-3.0, local-only requests, no automatic steps.
;(()=>{
 const el=id=>document.getElementById('dv-'+id),panel=el('panel'),msg=el('status'),field=el('text'),button=el('go'),ok=el('ok'),pic=el('photo'),mark=el('mark'),frame=document.getElementById('viewer');
 let wait=null,seq=0,abort=null;
 function clear(){
   seq++;abort?.abort();wait=null;ok.hidden=true;el('preview').hidden=true;pic.removeAttribute('src');button.disabled=false;msg.textContent='';
 }
 function sync(){panel.hidden=frame.hidden||!viewerUrl;if(panel.hidden)clear()}
 new MutationObserver(()=>{clear();sync()}).observe(frame,{attributes:true,attributeFilter:['src','hidden']});sync();
 function call(data){
   return new Promise((resolve,reject)=>{
    const ch=new MessageChannel(),timer=setTimeout(()=>{ch.port1.close();reject(Error())},4000);
    ch.port1.onmessage=e=>{clearTimeout(timer);ch.port1.close();if(e.data.error)reject(Error());else resolve(e.data)};
    frame.contentWindow.postMessage({...data,dive:1},new URL(viewerUrl).origin,[ch.port2]);
   });
 }
 async function request(fixed){
   clear();const id=seq,prompt=field.value.trim();
   if(!prompt&&!fixed){msg.textContent='اكتب طلبك أولًا';field.focus();return}
   button.disabled=true;msg.textContent='جاري قراءة الشاشة…';
   try{
    const shot=await call({kind:'grab'});if(seq!==id)return;
    let p={action:fixed,note:{home:'الشاشة الرئيسية',down:'تمرير لأسفل',up:'تمرير لأعلى'}[fixed]};
    if(!fixed){
     msg.textContent='النموذج المحلي يحلل لقطة واحدة…';abort=new AbortController();
     const r=await fetch('/api/dive',{method:'POST',headers:{'X-App-Token':token,'Content-Type':'application/json'},body:JSON.stringify({prompt,image:shot.url.split(',')[1]}),signal:abort.signal});
     if(!r.ok){if(seq===id)msg.textContent='تأكد من تشغيل Ollama وتنزيل qwen3-vl:2b. جرّب أمرًا أبسط.';return}
     p=await r.json();
    }
    if(seq!==id)return;
    msg.textContent=p.note||'راجع الحركة المقترحة';
    if(!['tap','up','down','home'].includes(p.action))return;
    wait={...p,i:shot.i};pic.src=shot.url;el('preview').hidden=false;
    mark.hidden=p.action!=='tap';mark.style.left=(p.x*100)+'%';mark.style.top=(p.y*100)+'%';
    ok.textContent={tap:'اضغط مكان الدائرة',up:'مرّر لأعلى',down:'مرّر لأسفل',home:'ارجع للرئيسية'}[p.action];ok.hidden=false;
   }catch{if(seq===id)msg.textContent='انتظر ظهور شاشة الآيفون واتصاله.'}
   finally{if(seq===id)button.disabled=false}
 }
 ok.onclick=async()=>{
   if(!wait)return;
   const p=wait;clear();const id=seq;
   try{await call({...p,kind:'apply'});if(seq===id)msg.textContent='تم إرسال الحركة. تأكد من النتيجة على الآيفون.'}
   catch{if(seq===id)msg.textContent='تغيرت الشاشة أو تعذر التنفيذ. اطلب اقتراحًا جديدًا.'}
 };
 el('cancel').onclick=clear;field.oninput=clear;button.onclick=()=>request(null);
 for(const key of ['home','up','down'])el(key).onclick=()=>request(key);
 field.onkeydown=e=>{if(e.key==='Enter'&&!button.disabled){e.preventDefault();request(null)}};
})();
