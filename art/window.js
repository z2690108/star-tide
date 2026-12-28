// CSS 安全区转换为比例，避免再乘设备像素比。优先让浏览器处理全屏 Esc。
window.StarTideWindow ??= (() => {
  const probe=document.createElement('div');
  probe.style.cssText='position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
  document.body.appendChild(probe);
  let escapeUntil=0;
  return {
    cssWidth:()=>document.getElementById('canvas').getBoundingClientRect().width,
    touch:()=>matchMedia('(pointer:coarse)').matches,
    insets(){
      const css=getComputedStyle(probe);
      return [parseFloat(css.paddingLeft)/innerWidth,parseFloat(css.paddingTop)/innerHeight,
              parseFloat(css.paddingRight)/innerWidth,parseFloat(css.paddingBottom)/innerHeight];
    },
    fullscreen:()=>!!document.fullscreenElement||performance.now()<escapeUntil,
    listen(signal){
      const changed=()=>signal('layout');
      window.visualViewport?.addEventListener('resize',changed);
      window.addEventListener('resize',changed);
      document.addEventListener('fullscreenchange',()=>{escapeUntil=performance.now()+250;changed()});
      for(const event of ['blur','pointercancel']) window.addEventListener(event,()=>signal('cancel'));
      window.addEventListener('mouseout',e=>{if(!e.relatedTarget && e.buttons) signal('cancel')});
    }
  };
})()
