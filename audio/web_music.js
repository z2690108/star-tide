// 两个起始声部一起预约，后续声部从同一个音频时钟取模。
// 解码期间保留旧旋律，过期请求即使完成也不能抢回新一局。
window.StarTideMusic = (() => {
  if (!window.AudioContext || !new Audio().canPlayType('audio/ogg; codecs="vorbis"')) return null;
  let ctx;
  try { ctx = new AudioContext({sampleRate:24000}); } catch { return null; }
  const layers = new Map();
  let start = null, failed = false, current = 0, target = 0;
  const position = () => start === null ? 0 : Math.max(0,ctx.currentTime-start)%96;
  function prepare(id,encoded) {
    const track = {gain:ctx.createGain()};
    layers.set(id,track);
    track.gain.gain.value = 0;
    track.gain.connect(ctx.destination);
    const data = Uint8Array.from(atob(encoded), c => c.charCodeAt(0));
    ctx.decodeAudioData(data.buffer).then(buffer => {
      if (layers.get(id)!==track) return;
      track.buffer = buffer;
      if (start===null && (!layers.get(-1)?.buffer || !layers.get(current)?.buffer)) return;
      const when = Math.max(start ?? 0,ctx.currentTime + .025);
      if (start===null) start=when;
      for (const part of layers.values()) {
        if (part.source || !part.buffer) continue;
        const node=ctx.createBufferSource();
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
    resume:()=>ctx.resume(), close:()=>ctx.close(),
    mix(left,right,w,bed,lead) {
      current=left;
      target=right;
      if (!layers.get(target)?.source) w=0;
      for (const [id,t] of layers) {
        if (id!==-1 && id!==current && id!==target) {
          t.source?.stop(ctx.currentTime+.065);
          t.gain.gain.setTargetAtTime(0,ctx.currentTime,.012);
          layers.delete(id);
          continue;
        }
        const amp=id===-1 ? bed : lead*(current===target ? 1 : id===target ? w : 1-w);
        if (t.amp!==amp) {
          t.amp=amp;
          t.gain.gain.setTargetAtTime(amp,ctx.currentTime,.016);
        }
      }
      return w;
    }
  };
})()
