const $=id=>document.getElementById(id),I=n=>icons[n]||'',esc=t=>String(t).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const zaloChatUrl='https://zalo.salework.net/v2/c/342271336354197283_5809565160405064451_0_0';
document.querySelectorAll('[data-icon]').forEach(b=>b.insertAdjacentHTML('afterbegin',I(b.dataset.icon)))

const cats=['Tất cả phiếu','Đang bảo hành','Sắp đến hạn','Quá hạn SLA','Chờ trả khách','Quá hạn'],tints=['#a992ff','#69aaff','#f5b851','#ff747f','#52d6af','#ff9274'],symbols=['files','wrench','clock-3','circle-alert','package-check','calendar-days']
const dates=d=>{let v=new Date();v.setDate(v.getDate()+d);return v.toLocaleDateString('vi-VN',{day:'2-digit',month:'2-digit',year:'numeric'})}
const stockLabels = {
  IN_SHOP: ['Có hàng', 'Có hàng tại 125LVV', 'available'],
  OTHER_SHOPS: ['Không tồn', '125LVV không tồn · Shop khác còn hàng', 'other-shop'],
  OUT_OF_STOCK: ['Hết hàng', 'Hết hàng khả dụng toàn hệ thống', 'unavailable'],
};
function stockLabel(status) {
  if (!Object.hasOwn(stockLabels, status)) return '';
  const [label, description, tone] = stockLabels[status];
  return `<small class="stock-label stock-label--${tone}" title="${description}">${label}</small>`;
}
function waitingOver60(item,today=new Date()){
if(item.raw.da_tra_khach||item.bucket!=='READY_RETURN'||!item.ngayTnMs)return false;
const received=new Date(item.ngayTnMs);
if(Number.isNaN(received.getTime()))return false;
const days=(Date.UTC(today.getFullYear(),today.getMonth(),today.getDate())-Date.UTC(received.getFullYear(),received.getMonth(),received.getDate()))/86400000;
return days>=60;
}
let rows=[];
let filter=0,flag=0,sel=null,sort=0,shown=rows,tm
function toast(msg){clearTimeout(tm);$('toast').textContent=msg;$('toast').hidden=false;tm=setTimeout(()=>$('toast').hidden=true,2700)}
function time(){$('when').innerHTML='<i class="dot"></i> Dữ liệu PC &nbsp;·&nbsp; Cập nhật lúc '+new Date().toLocaleTimeString('vi-VN',{hour:'2-digit',minute:'2-digit'})}
time()
const counts=Array(6).fill(0);
function stats(){
if($('stats').childElementCount){$('stats').querySelectorAll('[data-cat]').forEach(b=>{const on=+b.dataset.cat===filter;b.classList.toggle('active',on);b.setAttribute('aria-pressed',on)});return}

$('stats').innerHTML=cats.map((t,i)=>{let n=counts[i]

return `<button class="stat ${filter==i?'active':''}" style="--c:${tints[i]}" data-cat="${i}" title="${i===5?'Chờ trả khách và đã đủ 60 ngày kể từ ngày tiếp nhận':t}" aria-pressed="${filter==i}"><span class="metric"><b>${n}</b></span><span class="stat-icon">${I(symbols[i])}</span><span class="stat-name">${t}</span></button>`}).join('')}
function norm(s){return s.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replaceAll('đ','d')}

