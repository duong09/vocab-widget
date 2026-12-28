// Vẽ nền thiên hà (tối) và bình minh từ quỹ đạo (sáng) thành ảnh cho app và widget.
//   node tools/sky.mjs        cần gói playwright, ghi thẳng vào hai tệp .xcassets
// Vẽ sẵn thành ảnh vì hàng nghìn ngôi sao vẽ lúc chạy sẽ làm app khựng và widget quá nặng.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const { chromium } = createRequire(import.meta.url)('playwright');

/** Chạy trong trình duyệt. `mute` là độ phủ để chữ nhỏ nằm thẳng trên nền vẫn đọc được. */
function draw({ name, w, h, scale, mute }) {
const rng=s=>()=>(s=(s*16807)%2147483647)/2147483647;
const lin=(x,h,cs)=>{const g=x.createLinearGradient(0,0,0,h);cs.forEach((c,i)=>g.addColorStop(i/(cs.length-1),c));return g};
const glow=(x,a,b,r,c,sx=1,sy=1,rot=0)=>{x.save();x.translate(a,b);x.rotate(rot);x.scale(sx,sy);const g=x.createRadialGradient(0,0,0,0,0,r);g.addColorStop(0,c);g.addColorStop(1,c.slice(0,7)+'00');x.fillStyle=g;x.fillRect(-r,-r,2*r,2*r);x.restore()};
const dot=(x,a,b,r,c)=>{x.fillStyle=c;x.beginPath();x.arc(a,b,r,0,7);x.fill()};
const spark=(x,a,b,r,c)=>{x.fillStyle=c;x.beginPath();for(let i=0;i<8;i++){const q=i*Math.PI/4,k=i%2?r*.16:r;x.lineTo(a+Math.cos(q)*k,b+Math.sin(q)*k)}x.fill()};
const star=(x,a,b,r,k,i)=>dot(x,a,b,r,`rgba(${i%6==0?'160,190,255':i%9==0?'255,214,170':i%13==0?'255,180,200':'255,255,255'},${k})`);
const paint={
dark(x,w,h){x.fillStyle=lin(x,h,['#03050f','#060d22','#0a1430','#0b1026']);x.fillRect(0,0,w,h);
 const r=rng(77),n=()=>(r()+r()+r()+r()-2)/2,cx=w*.56,cy=h*.8,R=-.5,q=.42,C=Math.cos(R),S=Math.sin(R);
 const put=(a,b)=>[cx+a*C-b*q*S,cy+a*S+b*q*C];
 glow(x,w*.1,h*.12,240,'#5a3f9c4d',1.3,.8,.4);glow(x,w*.95,h*.8,270,'#2a6f9a4a',1.2,.8,-.5);glow(x,w*.05,h*.82,220,'#8a3f7a3d',1.2,.8,.3);glow(x,w*.95,h*.1,180,'#2f5fae38',1.2,.8);
 for(let i=0;i<5200;i++){const k=r();star(x,r()*w,r()*h,k>.985?1.4:k>.9?.9:.5,.2+.7*k*k*k,i)}
 glow(x,cx,cy,300,'#5b6fd052',1.25,.52,R);glow(x,cx,cy,190,'#a77bd04a',1.2,.5,R);
 for(let i=0;i<9000;i++){const arm=i%2,t=Math.pow(r(),.75)*2.9*Math.PI,d=16+t*31,sp=9+d*.13,a=t+arm*Math.PI,[X,Y]=put(Math.cos(a)*d+n()*sp*1.7,Math.sin(a)*d+n()*sp*1.7),k=r();star(x,X,Y,k>.98?1.15:k>.8?.65:.42,(.2+.7*k*k)*(1-d/440),i)}
 for(let i=0;i<26;i++){const t=(.5+r()*2.2)*Math.PI,d=16+t*31,[X,Y]=put(Math.cos(t+(i%2)*Math.PI)*d,Math.sin(t+(i%2)*Math.PI)*d);glow(x,X,Y,14+r()*16,i%3?'#7f9cff30':'#ff8fc02e')}
 glow(x,cx,cy,80,'#ffd9a86e',1.2,.6,R);glow(x,cx,cy,30,'#fff1d8a0',1.2,.7,R)},
light(x,w,h){x.fillStyle=lin(x,h,['#c6d7f4','#d3dff6','#ece9f6','#ffe9d2','#ffdcae']);x.fillRect(0,0,w,h);
 const r=rng(15);for(let i=0;i<240;i++){const b=r();dot(x,r()*w,b*h*.7,r()>.9?1.4:.75,`rgba(255,255,255,${(.5+.5*r())*(1-b*.6)})`)}
 const R=620,cx=w*.42,cy=h*.765+R,A=-1.27,sx=cx+Math.cos(A)*R,sy=cy+Math.sin(A)*R;
 glow(x,sx,sy,330,'#fff0c8f0');glow(x,sx,sy,170,'#ffd98ae0');
 for(const[d,k]of[[46,.12],[30,.2],[18,.32],[9,.55]]){x.fillStyle=`rgba(150,205,255,${k})`;x.beginPath();x.arc(cx,cy,R+d,0,7);x.fill()}
 dot(x,sx,sy-4,24,'#fffdf2');
 x.save();x.beginPath();x.arc(cx,cy,R,0,7);x.clip();const g=x.createLinearGradient(0,h*.76,0,h);g.addColorStop(0,'#cfe6fb');g.addColorStop(.3,'#9cc4ec');g.addColorStop(1,'#8fb8e4');x.fillStyle=g;x.fillRect(0,h*.7,w,h);
 for(let i=0;i<120;i++){const t=r(),a=r()*w,b=h*.775+t*h*.23+((a-cx)/R)**2*R/2;glow(x,a,b,12+t*34,'#ffffff'+(t>.5?'8c':'b0'),2.4,.16,(a-cx)/R)}
 glow(x,sx,sy,190,'#fff0c0d0',1.4,.6,.3);x.restore();
 x.strokeStyle='#ffffffe6';x.lineWidth=2;x.beginPath();x.arc(cx,cy,R,-2.2,-.9);x.stroke();
 x.save();x.translate(sx,sy-4);for(const[t,l]of[[0,150],[Math.PI/2,90],[Math.PI/4,60],[-Math.PI/4,60]]){x.save();x.rotate(t);const q=x.createLinearGradient(-l,0,l,0);q.addColorStop(0,'#fff0');q.addColorStop(.5,'#ffffffe0');q.addColorStop(1,'#fff0');x.fillStyle=q;x.fillRect(-l,-1,2*l,2);x.restore()}x.restore();
 const m=x.createLinearGradient(w*.8,40,w*.92,80);m.addColorStop(0,'#ffffffe6');m.addColorStop(1,'#ffffff30');x.fillStyle=m;x.beginPath();x.arc(w*.85,60,23,0,7);x.fill();
 for(const[a,b,s]of[[.1,.05,7],[.5,.05,6],[.95,.2,6],[.04,.42,7],[.96,.5,6]])spark(x,w*a,h*b,s,'#ffffff')}};

const canvas = document.createElement('canvas');
canvas.width = Math.round(w * scale);
canvas.height = Math.round(h * scale);
const x = canvas.getContext('2d');
x.scale(scale, scale);
paint[name](x, w, h);
x.fillStyle = name === 'dark' ? `rgba(8,16,38,${mute})` : `rgba(240,246,255,${mute})`;
x.fillRect(0, 0, w, h);
return canvas.toDataURL('image/jpeg', 0.9).split(',')[1];
}

/** Ảnh cả màn hình chỉ app cần. Ảnh nhỏ dùng chung với widget. */
const jobs = [
  { set: 'App/Assets.xcassets', file: 'sky', w: 390, h: 844, scale: 3 },
  { set: 'Shared/Sky.xcassets', file: 'scene', w: 546, h: 573, scale: 1.4 },
];
const info = { author: 'xcode', version: 1 };
const json = (path, value) => writeFileSync(path, `${JSON.stringify(value, null, 2)}\n`);

const browser = await chromium.launch();
const page = await browser.newPage();
mkdirSync('Shared/Sky.xcassets', { recursive: true });
json('Shared/Sky.xcassets/Contents.json', { info });
for (const { set, file, ...size } of jobs) {
  for (const [name, mute] of [['dark', 0], ['light', 0.1]]) {
    const dir = `${set}/${file}-${name}.imageset`;
    mkdirSync(dir, { recursive: true });
    writeFileSync(`${dir}/${file}.jpg`, Buffer.from(await page.evaluate(draw, { name, mute, ...size }), 'base64'));
    json(`${dir}/Contents.json`, { images: [{ idiom: 'universal', filename: `${file}.jpg` }], info });
  }
}
await browser.close();
