import asyncio,sys,pathlib,json
from aiohttp import web
from playwright.async_api import async_playwright
from pathlib import Path
sys.path.insert(0,'windows')
from iphone_desktop.app import create_app,Controller
from iphone_desktop.local_dive import proposal
async def main():
 c=Controller();c.state='connected';c.engine_port=40101
 app=create_app(c,40100,'demo')
 mock=web.Application()
 events=[]
 async def root(r):
  return web.Response(text='<canvas width=360 height=690 id="c"></canvas><script>const canvas=document.getElementById("c");canvas.getContext("2d").fillRect(0,0,360,690);'+'let visualRotation=0; function touchCoords(e){const r=canvas.getBoundingClientRect();return {x:Math.round((e.clientX-r.left)/r.width*65535),y:Math.round((e.clientY-r.top)/r.height*65535)}}'+Path('windows/iphone_desktop/web/dive-frame.js').read_text().replace('__DIVE_ORIGIN__','http://127.0.0.1:40100')+'</script>',content_type='text/html')
 async def post(r):
  events.append(await r.json());return web.Response(text='{}')
 mock.router.add_get('/',root);mock.router.add_post('/touch',post);mock.router.add_post('/button',post)
 async def model(r):
  data=await r.json();assert data['model']=='qwen3-vl:2b'
  return web.json_response({'message':{'content':json.dumps({'action':'tap','x':250,'y':650,'note':'اختبار'})}})
 ai=web.Application();ai.router.add_post('/api/chat',model)
 for a,p in [(app,40100),(mock,40101),(ai,11434)]:
  runner=web.AppRunner(a);await runner.setup();await web.TCPSite(runner,'127.0.0.1',p).start()
 async with async_playwright() as pw:
  b=await pw.chromium.launch(args=['--no-sandbox'])
  page=await b.new_page(viewport={'width':1280,'height':850});page.set_default_timeout(5000)
  page.on('pageerror',lambda err:print('page error',err))
  await page.goto('http://127.0.0.1:40100/')
  await page.fill('#dv-text','اضغط سبعة');await page.click('#dv-go')
  await page.wait_for_selector('#dv-ok');await asyncio.sleep(1.6);assert not events
  await page.click('#dv-ok');await asyncio.sleep(.3)
  assert events[0]==dict(type='contact',x=16384,y=42598) and events[1]['type']=='release',events
  await page.click('#dv-home');await page.click('#dv-ok');await asyncio.sleep(.25)
  assert events[-1]['name']=='home'
  await page.click('#dv-up');await page.click('#dv-ok');await asyncio.sleep(.65)
  assert events[-1]['type']=='release' and len(events)==15
  await page.click('#dv-down');await page.wait_for_selector('#dv-ok')
  await page.frames[1].evaluate("canvas.getContext('2d').clearRect(0,0,360,690);canvas.getContext('2d').fillStyle='#fff';canvas.getContext('2d').fillRect(0,0,360,690)")
  await page.click('#dv-ok');await asyncio.sleep(.3);assert len(events)==15
  await b.close();print('PASS: preview, human approval, coordinates, home, swipe, stale screen rejection')
 for x in [{'action':'tap','x':1001,'y':0},{'action':'danger'},{'action':'tap','x':float('nan'),'y':2}]:
  try: proposal(x);raise AssertionError()
  except ValueError:pass
asyncio.run(main())