const cards=new Map(),motion=new WeakMap(),reduceMotion=matchMedia('(prefers-reduced-motion: reduce)');
const searchIndex=new Map(rows.map(o=>[o.i,norm([o.product,o.name,o.so,o.sn,o.tel].join(' '))]));
let listSignature='',detailSelection=Symbol(),pendingList=0;
function animateIn(el){
if(!el||reduceMotion.matches||document.hidden)return;
motion.get(el)?.cancel();
const animation=el.animate([{opacity:.55,transform:'translateY(4px)'},{opacity:1,transform:'translateY(0)'}],
{duration:navigator.deviceMemory&&navigator.deviceMemory<=4?110:170,easing:'cubic-bezier(.2,.7,.2,1)'});
motion.set(el,animation);const clear=()=>{if(motion.get(el)===animation)motion.delete(el)};animation.onfinish=clear;animation.oncancel=clear;
}
reduceMotion.addEventListener('change',()=>{if(reduceMotion.matches)document.getAnimations().forEach(a=>a.cancel())});
document.addEventListener('visibilitychange',()=>{if(document.hidden)document.getAnimations().forEach(a=>a.cancel())});
function scheduleList(){if(!pendingList)pendingList=requestAnimationFrame(()=>{pendingList=0;list()})}
function list(){
const q=norm($('query').value.trim());
shown=rows.filter(o=>(!filter||o.cat===filter)&&o.flags[flag]&&(searchIndex.get(o.i)+' '+norm(o.note)).includes(q));
if(sort===0)shown.sort((a,b)=>b.receivedAt-a.receivedAt);
if(sort===1)shown.sort((a,b)=>(a.days??Infinity)-(b.days??Infinity));
if(sort===2)shown.sort((a,b)=>a.name.localeCompare(b.name,'vi'));
const sorter=$('sort');
if(sorter.dataset.sort!==String(sort)){sorter.innerHTML=I('arrow-up-down')+['Mới nhất','Hạn trả','Tên khách'][sort];sorter.dataset.sort=sort}
if(!$('chips').childElementCount)$('chips').innerHTML=['Tất cả','Tồn ≥ 3 ngày','Hỏi PBH','Zalo'].map((t,j)=>'<button data-flag="'+j+'">'+t+'</button>').join('');
$('chips').querySelectorAll('button').forEach(b=>b.classList.toggle('on',+b.dataset.flag===flag));
$('count').textContent=shown.length;
if(!shown.some(o=>o.i===sel))sel=shown[0]?.i;
const signature=shown.map(o=>o.i).join(',');
if(signature!==listSignature||!$('rows').childElementCount){
const fragment=document.createDocumentFragment();
for(const o of shown){
let card=cards.get(o.i);
if(!card){const template=document.createElement('template');template.innerHTML=`<button class="grid order ${o.i==sel?'active':''}" data-row="${o.i}" style="--c:${tints[o.cat]}"><div class="product"><div><b>${esc(o.product)}</b><small>${esc(o.name)}</small></div></div><div><span class="code">${o.so}</span><small><i class="dot"></i>${esc(o.status)}</small></div><div><span class="pill">${esc(o.label)}</span><small>${esc(o.due)}</small>${stockLabel(o.stockStatus)}</div></button>`;card=template.content.firstElementChild;cards.set(o.i,card)}
card.classList.toggle('active',o.i===sel);fragment.append(card);
}
if(!shown.length){const empty=document.createElement('div');empty.className='empty';empty.innerHTML=I('search-x')+'Không tìm thấy phiếu phù hợp.<br><button style="margin:15px auto" id="clear">Xóa bộ lọc</button>';fragment.append(empty)}
$('rows').replaceChildren(fragment);$('rows').scrollTop=0;listSignature=signature;animateIn($('rows'));
}
else $('rows').querySelectorAll('[data-row]').forEach(b=>b.classList.toggle('active',+b.dataset.row===sel));
if(detailSelection!==sel){detailSelection=sel;detail();animateIn($('detail').querySelector('.scroll'))}
}

