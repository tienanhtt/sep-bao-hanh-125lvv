const fs=require('fs'),postcss=require('postcss'),path=require('path');
process.chdir(__dirname);
const root=path.resolve(__dirname,'..');
if(!root)throw Error('SEP_RUST_ROOT missing');
const original=fs.readFileSync(path.join(root,'../sep-warranty-pc/index.html'),'utf8');
const legacyCss=original.match(/<style>([^]*?)<\/style>/)[1];
const sheet=postcss.parse(legacyCss);
sheet.walkRules(rule=>{
if(rule.parent.type==='atrule'&&/keyframes/.test(rule.parent.name))return;
rule.selectors=rule.selectors.map(selector=>{
if(selector===':root'||selector==='body'||selector==='html')return '#legacyHost';
return '#legacyHost '+selector.replace(/^(?:body|html)\s+/,'');
});
});
let body=original.slice(original.indexOf('<body>')+6,original.lastIndexOf('<script>'));
const intakeStart=body.indexOf('  <div id="intakeWorkspace"');
const toastStart=body.indexOf('  <div id="toast"');
if(intakeStart<0||toastStart<0)throw Error('Legacy intake boundary');
const hidden=body.slice(0,intakeStart).replaceAll('id="toast"','id="legacyToast"');
const intake=body.slice(intakeStart,toastStart);
let script=original.slice(original.lastIndexOf('<script>')+8,original.lastIndexOf('</script>'));
const start=script.indexOf('    function render() {'),end=script.indexOf('    function renderDetail(',start);
script=script.slice(0,start)+'    function render(){ window.sepRefresh?.(); }\n'+script.slice(end);
let modern=fs.readFileSync('app.js','utf8');
modern=modern.replace('const rows=snapshot.items.map','let rows=snapshot.items.map');
modern=modern.replace('const counts=Array(6).fill(0);counts[0]=rows.length;rows.forEach(o=>{if(o.cat)counts[o.cat]++});','const counts=Array(6).fill(0);');
modern=modern.replace('\nstats();list()\n','\n');
const formStart=modern.indexOf('function intake(o){'),formEnd=modern.indexOf("$('home').onclick",formStart);
modern=modern.slice(0,formStart)+`function intake(o){ if(o)prefillIntakeFromOrder(snapshot.items[o.i].raw);else switchAppTab("INTAKE"); }\n`+modern.slice(formEnd);
modern=modern.replace(/if\(d.run\)dialog\([^]*?\n\}\)\s*$/, 'if(d.run)void realAction(d.run)\n})');
modern=modern.replace("$('savefullnote').onclick=()=>{", "$('savefullnote').onclick=async()=>{");
const saveStart=modern.indexOf("$('savefullnote').onclick="),saveEnd=modern.indexOf('\n}',saveStart);
modern=modern.slice(0,saveStart)+`$('savefullnote').onclick=async()=>{
const button=$('savefullnote'),previous=getNote(o.so);
const draft={...previous,personalNote:$('fullnote').value.trim()};
box.querySelectorAll('[data-mark]').forEach(b=>draft[b.dataset.mark]=b.getAttribute('aria-pressed')==='true');
button.disabled=true;
try{await persistNote(o.so,draft);v.note=draft;o.note=draft.personalNote;toast('Đã lưu đánh dấu và ghi chú');}
catch(error){notesMap[o.so.toUpperCase()]=previous;toast('Chưa lưu được · '+error.message)}
finally{button.disabled=false}
};`+modern.slice(saveEnd);
modern=modern.replaceAll('Thao tác chỉ lưu trong phiên xem thử.','Ghi chú được lưu trên PC, dùng lại ở ca sau.').replaceAll('Bấm để mô phỏng sao chép mẫu nhắn Lark','Bấm để sao chép mẫu nhắn Lark');
modern=modern.replace("Dữ liệu PC &nbsp;·&nbsp; Nạp lúc ","Dữ liệu PC &nbsp;·&nbsp; Cập nhật lúc ");
modern=modern.replace("function tab(on){document.body.classList.remove('inspect');$('home').classList.toggle('on',!on);$('new').classList.toggle('on',on);$('dash').hidden=on;$('intake').hidden=!on;animateIn(on?$('intake'):$('dash'))}",'function tab(on){switchAppTab(on?"INTAKE":"ORDERS")}');
modern=modern.replace("$('new').onclick=()=>{if(!$('intake').innerHTML)intake();else tab(true)}","$('new').onclick=()=>tab(true)");
modern=modern.replace("if(b.id=='again')intake(rows[sel])","if(b.id=='again')intake(rows[sel])");
modern=modern.replace('!modal.open','!modal.open');
const mapStart=modern.indexOf('let rows=snapshot.items.map('),mapEnd=modern.indexOf('\nlet filter=',mapStart);
const mapping=modern.slice(mapStart,mapEnd).replace('let rows=','rows=');
modern=modern.slice(0,mapStart)+'let rows=[];'+modern.slice(mapEnd);
const bridge=`
let actionBusy=false,lastDataDay='',lastDataSignature='';
window.sepToast=toast;
const originalSwitch=switchAppTab;
switchAppTab=function(name){
 originalSwitch(name);
 const on=name==="INTAKE";
 document.body.classList.remove('inspect');
 $('home').classList.toggle('on',!on);$('new').classList.toggle('on',on);
 $('dash').hidden=on;$('intake').hidden=!on;
 animateIn(on?$('intake'):$('dash'));
};
const originalToast=showToast;showToast=toast;
window.sepRefresh=function(){
 const day=new Date().toLocaleDateString('sv-SE');
 snapshot.items=evaluateAll();
 ${mapping}
 for(const key of counts.keys())counts[key]=0;
 counts[0]=rows.length;for(const o of rows)if(o.cat)counts[o.cat]++;
 cards.clear();searchIndex.clear();
 for(const o of rows)searchIndex.set(o.i,norm([o.product,o.name,o.so,o.sn,o.tel].join(' ')));
 listSignature='';detailSelection=Symbol();
 $('stats').replaceChildren();stats();list();
 $('when').innerHTML='<i class="dot"></i> '+esc(syncMeta.updatedAt?'Cập nhật '+syncMeta.updatedAt:'Dữ liệu trên PC')+' · '+rows.length+' SO';
 lastDataDay=day;
};
async function request(path,body){
 const response=await fetch(path,{method:body===undefined?'GET':'POST',headers:body===undefined?{}:{'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
 let data;try{data=await response.json()}catch{throw Error('Server không trả dữ liệu hợp lệ')}
 if(!response.ok||data.ok===false)throw Error(data.error||'Yêu cầu thất bại');
 return data;
}
async function reloadData(){
 const data=await request('/api/state');rawOrders=data.orders||[];notesMap=data.notes||{};syncMeta=data.meta||{};
 window.sepRefresh();
}
async function realAction(name){
 if(actionBusy||intakeState.busy){toast('Đang có tác vụ chạy, vui lòng đợi');return}
 if(name==='Hỏi PBH'||name==='Xin hàng'){
 const item=snapshot.items[sel];if(!item)return;
 actionBusy=true;
 const button=Array.from($('detail').querySelectorAll('[data-run]')).find(b=>b.dataset.run===name);
 if(button)button.disabled=true;
 try{await (name==='Hỏi PBH'?handleSubmitPbh(item):handleRequestStock(item))}
 catch(error){toast(error.message)}
 finally{actionBusy=false;if(button)button.disabled=false}
 return;
 }
 const routes={'KT công việc':'/api/run-work-check','KT khóa học':'/api/run-courses-check','Check kho':'/api/check-stock','Tải từ Cloud':'/api/sync-cloud','Đồng bộ từ SEP':'/api/sync-sep'};
 const route=routes[name];if(!route)return;
 actionBusy=true;
 const buttons=Array.from(document.querySelectorAll('#dash .actions [data-run]'));buttons.forEach(b=>b.disabled=true);
 const button=buttons.find(b=>b.dataset.run===name),old=button?.innerHTML;
 if(button)button.innerHTML=I('refresh-cw')+'Đang chạy…';
 toast('Đang '+name.toLocaleLowerCase('vi')+'…');
 try{await request(route,{});await reloadData();toast('Đã hoàn tất '+name.toLocaleLowerCase('vi'))}
 catch(error){toast(error.message)}
 finally{actionBusy=false;buttons.forEach(b=>b.disabled=false);if(button)button.innerHTML=old}
}
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&lastDataDay!==new Date().toLocaleDateString('sv-SE'))window.sepRefresh()});
async function checkAppUpdate(){
 const btn=$('btnCheckUpdate');if(!btn||btn.disabled)return;
 const old=btn.innerHTML;btn.disabled=true;btn.innerHTML=I('refresh-cw')+'Đang kiểm tra…';
 try{
  const info=await request('/api/update/check');
  if(!info.hasUpdate){
   const msg=info.noReleaseYet?'Chưa có bản phát hành mới trên GitHub (đang dùng v'+info.currentVersion+')':'Bạn đang ở phiên bản mới nhất (v'+info.currentVersion+')';
   toast(msg);return;
  }
  const mb=info.assetSize?(info.assetSize/1048576).toFixed(2)+' MB':'';
  const notes=String(info.notes||'').trim()||'Bản cập nhật mới cho SEP Bảo Hành PC.';
  const body='<div class="update-meta"><span>Hiện tại: <b>v'+esc(info.currentVersion)+'</b></span><span>Bản mới: <b>v'+esc(info.latestVersion)+'</b></span>'+(mb?'<span>Dung lượng: <b>'+esc(mb)+'</b></span>':'')+'</div>'+
   '<div class="update-notes">'+esc(notes)+'</div>'+
   '<p class="muted" style="font-size:12px">Ứng dụng sẽ tự tải tệp cài đặt từ GitHub Releases, thay thế bản cũ và khởi động lại.</p>';
  dialog('Cập nhật SEP Bảo Hành v'+esc(info.latestVersion),body,'Cập nhật ngay',async()=>{
   if(actionBusy||intakeState.busy){toast('Đang có thao tác SEP chạy, hãy đợi xong rồi cập nhật');return}
   actionBusy=true;btn.disabled=true;btn.innerHTML=I('refresh-cw')+'Đang tải…';
   toast('Đang tải v'+info.latestVersion+' từ GitHub…');
   try{
    const res=await request('/api/update/apply',{});
    toast(res.message||'Đang khởi động lại bản mới…');
   }catch(err){
    actionBusy=false;btn.disabled=false;btn.innerHTML=old;toast('Cập nhật thất bại · '+err.message);
   }
  });
 }catch(error){
  toast('Kiểm tra cập nhật lỗi · '+error.message);
 }finally{
  if(!actionBusy){btn.disabled=false;btn.innerHTML=old;}
 }
}
if($('btnCheckUpdate'))$('btnCheckUpdate').onclick=()=>void checkAppUpdate();
window.sepRefresh();
`;
const font='node_modules/@fontsource/be-vietnam-pro/';
const fonts=[400,500,600,700].map(w=>fs.readFileSync(font+w+'.css','utf8').replace(/url\(.\/([^)]*)\)/g,(_,f)=>'url(data:font/woff2;base64,'+fs.readFileSync(font+f).toString('base64')+')')).join('\n');
const iconNames='shield-check layers layout-dashboard clipboard-plus chevron-down refresh-cw warehouse list-checks graduation-cap cloud-download download ellipsis search sliders-horizontal copy clock-3 circle-alert circle-check-big package-check wrench files list-filter arrow-up-down x check clipboard-list truck store user-round phone calendar-days message-square-text sticky-note arrow-right circle-dot arrow-left plus rotate-ccw chevron-right send boxes triangle-alert pencil package search-x bell circle-help save package-open history'.split(' ');
const icons={};for(const n of iconNames)icons[n]=fs.readFileSync('node_modules/lucide-static/icons/'+n+'.svg','utf8').replace(/<svg[^>]*>/,'<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">');
const version=fs.readFileSync(path.join(root,'Cargo.toml'),'utf8').match(/^version = "([^"]+)"/m)[1];
let html=fs.readFileSync('page.html','utf8').replace('SEP Bảo Hành · Xem thử giao diện PC','SEP Bảo Hành • 125LVV (PC)').replace('BẢN XEM THỬ','PC · '+version);
html=html.replace('/*font*/',()=>fonts).replace('/*css*/',()=>sheet.toString()+'\n'+fs.readFileSync('style.css','utf8')+fs.readFileSync('production.css','utf8')+fs.readFileSync('intake-glass.css','utf8'));
html=html.replace('<section id="intake" hidden></section>','<section id="intake" hidden><div id="legacyHost">'+intake+'</div></section>');
html=html.replace('</main>','</main><div id="legacyHidden" hidden>'+hidden+'</div><div id="legacyToast" hidden></div>');
// Existing workflow code retains all intake validation and PC API contracts.
script=script.replace('document.getElementById("toast")','document.getElementById("legacyToast")');
html=html.replace('<script>/*js*/</script>',()=>'<script>'+script+'</script><script>(()=>{const snapshot={items:[]};const icons='+JSON.stringify(icons)+';\n'+modern+'\n'+bridge+'})();</script>');
if(/mô phỏng|Xem thử giao diện PC|Chạy thử|BẢN XEM THỬ/.test(html))throw Error('Preview-only text in production');
const notices=fs.readFileSync('node_modules/lucide-static/LICENSE','utf8')+'\n'+fs.readFileSync(font+'LICENSE','utf8');
html+='\n<!-- Third-party licenses\n'+notices+'\n-->';
fs.mkdirSync(path.join(root,'web'),{recursive:true});
fs.writeFileSync(path.join(root,'web/index.html'),html);
fs.writeFileSync('production-app.js',modern+'\n'+bridge);
console.log('Production UI generated without embedded customer data');
