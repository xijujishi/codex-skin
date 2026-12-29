/* MIKU 39 | Composer 2.0 · standalone renderer add-on
   Works on the outer surface only. No keystroke or draft inspection. */
;(function installComposer() {
  'use strict';
  const key = '__MIKU_COMPOSER_FX__', version = '2.0.0';
  window[key]?.cleanup?.();
  const surface = '[data-composer-layout][data-composer-surface-variant], .composer-surface-chrome, [data-composer-surface]';
  const editor = '[data-codex-composer], .ProseMirror, [contenteditable="true"][role="textbox"], textarea';
  const signal = new AbortController(), instances = new Map();
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const contrast = matchMedia('(forced-colors: active)');
  const listen = (node, name, fn, group = signal) => node.addEventListener(name, fn, {capture:true,passive:true,signal:group.signal});
  const clamp = (n,a=0,b=1) => Math.max(a, Math.min(n,b));
  const PI = Math.PI, TAU = PI*2, mint = '#63fff1', pearl = '#e7ffff', rose = '#ff779f';
  const glow = (c,x,y,r,color,alpha) => {
    const g=c.createRadialGradient(x,y,0,x,y,r);
    g.addColorStop(0,color); g.addColorStop(1,color+'00');
    c.fillStyle=g; c.globalAlpha=alpha; c.fillRect(x-r,y-r,r*2,r*2);
  };
  function sparkle(c,x,y,r,color,alpha) {
    c.save(); c.translate(x,y); c.scale(r,r);
    c.beginPath(); c.moveTo(0,-1);
    for(let i=0;i<4;i++){ c.quadraticCurveTo(.09,-.09,1,0); c.rotate(PI/2); }
    c.fillStyle=color; c.globalAlpha=alpha; c.fill(); c.restore();
  }
  // Arc length around a rounded rectangle, starting at the top left tangent.
  function track(w,h,r){
    const x=w-2*r,y=h-2*r,a=r*PI/2,L=(x+y+2*a)*2;
    const parts=[[x,r,0,0],[a,w-r,r,-PI/2],[y,w,r,PI/2],[a,w-r,h-r,0],
                 [x,w-r,h,PI],[a,r,h-r,PI/2],[y,0,h-r,-PI/2],[a,r,r,PI]];
    function at(s){
      s=((s%L)+L)%L;
      for(let i=0;i<8;i++){
        const [len,cx,cy,start]=parts[i];
        if(s<=len) {
          if(i%2===0)return [cx+s*Math.cos(start),cy+s*Math.sin(start),start];
          const angle=start+s/r;
          return [cx+r*Math.cos(angle),cy+r*Math.sin(angle),angle+PI/2];
        }
        s-=len;
      }
      return [r,0,0];
    }
    return {at,L,mid:x/2};
  }
  // The trail follows the curve at the corners. No glow can leave the clip.
  function comet(c,rail,s,len,dir,color,alpha,star){
    const pts=[];
    for(let i=0;i<=28;i++)pts.push(rail.at(s-dir*len*i/28));
    const [x,y,angle]=pts[0];
    const grad=c.createLinearGradient(x,y,pts[28][0],pts[28][1]);
    grad.addColorStop(0,pearl); grad.addColorStop(.09,color); grad.addColorStop(.6,color+'69'); grad.addColorStop(1,color+'00');
    c.beginPath(); pts.forEach(([u,v],i)=>i?c.lineTo(u,v):c.moveTo(u,v));
    c.strokeStyle=grad;
    for(const [width,gain] of [[9,.065],[4,.15],[1.55,1]]){
      c.globalAlpha=alpha*gain; c.lineWidth=width; c.stroke();
    }
    glow(c,x,y,14,color,alpha*.34);
    if(star) {
      const nx=-Math.sin(angle),ny=Math.cos(angle);
      sparkle(c,x+nx*2.25,y+ny*2.25,3.65,pearl,alpha);
    }
  }
  function spectrum(c,w,time,gain,age,focus,hover) {
    const compact=w<440, step=compact?2.25:3;
    const mid=w/2, cy=5.7, length=19*step;
    c.save(); c.translate(mid,cy);
    const wash=c.createRadialGradient(0,0,1,0,0,1.53*length);
    wash.addColorStop(0,'#2dffea'); wash.addColorStop(1,'#2dffea00');
    c.save(); c.scale(1,.16); c.fillStyle=wash;
    c.globalAlpha=.095+.09*gain; c.fillRect(-100,-38,200,100); c.restore();
    c.lineCap='round'; c.lineWidth=compact?1.2:1.58;
    for(let i=-19;i<=19;i++){
      const j=Math.abs(i),p=j/19;
      const beat=.5+.5*Math.sin(i*.84-time*3.5+Math.sin(i*.61+time*1.7)*1.9);
      const music=.5+.5*Math.cos(j*.61-time*1.6);
      const pulse=age<.7?Math.exp(-((p-age*2.55)**2)*19):0;
      const env=(1-p**1.6);
      const amplitude=clamp((.1+.46*beat+.42*music+.07*focus+.06*hover)*env+
        (.1+.24*beat)*gain+(.23+.18*music)*pulse);
      const half=.16+amplitude*3.92;
      const x=Math.round(i*step);
      c.beginPath();c.moveTo(x,-half);c.lineTo(x,half);
      c.strokeStyle=j===0||j===1?pearl:(j===14||j===15?rose:mint);
      c.globalAlpha=clamp(.46+.43*amplitude+.15*focus+.23*pulse);
      c.stroke();
    }
    for(const dir of [-1,1]){
      c.save(); c.scale(dir,1);
      const base=length+8;
      c.strokeStyle=rose; c.lineWidth=1.55;
      for(let n=0;n<2;n++){
        c.globalAlpha=clamp(.88-.25*n+.15*gain);
        c.beginPath();c.moveTo(base+n*3.6-1.3,2.2);c.lineTo(base+n*3.6+1.3,-2.2);c.stroke();
      }
      const fade=c.createLinearGradient(base+9,0,base+45,0);
      fade.addColorStop(0,'#74fff2a6'); fade.addColorStop(1,'#74fff200');
      c.lineWidth=.8;c.strokeStyle=fade; c.globalAlpha=.82;
      c.beginPath(); c.moveTo(base+10,0);c.lineTo(base+45,0);c.stroke();
      c.restore();
    }
    c.restore();
  }
  function attach(box){
    const group=new AbortController(), layer=document.createElement('canvas');
    const c=layer.getContext('2d',{alpha:true});
    if(!c)return;
    const relative=getComputedStyle(box).position==='static';
    const oldPosition=box.style.position;
    if(relative)box.style.position='relative';
    layer.dataset.mikuFx=version;
    layer.setAttribute('aria-hidden','true');
    layer.setAttribute('inert','');
    layer.style.cssText='display:block!important;position:absolute!important;inset:0!important;width:100%!important;height:100%!important;max-width:none!important;max-height:none!important;min-width:0!important;min-height:0!important;box-sizing:border-box!important;margin:0!important;padding:0!important;border:none!important;border-radius:inherit!important;pointer-events:none!important;user-select:none!important;z-index:11!important;contain:strict!important;';
    box.appendChild(layer);
    let w=0,h=0,r=0,scale=0,rail,edge,visible=false,frame=0,last=-Infinity;
    let inside=false,focus=box.matches(':focus-within'),px=0,py=0,mx=0,my=0;
    let hover=0,focusLevel=+focus,strokeAt=-Infinity,tapAt=-Infinity,tapFrom=0;
    let showWave=false;
    const available=()=>visible&&w>=90&&h>=26&&layer.isConnected&&!document.hidden&&!contrast.matches;
    function resize(){
      const s=getComputedStyle(box);
      w=layer.clientWidth; h=layer.clientHeight;
      const e=box.querySelector(editor);
      const pad=e?e.getBoundingClientRect().top-box.getBoundingClientRect().top:0;
      showWave=w>=245&&h>=68&&pad>=11&&box.dataset.composerLayout!=='single-line';
      r=clamp(parseFloat(s.borderTopLeftRadius)||12,3,Math.min(w,h)*.5);
      scale=clamp(devicePixelRatio,1,2);
      if(w>=90&&h>=26){
        layer.width=Math.round(w*scale);layer.height=Math.round(h*scale);
        c.setTransform(scale,0,0,scale,0,0);
        rail=track(w-2.5,h-2.5,r-1.25);
        edge=c.createLinearGradient(0,0,w,h);
        for(const [i,color] of [[0,'#5cf1e2'],[.32,'#58c9cc'],[.62,'#89ffed'],[.86,'#56d6dc'],[1,'#fb8cbc']])edge.addColorStop(i,color);
      }else {layer.width=layer.height=1}
      refresh();
    }
    function draw(t){
      const still=reduce.matches;
      const time=still?1:t/1000;
      const age=still?Infinity:(t-strokeAt)/1000;
      const down=still?Infinity:(t-tapAt)/1000;
      const gain=Math.exp(-Math.max(0,age)*4.9);
      hover+=((inside?1:0)-hover)*(still?1:.22);
      focusLevel+=((focus?1:0)-focusLevel)*(still?1:.21);
      mx+=(px-mx)*(still?1:.3); my+=(py-my)*(still?1:.3);
      c.clearRect(0,0,w,h); c.save();
      c.beginPath(); c.roundRect(0,0,w,h,r); c.clip();
      c.beginPath(); c.roundRect(.75,.75,w-1.5,h-1.5,r-.75);
      c.strokeStyle=edge;
      const extra=.16*hover+.32*focusLevel+.22*gain;
      for(const [width,alpha] of [[16,.019+extra*.05],[7,.046+extra*.08],[1.25,.5+extra]]){
        c.lineWidth=width; c.globalAlpha=clamp(alpha); c.stroke();
      }
      if(hover>.01) {
        const spot=c.createRadialGradient(mx,my,0,mx,my,Math.min(125,w*.39));
        spot.addColorStop(0,pearl);spot.addColorStop(.28,mint);spot.addColorStop(1,mint+'00');
        c.strokeStyle=spot;
        for(const [width,a] of [[26,.08],[15,.13],[7,.24],[2.5,.98]]){
          c.lineWidth=width;c.globalAlpha=a*hover;c.stroke();
        }
      }
      c.save(); c.translate(1.25,1.25);
      const speed=TAU*time/10, start=rail.L*((time/10+.047)%1);
      const len=clamp(w*.22,45,176);
      comet(c,rail,start,len,1,mint,.86+.1*Math.cos(speed),true);
      comet(c,rail,start+rail.L*.5,len*.68,1,rose,.72+.14*focusLevel,true);
      for(const [elapsed,origin,span,life,col] of [[age,rail.mid,w*.49,.66,mint],[down,tapFrom,Math.min(210,w*.38),.61,rose]]){
        if(elapsed<0||elapsed>=life)continue;
        const p=elapsed/life;
        for(const dir of [-1,1])comet(c,rail,origin+dir*span*p*(2-p),Math.min(95,span*.56),dir,col,(1-p)**1.25,false);
      }
      c.restore();
      if(showWave)spectrum(c,w,time,gain,age,focusLevel,hover);
      c.restore();
    }
    function tick(t){
      frame=0;
      if(!available())return;
      const fps=inside||t-strokeAt<800||t-tapAt<800?45:24;
      if(reduce.matches||t-last>=1000/fps-1) {draw(t);last=t}
      if(!reduce.matches)frame=requestAnimationFrame(tick);
    }
    function refresh(){
      layer.style.visibility=contrast.matches?'hidden':'visible';
      if(!available()){
        if(frame)cancelAnimationFrame(frame);
        frame=0;
      }else if(!frame)frame=requestAnimationFrame(tick);
    }
    const on=(event,fn)=>listen(box,event,fn,group);
    function point(event){
      if(reduce.matches)return;
      const b=layer.getBoundingClientRect();
      px=(event.clientX-b.left)*w/(b.width||1);
      py=(event.clientY-b.top)*h/(b.height||1);
      if(!inside){mx=px;my=py}
      inside=true;
      if(!frame)refresh();
    }
    function out(){inside=false;refresh()}
    function hit(event){
      if(!rail||reduce.matches)return;
      point(event);
      let distance=Infinity;
      for(let i=0;i<120;i++){
        const s=rail.L*i/120;
        const [x,y]=rail.at(s);
        const d=(px-x)**2+(py-y)**2;
        if(d<distance){distance=d;tapFrom=s}
      }
      tapAt=performance.now();
    }
    function beat(){
      if(!reduce.matches)strokeAt=performance.now();
      refresh();
    }
    on('pointermove',point);on('pointerenter',point);on('pointerdown',hit);
    on('pointerleave',ev=>{if(ev.target===box)out()});on('pointercancel',out);
    on('pointerup',ev=>{if(ev.pointerType==='touch')out()});
    on('focusin',()=>{focus=true;refresh()});
    on('focusout',ev=>{focus=box.contains(ev.relatedTarget);refresh()});
    on('input',beat);
    const ro=new ResizeObserver(resize);
    const io=new IntersectionObserver(entries=>{visible=entries.at(-1).isIntersecting;refresh()});
    ro.observe(box); io.observe(box);
    resize();
    return {
      layer,resize,refresh,
      summary:()=>({width:w,height:h,wave:showWave,animating:!!frame&&!reduce.matches,focused:focus,hover:inside}),
      remove(){
        group.abort();ro.disconnect();io.disconnect();cancelAnimationFrame(frame);
        layer.remove();
        if(relative&&box.style.position==='relative')box.style.position=oldPosition;
      }
    };
  }
  let disposed=false,timer=0;
  function ensure(){
    if(disposed)return;
    const wanted=new Set();
    for(const el of document.querySelectorAll(surface)){
      if(el.matches('[contenteditable="true"],input,textarea')||el.closest('[contenteditable="true"]'))continue;
      const e=el.querySelector(editor);
      if(e&&e.closest(surface)===el)wanted.add(el);
    }
    for(const [el,fx] of instances){
      if(!wanted.has(el)||fx.layer.parentNode!==el){fx.remove();instances.delete(el)}
    }
    for(const el of wanted)if(!instances.has(el)){
      const fx=attach(el); if(fx)instances.set(el,fx);
    }
  }
  function schedule(){
    if(!timer&&!disposed)timer=setTimeout(()=>{timer=0;ensure()},90);
  }
  const match=surface+', '+editor+', [data-miku-fx]';
  const observer=new MutationObserver(records=>{
    if(timer)return;
    for(const rec of records){
      for(const nodes of [rec.addedNodes,rec.removedNodes]){
        for(const n of nodes){
          if(n.nodeType===1&&(n.matches(match)||n.querySelector(match))){schedule();return}
        }
      }
    }
  });
  observer.observe(document.documentElement,{childList:true,subtree:true});
  const refresh=()=>{for(const fx of instances.values())fx.refresh()};
  listen(document,'visibilitychange',refresh);
  listen(reduce,'change',refresh);
  listen(contrast,'change',refresh);
  listen(window,'resize',()=>{for(const fx of instances.values())fx.resize()});
  const check=setInterval(()=>{if(!document.hidden)ensure()},5000);
  function cleanup(){
    disposed=true; clearTimeout(timer);clearInterval(check);observer.disconnect();signal.abort();
    for(const fx of instances.values())fx.remove();
    instances.clear();
    if(window[key]?.cleanup===cleanup)delete window[key];
    return true;
  }
  const status=()=>({version,reduced:reduce.matches,visible:!document.hidden,surfaces:[...instances.values()].map(fx=>fx.summary()).filter(s=>s.width&&s.height)});
  window[key]={ensure,cleanup,status,version,install:installComposer};
  ensure();
})();
