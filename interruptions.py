"""在 scripts/web_fixture.py 导出的隔离 Web 测试包上复测取消和安全区。"""
import sys,json
from functools import partial
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
from threading import Thread
from playwright.sync_api import sync_playwright

s=ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=sys.argv[1]))
Thread(target=s.serve_forever,daemon=True).start()
with sync_playwright() as w:
    b=w.chromium.launch(executable_path='/usr/bin/chromium',args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
    p=b.new_page(viewport=dict(width=390,height=844),is_mobile=True,has_touch=True)
    c=p.context.new_cdp_session(p)
    c.send('Emulation.setSafeAreaInsetsOverride',{'insets':dict(top=59,bottom=34,left=0,right=0)})
    p.goto(f'http://127.0.0.1:{s.server_port}/')
    p.wait_for_function("!!window.tideProbe",timeout=45000)
    def read():return json.loads(p.evaluate('tideProbe'))
    def check(expr):p.wait_for_function("()=>{const a=JSON.parse(tideProbe);return "+expr+"}",timeout=6000)
    def touch(act,points):
        c.send('Input.dispatchTouchEvent',dict(type='touch'+act,touchPoints=[dict(x=x,y=y,id=i) for i,x,y in points]))
    a=read()
    print('safe',a[:3])
    assert abs(a[1]-93.25)<.1 and abs(a[2]-.8125)<.01
    p.touchscreen.tap(365,25)
    p.wait_for_timeout(400)
    assert read()[9]==0
    touch('Start',[(1,195,500)])
    check('a[3]')
    touch('Start',[(1,195,500),(2,365,113)])
    p.wait_for_timeout(300)
    assert read()[3] and read()[9]==0
    touch('Cancel',[])
    check('!a[3] && !a[6]')
    print('background, multi-touch, cancel PASS')
    p.mouse.move(195,500)
    p.mouse.down()
    check('a[3]')
    p.evaluate('window.dispatchEvent(new Event("blur"))')
    check('!a[3]')
    p.mouse.up()
    assert read()[7]==1 and read()[6]==0
    print('blur PASS')
    p.mouse.down()
    check('a[3]')
    p.mouse.move(-20,470)
    p.mouse.up()
    check('!a[3] && a[6]===0')
    print('mouse exit PASS')
    b.close()
