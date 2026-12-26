import asyncio, os, secrets, json, base64, time, collections
import httpx
from fastapi import FastAPI, Request, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.responses import FileResponse, Response, JSONResponse
from ios_driver import Driver, fingerprint
from vision_grounding import plan

app=FastAPI(docs_url=None,redoc_url=None,openapi_url=None)
driver=Driver()
calls=collections.deque()
busy=asyncio.Lock()
def auth(value,name):
    secret=os.getenv(name,"")
    return len(secret)>=32 and secrets.compare_digest(value.encode(),("Bearer "+secret).encode())

def limit():
    now=time.monotonic()
    while calls and calls[0]<now-60:calls.popleft()
    if len(calls)>=25:raise HTTPException(429)
    calls.append(now)

@app.middleware("http")
async def headers(request,call_next):
    res=await call_next(request)
    res.headers["Cache-Control"]="no-store"
    res.headers["Content-Security-Policy"]="default-src 'self'; connect-src 'self' wss:; style-src 'self' 'unsafe-inline'; media-src 'self' blob:; frame-ancestors 'none'; base-uri 'none'"
    res.headers["Referrer-Policy"]="no-referrer"
    return res

@app.get("/")
def root():return FileResponse("index.html")

@app.get("/health")
def health():return {"ok":True}

@app.get("/assets/{file}")
def assets(file:str):
    if file not in ("app.js","manifest.webmanifest","icon.svg"): raise HTTPException(404)
    return FileResponse(file)

async def packet(request,scope):
    if not auth(request.headers.get("authorization",""),scope):raise HTTPException(401)
    limit()
    b=bytearray()
    async for part in request.stream():
        if len(b)+len(part)>6500000:raise HTTPException(413)
        b.extend(part)
    try:
        d=json.loads(b)
        if not isinstance(d,dict):raise ValueError()
        return d
    except ValueError:raise HTTPException(400)

def goal(d):
    text=d["goal"].strip()
    if not 1<=len(text)<=600:raise ValueError("goal")
    return text

def image(d):
    return (base64.b64decode(d["image"],validate=True),"",1,1) if d.get("image") else None

@app.post("/native")
async def native(request:Request):
    d=await packet(request,"NATIVE_TOKEN")
    try:
        labels=d["labels"]
        shot=image(d)
        if not shot or not isinstance(labels,list) or len(labels)>60 or not all(isinstance(x,str) and len(x)<=500 for x in labels):raise ValueError()
        return await plan(goal(d),shot,[],labels)
    except Exception:return JSONResponse({"message":"تعذر تحليل الشاشة"},502)

@app.post("/shortcut")
async def shortcut(request:Request):
    d=await packet(request,"NATIVE_TOKEN")
    try:
        result,_=await plan(goal(d),image(d),[])
        return result
    except Exception:return JSONResponse({"message":"تعذر التحليل. راجع اللقطة ومفتاح الخدمة.","url":""},502)

async def groq(path,**kwargs):
    async with httpx.AsyncClient(timeout=30) as c:
        r=await c.post("https://api.groq.com/openai/v1/audio/"+path,headers={"Authorization":"Bearer "+os.environ["GROQ_API_KEY"]},**kwargs)
        return r.raise_for_status()

@app.post("/voice/{mode}")
async def voice(request:Request,mode:str):
    d=await packet(request,"WEB_TOKEN")
    try:
        if mode=="listen":
            fmt=d["format"]
            if fmt not in ("mp4","webm"):raise ValueError()
            raw=base64.b64decode(d["audio"],validate=True)
            r=await groq("transcriptions",files={"file":("clip."+fmt,raw,"audio/"+fmt)},data={"model":"whisper-large-v3-turbo","language":"ar"})
            return {"text":r.json()["text"][:600]}
        if mode=="talk":
            r=await groq("speech",json={"model":"canopylabs/orpheus-arabic-saudi","voice":os.getenv("VOICE","Fahad"),"input":goal(d)[:180],"response_format":"wav"})
            return Response(r.content,media_type="audio/wav")
    except Exception:raise HTTPException(502)
    raise HTTPException(404)

@app.websocket("/ws")
async def websocket(ws:WebSocket):
    origin=os.getenv("PUBLIC_ORIGIN","").rstrip("/")
    if not origin or ws.headers.get("origin")!=origin:
        await ws.close();return
    await ws.accept()
    task=None
    pending=None
    history=[]
    async def work(d):
        nonlocal pending
        try:
            if "approve" in d:
                old,pending=pending,None
                if not old or d["approve"]!=old[0] or time.monotonic()>old[1]:raise ValueError()
                async with busy:
                    frame=await driver.capture()
                    if not frame or fingerprint(frame)!=old[2] or time.monotonic()>old[1]:
                        await ws.send_json({"message":"تغيّرت الشاشة أو انتهت المهلة. أعد الطلب."});return
                    await driver.execute(old[3],old[4])
                    history.append(old[5])
                    await ws.send_json({"message":"أُرسل الإجراء. تابع للتحقق من النتيجة."})
                return
            pending=None
            limit()
            text=goal(d)
            if not d.get("resume"):history.clear()
            frame=await driver.capture() if d.get("control") is True else None
            result,arg=await plan(text,frame or image(d),history[-6:])
            result["mode"]="WDA" if frame else "إرشاد"
            if result["detail"]:
                nonce=secrets.token_urlsafe(20)
                pending=(nonce,time.monotonic()+20,fingerprint(frame),result["action"],arg,result["detail"])
                result["nonce"]=nonce
            await ws.send_json(result)
        except Exception:
            await ws.send_json({"message":"تعذّر إتمام الخطوة. تحقق من الاتصال والحصة وحالة الشاشة قبل الإعادة."})
    try:
        hello=await asyncio.wait_for(ws.receive_json(),8)
        if not auth("Bearer "+hello["token"],"WEB_TOKEN"):
            await ws.close(code=4401);return
        await ws.send_json({"message":"متصل. اكتب طلبك أو سجّله."})
        while True:
            d=await asyncio.wait_for(ws.receive_json(),300)
            if task and not task.done():
                task.cancel()
                await asyncio.gather(task,return_exceptions=True)
            if d.get("stop"):
                pending=None
                history.clear()
                await ws.send_json({"message":"أوقفت المتابعة."})
            else:task=asyncio.create_task(work(d))
    except (TimeoutError,WebSocketDisconnect,KeyError,TypeError,ValueError,AttributeError):pass
    finally:
        if task:
            task.cancel()
            await asyncio.gather(task,return_exceptions=True)
        if ws.client_state.name=="CONNECTED" and ws.application_state.name=="CONNECTED":await ws.close()
