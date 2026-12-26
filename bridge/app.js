const el=id=>document.getElementById(id)
let sock,nonce,rec,audio,abort,epoch=0,token='',stream
const canvas=document.createElement('canvas'),ctx=canvas.getContext('2d')
canvas.width=640;canvas.height=300
function show(text){
 el('answer').textContent=text
 ctx.fillStyle='#081929';ctx.fillRect(0,0,640,300);ctx.fillStyle='#76f4cd';ctx.font='bold 29px system-ui';ctx.textAlign='center'
 ctx.fillText('Dive • '+el('state').textContent,320,58)
 ctx.fillStyle='white'
 for(let i=0;i<4;i++)ctx.fillText(text.slice(i*33,i*33+33),320,115+i*44,590)
}
function clear(){nonce=null;el('approve').hidden=el('open').hidden=true}
function mute(){epoch++;abort?.abort();audio?.pause();if(audio)URL.revokeObjectURL(audio.src);audio=null}
function stop(){
 mute();clear();stream?.getTracks().forEach(t=>t.stop())
 if(rec?.state==='recording')rec.stop()
 el('mic').textContent='تسجيل'
 if(sock?.readyState===1)sock.send('{"stop":true}')
 sock?.close();sock=null;token='';el('state').textContent='غير متصل';show('توقفت جلسة الويب.')
}
el('stop').onclick=stop
async function voice(mode,data){
 abort=new AbortController()
 const r=await fetch('/voice/'+mode,{method:'POST',signal:abort.signal,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(data)})
 if(!r.ok)throw Error()
 return mode==='talk'?r.blob():r.json()
}
el('connect').onclick=()=>{
 stop();token=el('token').value.trim();el('token').value=''
 if(token.length<32)return show('تحقق من رمز الويب.')
 const s=sock=new WebSocket((location.protocol==='https:'?'wss://':'ws://')+location.host+'/ws')
 s.onopen=()=>s.send(JSON.stringify({token}))
 s.onclose=()=>{if(sock===s){stop();show('انقطع الاتصال. راجع الرمز وعنوان الخادم.')}}
 s.onmessage=async e=>{
  if(sock!==s)return
  const d=JSON.parse(e.data);clear();mute();el('state').textContent=d.mode||'متصل';show(d.message)
  if(d.nonce){nonce=d.nonce;el('approve').textContent='موافقة لمرة واحدة • '+d.detail;el('approve').hidden=false}
  if(d.url){el('open').href=d.url;el('open').hidden=false}
  if(el('talk').checked){
   const id=epoch
   try{const b=await voice('talk',{goal:d.message});if(id===epoch){audio=new Audio(URL.createObjectURL(b));await audio.play()}}
   catch{if(id===epoch)el('state').textContent='النص فقط'}
  }
 }
}
const encode=blob=>new Promise((ok,no)=>{const r=new FileReader();r.onload=()=>ok(r.result.split(',')[1]);r.onerror=no;r.readAsDataURL(blob)})
async function send(resume){
 mute();clear()
 if(sock?.readyState!==1)return show('اتصل أولاً.')
 const goal=el('goal').value.trim(),file=el('shot').files[0],id=epoch
 if(!goal)return show('اكتب الطلب.')
 if(file?.size>4500000)return show('صغّر الصورة لأقل من ٤٫٥ ميغابايت.')
 const image=file?await encode(file):''
 if(epoch!==id)return
 sock.send(JSON.stringify({goal,image,resume,control:el('control').checked}))
 el('shot').value='';show('أحلّل الطلب…')
}
el('send').onclick=()=>send(false)
el('next').onclick=()=>send(true)
el('approve').onclick=()=>{if(nonce&&sock?.readyState===1){mute();sock.send(JSON.stringify({approve:nonce}));clear();show('أتحقق من ثبات الشاشة…')}}
el('mic').onclick=async()=>{
 if(rec?.state==='recording'){rec.stop();return}
 if(sock?.readyState!==1)return show('اتصل أولاً.')
 mute();clear();const id=epoch
 try{
  const st=await navigator.mediaDevices.getUserMedia({audio:true})
  if(epoch!==id){st.getTracks().forEach(t=>t.stop());return}
  stream=st
  const chunks=[],r=rec=new MediaRecorder(st)
  r.ondataavailable=e=>chunks.push(e.data)
  r.onstop=async()=>{
   st.getTracks().forEach(t=>t.stop());el('mic').textContent='تسجيل'
   if(id!==epoch)return
   try{
    show('أحوّل الصوت إلى نص…')
    const data=await encode(new Blob(chunks))
    if(id!==epoch)return
    const d=await voice('listen',{audio:data,format:r.mimeType.includes('mp4')?'mp4':'webm'})
    if(id===epoch){el('goal').value=d.text;await send(false)}
   }catch{if(id===epoch)show('تعذر تحويل الصوت. جرّب إملاء لوحة المفاتيح.')}
  }
  r.start();el('mic').textContent='إنهاء';show('أسمعك…')
  setTimeout(()=>{if(r.state==='recording')r.stop()},15000)
 }catch{stream?.getTracks().forEach(t=>t.stop());show('تعذّر تشغيل المايك.')}
}
el('pip').onclick=async()=>{
 try{const v=el('video');show(el('answer').textContent);v.srcObject ||=canvas.captureStream(3);await v.play()
 if(v.requestPictureInPicture)await v.requestPictureInPicture()
 else v.webkitSetPresentationMode('picture-in-picture')
 }catch{show('المتصفح لم يسمح بالنافذة العائمة.')}
}
window.addEventListener('pagehide',stop)
