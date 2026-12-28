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
    assert p.evaluate('probes.find(p=>p.music).started.filter(s=>Math.abs(s[0]-96)<.002).length===2')
    if mode=='pending':
        # 390×844 的真实菜单触控。暂停时音乐仍应前进，静音后输出降为零。
        def tap(x,y):
            p.touchscreen.tap(x,y)
            p.wait_for_timeout(1050)
        tap(365,103)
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
        assert p.evaluate('probes.length===2&&probes.find(p=>p.music).started.filter(s=>Math.abs(s[0]-96)<.002).length===2')
        print('pause / mute / resume PASS',flush=True)
    p.close()

# 设备策略模拟，不能替代 iPhone 真机。旧回归只挂起第一次 resume，
# 同一次按下中的第二次请求也能解除它，没覆盖“所有请求都等到触摸内启动音源”。
IOS = """
let permitted=false, releases=0;
addEventListener('touchend',e=>{
 if (e.isTrusted && ++releases===2) permitted=true;
},true);
const hook=AudioBufferSourceNode.prototype.start;
AudioBufferSourceNode.prototype.start=function(...args){
 const e=window.event;
 if(!window.delayFirst && e?.isTrusted && e.type==='touchend' && this.buffer.length===1)
   permitted=true;
 return hook.apply(this,args)
};
const Actual=window.AudioContext;
window.AudioContext=new Proxy(Actual,{construct(C,args){
 const ctx=new C(...args);
 const resume=ctx.resume.bind(ctx);
 ctx.suspend();
 ctx.resume=()=>permitted ? resume() : new Promise(()=>{});
 return ctx;
}});
"""

def check_iphone_path(browser,url,delay_first):
    p=browser.new_page(viewport={'width':390,'height':844},has_touch=True,is_mobile=True,
                       user_agent='Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 CriOS/136.0 Mobile/15E148 Safari/604.1')
    p.add_init_script('window.delayFirst='+str(delay_first).lower()+';'+INJECT+IOS)
    p.goto(url,timeout=90000)
    p.locator('#status').wait_for(state='hidden',timeout=90000)
    p.wait_for_function('!!window.StarTideAudio')
    gesture(p,True)
    assert p.evaluate('clicks===0')
    if delay_first:
        p.wait_for_timeout(1400)
        assert p.locator('#sound-retry').count()==0
        assert p.evaluate('StarTideMusic.position()===0')
        gesture(p,True)
    p.wait_for_function('StarTideMusic.position()>.25&&probes[0].peak>.0001',timeout=10000)
    p.locator('#sound-retry').wait_for(state='detached',timeout=4000)
    events=p.evaluate('probes[0].started.map(e=>e[0])')
    assert p.evaluate('probes.length===1')
    assert sum(abs(length-96)<.002 for length in events)==2
    if not delay_first:
        assert sum(abs(length-.156)<.002 for length in events)==1
    print('iOS branch, first drag blocked',delay_first,'PASS',events[:8],flush=True)
    p.close()

def check_autoplay(browser,url):
    # 在任何触摸和页面求值前，由页面自行记录首个真实音频输出。
    p=browser.new_page(viewport={'width':390,'height':844},has_touch=True,is_mobile=True)
    p.add_init_script(INJECT+"""
    setInterval(()=>{
      const m=probes.find(p=>p.music);
      if(m?.peak>.0001 && window.StarTideMusic?.position()>.25 && !navigator.userActivation.hasBeenActive)
        console.log('music-before-activation');
    },50);
    """)
    with p.expect_console_message(lambda m: m.text=='music-before-activation',timeout=45000):
        p.goto(url,timeout=90000)
    assert p.locator('#sound-retry').count()==0
    assert p.evaluate('clicks===0 && probes.find(p=>p.music).started.filter(s=>Math.abs(s[0]-96)<.002).length===2')
    print('zero gesture autoplay PASS',flush=True)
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
        if not args.baseline:
            auto=playwright.chromium.launch(executable_path='/usr/bin/chromium',args=['--enable-unsafe-swiftshader','--use-angle=swiftshader','--autoplay-policy=no-user-gesture-required'])
            check_autoplay(auto,url)
            auto.close()
        check(b,url,'pending','',True,args.baseline)
        if not args.baseline:
            check(b,url,'reject','pending',False)
            check(b,url,'','',True)
            check_iphone_path(b,url,False)
            check_iphone_path(b,url,True)
        b.close()
    server.shutdown()