function larkMessageLink(value,label){
try{const url=new URL(value||'');if(url.protocol!=='https:'||url.hostname!=='applink.larksuite.com'||!url.pathname.includes('message'))return '';
return '<a class="lark-link" href="'+esc(url.href)+'" target="_blank" rel="noopener noreferrer">'+I('message-square-text')+label+'</a>';}catch{return ''}
}
function pbhThread(raw){
  const result=cleanPbhMessage(raw.lark_result_text), note=cleanPbhMessage(raw.lark_note);
  const source=larkMessageLink(raw.lark_result_url,'Xem tin nhắn Lark');
  const returned=larkMessageLink(raw.lark_return_url,'Xem tin chuyển về');
  const summary=result||note;
  if(!summary&&!source&&!returned)return '';
  const comparable=text=>text.toLowerCase().replace(/\s+/g,' ').trim();
  const extra=result&&note&&!comparable(result).includes(comparable(note))&&!comparable(note).includes(comparable(result));
  return '<div class="full pbh-thread"><span>Thông tin từ Lark PBH</span><div class="pbh-branch">'+
    '<article class="pbh-reply"><div class="pbh-reply-body">'+esc(summary)+'</div>'+source+'</article>'+
    (extra||returned?'<article class="pbh-reply pbh-reply-child">'+(extra?'<div class="pbh-reply-body">'+esc(note)+'</div>':'')+returned+'</article>':'')+
    '</div></div>';
}
function detail(){
const o=rows[sel],box=$('detail');
if(!o){box.innerHTML='<div class="empty">'+I('clipboard-list')+'Chọn một phiếu để xem chi tiết</div>';return}
const v=snapshot.items[o.i],r=v.raw,n=v.note||{},hasSn=o.sn&&!['—','.','-','x','X'].includes(o.sn);
box.style.setProperty('--c',tints[o.cat]);
const progress='<div class="full processing"><span class="field">Tiến trình xử lý</span><div class="timeline" aria-label="Tiến trình bảo hành">'+['Tiếp nhận','Chuyển hãng','Sửa chữa','Trả khách'].map((label,j)=>'<div class="step '+(j<o.step?'done':j===o.step?'current':'')+'"'+(j===o.step?' aria-current="step"':'')+'><i>'+I(j<o.step?'check':['clipboard-list','truck','wrench','package-check'][j])+'</i>'+label+'</div>').join('')+'</div><div class="position">'+I('store')+'<div>'+esc(o.location)+' <span>('+esc(o.status)+')</span></div></div></div>';
const date=s=>s?new Date(s).toLocaleDateString('vi-VN',{day:'2-digit',month:'2-digit',year:'numeric'}):'—';
const pair=(k,val,full=false)=>'<div class="'+(full?'full':'')+'"><span>'+k+'</span><b>'+esc(val||'—')+'</b></div>';
const phone=String(o.tel||'').replace(/[^0-9]/g,'').replace(/^84(?=[35789]\d{8}$)/,'0');
const zalo=/^0[35789]\d{8}$/.test(phone)
  ? '<a class="zalo-contact" href="'+zaloChatUrl+'" target="_blank" rel="noopener noreferrer" title="Copy SĐT và mở Zalo" aria-label="Copy SĐT và mở Zalo">Zalo</a>'
  : '<button class="zalo-contact" type="button" disabled title="Chưa có SĐT đầy đủ">Zalo</button>';
const customer='<div class="full"><span>Khách hàng</span><div class="customer-contact"><b>'+esc(o.name+' · '+o.tel)+'</b>'+zalo+'</div></div>';
let stock='';
if(v.isShopExchange){
const status=r.stock_status,asked=r.stock_requested_by;
const stockText=status==='IN_SHOP'?'Có hàng tại shop 125LVV · '+(r.stock_shop_qty||1)+' khả dụng':status==='OTHER_SHOPS'?'Shop 125LVV hết hàng · Shop khác còn hàng':status==='OUT_OF_STOCK'?'Hết hàng khả dụng toàn hệ thống':'Chưa xác nhận được tồn kho';
stock='<div class="section"><h3>Tồn kho đổi mới</h3><p style="margin-top:8px">'+esc(stockText)+'</p>'+
(status==='OTHER_SHOPS'&&r.stock_other_shops?'<p class="stock-where">'+esc(r.stock_other_shops)+'</p>':'')+
(r.stock_sn_list?'<div class="info">'+pair('S/N khả dụng tại 125LVV',r.stock_sn_list,true)+'</div>':'');
if(asked)stock+='<p class="reason">'+esc(r.stock_ack||asked)+'</p>';
if(status==='OTHER_SHOPS'&&r.stock_sku_verified&&r.ma_hang&&!r.da_tra_khach){
  stock+='<button class="primary follow" style="margin-top:12px" data-run="Xin hàng">'+I('send')+'Xin hàng</button>'+
    '<p class="reason">Mã hàng '+esc(r.ma_hang)+' · Soạn nháp trong Lark</p>';
}else if(status==='OTHER_SHOPS'){
  stock+='<p class="reason">Cần kết quả Check kho khớp mã hàng.</p>';
}
stock+='</div>';
}else{
const at=r.lark_submitted_at||n.submittedAtText,enabled=v.needSubmit||!!at;
const reason=at?(r.lark_submitted_at?'Đã có tin nhắn hỏi trên group PBH_125LVV_HCM lúc ':'Đã bấm submit lúc ')+at:
v.needSubmit?'Đủ điều kiện · Chưa có thông tin xử lý > '+v.missThr+' ngày làm việc':
v.hasSepOrLark?'Tự tắt — Đã có thông tin xử lý trên SEP hoặc Lark':'Tự tắt — Chưa vượt ngưỡng > '+v.missThr+' ngày làm việc';
stock='<div class="section"><button class="follow '+(enabled?'primary':'')+'" '+(enabled?'data-run="Hỏi PBH"':'disabled')+'>'+I('send')+(at?'Đã submit hỏi PBH ('+esc(at)+')':v.needSubmit?'Submit hỏi tình trạng PBH':'Submit hỏi PBH (Tự tắt)')+'</button><p class="reason">'+esc(reason)+'</p></div>';
}
box.innerHTML='<div class="dhead"><div class="line"><div class="inline"><button class="back plain" id="back" aria-label="Đóng">'+I('arrow-left')+'</button><h2>'+esc(o.so)+'</h2></div><button class="plain" title="Sao chép SO" data-copy="'+esc(o.so)+'">'+I('copy')+'</button></div><div class="detail-status" style="color:var(--c)">'+esc(o.label)+'</div><div class="actions detail-actions"><button id="again">'+I('plus')+'Lên phiếu mới</button><button '+(hasSn?'data-copy="'+esc(o.sn)+'"':'disabled')+'>'+I('copy')+'Copy S/N</button></div></div>'+
'<div class="scroll"><div class="section"><div class="product-title">'+esc(o.product)+'</div><div class="info">'+
pair('S/N · IMEI',o.sn)+pair('Thời gian xuất bán',r.ngay_xuat_ban)+
pair('Loại bảo hành',o.type+' ('+(v.isShort?'5–7':'7–14')+'N LV)',true)+
pair('Ngày tiếp nhận',o.received)+pair('Hạn SLA dự kiến',date(v.expectedSla))+
pair('Ngày hẹn khách',o.due)+customer+
progress+'</div></div>'+
'<div class="section"><h3>Thông tin xử lý</h3><div class="info">'+pair('Mô tả lỗi',o.desc,true)+pair('Kết quả sửa SEP',r.ket_qua_sua||'(Chưa có thông tin sửa)',true)+
(r.ghi_chu_pbh?pair('Ghi chú PBH',r.ghi_chu_pbh,true):'')+
pbhThread(r)+'</div></div>'+stock+
'<div class="section"><h3>Đánh dấu & Ghi chú ngoài ca</h3><div class="notechecks">'+
[['checkedFollowUp','Ưu tiên ca tới'],['checkedAskPbh','Cần hỏi PBH'],['checkedZalo','Nhắn Zalo vào ca']].map(([key,label])=>'<button class="mark '+(n[key]?'on':'')+'" aria-pressed="'+!!n[key]+'" data-mark="'+key+'">'+(n[key]?I('check'):'')+label+'</button>').join('')+
'</div><textarea id="fullnote" aria-label="Ghi chú riêng cho ca sau" rows="3" placeholder="Ghi chú riêng cho ca sau…">'+esc(o.note)+'</textarea><button class="primary follow" id="savefullnote" style="margin-top:10px">'+I('save')+'Lưu đánh dấu & ghi chú</button><p class="preview-note">Ghi chú được lưu trên PC, dùng lại ở ca sau.</p></div></div>';
box.querySelector('a.zalo-contact')?.addEventListener('click', () => {
  if (!navigator.clipboard) { toast('Không sao chép được SĐT'); return; }
  navigator.clipboard.writeText(phone).then(() => toast('Đã sao chép SĐT')).catch(() => toast('Không sao chép được SĐT'));
});
box.querySelectorAll('[data-mark]').forEach(b=>b.onclick=()=>{const on=b.getAttribute('aria-pressed')!=='true';b.setAttribute('aria-pressed',on);b.classList.toggle('on',on);b.querySelector('svg')?.remove();if(on)b.insertAdjacentHTML('afterbegin',I('check'));});
$('savefullnote').onclick=async()=>{
const button=$('savefullnote'),previous=getNote(o.so);
const draft={...previous,personalNote:$('fullnote').value.trim()};
box.querySelectorAll('[data-mark]').forEach(b=>draft[b.dataset.mark]=b.getAttribute('aria-pressed')==='true');
button.disabled=true;
try{await persistNote(o.so,draft);v.note=draft;o.note=draft.personalNote;toast('Đã lưu đánh dấu và ghi chú');}
catch(error){notesMap[o.so.toUpperCase()]=previous;toast('Chưa lưu được · '+error.message)}
finally{button.disabled=false}
};
}

