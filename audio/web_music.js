// Godot 4.7 Web 的 Sample 与长轨共用手势，分别确认状态。
// 不等待上次 Promise；旧回调不能覆盖后一次恢复结果。
window.StarTideAudio ??= (() => {
  const effects=window.starTideSample;
  const enabled=[false,false], states=new WeakMap();
  let active=false, music=null, fallback=false;
  function state(c) {
    if (!c) return 'initial';
    if (c.state==='running') return 'running';
    if (c.state==='closed') return 'failed';
    const s=states.get(c);
    return s?.name==='running' ? 'suspended' : s?.name || 'initial';
  }
  function wake(c) {
    if (!c || c.state==='running' || c.state==='closed') return;
    const ticket={name:'resuming'};
    states.set(c,ticket);
    const done=()=>{ticket.name=c.state==='running'?'running':'failed'};
    setTimeout(done,800);
    try { c.resume().then(done,done); } catch { done(); }
  }
  function resume() {
    if (!active || document.hidden) return;
    if (enabled[1] || (fallback && enabled[0])) wake(effects);
    if (!enabled[0] || fallback) return;
    if (!music) {
      try {
        if (!new Audio().canPlayType('audio/ogg; codecs="vorbis"')) throw Error();
        music=new AudioContext({sampleRate:24000});
      } catch { fallback=true; wake(effects); return; }
    }
    wake(music);
  }
  function gesture(e) {
    if (!e.isTrusted) return;
    active=true;
    resume();
  }
  for (const type of ['pointerdown','pointerup','touchstart','touchend','mousedown','mouseup','keydown'])
    window.addEventListener(type,gesture,{capture:true,passive:true});
  for (const type of ['focus','pageshow']) window.addEventListener(type,resume);
  document.addEventListener('visibilitychange',resume);
  navigator.mediaDevices?.addEventListener?.('devicechange',resume);
  return {
    settings(m,s) { enabled[0]=m;enabled[1]=s;resume(); },
    resume,
    active:()=>active,
    ctx:()=>music,
    fallback:()=>fallback,
    useSample(){ fallback=true;resume(); },
    status:()=>state(effects),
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
    gate.ctx().decodeAudioData(data.buffer).then(buffer => {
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
    close:()=>{gate.useSample();gate.ctx()?.close()},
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
