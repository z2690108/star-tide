"""运行隔离导出包，使用浏览器的鼠标和触控事件，绝不改写游戏状态。"""
import json, math, os, shutil, statistics, sys
from pathlib import Path
from functools import partial
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
from threading import Thread
from playwright.sync_api import sync_playwright

out=Path(sys.argv[2])
out.mkdir(parents=True,exist_ok=True)
server=ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=sys.argv[1]))
Thread(target=server.serve_forever,daemon=True).start()
url=f'http://127.0.0.1:{server.server_port}/'
sizes=[(390,844),(1366,768),(768,1024),(360,640),(375,812),(480,840),(1920,1080),(3440,1440)]
def check(b,w,h,dpr,touch,zoom=1):
    p=b.new_page(viewport=dict(width=w,height=h),is_mobile=touch,has_touch=touch,device_scale_factor=dpr)
    p.on('console',lambda m: print(m.text[:200]) if m.type=='error' else None)
    p.on('pageerror',lambda e: print('JS',e))
    p.add_init_script('''window.framesMs=[];let last=0;function tick(t){if(last)framesMs.push(t-last);last=t;requestAnimationFrame(tick)}requestAnimationFrame(tick)''')
    c=p.context.new_cdp_session(p)
    p.goto(url,timeout=90000)
    p.wait_for_function('!!window.tideProbe',timeout=90000)
    if zoom!=1:
        c.send('Emulation.setPageScaleFactor',dict(pageScaleFactor=zoom))
    def read():
        return json.loads(p.evaluate("tideProbe"))
    def wait(expression):
        try: p.wait_for_function('()=>{const a=JSON.parse(tideProbe);return '+expression+'}',timeout=100000)
        except Exception:
            print("FAILED",expression,read(),p.evaluate("[innerWidth,innerHeight,visualViewport.scale,canvas.width,canvas.height]"),flush=True)
            raise
    def drag(action,x=0,y=0):
        if touch:
            c.send('Input.dispatchTouchEvent',dict(type='touch'+action,touchPoints=[dict(x=x,y=y)] if action not in ('End','Cancel') else []))
        elif action=='Start':
            p.mouse.move(x,y)
            p.mouse.down()
        elif action=='Move':p.mouse.move(x,y)
        else:p.mouse.up()
    p.wait_for_timeout(550)
    z=min(w/480,h/840)
    x=w/2
    y=h/2+120*z
    a=read()
    print('layout',w,h,dpr,touch,zoom,a[:3],flush=True)
    assert a[11]==840 and abs(a[0]/a[2]-(w/z-480)/2)<.1 and abs(a[1]/a[2]-(h/z-840)/2)<.1
    name=f'{w}x{h}-{dpr}-{zoom}'
    p.screenshot(path=out/(name+'.png'),scale='css')
    p.evaluate('framesMs.length=0')
    if w/h>.7:
        p.mouse.click(15,15)
        p.mouse.click(15,h/2)
        p.wait_for_timeout(250)
        assert read()[9]==0 and not read()[3]
    drag('Start',x,y)
    wait("a[3]")
    drag('Move',x+60*z,y)
    wait('a[4]>.2')
    dx=read()[4]
    # 浏览器鼠标事件可能取整到一个 CSS 像素，比较实际送入的位移。
    assert abs(dx-math.sin(1.46*(.115/.24)*(.5+.5*.115/.24)))<.035,dx
    drag('Move',x,y-210*z)
    wait('a[12]')
    drag('End')
    wait('!a[3] && a[6]===0')
    if w in (390,1366) and zoom==1:
        drag('Start',x,y)
        wait('a[3]')
        p.set_viewport_size(dict(width=h,height=w))
        wait("!a[3] && a[6]===0")
        drag('End')
        p.set_viewport_size(dict(width=w,height=h))
        wait(f"Math.abs(a[2]-{dpr*z})<.01")
        p.wait_for_timeout(800)
        if not touch:
            p.keyboard.press('Escape')
            wait('a[9]!==0')
            p.keyboard.press('Escape')
            wait('a[9]===0')
    drag('Start',x,y)
    wait('a[3]')
    p.wait_for_timeout(220)
    drag('End')
    wait('a[6]===1')
    if w==1366:
        p.mouse.click(12,400)
        p.set_viewport_size(dict(width=1120,height=810))
    wait('a[7]===2')
    a=read()
    assert a[8]==50 and not a[10] and a[11]==840,a
    times=sorted(p.evaluate('framesMs'))
    print('WEB PASS',name,'dx',dx,'score',a[8],'rAF median/p95 ms',statistics.median(times),times[int(.95*len(times))],flush=True)
    p.close()

with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path=None if os.getenv('CI') else shutil.which('chromium'),args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
    for w,h in sizes:
        check(b,w,h,3 if w==375 else 2 if w==390 else 1,w<=768)
    check(b,480,840,1,True,1.25)
    b.close()
