"""在导出目录临时启动 HTTP，用 Chromium 的真实触控与原生 AudioContext 验证出声。"""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread
from playwright.sync_api import sync_playwright

# 保持真实音频节点，仅拦截指定上下文的首次恢复。记录连接至输出的音量。
INJECT = """
window.probes=[];window.clicks=0;
addEventListener('click',()=>clicks++,true);
const Native=window.AudioContext;
window.AudioContext=new Proxy(Native,{construct(C,args){
 const ctx=new C(...args), music=args[0]?.sampleRate===24000;
 const probe={ctx,music,attempts:0,started:[],peak:0};
 probes.push(probe);
 const resume=ctx.resume.bind(ctx);
 const fault=music?window.musicFault:window.effectFault;
 if(fault)ctx.suspend();
 ctx.resume=()=>{
   probe.attempts++;
   if(fault && probe.attempts===1)
     return fault==='pending'?new Promise(()=>{}):Promise.reject(new Error('test blocked'));
   return resume()
 };
 const analyzer=ctx.createAnalyser(),level=new Float32Array(analyzer.fftSize);
 probe.analyzer=analyzer;
 setInterval(()=>{analyzer.getFloatTimeDomainData(level);probe.peak=Math.max(probe.peak,...level)},35);
 return ctx;
}});
const connect=AudioNode.prototype.connect;
AudioNode.prototype.connect=function(dest,...a){
 const p=probes.find(p=>p.ctx===this.context);
 if(p && dest===this.context.destination)connect.call(this,p.analyzer);
 return connect.call(this,dest,...a)
};
const start=AudioBufferSourceNode.prototype.start;
AudioBufferSourceNode.prototype.start=function(...a){
 const p=probes.find(p=>p.ctx===this.context);
 if(p)p.started.push([this.buffer.duration,performance.now()]);
 return start.apply(this,a)
};
"""

def gesture(page,touch):
    if touch:
        cdp=page.context.new_cdp_session(page)
        for action,x,y in [('Start',220,510),('Move',238,455),('End',0,0)]:
            cdp.send('Input.dispatchTouchEvent',dict(type='touch'+action,
                     touchPoints=[dict(x=x,y=y)] if x else []))
            page.wait_for_timeout(260)
    else:
        page.mouse.move(218,515)
        page.mouse.down()
        page.wait_for_timeout(320)
        page.mouse.move(233,470)
        page.mouse.up()

def check(browser,url,mode,fx,touch,baseline=False):
    p=browser.new_page(viewport={'width':390,'height':844},has_touch=True,is_mobile=True)
    p.add_init_script(f'window.musicFault="{mode}";window.effectFault="{fx}";'+INJECT)
    p.on('pageerror',lambda e: print('pageerror',e))
    p.goto(url,timeout=90000)
    p.locator('#status').wait_for(state='hidden',timeout=90000)
    p.wait_for_timeout(2600)
    gesture(p,touch)
    p.wait_for_timeout(2700)
    status="""()=>probes.map(p=>[p.music,p.ctx.state,p.attempts,p.peak,p.started.map(s=>s[0]).slice(0,6)])"""
    print(mode,fx,'touch',touch,'clicks',p.evaluate('clicks'),p.evaluate(status),flush=True)
    if baseline:
        p.touchscreen.tap(365,24)
        p.wait_for_timeout(1700)
        print('after pause',p.evaluate(status),flush=True)
        p.close()
        return
    assert p.evaluate('probes.length===2&&probes.every(p=>p.ctx.state==="running"&&p.peak>.0001)')
    assert p.evaluate('probes.find(p=>!p.music).started.some(s=>Math.abs(s[0]-.156)<.002)')
    if touch: assert p.evaluate('clicks===0')
    assert p.evaluate('StarTideMusic.position()>0')
    p.evaluate('Promise.all(probes.map(p=>p.ctx.suspend()))')
    p.evaluate('window.dispatchEvent(new Event("pageshow"))')
    p.wait_for_function('probes.every(p=>p.ctx.state==="running")',timeout=5000)
    p.evaluate('Promise.all(probes.map(p=>p.ctx.suspend()))')
    p.evaluate('navigator.mediaDevices.dispatchEvent(new Event("devicechange"))')
    p.wait_for_function('probes.every(p=>p.ctx.state==="running")',timeout=5000)
    assert p.evaluate('probes.find(p=>p.music).started.length===2')
    if mode=='pending':
        # 390×844 的真实菜单触控。暂停时音乐仍应前进，静音后输出降为零。
        def tap(x,y):
            p.touchscreen.tap(x,y)
            p.wait_for_timeout(1050)
        tap(365,24)
        pos=p.evaluate('StarTideMusic.position()')
        tap(107,382)
        p.evaluate('probes.forEach(p=>p.peak=0)')
        p.wait_for_timeout(500)
        assert p.evaluate('probes.find(p=>p.music).peak<.0001')
        tap(188,382)
        tap(107,382)
        assert p.evaluate('probes.find(p=>p.music).peak>.0001')
        assert p.evaluate('StarTideMusic.position()')>pos
        tap(188,382)
        assert p.evaluate('probes.length===2&&probes.find(p=>p.music).started.length===2')
        print('pause / mute / resume PASS',flush=True)
    p.close()

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('directory')
    parser.add_argument('--baseline',action='store_true')
    args=parser.parse_args()
    server=ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=args.directory))
    Thread(target=server.serve_forever,daemon=True).start()
    url=f'http://127.0.0.1:{server.server_port}/'
    with sync_playwright() as playwright:
        b=playwright.chromium.launch(executable_path='/usr/bin/chromium',args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
        check(b,url,'pending','',True,args.baseline)
        if not args.baseline:
            check(b,url,'reject','pending',False)
            check(b,url,'','',True)
        b.close()
    server.shutdown()
