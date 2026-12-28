"""对 scripts/web_fixture.py 的隔离导出执行。真正改变 Chromium 页面缩放，而非捏合缩放。"""
import json,sys,tempfile,shutil
from pathlib import Path
from functools import partial
from threading import Thread
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from playwright.sync_api import sync_playwright

out=Path(sys.argv[2])
out.mkdir(parents=True,exist_ok=True)
server=ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=sys.argv[1]))
Thread(target=server.serve_forever,daemon=True).start()
with sync_playwright() as pw,tempfile.TemporaryDirectory() as profile:
    b=pw.chromium.launch_persistent_context(profile,viewport=None,no_viewport=True,executable_path=shutil.which('chromium'),headless=True,args=['--window-size=1000,648','--enable-unsafe-swiftshader','--use-angle=swiftshader'])
    s=b.new_page()
    s.goto('chrome://settings/appearance')
    p=b.pages[0]
    p.bring_to_front()
    p.on('pageerror',lambda e: print(e))
    p.goto(f'http://127.0.0.1:{server.server_port}/')
    p.wait_for_function('!!window.tideProbe',timeout=60000)
    p.context.new_cdp_session(p).send('Emulation.setFocusEmulationEnabled',{'enabled':False})
    p.evaluate('''window.ev=[];for(const k of ["blur","visibilitychange","focus","mouseup","mousedown"]) window.addEventListener(k,e=>ev.push([k,document.hidden,document.hasFocus()]),true)''')
    def read():return json.loads(p.evaluate('tideProbe'))
    def wait(expr):
        try:p.wait_for_function("()=>{const a=JSON.parse(tideProbe);return "+expr+"}",timeout=35000)
        except Exception:
            print('FAILED',expr,read())
            raise
    def zoom(z):
        actual=s.evaluate('async z=>{await chrome.settingsPrivate.setDefaultZoom(z);return chrome.settingsPrivate.getDefaultZoom()}',z)
        assert abs(actual-z)<.001
        p.wait_for_function('z=>Math.abs(devicePixelRatio-z)<0.001',arg=z)
        p.wait_for_timeout(800)
    def point(x,y):
        a=read()
        ratio=p.evaluate('devicePixelRatio')
        return ((a[0]+x*a[2])/ratio,(a[1]+y*a[2])/ratio)
    for z in [.8,1.25]:
        zoom(z)
        print('ZOOM',z,p.evaluate('[innerWidth,innerHeight,devicePixelRatio,visualViewport.scale]'),read()[:3])
        p.mouse.move(*point(240,540))
        p.mouse.down()
        wait('a[3]')
        p.mouse.move(*point(300,540))
        wait('a[4]>.2')
        assert abs(read()[4]-.494622)<.04
        print('AIM',read()[4])
        p.mouse.move(*point(300,300))
        wait('a[12]')
        p.mouse.up()
        wait('!a[3] && a[6]===0 && a[7]===1');print('CANCEL',read())
    p.mouse.move(*point(240,540))
    p.mouse.down()
    wait('a[3]')
    s.bring_to_front()
    p.wait_for_timeout(300)
    p.bring_to_front()
    p.wait_for_timeout(500)
    print('BEFORE UP',read(),p.evaluate('ev'))
    p.mouse.up()
    wait('!a[3] && a[6]===0 && a[7]===1')
    print('FOCUS PASS')
    p.evaluate('document.documentElement.requestFullscreen()')
    p.wait_for_function('!!document.fullscreenElement')
    p.wait_for_timeout(1800);print('BEFORE FULL',read())
    p.mouse.move(*point(240,540))
    p.mouse.down()
    wait('a[3]')
    p.wait_for_timeout(280)
    p.mouse.up()
    wait('a[6]===1');print('LAUNCH',read())
    p.mouse.click(*point(245,500))
    wait('a[10]')
    p.evaluate('document.exitFullscreen()')
    zoom(1.)
    wait('a[7]===2 && a[6]===0')
    print('AFTER',read());assert read()[8]==50
    print('FULLSCREEN FLIGHT 3x PASS',read())
    b.close()
    b=pw.chromium.launch(executable_path=shutil.which('chromium'),args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
    p=b.new_page(viewport={'width':844,'height':390},is_mobile=True,has_touch=True)
    c=p.context.new_cdp_session(p)
    c.send('Emulation.setSafeAreaInsetsOverride',{'insets':dict(left=59,right=24,top=0,bottom=21)})
    p.goto(f'http://127.0.0.1:{server.server_port}/')
    p.wait_for_function('!!window.tideProbe',timeout=60000)
    a=read()
    assert abs(a[2]-369/840)<.001 and abs(a[0]-(59+(844-83-480*a[2])/2))<.01,a
    def tap(x,y):p.touchscreen.tap(*point(x,y))
    tap(382,94)
    wait('a[9]!==0')
    p.screenshot(path=out/'landscape.png')
    tap(120,510)
    wait('a[9]===2')
    tap(240,720)
    wait('a[9]===1')
    tap(240,370)
    wait('a[9]===0')
    print('LANDSCAPE PASS',a[:3])
    b.close()
