// 触摸事件内同步启动输出。iOS 复用 Godot 的设备时钟，音乐仍单独调音量。
window.StarTideAudio ??= (() => {
  const effects=window.starTideSample;
  const apple=/iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform==='MacIntel' && navigator.maxTouchPoints>1);
  const shared=!!(apple && effects);
  const enabled=[false,false], states=new WeakMap();
  let active=false, music=null, fallback=false, decoder, hint, timer;
  function monitor(c) {
    if (!states.has(c)) states.set(c,{time:c.currentTime,at:performance.now(),phase:'initial'});
    const s=states.get(c);
    if (c.currentTime!==s.time) {
      s.time=c.currentTime;
      s.at=performance.now();
      if (c.state==='running') s.phase='running';
    }
    return s;
  }
  function state(c) {
    if (!c) return 'initial';
    if (c.state==='closed') return 'failed';
    const s=monitor(c);
    if (c.state==='running') {
      if (performance.now()-s.at>650) return 'stalled';
      return s.phase==='running'?'running':'resuming';
    }
    return s.phase==='running'?'suspended':s.phase;
  }
  function wake(c,inGesture) {
    if (!c || c.state==='closed') return;
    const s=monitor(c);
    const ready=state(c)==='running';
    if (ready && (!shared || s.primed || !inGesture)) return;
    // WebKit 可能直到触摸回调内启动第一个音源才开放输出。
    // 直接接一个全零帧，不等 JS Promise、下一帧或 Ogg 解码。
    if (inGesture && (shared || c.state!=='running')) {
      try {
        const node=c.createBufferSource();
        node.buffer=c.createBuffer(1,1,c.sampleRate);
        node.connect(c.destination);
        node.onended=()=>node.disconnect();
        node.start(0);
        s.primed=true;
      } catch { /* 仍可独立尝试 resume */ }
    }
    if (ready) return;
    const ticket=s.ticket={};
    s.phase='resuming';
    const done=()=>{
      if (ticket!==s.ticket) return;
      monitor(c);
      if (c.state!=='running') s.phase='failed';
    };
    setTimeout(done,800);
    try { c.resume().then(done,done); } catch { done(); }
  }
  function checkOutput() {
    clearTimeout(timer);
    if (document.hidden || !active) return;
    const blocked=(enabled[1] && effects && state(effects)!=='running') ||
      (enabled[0] && state(fallback?effects:music)!=='running');
    if (!blocked) {
      hint?.remove();
      hint=null;
      return;
    }
    if (!hint) {
      hint=document.createElement('button');
      hint.id='sound-retry';
      hint.textContent='轻点开声';
      hint.style.cssText='position:fixed;z-index:10;left:31%;top:0;height:44px;padding:0 4px;border:none;background:transparent;color:#b5dedc;font:clamp(11px,3.1vw,15px) sans-serif;touch-action:manipulation';
      document.body.appendChild(hint);
    }
    timer=setTimeout(checkOutput,500);
  }
  function resume(inGesture=false) {
    if (!active || document.hidden) return;
    if (enabled[0] && !fallback && !music) {
      try {
        if (!new Audio().canPlayType('audio/ogg; codecs="vorbis"')) throw Error();
        music=shared?effects:new AudioContext({sampleRate:24000});
      } catch { fallback=true; }
    }
    if (enabled[1] || (enabled[0] && (fallback || shared))) wake(effects,inGesture===true);
    if (enabled[0] && !fallback && !shared) wake(music,inGesture===true);
    clearTimeout(timer);
    timer=setTimeout(checkOutput,900);
  }
  function gesture(e) {
    if (!e.isTrusted) return;
    active=true;
    resume(true);
  }
  for (const type of ['pointerdown','pointerup','touchstart','touchend','mousedown','mouseup','click','keydown'])
    window.addEventListener(type,gesture,{capture:true,passive:true});
  for (const type of ['focus','pageshow']) window.addEventListener(type,resume);
  document.addEventListener('visibilitychange',resume);
  navigator.mediaDevices?.addEventListener?.('devicechange',resume);
  return {
    settings(m,s) { enabled[0]=m;enabled[1]=s;resume(); },
    resume,
    active:()=>active,
    ctx:()=>music,
    // 设备通常是 44.1/48 kHz，离线解码维持 24 kHz 内存预算，无第二个硬件输出。
    decode(data) {
      if (shared && !decoder && window.OfflineAudioContext) {
        try { decoder=new OfflineAudioContext(2,1,24000); } catch { decoder=null; }
      }
      return (decoder || music).decodeAudioData(data);
    },
    fallback:()=>fallback,
    useSample(){
      fallback=true;
      if (music && !shared) music.close();
      decoder=null;
      resume();
    },
    status:()=>effects?state(effects):'untracked',
    musicStatus:()=>state(fallback?effects:music)
  };
})();
// 两个起始声部一起预约，后续声部从同一个音频时钟取模。
// 解码期间保留旧旋律，过期请求即使完成也不能抢回新一局。
window.StarTideMusic ??= (() => {
  const gate=window.StarTideAudio;
  const layers = new Map();
  let start = null, failed = false, current = 0, target = 0;
  const position = () => start === null || !gate.ctx() ? 0 : Math.max(0,gate.ctx().currentTime-start)%96;
  function prepare(id,encoded) {
    const track = {gain:gate.ctx().createGain()};
    layers.set(id,track);
    track.gain.gain.value = 0;
    track.gain.connect(gate.ctx().destination);
    const data = Uint8Array.from(atob(encoded), c => c.charCodeAt(0));
    gate.decode(data.buffer).then(buffer => {
      if (layers.get(id)!==track) return;
      track.buffer = buffer;
      if (start===null && (!layers.get(-1)?.buffer || !layers.get(current)?.buffer)) return;
      const when = Math.max(start ?? 0,gate.ctx().currentTime + .025);
      if (start===null) start=when;
      for (const part of layers.values()) {
        if (part.source || !part.buffer) continue;
        const node=gate.ctx().createBufferSource();
        node.buffer=part.buffer;
        node.loop=true;
        node.loopEnd=96;
        node.connect(part.gain);
        node.start(when,(when-start)%96);
        part.source=node;
      }
    }).catch(()=>{failed=true});
  }
  return {
    position, prepare, has:id=>layers.has(id), failed:()=>failed,
    close:()=>{
      for (const layer of layers.values()) {
        layer.source?.stop();
        layer.gain.disconnect();
      }
      layers.clear();
      gate.useSample();
    },
    mix(left,right,w,bed,lead) {
      current=left;
      target=right;
      if (!layers.get(target)?.source) w=0;
      for (const [id,t] of layers) {
        if (id!==-1 && id!==current && id!==target) {
          t.source?.stop(gate.ctx().currentTime+.065);
          t.gain.gain.setTargetAtTime(0,gate.ctx().currentTime,.012);
          layers.delete(id);
          continue;
        }
        const amp=id===-1 ? bed : lead*(current===target ? 1 : id===target ? w : 1-w);
        if (t.amp!==amp) {
          t.amp=amp;
          t.gain.gain.setTargetAtTime(amp,gate.ctx().currentTime,.016);
        }
      }
      return w;
    }
  };
})()