function reset(){filter=flag=sort=0;sel=null;$('query').value='';stats();list()}

const modal=$('modal')
function dialog(title,body,action,fn){
modal.innerHTML='<div class="line"><h2>'+title+'</h2><button class="plain" aria-label="Đóng" id="close">'+I('x')+'</button></div>'+body+'<div class="actions"><button id="cancel">Hủy</button><button class="primary" id="ok">'+action+'</button></div>'
$('cancel').onclick=$('close').onclick=()=>modal.close();$('ok').onclick=()=>{modal.close();fn()};modal.showModal();animateIn(modal)}
function tab(on){switchAppTab(on?"INTAKE":"ORDERS")}
const types=['Bảo hành hãng','Thẩm định','Bảo hành 1 đổi 1','Bảo hành RV-RN (chưa rơi)','Sửa chữa dịch vụ','Bảo hành RV-RN','Bảo hành','Bảo hành dịch vụ']
function intake(o){ if(o)prefillIntakeFromOrder(snapshot.items[o.i].raw);else switchAppTab("INTAKE"); }
$('home').onclick=()=>tab(false);$('new').onclick=()=>tab(true)
$('query').oninput=scheduleList;$('sort').onclick=()=>{sort=(sort+1)%3;list()}
document.addEventListener('keydown',e=>{if(e.key=='Escape'&&!modal.open){document.body.classList.remove('inspect');$('menu').hidden=true}if(e.key=='/'&&!modal.open&&!$('dash').hidden&&!e.target.matches('input,textarea')){e.preventDefault();$('query').focus()}})
document.addEventListener('click',e=>{
const b=e.target.closest('button')
if(b?.id!='more')$('menu').hidden=true
if(!b)return
let d=b.dataset
if(b.id=='more')$('menu').hidden=!$('menu').hidden
if(d.cat!==undefined){filter=+d.cat;flag=0;stats();list()}
if(d.flag!==undefined){flag=+d.flag;list()}
if(d.row!==undefined){if(sel===+d.row){if(innerWidth<=960)document.body.classList.add('inspect');return}sel=+d.row;detailSelection=sel;document.querySelector('.order.active')?.classList.remove('active');b.classList.add('active');detail();animateIn($('detail').querySelector('.scroll'));if(innerWidth<=960)document.body.classList.add('inspect')}
if(b.id=='back')document.body.classList.remove('inspect')
if(b.id=='clear')reset()
if(b.id=='again')intake(rows[sel])
if(b.id=='edit'){let o=rows[sel];dialog('Ghi chú nội bộ','<p>'+o.so+' · '+esc(o.product)+'</p><textarea rows="4" id="note" style="margin-bottom:15px">'+esc(o.note)+'</textarea>','Lưu ghi chú',()=>{o.note=$('note').value;detail();toast('Đã lưu ghi chú trong phiên xem thử')})}
if(d.copy)navigator.clipboard.writeText(d.copy).then(()=>toast('Đã sao chép '+d.copy)).catch(()=>toast(d.copy))
if(d.run)void realAction(d.run)
})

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
 rows=snapshot.items.map((v,i)=>{
const r=v.raw,lateReturn=waitingOver60(v),cat=r.da_tra_khach?0:lateReturn?5:({OVERDUE:3,WARNING:2,READY_RETURN:4}[v.bucket]||1);
return {i,m:i,receivedAt:v.ngayTnMs||0,name:r.ten_khach||'—',product:r.san_pham||r.ma_hang||'Chưa có tên thiết bị',so:r.so,sn:r.imei||'—',tel:r.sdt||'—',desc:r.mo_ta_tn||'—',status:r.trang_thai||'—',type:r.loai_bh||'—',days:v.calToDue,received:r.ngay_tn||'—',due:r.hen_khach||'—',location:v.locationShortLabel,cat,
label:r.da_tra_khach?'Đã trả':lateReturn?'Chờ trả ≥ 60 ngày':v.badge,note:v.note?.personalNote||'',flags:[true,v.hasDelay3d,v.hasAskPbh,v.isZaloNew],
stockStatus:r.stock_status,
step:r.da_tra_khach?4:v.bucket==='READY_RETURN'?3:r.trang_thai==='Đang tiếp nhận'?0:r.trang_thai==='Đang điều phối'?1:2};
});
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
