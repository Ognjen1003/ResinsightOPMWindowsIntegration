const DEFAULTS={"variables":"","crossMode":"square","summaryProfiles":true,"summaryConnections":false,"title":"Coreflood - cylindrical plug","orientation":"horizontal","fluid":"WATER","mode":"BHP","length":6.59,"diameter":3.81,"nx":10,"ny":5,"nz":5,"top":187,"poro":0.19,"kx":57.9,"ky":57.9,"kz":57.9,"p0":100,"sw":0.233,"sg":0,"rs":0,"injDelta":4.75,"prodDelta":3,"capDelta":10,"qIn":1,"qOut":1,"rateBasis":"metered","meterP":100,"convertP":100,"portFactor":1,"wellDiameter":0.06,"dt":30,"duration":6480,"start":"2027-01-01","waterP":100,"bw":1.029,"cw":5e-05,"muw":0.966,"cvw":0,"rockP":1.0132,"cr":1e-06,"rhoO":0.8416,"rhoW":1.0182,"rhoG":0.000762751799,"extrapolate":false,"sourceInterpretation":"bar","pvdg":[[46.0,0.007901571,0.017801],[48.0,0.007792135,0.017802],[50.0,0.007685911,0.017803],[52.0,0.007582773,0.017804],[54.0,0.0074826,0.017805],[56.0,0.007385277,0.017806],[58.0,0.007290697,0.017807],[60.0,0.007198756,0.017808],[62.0,0.007109357,0.017809],[64.0,0.007022405,0.01781],[66.0,0.006937811,0.017811],[68.0,0.006855491,0.017812],[100.0,0.0065,0.017815]],"pvto":[[1e-05,1.0,1.000000001,24.4],[2e-05,100.0,1.000000002,24.3],["",120.0,1.000000001,24.4]],"swfn":[[0.233,0.0,50.0],[0.42,0.05573,5.0],[0.45,0.0911,4.0],[0.48,0.12731,3.2],[0.5,0.1666,2.4],[0.52,0.2069,1.6],[0.54,0.24426,0.8],[0.56,0.31269,0.75],[0.59,0.40559,0.7],[0.62,0.52456,0.65],[0.64,0.63388,0.6],[0.66,0.73095,0.55],[0.68,0.80903,0.5],[0.69,0.85428,0.45],[0.71,1.0,0.4]],"sgfn":[[0.0,0.0,0.0],[0.2,0.025,0.0],[0.35,0.05,0.0],[0.55,0.15,0.0],[0.65,0.25,0.0],[0.767,1.0,0.0]],"sof3":[[0,0,0],[0.29,0.0,0.0],[0.31,0.0,0.0],[0.32,0.0,0.005882352941176477],[0.34,0.0,0.017647058823529432],[0.36,1e-05,0.029411764705882353],[0.38,4e-05,0.0411764705882353],[0.41,0.00026,0.0588235294117647],[0.44,0.00094,0.07647058823529412],[0.46,0.00238,0.08823529411764708],[0.48,0.004,0.1],[0.5,0.00716,0.12000000000000002],[0.52,0.01312,0.14000000000000004],[0.55,0.02433,0.17000000000000007],[0.58,0.04952,0.2],[0.767,1.0,1.0]]};
'use strict';
const ATM_BAR=1.01325;
const LAB_DARCY=9.869233e-16*1e-4/0.01*101325/0.001*1e6*3600;
const FIELDS={
 variables:{kind:'bindings'},
 crossMode:{kind:'choice',values:['square','actnum']},summaryProfiles:{kind:'bool'},summaryConnections:{kind:'bool'},
 title:{kind:'text'},orientation:{kind:'choice',values:['horizontal','vertical']},fluid:{kind:'choice',values:['WATER','GAS']},mode:{kind:'choice',values:['BHP','RESV']},
 length:{min:0,strict:true},diameter:{min:0,strict:true},nx:{min:1,int:true},ny:{min:1,int:true},nz:{min:1,int:true},top:{min:0},poro:{min:0,max:1,strict:true},kx:{min:0,strict:true},ky:{min:0,strict:true},kz:{min:0,strict:true},
 p0:{min:0,strict:true},sw:{min:0,max:1},sg:{min:0,max:1},rs:{min:0},injDelta:{min:0,strict:true},prodDelta:{min:0,strict:true},capDelta:{min:0,strict:true},
 qIn:{min:0,strict:true},qOut:{min:0,strict:true},rateBasis:{kind:'choice',values:['metered','surface','reservoir']},meterP:{min:0,strict:true},convertP:{min:0,strict:true},portFactor:{min:0,strict:true},wellDiameter:{min:0,strict:true},
 dt:{min:0,strict:true},duration:{min:0,strict:true},start:{kind:'date'},
 waterP:{min:0,strict:true},bw:{min:0,strict:true},cw:{min:0},muw:{min:0,strict:true},cvw:{min:0},rockP:{min:0,strict:true},cr:{min:0},rhoO:{min:0,strict:true},rhoW:{min:0,strict:true},rhoG:{min:0,strict:true},
 extrapolate:{kind:'bool'},sourceInterpretation:{kind:'choice',values:['bar','atm']}
};
const LABELS={title:'Case title',length:'Core length',diameter:'Core diameter',nx:'NX',ny:'NY',nz:'NZ',top:'Top depth',poro:'Porosity',kx:'X permeability',ky:'Y permeability',kz:'Z permeability',p0:'Initial pressure',sw:'Initial water saturation',sg:'Initial gas saturation',rs:'Initial dissolved gas ratio',injDelta:'Injection pressure offset',prodDelta:'Production pressure offset',capDelta:'Injection BHP limit offset',qIn:'Injection input rate',qOut:'Production reservoir rate',meterP:'Metering pressure',convertP:'Conversion pressure',portFactor:'Port coupling multiplier',wellDiameter:'Port diameter',dt:'Time step increment',duration:'Total injection time',waterP:'Water reference pressure',bw:'Water formation volume factor',cw:'Water compressibility',muw:'Water viscosity',cvw:'Water viscosibility',rockP:'Rock reference pressure',cr:'Rock compressibility',rhoO:'Oil density',rhoW:'Water density',rhoG:'Gas density',start:'Start date'};
const TABLES={
 pvdg:{name:'PVDG',columns:['Pressure (bar abs)','Bg (rcc/scc)','Viscosity (cP)'],tab:'fluids'},
 pvto:{name:'PVTO',columns:['Rs (scc/scc)','Pressure (bar abs)','Bo (rcc/scc)','Viscosity (cP)'],tab:'fluids'},
 swfn:{name:'SWFN',columns:['Sw (fraction)','Krw (fraction)','Pcow (bar)'],tab:'saturation'},
 sgfn:{name:'SGFN',columns:['Sg (fraction)','Krg (fraction)','Pcog (bar)'],tab:'saturation'},
 sof3:{name:'SOF3',columns:['So (fraction)','Krow (fraction)','Krog (fraction)'],tab:'saturation'}
};
function clone(x){return JSON.parse(JSON.stringify(x));}
function last(items){return items[items.length-1];}
function preset(mode){
  if(mode!=='bar'&&mode!=='atm')throw Error('Unknown source pressure convention.');
  const s=clone(DEFAULTS);
  s.sourceInterpretation=mode;
  if(mode==='atm'){
    for(const key of ['p0','waterP','rockP','meterP','convertP'])s[key]*=ATM_BAR;
    for(const key of ['cw','cvw','cr'])s[key]/=ATM_BAR;
    s.pvdg.forEach(row=>row[0]*=ATM_BAR);
    s.pvto.forEach(row=>row[1]*=ATM_BAR);
    for(const key of ['swfn','sgfn'])s[key].forEach(row=>row[2]*=ATM_BAR);
  }
  return s;
}
function num(v){if(typeof v==='number')return v;const s=String(v).trim();if(!s)return NaN;const normalized=/^[+-]?(?:\d+,\d*|\d*,\d+)(?:[eE][+-]?\d+)?$/.test(s)?s.replace(',','.'):s;return /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(normalized)?Number(normalized):NaN;}
const DEFAULT_TOKEN=Symbol('keyword default');
const SCALAR_DEFAULTS={bw:1,cw:0.00004/ATM_BAR,muw:0.5,cvw:0};
function bindings(source){
 if(typeof source!=='string'||source.length>20000)throw Error('Use at most 20,000 characters of variable definitions.');
 const definitions=new Map(),values=new Map(),visiting=new Set();
 for(const [index,line]of source.split(/\r?\n/).entries()){
  const text=line.split('#')[0].trim();if(!text)continue;
  const match=text.match(/^([A-Za-z_][A-Za-z0-9_]{0,31})\s*=\s*(\S+)$/);
  if(!match)throw Error('Variable line '+(index+1)+': use name = number or name = another_name.');
  const [,name,value]=match;
  if(['__proto__','constructor','prototype','NaN','Infinity'].includes(name))throw Error('Reserved variable name: '+name+'.');
  if(definitions.has(name))throw Error('Duplicate variable: '+name+'.');
  if(definitions.size>=100)throw Error('Use at most 100 variables.');definitions.set(name,value);
 }
 function resolve(token){
  const value=num(token);if(Number.isFinite(value))return value;
  const name=String(token).trim();if(!/^[A-Za-z_][A-Za-z0-9_]{0,31}$/.test(name))throw Error('Expected a finite number or a defined variable; received "'+name+'".');
  if(values.has(name))return values.get(name);
  if(!definitions.has(name))throw Error('Undefined variable: '+name+'.');
  if(visiting.has(name))throw Error('Circular variable definition: '+name+'.');
  visiting.add(name);const result=resolve(definitions.get(name));visiting.delete(name);values.set(name,result);return result;
 }
 for(const name of definitions.keys())resolve(name);
 return resolve;
}
function tokens(value,resolve,limit){
 const text=String(value==null?'':value).trim();if(!text)return [null];
 const out=[];
 for(const token of text.split(/\s+/)){
  const repeat=token.match(/^(\d+)\*(.*)$/),count=repeat?Number(repeat[1]):1,payload=repeat?repeat[2]:token;
  if(!Number.isSafeInteger(count)||count<1||count>limit||out.length+count>limit)throw Error('Repeat exceeds the '+limit+' available items or has an invalid count.');
  const result=payload===''||payload==='*'?DEFAULT_TOKEN:resolve(payload);
  for(let i=0;i<count;i++)out.push(result);
 }
 return out;
}
function scalar(value,resolve,key){
 const out=tokens(value,resolve,1);let n=out[0];
 if(n===DEFAULT_TOKEN){if(!Object.prototype.hasOwnProperty.call(SCALAR_DEFAULTS,key))throw Error('No supported default for '+(LABELS[key]||key)+'. Enter an explicit value.');n=SCALAR_DEFAULTS[key];}
 if(n===null)throw Error('Enter a value for '+(LABELS[key]||key)+'.');return n;
}
function tableValues(key,rows,resolve){
 const def=TABLES[key],width=def.columns.length;
 const result=rows.map((row,ri)=>{
  const context=def.name+' row '+(ri+1)+': ';
  if(!Array.isArray(row)||row.length!==width)throw Error(context+'wrong column count.');
  let expanded=[];
  for(let ci=0;ci<width;ci++){try{expanded.push(...tokens(row[ci],resolve,width));}catch(err){throw Error(context+'column '+(ci+1)+': '+err.message);}}
  // Packed/repeated values may fill trailing empty editor slots. Interior blanks remain meaningful.
  while(expanded.length>width&&last(expanded)===null)expanded.pop();
  if(expanded.length!==width)throw Error(context+'expanded row must contain exactly '+width+' items.');
  return expanded.map((v,ci)=>{
   if(key==='pvto'&&ci===0&&(v===null||v===DEFAULT_TOKEN))return null;
   if(v===DEFAULT_TOKEN&&key==='swfn'&&ci>0)return DEFAULT_TOKEN;
   if(v===DEFAULT_TOKEN)throw Error(context+'column '+(ci+1)+' has no supported default. Enter an explicit value.');
   if(v===null)throw Error(context+'column '+(ci+1)+' is blank. Enter an explicit value.');return v;
  });
 });
 if(key==='swfn'){
  if(result.some((r,i)=>r[0]<0||r[0]>1||(i&&r[0]<=result[i-1][0])))throw Error('SWFN saturations must increase strictly within [0, 1].');
  for(let ci=1;ci<width;ci++){
   const known=result.filter(r=>r[ci]!==DEFAULT_TOKEN);
   if(known.length<(ci===1?2:1))throw Error('SWFN column '+(ci+1)+' needs at least '+(ci===1?'two':'one')+' explicit values for interpolation.');
   let k=0;
   for(const row of result)if(row[ci]===DEFAULT_TOKEN){
    if(row[0]<=known[0][0])row[ci]=known[0][ci];
    else if(row[0]>=last(known)[0])row[ci]=last(known)[ci];
    else{while(known[k+1][0]<row[0])k++;const a=known[k],b=known[k+1];row[ci]=a[ci]+(row[0]-a[0])/(b[0]-a[0])*(b[ci]-a[ci]);}
   }
  }
 }
 return result;
}
function fmt(v){if(!Number.isFinite(v))throw Error('Cannot serialize a non-finite number.');if(v===0)return '0';return Number(v.toPrecision(14)).toString();}
function barToAtm(x){return x/ATM_BAR;}
function compress(a){let out=[],n=1;for(let i=1;i<=a.length;i++){if(i<a.length&&a[i]===a[i-1])n++;else{out.push(n>1?n+'*'+a[i-1]:a[i-1]);n=1;}}let lines=[],line='';for(const token of out){if(line.length+token.length>110){lines.push(line);line='';}line+=(line?' ':'')+token;}if(line)lines.push(line);return lines.map(l=>' '+l).join('\n');}
function arrayKeyword(name,a){return name+'\n'+compress(a.map(fmt))+' /\n';}
function circlePrimitive(x,y,r){let sign=Math.sign(x)*Math.sign(y);x=Math.min(r,Math.abs(x));y=Math.min(r,Math.abs(y));if(!x||!y)return 0;const t=Math.sqrt(Math.max(0,r*r-y*y));const G=v=>{const h=Math.sqrt(Math.max(0,r*r-v*v));return .5*(v*h+r*r*Math.atan2(v,h));};return sign*(x<=t?x*y:t*y+G(x)-G(t));}
function diskRect(a,b,c,d,r){const A=circlePrimitive(b,d,r)-circlePrimitive(a,d,r)-circlePrimitive(b,c,r)+circlePrimitive(a,c,r);return Math.max(0,Math.min((b-a)*(d-c),A));}
function aperture(fixed,a,b,r){if(Math.abs(fixed)>=r)return 0;const t=Math.sqrt(r*r-fixed*fixed);return Math.max(0,Math.min(b,t)-Math.max(a,-t))/(b-a);}
function migrateCase(raw){const s=clone(raw);if(s.variables===undefined)s.variables='';if(s.crossMode===undefined)s.crossMode='square';if(s.summaryProfiles===undefined)s.summaryProfiles=true;if(s.summaryConnections===undefined)s.summaryConnections=false;return s;}
function monitorBlocks(s){
 const horizontal=s.orientation==='horizontal',axial=horizontal?s.nx:s.nz;
 const index=(value,count)=>Math.min(count,Math.max(1,Math.floor(value)));
 const stations=[...new Set([1,index(axial/4,axial),index(axial/2,axial),index(3*axial/4,axial)])];
 const j=index(s.ny/2,s.ny);
 return stations.map(q=>horizontal?{i:q,j,k:index(s.nz/2,s.nz)}:{i:index(s.nx/2,s.nx),j,k:q});
}
function grid(s){
 const horizontal=s.orientation==='horizontal',square=s.crossMode!=='actnum',n=s.nx*s.ny*s.nz;
 let width=square?s.diameter*Math.sqrt(Math.PI)/2:s.diameter;
 let dx=(horizontal?s.length:width)/s.nx,dy=width/s.ny,dz=(horizontal?width:s.length)/s.nz;
 const nu=horizontal?s.ny:s.nx,nv=horizontal?s.nz:s.ny,du=width/nu,dv=width/nv,r=s.diameter/2;
 const cross=[];for(let v=0;v<nv;v++)for(let u=0;u<nu;u++){
  const x=(u+.5)*du-width/2,y=(v+.5)*dv-width/2,on=square||x*x+y*y<=r*r*(1+1e-12);
  cross.push({area:on?du*dv:0,f:on?1:0,u,v,cx:x,cy:y});
 }
 // Choose the ACTNUM topology on the nominal diameter, then scale full cells.
 const idealArea=Math.PI*r*r,rawArea=cross.reduce((sum,c)=>sum+c.area,0),rawWidth=width,before={DX:dx,DY:dy,DZ:dz};
 const factor=square?1:Math.sqrt(idealArea/rawArea);
 if(!Number.isFinite(factor)||factor<=0)throw Error('The cross-section has no finite positive active area.');
 if(!square){
  width*=factor;
  if(horizontal){dy*=factor;dz*=factor;}else{dx*=factor;dy*=factor;}
  const cellArea=horizontal?dy*dz:dx*dy;
  for(const c of cross){c.area=c.f?cellArea:0;c.cx*=factor;c.cy*=factor;}
 }
 const correction={factor,rawArea,rawWidth,before,after:{DX:dx,DY:dy,DZ:dz},axes:horizontal?['DY','DZ']:['DX','DY']};
 let act=[],pv=[],mx=[],my=[],mz=[],inlet=[],outlet=[],active=0,bulk=0,center=null;
 const axialStep=horizontal?dx:dz,ka=horizontal?s.kx:s.kz;
 for(const c of cross)if(c.f&&(!center||c.cx*c.cx+c.cy*c.cy<center.cx*center.cx+center.cy*center.cy-1e-12))center=c;
 for(let k=0;k<s.nz;k++)for(let j=0;j<s.ny;j++)for(let i=0;i<s.nx;i++){
  const u=horizontal?j:i,v=horizontal?k:j,crossCell=cross[v*nu+u],on=crossCell.f===1;
  act.push(on?1:0);pv.push(1);mx.push(1);my.push(1);mz.push(1);
  if(on){active++;bulk+=dx*dy*dz;const cell={i:i+1,j:j+1,k:k+1,area:crossCell.area,cf:LAB_DARCY*ka*crossCell.area/(axialStep/2)*s.portFactor};
   if((horizontal?i:k)===0)inlet.push(cell);if((horizontal?i:k)===(horizontal?s.nx:s.nz)-1)outlet.push(cell);
  }
 }
 const area=cross.reduce((a,c)=>a+c.area,0),profiles=[];
 if(center)for(let q=1;q<=(horizontal?s.nx:s.nz);q++)profiles.push(horizontal?{i:q,j:center.u+1,k:center.v+1}:{i:center.u+1,j:center.v+1,k:q});
 return {n,dx,dy,dz,width,act,pv,mx,my,mz,active,bulk,pore:bulk*s.poro,cross,nu,nv,inlet,outlet,analytic:Math.PI*r*r*s.length,area,idealArea:Math.PI*r*r,equivalentDiameter:2*Math.sqrt(area/Math.PI),profiles,monitors:monitorBlocks(s),correction};
}
function completionRecord(name,c,s){
 // COMPDAT items 1-14. One schema for every row, including the final outlet row.
 const direction=s.orientation==='horizontal'?'Z':'X';
 return " '"+name+"' "+[c.i,c.j,c.k,c.k].join(' ')+" 'OPEN' 1* "+fmt(c.cf)+' '+fmt(s.wellDiameter)+" 1* 0 0 '"+direction+"' 1* /";
}
function summarySection(s,g){
 const requiredField=['FGSAT','FWSAT','FOSAT','FOIP','FWIP','FGIP'];
 const field=['FPR','FPRP','FOPR','FWPR','FGPR','FLPR','FOPT','FWPT','FGPT','FLPT','FWIR','FWIT','FGIR','FGIT','FVIR','FVIT','FVPR','FVPT','FWCT','FGOR','FWGR','FOE','FOEW'];
 let out='SUMMARY\nRUNSUM\n-- Required field saturations and phase inventories: always requested.\n'+requiredField.join('\n')+'\n\n-- Core-wide pressures, phase rates, reservoir volumes and recovery.\n'+field.join('\n')+'\n';
 const well=(kw,names)=>kw+"\n "+names.map(n=>"'"+n+"'").join(' ')+' /\n';
 for(const kw of ['WBHP','WBHPT','WSTAT','WMCTL'])out+=well(kw,['INLET','OUTLET']);
 for(const kw of ['WOPR','WWPR','WGPR','WLPR','WOPT','WWPT','WGPT','WLPT','WVPR','WVPT','WVPRT','WWCT','WGOR','WWGR'])out+=well(kw,['OUTLET']);
 for(const kw of [s.fluid==='WATER'?'WWIR':'WGIR',s.fluid==='WATER'?'WWIT':'WGIT','WVIR','WVIT','WVIRT'])out+=well(kw,['INLET']);
 out+='-- Required phase saturations and relative permeabilities at four axial stations.\n-- Axial indices: 1, floor(N/4), floor(N/2), floor(3*N/4).\n-- Transverse indices: floor(N/2); clamp to [1,N] and omit repeated stations.\n';
 for(const kw of ['BSOIL','BSGAS','BSWAT','BOSAT','BGSAT','BWSAT','BKRO','BKRW','BKRG'])out+=kw+'\n'+g.monitors.map(c=>' '+c.i+' '+c.j+' '+c.k+' /').join('\n')+'\n/\n';
 if(s.summaryProfiles){
  out+='-- Optional phase pressures, capillarity and phase-pair oil permeability at the same axial stations.\n';
  for(const kw of ['BPR','BWPR','BGPR','BWPC','BGPC','BKROW','BKROG'])out+=kw+'\n'+g.monitors.map(c=>' '+c.i+' '+c.j+' '+c.k+' /').join('\n')+'\n/\n';
 }
 if(s.summaryConnections){
  out+='-- End-face connection pressures and signed reservoir/phase flows.\n';
  for(const kw of ['CPR','COFR','CWFR','CGFR','CVFR']){
   out+=kw+'\n';for(const [name,cells]of [['INLET',g.inlet],['OUTLET',g.outlet]])for(const c of cells)out+=" '"+name+"' "+c.i+' '+c.j+' '+c.k+' /\n';out+='/\n';
  }
 }
 return out;
}
function timeSteps(dt,total){const ratio=total/dt;let count=Math.floor(ratio+1e-12);let rem=total-count*dt;if(rem<0&&Math.abs(rem)<1e-9*Math.max(1,total))rem=0;if(rem<0){count--;rem=total-count*dt;}const steps=[];if(count)steps.push((count>1?count+'*':'')+fmt(dt/3600));if(rem>1e-10*Math.max(1,total))steps.push(fmt(rem/3600));return {count:count+(rem>1e-10*Math.max(1,total)?1:0),repeat:count,remainder:Math.max(0,rem),text:steps.join(' ')};}
function interpolate(rows,x,col,transform=false,allow=false){if(!allow&&(x<rows[0][0]-1e-10||x>last(rows)[0]+1e-10))throw Error('Gas PVT conversion pressure is outside the PVDG range. Extend the table or explicitly allow endpoint extrapolation.');let k=0;while(k<rows.length-2&&rows[k+1][0]<x)k++;let a=rows[k],b=rows[k+1],f=(x-a[0])/(b[0]-a[0]);let y=transform?(1/a[col]+f*(1/b[col]-1/a[col])):a[col]+f*(b[col]-a[col]);if(transform)y=1/y;if(!Number.isFinite(y)||y<=0)throw Error('PVT interpolation produced a non-positive property.');return y;}
function fluidB(s,p){if(s.fluid==='WATER'){const x=s.cw*(p-s.waterP);return s.bw/(1+x+x*x/2);}return interpolate(s.pvdg,p,1,true,s.extrapolate);}
function rates(s){let factor=1,bRef=null,bMeter=null;if(s.mode==='RESV'&&s.rateBasis!=='reservoir'){bRef=fluidB(s,s.convertP);if(s.rateBasis==='metered'){bMeter=fluidB(s,s.meterP);factor=bRef/bMeter;}else factor=bRef;}return {factor,bRef,bMeter,inj:s.qIn*factor*60,prod:s.qOut*60};}
function validate(raw){
 const s=migrateCase(raw),errors=[],warnings=[];const fail=(field,message)=>errors.push({field,message});
 let resolve;try{resolve=bindings(s.variables);}catch(err){fail('variables',err.message);return {s,errors,warnings};}
 for(const [id,rule]of Object.entries(FIELDS)){
  if(rule.kind==='bindings')continue;
  if(rule.kind==='text'){if(typeof s[id]!=='string'||!s[id].trim()||s[id].length>80||/[\r\n/]|[^\x20-\x7e]/.test(s[id]))fail(id,'Use a non-empty ASCII title of up to 80 characters, without slashes or newlines.');continue;}
  if(rule.kind==='bool'){if(typeof s[id]!=='boolean')fail(id,'Use a boolean value.');continue;}
  if(rule.kind==='choice'){if(!rule.values.includes(s[id]))fail(id,'Select a supported option.');continue;}
  if(rule.kind==='date'){if(typeof s[id]!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(s[id])||!Number.isFinite(Date.parse(s[id]+'T00:00:00Z'))||new Date(s[id]+'T00:00:00Z').toISOString().slice(0,10)!==s[id]||Number(s[id].slice(0,4))<1900)fail(id,'Enter a valid calendar date from year 1900 onward.');continue;}
  try{s[id]=scalar(s[id],resolve,id);}catch(err){fail(id,err.message);continue;}if(!Number.isFinite(s[id])||(rule.int&&!Number.isInteger(s[id]))||(rule.strict?s[id]<=rule.min:s[id]<rule.min)||(rule.max!==undefined&&s[id]>rule.max))fail(id,(LABELS[id]||id)+' is outside its allowed numeric range.');
 }
 if(errors.length)return {s,errors,warnings};
 if(s.nx*s.ny*s.nz>200000)fail('nx','Limit the model to 200,000 logical cells.');
 if(s.crossMode==='actnum'&&Math.min(s.orientation==='horizontal'?s.ny:s.nx,s.orientation==='horizontal'?s.nz:s.ny)<5)fail('crossMode','Use at least five cells in each transverse direction to resolve a circular ACTNUM mask.');
 if((s.orientation==='horizontal'?s.nx:s.nz)<2)fail(s.orientation==='horizontal'?'nx':'nz','Use at least two axial cells so the ports occupy different end faces.');
 if(s.sw+s.sg>1+1e-12)fail('sg','Water and gas saturations must sum to at most one.');
 if(s.p0-s.prodDelta<=0)fail('prodDelta','Production BHP must remain positive in absolute pressure.');
 if(s.capDelta<s.injDelta)warnings.push('The RESV injection BHP cap is below the pressure-driven inlet setting.');
 if(s.duration/s.dt>200000)fail('duration','Limit the schedule to 200,000 reporting increments.');
 for(const [key,def]of Object.entries(TABLES)){
  if(!Array.isArray(s[key])||s[key].length<2||s[key].length>5000){fail(key,def.name+' requires 2–5,000 rows.');continue;}
  try{s[key]=tableValues(key,s[key],resolve);}catch(err){fail(key,err.message);}
 }
 if(errors.length)return {s,errors,warnings};
 for(const key of ['swfn','sgfn','sof3']){
  const rows=s[key];for(let i=0;i<rows.length;i++){
   const r=rows[i];if(r[0]<0||r[0]>1||(i&&r[0]<=rows[i-1][0]))fail(key,TABLES[key].name+' saturations must increase strictly within [0, 1].');
   const last=key==='sof3'?2:1;for(let c=1;c<=last;c++)if(r[c]<0||r[c]>1)fail(key,TABLES[key].name+' relative permeability must lie within [0, 1].');
   if(key==='sof3'&&i&&(r[1]<rows[i-1][1]||r[2]<rows[i-1][2]))fail(key,'SOF3 oil permeability must not decrease with oil saturation.');
  }
 }
 if(s.sw<s.swfn[0][0]-1e-10||s.sw>last(s.swfn)[0]+1e-10)fail('sw','Initial water saturation lies outside SWFN coverage.');
 if(s.sg<s.sgfn[0][0]-1e-10||s.sg>last(s.sgfn)[0]+1e-10)fail('sg','Initial gas saturation lies outside SGFN coverage.');
 if(s.sof3[0][0]>1e-12||s.sof3[0][1]!==0||s.sof3[0][2]!==0)fail('sof3','SOF3 must start at zero oil saturation with zero oil relative permeabilities.');
 if(Math.abs(last(s.sof3)[0]-(1-s.swfn[0][0]))>1e-8)fail('sof3','The final SOF3 saturation must equal 1 minus connate water saturation (first SWFN saturation).');
 for(let i=0;i<s.pvdg.length;i++){const r=s.pvdg[i];if(r.some(v=>v<=0)||(i&&r[0]<=s.pvdg[i-1][0]))fail('pvdg','PVDG needs strictly increasing positive pressure, positive Bg and viscosity.');}
 let branches=0,prevRs=-1,prevPb=-1,branchP=-1;
 for(let i=0;i<s.pvto.length;i++){const r=s.pvto[i];if(r[0]!==null){branches++;if(r[0]<0||r[0]<=prevRs||r[1]<=prevPb)fail('pvto','PVTO saturated Rs and bubble-point pressures must increase strictly.');prevRs=r[0];prevPb=r[1];branchP=r[1];}else{if(!branches||r[1]<=branchP)fail('pvto','PVTO continuation pressures must increase within an existing Rs branch.');branchP=r[1];}if(r.slice(1).some(v=>v<=0))fail('pvto','PVTO pressure, Bo and viscosity must be positive.');}
 if(branches<2)fail('pvto','Provide at least two saturated Rs branches.');
 if(errors.length)return {s,errors,warnings};
 if(s.rs<s.pvto[0][0]||s.rs>prevRs)warnings.push('Initial Rs is outside the saturated Rs range. The inherited value is retained; review extrapolation during initialization.');
 if(s.p0-s.prodDelta<s.pvdg[0][0]||s.p0+Math.max(s.injDelta,s.capDelta)>last(s.pvdg)[0])warnings.push('The pressure envelope exceeds the inherited PVDG table. Extend gas PVT data before interpreting gas-phase results; the simulator may extrapolate.');
 if(s.orientation==='vertical')warnings.push('The initial pressure is uniform as requested. With gravity enabled, the vertical core is not initially hydrostatic.');
 if(s.mode==='BHP')warnings.push('Pressure-driven injection does not guarantee an immediate steady state. Assess steady behavior from simulated rates, saturation and material balance.');
 if(s.mode==='RESV')warnings.push('RESV targets are fixed reservoir-volume rates. BHP constraints may override them; equal reservoir-volume rates do not guarantee equal mass rates.');
 if(Math.max(...s.swfn.map(r=>Math.abs(r[2])))>s.injDelta+s.prodDelta)warnings.push('Water capillary pressures exceed the applied pressure difference. The inherited entry-pressure behavior may strongly affect displacement.');
 let g=null,r=null,t=null;try{g=grid(s);r=rates(s);t=timeSteps(s.dt,s.duration);}catch(e){fail('rateBasis',e.message);}
 if(g&&g.monitors.some(c=>!g.act[(c.k-1)*s.nx*s.ny+(c.j-1)*s.nx+c.i-1]))fail('crossMode','A required summary probe is inactive. Adjust the transverse mesh or cross-section.');
 if(g&&(!g.inlet.length||!g.outlet.length))fail('diameter','The cylinder has no active end-face connections.');
 if(g&&s.crossMode==='actnum')warnings.push('ACTNUM retains the nominal center-inside cell mask and scales '+g.correction.axes.join(' / ')+' by '+fmt(g.correction.factor)+' to match the ideal circular area. Corrected grid width: '+fmt(g.width)+' cm; target plug diameter: '+fmt(s.diameter)+' cm. The boundary remains stair-stepped.');
 return {s,errors,warnings,g,r,t};
}
function compile(raw){const result=validate(raw);if(result.errors.length){result.deck=null;return result;}const {s,g,r,t}=result;
 const sections=[];const add=x=>sections.push(x);const n=g.n;let maxBranch=0,count=0,branches=0;for(let row of s.pvto){if(row[0]!==null){maxBranch=Math.max(maxBranch,count);count=1;branches++;}else count++;}maxBranch=Math.max(maxBranch,count);
 const satN=Math.max(s.swfn.length,s.sgfn.length,s.sof3.length),pvtN=Math.max(s.pvdg.length,maxBranch);
 const d=new Date(s.start+'T00:00:00Z'),months=['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
 add('RUNSPEC\nTITLE\n '+s.title.trim()+'\n\n-- Laboratory deck: cm, atm absolute, hours, rcc/hour, cP, mD, g/cc.\n-- UI pressures are bar absolute; displayed time inputs are seconds.\nDIMENS\n '+s.nx+' '+s.ny+' '+s.nz+' /\n\nOIL\nGAS\nWATER\nDISGAS\nLAB\n\nTABDIMS\n 1 1 '+satN+' '+pvtN+' 1 '+branches+' /\n\nWELLDIMS\n 2 '+Math.max(g.inlet.length,g.outlet.length)+' 1 2 /\n\nSTART\n '+d.getUTCDate()+" '"+months[d.getUTCMonth()]+"' "+d.getUTCFullYear()+' /\n\nUNIFOUT\n');
 const adjustmentComment=s.crossMode==='actnum'?'-- Automatic area correction: transverse scale '+fmt(g.correction.factor)+'.\n-- Active area '+fmt(g.correction.rawArea)+' -> '+fmt(g.area)+' cm2; ideal '+fmt(g.idealArea)+' cm2.\n'+g.correction.axes.map(axis=>'-- '+axis+' '+fmt(g.correction.before[axis])+' -> '+fmt(g.correction.after[axis])+' cm.').join('\n')+'\n':'';
 add('GRID\n-- Cylinder: '+s.orientation+', length '+fmt(s.length)+' cm, diameter '+fmt(s.diameter)+' cm.\n-- Cross-section: '+(s.crossMode==='square'?'equal-area square':'circular ACTNUM center mask')+'.\n'+adjustmentComment+arrayKeyword('DX',Array(n).fill(g.dx))+arrayKeyword('DY',Array(n).fill(g.dy))+arrayKeyword('DZ',Array(n).fill(g.dz))+arrayKeyword('TOPS',Array(s.nx*s.ny).fill(s.top))+arrayKeyword('ACTNUM',g.act)+arrayKeyword('PORO',Array(n).fill(s.poro))+arrayKeyword('PERMX',Array(n).fill(s.kx))+arrayKeyword('PERMY',Array(n).fill(s.ky))+arrayKeyword('PERMZ',Array(n).fill(s.kz))+'INIT\n');
 const table=(key,pressureColumn)=>TABLES[key].name+'\n'+s[key].map(row=>' '+row.map((v,i)=>fmt(i===pressureColumn?barToAtm(v):v)).join(' ')).join('\n')+'\n/\n';
 let oil='PVTO\n';s.pvto.forEach((row,i)=>{oil+=' '+(row[0]===null?'   ':fmt(row[0])+' ')+fmt(barToAtm(row[1]))+' '+fmt(row[2])+' '+fmt(row[3]);if(i===s.pvto.length-1||s.pvto[i+1][0]!==null)oil+=' /';oil+='\n';});oil+='/\n';
 add('PROPS\n'+table('swfn',2)+table('sgfn',2)+table('sof3',-1)+'PVTW\n '+[barToAtm(s.waterP),s.bw,s.cw*ATM_BAR,s.muw,s.cvw*ATM_BAR].map(fmt).join(' ')+' /\n\n'+table('pvdg',0)+oil+'\nROCK\n '+fmt(barToAtm(s.rockP))+' '+fmt(s.cr*ATM_BAR)+' /\n\nDENSITY\n '+[s.rhoO,s.rhoW,s.rhoG].map(fmt).join(' ')+' /\n');
 add('SOLUTION\n-- Uniform initial pressure is specified in every logical grid cell.\n'+arrayKeyword('PRESSURE',Array(n).fill(barToAtm(s.p0)))+arrayKeyword('SWAT',Array(n).fill(s.sw))+arrayKeyword('SGAS',Array(n).fill(s.sg))+arrayKeyword('RS',Array(n).fill(s.rs)));
 add(summarySection(s,g));
 const h=s.orientation==='horizontal',refIn=h?s.top+g.width/2:s.top+g.dz/2,refOut=h?refIn:s.top+s.length-g.dz/2;
 let schedule="SCHEDULE\nRPTRST\n 'BASIC=3' 'FREQ=1' /\n\n-- Two end-face pressure manifolds, one connection per active face cell.\nWELSPECS\n 'INLET' 'CORE' "+g.inlet[0].i+' '+g.inlet[0].j+' '+fmt(refIn)+" '"+s.fluid+"' /\n 'OUTLET' 'CORE' "+g.outlet[0].i+' '+g.outlet[0].j+' '+fmt(refOut)+" 'OIL' /\n/\n\nCOMPDAT\n";
 schedule+='-- WELL I J K1 K2 STATUS SATNUM CTFAC DIAMETER KH SKIN DFACT DIRECTION PEQ_RADIUS\n';
 for(const [name,cells]of [['INLET',g.inlet],['OUTLET',g.outlet]])for(const c of cells)schedule+=completionRecord(name,c,s)+'\n';
 schedule+='/\n\n';const injBhp=s.p0+(s.mode==='BHP'?s.injDelta:s.capDelta),prodBhp=s.p0-s.prodDelta;
 if(s.mode==='BHP')schedule+="WCONINJE\n 'INLET' '"+s.fluid+"' 'OPEN' 'BHP' 2* "+fmt(barToAtm(injBhp))+" /\n/\n\nWCONPROD\n 'OUTLET' 'OPEN' 'BHP' 5* "+fmt(barToAtm(prodBhp))+" /\n/\n";
 else schedule+='-- Rate conversion at '+fmt(s.convertP)+' bar absolute; fixed RESV targets.\n-- Input basis: '+s.rateBasis+'; injected-volume factor '+fmt(r.factor)+".\nWCONINJE\n 'INLET' '"+s.fluid+"' 'OPEN' 'RESV' 1* "+fmt(r.inj)+' '+fmt(barToAtm(injBhp))+" /\n/\n\nWCONPROD\n 'OUTLET' 'OPEN' 'RESV' 4* "+fmt(r.prod)+' '+fmt(barToAtm(prodBhp))+" /\n/\n";
 schedule+='\n-- Increment '+fmt(s.dt)+' seconds; total injection time '+fmt(s.duration)+' seconds.\nTSTEP\n '+t.text+' /\n\nEND\n';add(schedule);
 result.deck=sections.join('\n');return result;
}
const Coreflood={DEFAULTS,preset,ATM_BAR,LAB_DARCY,FIELDS,LABELS,TABLES,num,bindings,scalar,tableValues,fmt,clone,barToAtm,diskRect,migrateCase,grid,completionRecord,summarySection,monitorBlocks,timeSteps,fluidB,rates,validate,compile};
if(typeof module!=='undefined'&&module.exports)module.exports=Coreflood;
