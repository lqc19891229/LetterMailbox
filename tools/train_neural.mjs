import fs from "node:fs";
const samples=JSON.parse(fs.readFileSync(new URL("../data/semantic_samples.json",import.meta.url),"utf8"));
const extra=JSON.parse(fs.readFileSync(new URL("../data/neural_smoke_samples.json",import.meta.url),"utf8"));
const categories=["topics","emotions","intents"], labels=categories.flatMap(c=>Object.keys(samples[c]).map(l=>[c,l]));
const punct=/[\s。，！？；、：,.!?;:]+/;
function grams(s){const d={};for(const part of s.toLowerCase().split(punct)){const a=Array.from(part);for(const n of [2,3])for(let i=0;i+n<=a.length;i++){const g=a.slice(i,i+n).join("");d[g]=(d[g]||0)+1}}return d}
const rows=categories.flatMap(c=>Object.entries(samples[c]).flatMap(([l,ss])=>ss.map(s=>({c,l,s}))));
const evalRows=categories.flatMap(c=>Object.entries(extra[c]).flatMap(([l,ss])=>ss.map(s=>({c,l,s}))));
const df={};for(const r of rows)for(const g of Object.keys(grams(r.s)))df[g]=(df[g]||0)+1;
const vocab=Object.keys(df).sort(), idf=vocab.map(g=>Math.log((1+rows.length)/(1+df[g]))+1), D=vocab.length,H=16,O=labels.length;
const ids=new Map(vocab.map((g,i)=>[g,i]));
function vector(s){const counts=grams(s),a=[];let norm=0;for(const [g,n] of Object.entries(counts)){const i=ids.get(g);if(i===undefined)continue;const v=(1+Math.log(n))*idf[i];a.push([i,v]);norm+=v*v}return {a:a.map(([i,v])=>[i,v/Math.sqrt(norm)]),coverage:a.length/Math.max(1,Object.keys(counts).length)}}
let seed=20261211;function rng(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
const w1=Array.from({length:H},()=>Array.from({length:D},()=> (rng()*2-1)*Math.sqrt(6/(D+H)))),b1=Array(H).fill(0),w2=Array.from({length:O},()=>Array.from({length:H},()=> (rng()*2-1)*Math.sqrt(6/(H+O)))),b2=Array(O).fill(0);
const groups=Object.fromEntries(categories.map(c=>[c,labels.map((p,i)=>p[0]===c?i:-1).filter(i=>i>=0)]));
function forward(a,c){const h=w1.map((w,j)=>Math.max(0,b1[j]+a.reduce((s,[i,v])=>s+w[i]*v,0)));const ix=groups[c];const z=ix.map(i=>b2[i]+w2[i].reduce((s,v,j)=>s+v*h[j],0));const max=Math.max(...z),e=z.map(v=>Math.exp(v-max)),sum=e.reduce((a,b)=>a+b,0);return {h,ix,p:e.map(v=>v/sum)}}
const train=rows.map(r=>({...r,...vector(r.s)}));const epochs=180,lr=.08;
for(let ep=0;ep<epochs;ep++){const order=train.slice();for(let i=order.length-1;i>0;i--){const j=Math.floor(rng()*(i+1));[order[i],order[j]]=[order[j],order[i]]}for(const r of order){const {h,ix,p}=forward(r.a,r.c);const dz=p.map((v,j)=>v-(labels[ix[j]][1]===r.l?1:0));const dh=h.map((v,j)=>v>0?ix.reduce((s,i,k)=>s+w2[i][j]*dz[k],0):0);for(let k=0;k<ix.length;k++){const i=ix[k];for(let j=0;j<H;j++)w2[i][j]-=lr*dz[k]*h[j];b2[i]-=lr*dz[k]}for(let j=0;j<H;j++){for(const [i,v] of r.a)w1[j][i]-=lr*dh[j]*v;b1[j]-=lr*dh[j]}}}
function evaluate(rs){let correct=0,accepted=0,acceptedCorrect=0;const per={};for(const r of rs){const {a,coverage}=vector(r.s),{ix,p}=forward(a,r.c);const order=p.map((v,i)=>[v,i]).sort((a,b)=>b[0]-a[0]);const ok=labels[ix[order[0][1]]][1]===r.l;correct+=+ok;const accept=a.length>=2&&coverage>=.4&&order[0][0]>=.85&&order[0][0]-order[1][0]>=.25;accepted+=+accept;acceptedCorrect+=+(accept&&ok);const x=per[r.c]??={n:0,correct:0,accepted:0,accepted_correct:0};x.n++;x.correct+=+ok;x.accepted+=+accept;x.accepted_correct+=+(accept&&ok)}return {n:rs.length,correct,accepted,accepted_correct:acceptedCorrect,per}}
const model={version:1,vocab,idf,w1,b1,w2,b2,labels,thresholds:{coverage:.4,score:.85,margin:.25}};
fs.writeFileSync(new URL("../data/neural_model.json",import.meta.url),JSON.stringify(model));
console.log(JSON.stringify({train:evaluate(rows),smoke:evaluate(evalRows)},null,2));
