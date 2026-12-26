import unittest, os, io, base64
from unittest.mock import patch,AsyncMock
from PIL import Image
from fastapi.testclient import TestClient
import main
from vision_grounding import mark,link
from ios_driver import Driver
web="a"*40
native="b"*40
origin="https://example.org"
buf=io.BytesIO()
Image.new("RGB",(320,640),"white").save(buf,"PNG")
shot=buf.getvalue()
xml='<root><XCUIElementTypeButton enabled="true" visible="true" label="Search" x="20" y="40" width="60" height="30"/></root>'
frame=(shot,xml,160,320)
class Bridge(unittest.TestCase):
    def setUp(self):
        ctx=patch.dict(os.environ,WEB_TOKEN=web,NATIVE_TOKEN=native,PUBLIC_ORIGIN=origin,WDA_IP="")
        ctx.start()
        self.addCleanup(ctx.stop)
        self.c=TestClient(main.app)
        main.calls.clear()
    def test_marks(self):
        img,marks=mark(frame)
        self.assertEqual(marks["1"][:2],[50,55])
        self.assertEqual(Image.open(io.BytesIO(base64.b64decode(img))).size,(320,640))
    def test_protected(self):
        with self.assertRaises(ValueError):mark((shot,xml.replace("Button","SecureTextField"),160,320))
    def test_address(self):
        with patch.dict(os.environ,WDA_IP="8.8.8.8",WDA_SESSION="abc"):
            with self.assertRaises(ValueError):Driver()
    def test_url(self):
        self.assertEqual(link("custom","bad"),"")
        self.assertTrue(link("web","a&b").endswith("a%26b"))
    def test_assets(self):
        for url in ["/","/assets/app.js","/assets/icon.svg","/health","/assets/manifest.webmanifest"]:
            self.assertEqual(self.c.get(url).status_code,200)
        self.assertEqual(self.c.get("/assets/main.py").status_code,404)
    def test_auth(self):
        for path in ["/native","/shortcut","/voice/listen"]:
            self.assertEqual(self.c.post(path,json={}).status_code,401)
        self.assertEqual(self.c.post("/native",headers={"Authorization":"Bearer "+web},json={}).status_code,401)
    def test_native(self):
        with patch.object(main,"plan",AsyncMock(return_value={"step":"TAP:Search","message":"بحث"})):
            r=self.c.post("/native",json={"goal":"ابحث","labels":["Search"],"image":base64.b64encode(shot).decode()},headers={"Authorization":"Bearer "+native})
            self.assertEqual(r.json()["step"],"TAP:Search")
    def test_wda(self):
        for op in ["approve","changed","stop"]:
            execute=AsyncMock()
            with patch.object(main.driver,"execute",execute),patch.object(main.driver,"capture",AsyncMock(side_effect=[frame,frame if op!="changed" else (shot,xml+" ",160,320)])),patch.object(main,"plan",AsyncMock(return_value=({"detail":"Search","action":"tap"},(50,55)))):
                with self.c.websocket_connect("/ws",headers={"Origin":origin}) as s:
                    s.send_json({"token":web});s.receive_json()
                    s.send_json({"goal":"search","control":True})
                    n=s.receive_json()["nonce"]
                    execute.assert_not_called()
                    if op=="stop":s.send_json({"stop":True});s.receive_json()
                    for _ in range(2):
                        s.send_json({"approve":n});s.receive_json()
                    self.assertEqual(execute.await_count,int(op=="approve"))
    def test_fallback(self):
        with patch.object(main.driver,"capture",AsyncMock(return_value=None)),patch.object(main,"plan",AsyncMock(return_value=({"detail":"","action":"guide"},None))):
            with self.c.websocket_connect("/ws",headers={"Origin":origin}) as s:
                s.send_json({"token":web});s.receive_json()
                s.send_json({"goal":"guide","control":True})
                self.assertEqual(s.receive_json()["mode"],"إرشاد")
if __name__=="__main__":unittest.main()
