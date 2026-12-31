import plistlib,zipfile,pathlib
from pathlib import Path
root=Path('out/WebDemos')
root.mkdir(parents=True,exist_ok=True)
html="""<!DOCTYPE html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1,user-scalable=no">
<style>*{box-sizing:border-box;touch-action:none;-webkit-user-select:none}body{margin:0;overflow:hidden;background:#070c1b;color:white;font:16px system-ui}canvas{width:100%;height:100%}header{position:absolute;inset:5% 7% auto;display:flex;justify-content:space-between;align-items:center;letter-spacing:3px}b{font-size:32px;letter-spacing:0}footer{position:absolute;bottom:6%;width:100%;text-align:center;font-weight:600;line-height:1.8}small{letter-spacing:2px;color:#b3c3df}</style>
<canvas></canvas><header>GAME<b id=score>0</b></header><footer><span id=msg></span><br><small id=best></small></footer>
<script>
const orbit='GAME'==='Orbit',c=document.querySelector('canvas'),g=c.getContext('2d'),$=s=>document.getElementById(s);
let w,h,r,t=0,last=0,n=0,hi=0,live=false,lost=false,a=0,dir=1,goal=2,balls=[],clock=0;
try{hi=+localStorage.best||0}catch{}
function size(){w=innerWidth;h=innerHeight;r=Math.min(w*.345,h*.31);c.width=w*2;c.height=h*2;g.setTransform(2,0,0,2,w,h)}
onresize=size;size();
let mint=orbit?'#59ffd1':'#c6a5ff',pink='#ff576e';
function hud(){$('score').textContent=n;$('best').textContent='KỶ LỤC   '+hi;$('msg').textContent=lost?'Chạm để chơi lại':live?(orbit?'Đổi hướng để tránh chấm đỏ':'Chạm vào các vòng sáng'):'Chạm để bắt đầu'}
function die(){live=false;lost=true;hud()}
function point(){n++;if(n>hi){hi=n;try{localStorage.best=n}catch{}}hud()}
function spawn(){let theta=Math.random()*6.283,d=r*.78*Math.sqrt(Math.random());balls.push({x:d*Math.cos(theta),y:d*Math.sin(theta),life:1.75})}
onpointerdown=e=>{
 if(!live){n=0;live=true;lost=false;t=a=0;dir=1;goal=1.5;balls=[];clock=.88;spawn();hud();return}
 if(orbit){dir*=-1;return}
 let i=balls.findIndex(b=>Math.hypot(e.clientX-w/2-b.x,e.clientY-h/2-b.y)<r*.23);
 if(i>=0){balls.splice(i,1);point();if(!balls.length){spawn();clock=.88}}
};
function disk(x,y,d,color,stroke=0){g.beginPath();g.arc(x,y,d,0,Math.PI*2);g.shadowColor=color;g.shadowBlur=stroke?0:22;
 if(stroke){g.lineWidth=stroke;g.strokeStyle=color;g.stroke()}else{g.fillStyle=color;g.fill()}g.shadowBlur=0}
function tick(now){
 let dt=Math.min(.04,(now-last)/1000);last=now;if(live)t+=dt;
 g.clearRect(-w/2,-h/2,w,h);
 for(let i=0;i<100;i++){g.fillStyle='#405076';g.fillRect(((i*131.71)%w)-w/2,((i*69.71+now*.008)%h)-h/2,1.5,1.5)}
 for(let i=1;i<6;i++)disk(0,0,r*i*.25,'#182746',1)
 if(orbit){
 let hazard=Math.PI+.6*Math.sin(t*1.25);
 if(live)a+=dir*dt*Math.min(4,1.55+n*.1);
 let diff=x=>Math.abs(Math.atan2(Math.sin(a-x),Math.cos(a-x)));
 if(live&&diff(hazard)<.16)die();
 if(live&&diff(goal)<.145){point();goal=goal>0? -1.45:1.45}
 disk(0,0,r,'#435783',3);
 disk(0,0,r*.4,'#132f46');disk(0,0,r*.31,'#246179',2);
 for(let [v,s,k] of [[hazard,.09,pink],[goal,.055,'#ffe681'],[a,.078,mint]])disk(r*Math.cos(v),r*Math.sin(v),r*s,k)
 }else{
 if(live){clock-=dt;if(clock<=0){spawn();clock=Math.max(.31,.94-n*.024)}}
 for(let b of balls){if(live)b.life-=dt;if(b.life<=0)die();let col=b.life<.5?pink:mint;disk(b.x,b.y,r*.09,col);disk(b.x,b.y,r*(.1+.085*Math.max(0,b.life)),col,3)}
 }
 requestAnimationFrame(tick)
}
spawn();hud();requestAnimationFrame(tick)
</script>"""
for game,folder in [('Orbit','www'),('Pulse','public')]:
    path='Payload/'+game+'.app/'
    info=dict(CFBundleDisplayName=game,CFBundleIdentifier='com.fastlick.demo.'+game.lower(),CFBundleVersion='1',CFBundleShortVersionString='1.0',CFBundleExecutable='Demo',CFBundlePackageType='APPL',MinimumOSVersion='18.0',UILaunchScreen={})
    with zipfile.ZipFile(root/(game+'.ipa'),'w',zipfile.ZIP_DEFLATED) as z:
        z.writestr(path+'Info.plist',plistlib.dumps(info))
        z.write('out/Demo',path+'Demo')
        z.writestr(path+folder+'/index.html',html.replace('GAME',game))
for name,path in [('bad','www/../escape'),('native','native.bin')]:
    with zipfile.ZipFile('out/'+name+'.ipa','w') as z:
        z.writestr('Payload/F.app/Info.plist',plistlib.dumps(info))
        z.writestr('Payload/F.app/www/index.html' if name=='bad' else 'Payload/F.app/other.txt','test')
        z.writestr('Payload/F.app/'+path,'test')
