
// GPL-3.0: independent local preview and input bridge.
;(()=>{
 const parentOrigin="__DIVE_ORIGIN__";
 if(!/^http:\/\/127\.0\.0\.1:\d+$/.test(parentOrigin)||parent===window)return;
 const small=document.createElement('canvas');small.width=24;small.height=42;
 function sample(){
  const g=small.getContext('2d',{willReadFrequently:true});
  g.drawImage(canvas,0,0,24,42);
  return g.getImageData(0,0,24,42).data;
 }
 let pending=null,serial=0,busy=false;
 async function send(path,body){
  const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
  if(!r.ok)throw Error('input failed');
 }
 const delay=ms=>new Promise(r=>setTimeout(r,ms));
 window.addEventListener('message',async e=>{
  if(e.source!==parent||e.origin!==parentOrigin||e.data?.dive!==1||!e.ports[0])return;
  const port=e.ports[0],m=e.data;
  try{
   if(busy||canvas.width<100||canvas.height<100)throw Error();
   if(m.kind==='grab'){
    const mini=document.createElement('canvas'),s=Math.min(1,960/Math.max(canvas.width,canvas.height));
    mini.width=Math.round(canvas.width*s);mini.height=Math.round(canvas.height*s);
    mini.getContext('2d').drawImage(canvas,0,0,mini.width,mini.height);
    pending={i:++serial,p:sample(),t:Date.now(),rot:visualRotation};
    port.postMessage({i:serial,url:mini.toDataURL('image/jpeg',0.82)});return;
   }
   if(m.kind!=='apply'||!pending||pending.i!==m.i)throw Error();
   const old=pending;pending=null;
   const pixels=sample();
   let changed=0;for(let i=0;i<pixels.length;i+=4)if(Math.abs(old.p[i]-pixels[i])+Math.abs(old.p[i+1]-pixels[i+1])+Math.abs(old.p[i+2]-pixels[i+2])>55)changed++;
   if(changed>12||Date.now()-old.t>155000||old.rot!==visualRotation)throw Error();
   busy=true;
   try{
    if(m.action==='home') await send('/button',{name:'home',state:'press'});
    else {
     const tap=m.action==='tap';
     if(!tap&&!['up','down'].includes(m.action))throw Error();
     if(tap&&![m.x,m.y].every(v=>Number.isFinite(v)&&v>=0&&v<=1))throw Error();
     const r=canvas.getBoundingClientRect(),n=tap?0:10;
     if(!r.width||!r.height)throw Error();
     let last;
     try{
      for(let k=0;k<=n;k++){
       const y=tap?m.y:(m.action==='down'?0.74-0.048*k:0.26+0.048*k);
       last=touchCoords({clientX:r.left+r.width*(tap?m.x:0.5),clientY:r.top+r.height*y});
       await send('/touch',{type:'contact',x:last.x,y:last.y});await delay(tap?60:23);
      }
     }finally{if(last)await send('/touch',{type:'release',x:last.x,y:last.y});}
    }
   }finally{busy=false}
   port.postMessage({ok:true});
  }catch{port.postMessage({error:true})}
 });
})();
