import os, re, ipaddress, asyncio, hashlib, base64
import httpx

class Driver:
    def __init__(self):
        self.host=os.getenv("WDA_IP","")
        self.sid=os.getenv("WDA_SESSION","")
        if self.host:
            if ipaddress.ip_address(self.host) not in ipaddress.ip_network("100.64.0.0/10") or not re.fullmatch("[A-Za-z0-9-]{1,80}",self.sid):
                raise ValueError("Check WDA_IP and WDA_SESSION")

    async def call(self,path,data=None):
        proxy="socks5://127.0.0.1:1055" if os.getenv("TS_AUTHKEY") else None
        async with httpx.AsyncClient(proxy=proxy,trust_env=False,timeout=4) as c:
            prefix="" if path=="wda/homescreen" else f"session/{self.sid}/"
            r=await c.request("GET" if data is None else "POST",f"http://{self.host}:8100/{prefix}"+path,json=data)
            v=r.raise_for_status().json()["value"]
            if isinstance(v,dict) and v.get("error"):
                raise RuntimeError("wda")
            return v

    async def capture(self):
        if not self.host:
            return None
        try:
            async with asyncio.timeout(5):
                size=await asyncio.wait_for(self.call("window/size"),1.5)
                xml=await self.call("source?format=xml")
                png=base64.b64decode(await self.call("screenshot"),validate=True)
                return png,xml,int(size["width"]),int(size["height"])
        except Exception:
            return None

    async def execute(self,action,args):
        if action=="tap":
            x,y=args
            return await self.call("wda/tap",dict(x=x,y=y))
        if action=="type":
            return await self.call("wda/keys",dict(value=list(args)))
        if action=="home":
            return await self.call("wda/homescreen",{})
        if action=="swipe":
            x,y,end=args
            return await self.call("wda/dragfromtoforduration",dict(fromX=x,fromY=y,toX=x,toY=end,duration=0.35))
        raise ValueError(action)

def fingerprint(frame):
    return hashlib.sha256(frame[0]+str(frame[1:]).encode()).digest()
