/* ALSEFA WebView SPA - UI in HTML/CSS/JS, Dart provides 6 APIs only. */
const $ = (s, r=document) => r.querySelector(s);
const $$ = (s, r=document) => Array.from(r.querySelectorAll(s));
const fmt = (n) => { const d = Number(n||0); return Number.isInteger(d) ? String(d) : d.toFixed(2); };
const money = (n) => `${state.config?.clinic?.currency || '৳'}${fmt(n)}`;
const esc = (s='') => String(s).replace(/[&<>"']/g, c=>({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[c]));
const today = () => new Date().toISOString().slice(0,10);
const timeNow = () => new Date().toLocaleTimeString([], {hour:'2-digit', minute:'2-digit'});

const state = {
  route: 'dashboard', args: {}, role: localStorage.getItem('alsefa.role') || 'guest', authed:false,
  config: null, protocols: [], summary: {}, queue: [], patients: [], sessions: [], expenses: [], dues: [], cashLocks: [],
  appointments: [], audit: [],
  search: '', selectedPatient: null, patientSessions: [], selectedProtocol: null,
};

function canSeeMoney(){ return state.role==='admin' || state.role==='receptionist'; }
function canSeeProfit(){ return state.role==='admin'; }
function isTherapist(){ return state.role==='therapist'; }

function toast(msg, type='info'){
  const root = $('#toast-root'); const el = document.createElement('div'); el.className='toast'; el.textContent=msg; root.appendChild(el);
  setTimeout(()=>{ el.style.opacity='0'; setTimeout(()=>el.remove(),250); }, 2400);
}

function modal(html){
  const root = $('#modal-root');
  root.innerHTML = `<div class="modal-backdrop" id="modal-backdrop"><div class="modal">${html}</div></div>`;
  $('#modal-backdrop').addEventListener('click', (e)=>{ if(e.target.id==='modal-backdrop') closeModal(); });
}
function closeModal(){ $('#modal-root').innerHTML=''; }

async function guard(fn, action=''){ 
  try { return await fn(); }
  catch(e){
    const msg = String((e && (e.message||e.code)) || e || '');
    if (msg.toLowerCase().includes('unauthorized') && !String(action).startsWith('auth.')){
      state.authed=false; state.role='guest'; localStorage.setItem('alsefa.role','guest');
      try{ AlsefaBridge.setToken(''); }catch(_){ }
      openLogin(true);
    }
    throw e;
  }
}
async function apiData(action,payload){ return guard(()=>AlsefaBridge.data(action,payload), action); }
async function apiSystem(action,payload){ return guard(()=>AlsefaBridge.system(action,payload), action); }
async function apiStorage(action,payload){ return guard(()=>AlsefaBridge.storage(action,payload), action); }
async function apiNav(action,payload){ return guard(()=>AlsefaBridge.navigation(action,payload), action); }
async function apiDevice(action,payload){ return guard(()=>AlsefaBridge.device(action,payload), action); }
async function apiEvent(action,payload){ return guard(()=>AlsefaBridge.event(action,payload), action); }

function receiptText(session, patient){
  const p = patient || state.selectedPatient || {};
  const s = session || {};
  const due = Number(s.due_amount||0); const paid = Number(s.paid_amount||0); const bill=Number(s.bill_amount||0); const disc=Number(s.discount_amount||0);
  return [
    'AL-SHEFA PHYSIOTHERAPY CENTER',
    'Official Receipt / Session Record',
    '--------------------------------',
    `Date: ${s.session_date||today()} ${s.session_time||''}`,
    `Receipt/Session ID: ${s.id||''}`,
    `Patient: ${p.name||s.patient_name||''} (${p.patient_code||s.patient_code||''})`,
    `Phone: ${p.phone||s.phone||''}`,
    `Diagnosis: ${s.diagnosis||p.diagnosis||''}`,
    `Protocol: ${s.protocol_code||p.protocol_code||''}`,
    `Session #: ${s.session_no||''}`,
    `VAS: ${s.vas_pain??''}  Recovery: ${s.recovery_percent??''}%`,
    `Pain Area: ${s.pain_area||''}`,
    `Notes: ${s.clinical_notes||''}`,
    '--------------------------------',
    `Bill: ${bill}  Discount: ${disc}  Paid: ${paid}  Due: ${due}`,
    `Payment Method: ${s.payment_method||'cash'}`,
    `Status: ${(s.payment_status|| (due>0?'DUE':'PAID')).toString().toUpperCase()}`,
    `Therapist/Operator: ${s.therapist||state.role||''}`,
    'Thank you.'
  ].join('\n');
}
async function shareReceipt(session){
  const txt = receiptText(session, state.selectedPatient);
  try { await apiDevice('shareText',{subject:'ALSEFA Receipt', text:txt}); toast('Share opened'); } catch(e) { await saveReceipt(session); }
}
async function saveReceipt(session){
  const txt = receiptText(session, state.selectedPatient);
  const name = `receipt-${(session.patient_code||'patient')}-${(session.session_date||today())}-${(session.session_no||session.id||'')}.txt`;
  const r = await apiStorage('saveTextDialog',{name, text:txt});
  if(r && r.ok===false) throw new Error('Save cancelled');
  toast('Receipt saved');
}
async function whatsappReceipt(session){
  const phone=((state.selectedPatient?.phone||session.phone||'')+'').replace(/\D/g,'');
  const text = encodeURIComponent(receiptText(session, state.selectedPatient));
  const url = phone ? `https://wa.me/${phone}?text=${text}` : `https://wa.me/?text=${text}`;
  await openExternal(url);
}


async function boot(){
  bindShell();
  try { state.config = await apiData('config.get', {forceRefresh:false}); } catch(e) { state.config = { clinic:{currency:'৳'}, roles:[{id:'admin',label:'ADMIN',pin:'1234'},{id:'receptionist',label:'RECEPTIONIST',pin:'2222'},{id:'therapist',label:'THERAPIST',pin:'3333'}] }; }
  await syncAuth();
  await loadProtocols();
  if (!state.authed) { openLogin(true); }
  if (state.authed && state.role==='admin') { try { await apiData('cashLock.autoLockPrevious',{}); } catch(_){} }
  await refreshAll();
  route('dashboard');
  setInterval(tickClock, 1000); tickClock();
  setInterval(async()=>{ if(state.authed){ try{ await syncAuth(); if(!state.authed){ openLogin(true); render(); } }catch(_){} } }, 60000);
  await apiEvent('emit',{name:'app.ready', data:{role:state.role}}).catch(()=>{});
}

async function syncAuth(){
  try {
    const me = await apiData('auth.me', {});
    state.authed = !!me?.authenticated;
    state.role = me?.role && me.role !== 'guest' ? me.role : (state.authed ? state.role : 'guest');
    localStorage.setItem('alsefa.role', state.role);
  } catch (_) { state.authed = false; state.role = 'guest'; }
}

async function loadProtocols(){
  try {
    const res = await apiData('protocols.list', {});
    state.protocols = Array.isArray(res) ? res : ([...(res?.builtin||[]), ...(res?.custom||[])]);
  } catch(e) { state.protocols = []; }
}

function bindShell(){
  $('#btn-home').onclick = ()=>route('dashboard');
  $('#btn-menu').onclick = openMenu;
  $('#dock-menu').onclick = openMenu;
  $$('.dock-btn[data-route]').forEach(btn=>btn.onclick=()=>route(btn.dataset.route));
  window.AlsefaApp = { navigate:(r,a)=>route(r,a||{}), back:()=>back() };
  document.addEventListener('keydown', (e)=>{ if(e.key==='Escape') { if($('#modal-root').innerHTML) closeModal(); else back(); } });
}

function tickClock(){
  const d=new Date(); $('#clock').textContent = d.toLocaleTimeString([], {hour12:false});
}

function setHeader(){
  const titles = {dashboard: isTherapist()?'THERAPIST':(state.role==='receptionist'?'RECEPTIONIST':'ADMIN DASHBOARD'), queue:'LIVE QUEUE', profile:'PATIENT PROFILE', newPatient:'NEW PATIENT', guide:'PROTOCOL GUIDE', research:'RESEARCH & EXPORT', ledgers:'FINANCE LEDGERS', dues:'OUTSTANDING DUES', cashLock:'CASH LOCK', appointments:'APPOINTMENTS', audit:'AUDIT LOGS'};
  $('#screen-title').textContent = titles[state.route] || 'AL-SEFA';
  $('#role-badge').textContent = state.role.toUpperCase();
  $$('.dock-btn[data-route]').forEach(b=>b.classList.toggle('active', b.dataset.route===state.route || (state.route==='profile'&&b.dataset.route==='queue')));
  const s = state.summary || {};
  const dot = $('#telemetry-dot'), txt=$('#telemetry-text');
  let mode='IDLE', color='var(--muted)';
  if ((s.unpaid||0)>0){ mode='ALERT'; color='var(--danger)'; }
  else if ((s.waiting||0)>0){ mode='WAITING'; color='var(--amber)'; }
  else if ((s.todayCount||0)>0){ mode='ACTIVE'; color='var(--success)'; }
  dot.style.background=color; txt.textContent=mode; txt.style.color=color;
}

async function refreshAll(){
  if (!state.authed) { state.summary={}; state.dues=[]; state.queue=[]; return; }
  try {
    const [summary, dues, queue] = await Promise.all([
      apiData('dashboard.summary',{}).catch(()=> ({})),
      canSeeMoney() ? apiData('sessions.due',{}).catch(()=>[]) : Promise.resolve([]),
      apiData('queue.today',{}).catch(()=>[])
    ]);
    state.summary = summary || {}; state.dues = dues || []; state.queue = queue || [];
  } catch(e) { console.error(e); }
}

async function route(name, args={}){
  if (!state.authed && name!=='dashboard') { openLogin(true); return; }
  state.route = name; state.args = args;
  if ((name==='research' || name==='ledgers' || name==='cashLock' || name==='audit') && !canSeeProfit()) { toast('Access restricted for this role'); state.route='dashboard'; }
  if (name==='dues' && !canSeeMoney()) { toast('Access restricted for this role'); state.route='dashboard'; }
  if (name==='newPatient' && !(state.role==='admin' || state.role==='receptionist')) { toast('Access restricted for this role'); state.route='dashboard'; }
  if (state.route==='profile' && args.patientId) {
    try { state.selectedPatient = await apiData('patients.get',{id:args.patientId}); state.patientSessions = await apiData('sessions.forPatient',{patientId:args.patientId}); }
    catch(e){ toast('Unable to load patient'); }
  }
  if (state.route==='profile' && !state.selectedPatient && args.patient) { state.selectedPatient=args.patient; state.patientSessions = await apiData('sessions.forPatient',{patientId:args.patient.id}).catch(()=>[]); }
  await render();
}
function back(){
  if ($('#modal-root').innerHTML) return closeModal();
  if (state.route==='dashboard') { confirmExit(); return; }
  route('dashboard');
}
function confirmExit(){
  modal(`<h3>EXIT APPLICATION</h3><div class="muted">Close ALSEFA?</div><div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn gold" id="m-yes">Exit</button></div>`);
  $('#m-no').onclick=closeModal; $('#m-yes').onclick=async()=>{ closeModal(); try{await apiNav('exit',{});}catch(e){} };
}

async function render(){
  if (state.authed) await refreshAll();
  setHeader();
  const root = $('#screen-root');
  const map = {dashboard:renderDashboard, queue:renderQueue, profile:renderProfile, newPatient:renderNewPatient, guide:renderGuide, research:renderResearch, ledgers:renderLedgers, dues:renderDues, cashLock:renderCashLock, appointments:renderAppointments, audit:renderAudit};
  const fn = map[state.route] || renderDashboard;
  root.innerHTML = await fn();
  bindRouteEvents();
}

function page(title, inner, color='var(--cyan)'){ return `<div class="page"><div class="page-title" style="color:${color}"><span>${esc(title)}</span><span class="line"></span></div>${inner}</div>`; }

function metric(label, value, color, icon, routeName){ return `<div class="card metric ${color}" data-route="${esc(routeName||'')}" ${routeName?`role="button" tabindex="0"`:''}><div class="metric-top"><span>${icon||'●'}</span><span>↗</span></div><div class="value">${esc(String(value))}</div><div class="label">${esc(label)}</div></div>`; }

async function renderDashboard(){
  const s = state.summary || {};
  const monthCash = Number(s.monthCash ?? s.cash ?? 0);
  const target = Number(state.config?.targets?.monthlyIncomeTarget ?? 150000) || 150000;
  const progress = Math.max(0, Math.min(1, monthCash / target));
  const remaining = Math.max(0, target - monthCash);
  const unsettled = (state.dues||[])[0];
  const todaySessions = await apiData('sessions.today',{}).catch(()=>[]);
  const allSessions = state.sessions?.length ? state.sessions : await apiData('sessions.all',{}).catch(()=>[]);
  const expensesToday = await apiData('expenses.today',{}).catch(()=>[]);
  const rush = await apiData('rushBuckets.get',{}).catch(()=>[]);
  const patients = await apiData('patients.list',{q:''}).catch(()=>[]);
  const byId = {}; (patients||[]).forEach(p=>{ byId[String(p.id)] = p; });
  const treated = (todaySessions.length? todaySessions : (allSessions||[]).filter(r=>Number(r.completed||0)===1 && String(r.session_date||'')===today())).filter(r=>Number(r.completed||0)===1).slice(0,50);
  const q = (state.search||'').toLowerCase().trim();
  const filtered = treated.filter(r => !q || `${r.patient_code} ${r.patient_name} ${r.phone} ${r.diagnosis} ${r.pain_area}`.toLowerCase().includes(q));
  const dueToday = treated.reduce((a,r)=>a + Number(r.due_amount||0), 0);
  const expToday = (expensesToday||[]).reduce((a,r)=>a + Number(r.amount||0),0);
  const totalDue = Number(s.due||0);
  const todayCash = Number(s.cash||0);
  const roleLabel = (state.role||'guest').toUpperCase();
  const now = new Date();
  const metaTime = now.toLocaleString([], {day:'2-digit', month:'short', year:'numeric', hour:'2-digit', minute:'2-digit'});
  const buckets = (rush||[]).map(r=>({hour:Number(r.hour), count:Number(r.count||0)})).filter(r=>r.hour>=8 && r.hour<=21);
  const maxRush = Math.max(1, ...buckets.map(b=>b.count));
  const peak = buckets.reduce((best,b)=> b.count>best.count?b:best, {hour:17,count:0});
  const peakLabel = peak.count>0 ? `${formatHour(peak.hour)} - ${formatHour((peak.hour+2)>21?21:peak.hour+2)}` : 'No rush yet';
  const barHours = [8,9,10,11,12,13,14,15,16,17,18,19];
  const bars = barHours.map(h=>{
    const c = (buckets.find(b=>b.hour===h)||{}).count||0;
    const pct = Math.max(8, Math.round((c/maxRush)*100));
    const hot = peak.count>0 && (h===peak.hour || h===peak.hour+1);
    return `<div class="d-bar ${hot?'hot':''}" style="height:${pct}%"></div>`;
  }).join('');
  const notice = peak.count>0 ? `⚠ NOTICE: HIGH PATIENT LOAD EXPECTED ${peakLabel}` : 'NOTICE: LIVE DATA SYNCED FROM CLINIC DATABASE';
  const alert = unsettled ? `<div class="d-alert" data-route="dues"><span class="d-alert-text">⚠️ UNSETTLED BILL ALERT • DUE: ${money(unsettled.due_amount)} (${esc(unsettled.patient_code||'')} ${esc(unsettled.patient_name||'')})</span></div>` : '';
  const capPct = Math.min(100, Math.round(((Number(s.todayCount||0) || treated.length) / 20) * 100));
  const patientCount = Number(s.todayCount||0) || treated.length;

  return `
  <div class="dash-screen">
    <div class="d-meta">
      <span>${esc(metaTime)}</span><span>•</span><span class="ok">SYNCED</span><span>•</span><span class="user">👤 ${esc(roleLabel)}</span><span>•</span><span>v${esc((state.config?.app?.version)||'1.0')}</span>
    </div>

    <div class="d-panel d-wave-card">
      <div class="d-wave-head">
        <span class="d-wave-title">Rush-Hour Radar Waveform</span>
        <span class="d-peak">Peak Rush: ${esc(peakLabel)}</span>
      </div>
      <div class="d-wave">${bars}<div class="d-baseline"></div></div>
      <div class="d-axis"><span>8:00 AM</span><span>10:00 AM</span><span>12:00 PM</span><span>2:00 PM</span><span>4:00 PM</span><span class="hot">6:00 PM</span><span>8:00 PM</span></div>
      <div class="d-ticker"><span class="d-ticker-text">${esc(notice)}</span></div>
    </div>

    <div class="d-mid">
      <div class="d-panel d-bio">
        <div class="d-bio-title">BIOMETRIC THERAPY SCAN // DIAGNOSTIC TELEMETRY</div>
        <div class="d-canvas-wrap"><canvas id="body-scan" width="320" height="180"></canvas></div>
      </div>
      <div class="d-panel d-capacity">
        <div class="d-cap-line">[ CLINIC CAPACITY: ${capPct}% • ${esc(String(patientCount))} ACTIVE ]</div>
        <div class="d-stat">
          <div class="d-stat-num">${esc(String(patientCount))}</div>
          <div class="d-stat-label">Today's Patients</div>
          <div class="d-stat-detail">QUEUE: ${esc(String(s.queueCount||0))} • WAITING: ${esc(String(s.waiting||0))}</div>
        </div>
      </div>
    </div>

    ${alert}

    <div class="d-grid4">
      <div class="d-panel d-money cash"><div class="d-money-label cash">Today's Cash</div><div class="d-money-value cash">${money(todayCash)}</div><div class="d-sub">Collected today</div></div>
      <div class="d-panel d-money exp"><div class="d-money-label exp">Today's Exp</div><div class="d-money-value exp">${money(expToday)}</div><div class="d-sub">Expense today</div></div>
      <div class="d-panel d-money due"><div class="d-money-label due">Today's Due</div><div class="d-money-value due">${money(dueToday)}</div><div class="d-sub">From treated</div></div>
      <div class="d-panel d-money total"><div class="d-money-label total">Total Due</div><div class="d-money-value total">${money(totalDue)}</div><div class="d-sub">Outstanding</div></div>
    </div>

    <div class="d-target">
      <div class="t-cost">TARGET: ${money(target)}</div>
      <div class="t-collected">COLLECTED: ${money(monthCash)} (${Math.round(progress*100)}%)</div>
      <div class="t-due">REMAINING: ${money(remaining)}</div>
    </div>

    <div class="d-panel d-table-card">
      <div class="d-table-head">
        <span class="d-table-title">Today's Treated Patients/Completed</span>
        <div class="d-search"><input type="text" placeholder="Search..." class="d-search-input" id="treated-search" value="${esc(state.search||'')}"><span class="d-search-icon">🔍</span></div>
      </div>
      <div class="d-table-scroll">
        <table class="d-data-table">
          <thead><tr class="d-head-row"><th>ID</th><th>Patient (Name)</th><th>Time</th><th>Village</th><th>Problem</th></tr></thead>
          <tbody class="d-tbody">
            ${filtered.length ? filtered.map(r=>{
              const p = byId[String(r.patient_id)] || {};
              const area = (p.address || r.address || '-');
              return `<tr class="d-row row-link" data-patient-id="${esc(r.patient_id)}"><td class="cell-id">${esc(r.patient_code||'')}</td><td class="cell-name">${esc(r.patient_name||'')}</td><td class="cell-time">${esc(r.session_time||'')}</td><td class="cell-small">${esc(area)}</td><td class="cell-problem">${esc(r.diagnosis || r.pain_area || '-')}</td></tr>`;
            }).join('') : `<tr><td colspan="5" class="d-empty">No treated patients found for today.</td></tr>`}
          </tbody>
        </table>
      </div>
    </div>

    <div class="d-actions">
      <button class="d-btn" data-route="newPatient"><span>+</span><span>New Patient</span></button>
      ${(isTherapist()||state.role==='receptionist') ? `<button class="d-btn d-btn-orange" disabled><span>+</span><span>Add Expense</span></button>` : `<button class="d-btn d-btn-orange" id="btn-add-expense"><span>+</span><span>Add Expense</span></button>`}
      <button class="d-btn d-btn-amber" data-route="guide"><span>⚡</span><span>125 Guide</span></button>
    </div>
  </div>`;
}

function formatHour(h){
  const hour = ((h%24)+24)%24; const am = hour>=12?'PM':'AM'; const h12 = hour%12===0?12:hour%12; return `${h12}:00 ${am}`;
}


async function treatedTable(){
  const rows = await apiData('sessions.all',{}).catch(()=>[]);
  const followUps = await apiData('followUps.list',{}).catch(()=>[]);
  const followIds = new Set(followUps.map(r=>String(r.id)));
  const treated = rows.filter(r=>Number(r.completed||0)===1).slice(0,50);
  const q = (state.search||'').toLowerCase().trim();
  const filtered = treated.filter(r => !q || `${r.patient_code} ${r.patient_name} ${r.phone} ${r.diagnosis}`.toLowerCase().includes(q));
  return `<div class="card"><div class="row stack-mobile" style="align-items:center;justify-content:space-between"><div class="page-title">TODAY'S TREATED PATIENTS</div><input class="input search" id="treated-search" placeholder="🔍 Search ID / Name / Phone..." value="${esc(state.search||'')}" /></div>
    <div class="table-wrap"><table><thead><tr><th>ID</th><th>PATIENT & PHONE</th><th>THERAPY & SESS</th><th>TIME AM/PM</th>${canSeeMoney()?'<th>BILL</th><th>PAID</th><th>DUE</th>':''}<th>STATUS</th>${canSeeMoney()?'<th>ACTION</th>':''}</tr></thead>
    <tbody>${filtered.length?filtered.map(r=>{
      const due=Number(r.due_amount||0), follow=followIds.has(String(r.patient_id));
      return `<tr class="row-link" data-patient-id="${esc(r.patient_id)}"><td class="gold-text" style="font-weight:800">${esc(r.patient_code||'')}</td><td>${esc(r.patient_name||'')}<div class="kv">${esc(r.phone||'')}</div></td><td>${esc(r.diagnosis||'')}<div class="kv">Sess #${esc(r.session_no||'')}</div></td><td>${esc(r.session_date||'')}<div class="kv">${esc(r.session_time||'')}</div></td>${canSeeMoney()?`<td>${money(r.bill_amount)}</td><td class="success-text">${money(r.paid_amount)}</td><td class="${due>0?'danger-text':'success-text'}" style="font-weight:800">${money(due)}</td>`:''}<td>${follow?'<span class="pill amber">FOLLOW-UP</span> ':''}${due>0?'<span class="pill danger">DUE</span>':'<span class="pill success">PAID</span>'}</td>${canSeeMoney()?`<td>${due>0?`<button class="btn gold btn-pay" data-session='${esc(JSON.stringify(r))}'>৳ Pay</button>`:'-'}</td>`:''}</tr>`;}).join(''):`<tr><td colspan="9" class="muted">No treated patients found.</td></tr>`}</tbody></table></div></div>`;
}

async function renderQueue(){
  const rows = await apiData('queue.today',{}).catch(()=>[]);
  return page("Today's Live Serial / Queue", `
    <div class="row" style="justify-content:space-between;align-items:center"><div class="muted small">Live clinic queue (arrival / serial)</div><div class="row">${!isTherapist()?'<button class="btn" id="btn-queue-add">ADD EXISTING PATIENT</button>':''}${(state.role==='admin'||state.role==='receptionist')?'<button class="btn gold" data-route="appointments">APPOINTMENTS</button>':''}</div></div>
    <div class="list">${rows.length?rows.map((r,i)=>{ const st=(r.status||'waiting'); const color=st==='done'?'var(--success)':(st==='in_treatment'?'var(--cyan)':(st==='cancelled'?'var(--danger)':'var(--gold)')); return `
      <div class="list-item row" style="align-items:center">
        <div style="width:34px;height:34px;border-radius:999px;border:1px solid ${color};display:grid;place-items:center;font-weight:900;color:${color}">${i+1}</div>
        <div style="flex:1;cursor:pointer" data-patient-id="${esc(r.patient_id)}"><div style="font-weight:800">${esc(r.patient_name)} • ${esc(r.patient_code)}</div><div class="small" style="color:${color};font-weight:700">${esc(r.visit_time||'')} • ${esc(st.toUpperCase())}</div></div>
        ${(state.role==='admin'||state.role==='receptionist'||state.role==='therapist')?`<select class="input" style="max-width:170px" data-queue-status="${esc(r.id)}"><option value="waiting" ${st==='waiting'?'selected':''}>waiting</option><option value="arrived" ${st==='arrived'?'selected':''}>arrived</option><option value="in_treatment" ${st==='in_treatment'?'selected':''}>in_treatment</option><option value="done" ${st==='done'?'selected':''}>done</option><option value="cancelled" ${st==='cancelled'?'selected':''}>cancelled</option></select>`:''}
      </div>`;}).join(''):'<div class="card muted">No patients in queue today. Add a patient to begin.</div>'}
    </div>`, 'var(--gold)');
}

async function renderNewPatient(){
  const code = await apiData('patients.nextCode',{}).then(r=>r.code).catch(()=>'AL-NEW');
  const options = state.protocols.map(p=>`<option value="${esc(p.code||p.id||'')}">${esc((p.code||'')+' '+(p.name_en||''))}</option>`).join('');
  return page('New Patient Registration', `
    <div class="card"><div class="row stack-mobile"><div class="field" style="flex:1"><label>Patient Code</label><input class="input" value="${esc(code)}" disabled></div><div class="field" style="flex:2"><label>Name</label><input class="input" id="np-name"></div></div>
    <div style="height:8px"></div>
    <div class="row stack-mobile"><div class="field" style="flex:1"><label>Age</label><input class="input" id="np-age" type="number"></div><div class="field" style="flex:1"><label>Gender</label><select class="input" id="np-gender"><option>Male</option><option>Female</option><option>Other</option></select></div><div class="field" style="flex:1"><label>Phone</label><input class="input" id="np-phone"></div></div>
    <div style="height:8px"></div>
    <div class="field"><label>Address</label><input class="input" id="np-address"></div><div style="height:8px"></div>
    <div class="field"><label>Diagnosis</label><input class="input" id="np-diagnosis"></div><div style="height:8px"></div>
    <div class="field"><label>Protocol</label><select class="input" id="np-protocol"><option value="">Select protocol</option>${options}</select></div><div style="height:8px"></div>
    <div class="field"><label>Notes</label><textarea class="input" id="np-notes"></textarea></div><div style="height:12px"></div>
    <div class="row"><button class="btn gold block" id="np-save">SAVE PATIENT</button><button class="btn block" data-route="dashboard">CANCEL</button></div></div>`, 'var(--gold)');
}

async function renderProfile(){
  const p = state.selectedPatient;
  if (!p) return page('Patient Profile', `<div class="card muted">No patient selected. <button class="btn" data-route="queue">Open Queue</button></div>`);
  const sessions = state.patientSessions || [];
  const last = sessions[0] || {};
  const dues = sessions.filter(s=>Number(s.due_amount||0)>0);
  return page('Patient Profile & Case Hub', `
    <div class="split">
      <div class="card"><div class="page-title">PATIENT</div>
        <div style="font-size:20px;font-weight:900;color:var(--gold)">${esc(p.patient_code||'')} • ${esc(p.name||'')}</div>
        <div class="muted" style="margin-top:6px">${esc(p.phone||'')} • ${esc(p.gender||'')} • Age ${esc(p.age||'')}</div>
        <div style="margin-top:8px">${esc(p.address||'')}</div>
        <div style="margin-top:8px" class="small muted">Diagnosis</div><div>${esc(p.diagnosis||'-')}</div>
        <div style="margin-top:8px" class="small muted">Protocol</div><div>${esc(p.protocol_code||'-')}</div>
        <div style="margin-top:8px" class="small muted">Notes</div><div>${esc(p.notes||'-')}</div>
        <div class="row" style="margin-top:12px"><button class="btn" id="btn-call">CALL</button><button class="btn gold" id="btn-wa">WHATSAPP</button><button class="btn" data-route="queue">QUEUE</button></div>
      </div>
      <div class="card gold"><div class="page-title" style="color:var(--gold)">CASE SNAPSHOT</div>
        <div class="grid-2">
          ${metric('SESSIONS', sessions.length,'','◷','')}
          ${metric('LAST VAS', (last.vas_pain ?? '-'), 'danger','!','')}
          ${metric('RECOVERY', (last.recovery_percent!=null? last.recovery_percent+'%':'-'), 'success','◔','')}
          ${metric('DUE', money(dues.reduce((a,r)=>a+Number(r.due_amount||0),0)), 'danger','৳','dues')}
        </div>
        <div class="canvas-wrap" style="margin-top:10px;height:160px"><canvas id="body-scan" width="320" height="160"></canvas></div>
        ${(state.role==='admin'||state.role==='receptionist')?`<div class="row" style="margin-top:10px"><button class="btn block" id="btn-appt-for-patient">+ APPOINTMENT</button><button class="btn danger block" id="btn-discharge">DISCHARGE</button></div>`:''}
      </div>
    </div>
    <div class="card"><div class="page-title">COMPLETE SESSION / QUICK ENTRY</div>
      <div class="row stack-mobile"><div class="field" style="flex:1"><label>VAS Pain (0-10)</label><input class="input" id="s-vas" type="number" min="0" max="10" value="${esc(last.vas_pain ?? 5)}"></div>
      <div class="field" style="flex:1"><label>Recovery %</label><input class="input" id="s-rec" type="number" min="0" max="100" value="${esc(last.recovery_percent ?? 50)}"></div>
      <div class="field" style="flex:1"><label>Pain Area</label><input class="input" id="s-area" value="${esc(last.pain_area || p.diagnosis || '')}"></div></div>
      <div style="height:8px"></div>
      <div class="row stack-mobile"><div class="field" style="flex:1"><label>Bill</label><input class="input" id="s-bill" type="number" value="500"></div><div class="field" style="flex:1"><label>Paid</label><input class="input" id="s-paid" type="number" value="500"></div><div class="field" style="flex:1"><label>Discount</label><input class="input" id="s-discount" type="number" value="0"></div><div class="field" style="flex:1"><label>Method</label><select class="input" id="s-method"><option value="cash">Cash</option><option value="bkash">bKash</option><option value="nagad">Nagad</option><option value="card">Card</option><option value="other">Other</option></select></div></div>
      <div style="height:8px"></div><div class="field"><label>Clinical Notes</label><textarea class="input" id="s-notes"></textarea></div>
      <div style="height:10px"></div><div class="row"><button class="btn gold block" id="btn-complete-session">COMPLETE SESSION</button><button class="btn block" id="btn-add-queue">ADD TO TODAY QUEUE</button></div>
    </div>
    <div class="card"><div class="page-title">SESSION HISTORY</div>
      <div class="table-wrap"><table><thead><tr><th>DATE</th><th>SESS</th><th>VAS</th><th>REC</th><th>AREA</th>${canSeeMoney()?'<th>BILL</th><th>PAID</th><th>DUE</th><th>ACTION</th>':''}</tr></thead>
      <tbody>${sessions.length?sessions.map(r=>`<tr><td>${esc(r.session_date||'')}<div class="kv">${esc(r.session_time||'')}</div></td><td>#${esc(r.session_no||'')}</td><td>${esc(r.vas_pain??'')}</td><td>${esc(r.recovery_percent??'')}%</td><td>${esc(r.pain_area||'')}</td>${canSeeMoney()?`<td>${money(r.bill_amount)}</td><td>${money(r.paid_amount)}</td><td class="${Number(r.due_amount||0)>0?'danger-text':'success-text'}">${money(r.due_amount)}</td><td><div class="row" style="gap:6px;flex-wrap:wrap">${Number(r.due_amount||0)>0?`<button class="btn gold btn-pay" data-session='${esc(JSON.stringify(r))}'>Collect</button>`:''}<button class="btn" data-receipt='${esc(JSON.stringify(r))}'>Receipt</button><button class="btn" data-wa-receipt='${esc(JSON.stringify(r))}'>WA</button></div></td>`:''}</tr>`).join(''):`<tr><td colspan="9" class="muted">No sessions yet.</td></tr>`}</tbody></table></div>
    </div>`);
}

async function renderGuide(){
  const q=(state.args.q||'').toLowerCase();
  const list = state.protocols.filter(p=>!q || `${p.code} ${p.name_en} ${p.name_bn} ${(p.tags||[]).join(' ')}`.toLowerCase().includes(q)).slice(0,200);
  const selected = state.selectedProtocol || list[0] || null;
  const detail = selected ? `
    <div class="card gold"><div class="page-title" style="color:var(--gold)">${esc(selected.code||'')} • ${esc(selected.name_en||'')}</div>
      <div class="muted">${esc(selected.name_bn||'')}</div>
      <div style="height:8px"></div><div><b class="gold-text">Region:</b> ${esc(selected.region||'-')}</div>
      <div style="height:6px"></div><div><b class="gold-text">Indications:</b> ${(selected.indications||[]).map(esc).join(', ')||'-'}</div>
      <div style="height:6px"></div><div><b class="gold-text">Contraindications:</b> ${(selected.contraindications||[]).map(esc).join(', ')||'-'}</div>
      <div style="height:6px"></div><div><b class="gold-text">Steps:</b><ol>${(selected.steps||[]).map(s=>`<li>${esc(s)}</li>`).join('')||'<li>-</li>'}</ol></div>
      <div><b class="gold-text">Home Advice:</b> ${(selected.home_advice||[]).map(esc).join(', ')||'-'}</div>
      ${state.role==='admin'?`<div class="row" style="margin-top:10px"><button class="btn" id="btn-proto-edit">EDIT/ADD CUSTOM</button></div>`:''}
    </div>` : `<div class="card muted">No protocol selected.</div>`;
  return page('125 Physiotherapy Guide', `
    <div class="split">
      <div class="card"><div class="row" style="align-items:center;justify-content:space-between"><div class="page-title">PROTOCOLS</div><input class="input search" id="guide-search" placeholder="Search protocol..." value="${esc(state.args.q||'')}"></div>
        ${state.role==='admin'?'<div class="row" style="margin:8px 0"><button class="btn gold block" id="btn-proto-edit">+ ADD CUSTOM PROTOCOL</button></div>':''}
        <div class="list" style="max-height:60vh;overflow:auto">${list.map(p=>`<div class="list-item" data-protocol="${esc(p.code||'')}" style="cursor:pointer;border-color:${selected&&selected.code===p.code?'#ffc400aa':'#1d4650'}"><div style="font-weight:800;color:var(--gold)">${esc(p.code||'')}</div><div>${esc(p.name_en||'')}</div><div class="kv">${esc(p.name_bn||'')}</div></div>`).join('') || '<div class="muted">No match.</div>'}</div>
      </div>
      ${detail}
    </div>`);
}

async function renderDues(){
  const rows = await apiData('sessions.due',{}).catch(()=>[]);
  return page('Outstanding Dues', `
    <div class="card"><div class="table-wrap"><table><thead><tr><th>PATIENT</th><th>DIAGNOSIS / SESSION</th><th>DUE</th><th>ACTION</th></tr></thead>
      <tbody>${rows.length?rows.map(r=>`<tr><td style="font-weight:800">${esc(r.patient_code||'')} • ${esc(r.patient_name||'')}</td><td>${esc(r.diagnosis||'')} • Sess #${esc(r.session_no||'')}<div class="kv">${esc(r.session_date||'')} ${esc(r.session_time||'')}</div></td><td class="danger-text" style="font-weight:900">${money(r.due_amount)}</td><td><button class="btn gold btn-pay" data-session='${esc(JSON.stringify(r))}'>৳ COLLECT</button></td></tr>`).join(''):`<tr><td colspan="4" class="success-text">No outstanding dues.</td></tr>`}</tbody></table></div></div>`, 'var(--danger)');
}

async function renderLedgers(){
  const [sessions, expenses] = await Promise.all([apiData('sessions.all',{}).catch(()=>[]), apiData('expenses.all',{}).catch(()=>[])]);
  const income = sessions.reduce((a,r)=>a+Number(r.paid_amount||0),0);
  const expense = expenses.reduce((a,r)=>a+Number(r.amount||0),0);
  return page('Financial Ledgers', `
    <div class="grid-3">${metric('TOTAL INCOME', money(income),'success','৳','')}${metric('TOTAL EXPENSE', money(expense),'danger','−','')}${metric('NET', money(income-expense),(income-expense)>=0?'success':'danger','◔','')}</div>
    <div class="split">
      <div class="card"><div class="page-title">INCOME (SESSIONS)</div><div class="table-wrap"><table><thead><tr><th>DATE</th><th>PATIENT</th><th>PAID</th><th>DUE</th></tr></thead><tbody>${sessions.slice(0,100).map(r=>`<tr><td>${esc(r.session_date||'')}</td><td>${esc(r.patient_name||'')}</td><td class="success-text">${money(r.paid_amount)}</td><td class="${Number(r.due_amount||0)>0?'danger-text':''}">${money(r.due_amount)}</td></tr>`).join('')}</tbody></table></div></div>
      <div class="card"><div class="page-title" style="color:var(--amber)">EXPENSES</div><div class="table-wrap"><table><thead><tr><th>DATE</th><th>TITLE</th><th>AMOUNT</th></tr></thead><tbody>${expenses.slice(0,100).map(r=>`<tr><td>${esc(r.expense_date||'')}</td><td>${esc(r.title||'')}<div class="kv">${esc(r.category||'')}</div></td><td class="danger-text">${money(r.amount)}</td></tr>`).join('') || '<tr><td colspan="3" class="muted">No expenses.</td></tr>'}</tbody></table></div></div>
    </div>
    <div class="row"><button class="btn gold" data-route="research">RESEARCH EXPORT</button><button class="btn" data-route="cashLock">CASH LOCK ARCHIVE</button><button class="btn danger" id="btn-add-expense">+ ADD EXPENSE</button></div>`);
}

async function renderResearch(){
  const s = state.summary || {};
  return page('Research & Analytics Lab', `
    <div class="grid-4">${metric('TODAY CASH', money(s.cash||0),'success','৳','')}${metric('MONTH CASH', money(s.monthCash||0),'gold','৳','')}${metric('DUE', money(s.due||0),'danger','!','')}${metric('NET', money(s.net||0),(Number(s.net||0)>=0?'success':'danger'),'◔','')}</div>
    <div class="card"><div class="page-title">RESEARCH EXPORT (ADMIN ONLY)</div>
      <div class="row stack-mobile"><div class="field" style="flex:1"><label>From Date</label><input class="input" id="rs-from" type="date"></div><div class="field" style="flex:1"><label>To Date</label><input class="input" id="rs-to" type="date"></div><div class="field" style="flex:1"><label>Format</label><select class="input" id="rs-format"><option value="json">JSON</option><option value="csv">CSV</option></select></div></div>
      <div style="height:10px"></div>
      <div class="row stack-mobile"><button class="btn gold block" id="btn-export-research-anon">EXPORT ANONYMIZED</button><button class="btn danger block" id="btn-export-research-full">EXPORT FULL (CONFIRM)</button></div>
      <div class="small muted" style="margin-top:10px">Anonymized export removes name/phone/address. Full export includes identifiable data and requires explicit confirmation.</div>
    </div>
    <div class="card"><div class="page-title">BACKUP / RESTORE</div>
      <div class="row stack-mobile"><button class="btn gold block" id="btn-export-json">EXPORT JSON BACKUP</button><button class="btn block" id="btn-export-encrypted">EXPORT ENCRYPTED (aspcenter)</button><button class="btn block" id="btn-restore">RESTORE BACKUP</button></div>
      <div class="small muted" style="margin-top:10px">Encrypted backup uses app password key <b>aspcenter</b> (AES-256-GCM engine path). Restore validates payload before import.</div>
    </div>
    <div class="card"><div class="page-title">AUDIT</div><div class="muted small">Admin actions are recorded. <button class="btn" data-route="audit">OPEN AUDIT LOGS</button></div></div>`);
}

async function renderCashLock(){
  const locks = await apiData('cashLock.list',{}).catch(()=>[]);
  return page('Cash Lock Archive', `
    <div class="card"><div class="page-title">LOCK TODAY</div><div class="muted small">Manual lock is available. (Midnight auto-lock will be enforced in backend service step.)</div><div style="height:8px"></div><div class="row stack-mobile"><div class="field" style="flex:1"><label>Note</label><input class="input" id="lock-note" placeholder="Day close note"></div><div style="display:flex;align-items:end"><button class="btn gold" id="btn-lock-today">LOCK TODAY</button></div></div></div>
    <div class="card"><div class="page-title">ARCHIVE</div><div class="table-wrap"><table><thead><tr><th>DATE</th><th>CASH</th><th>EXPENSE</th><th>NET</th><th>NOTE</th></tr></thead><tbody>${locks.length?locks.map(r=>`<tr><td>${esc(r.lock_date||'')}</td><td>${money(r.total_cash)}</td><td>${money(r.total_expense)}</td><td>${money(r.net_profit ?? r.net_total ?? 0)}</td><td>${esc(r.note||'')}</td></tr>`).join(''):'<tr><td colspan="5" class="muted">No locks yet.</td></tr>'}</tbody></table></div></div>`);
}

function bindRouteEvents(){
  $$('#screen-root [data-route]').forEach(el=>{ el.onclick = ()=> route(el.dataset.route, el.dataset.args ? JSON.parse(el.dataset.args):{}); });
  $$('.row-link[data-patient-id]').forEach(el=>{ el.onclick = (e)=>{ if(e.target.closest('button')) return; route('profile',{patientId: el.dataset.patientId}); }; });
  $$('.btn-pay[data-session]').forEach(btn=> btn.onclick = (e)=>{ e.stopPropagation(); openPay(JSON.parse(btn.dataset.session)); });
  $$('.btn[data-receipt]').forEach(btn=> btn.onclick = async (e)=>{ e.stopPropagation(); try{ await saveReceipt(JSON.parse(btn.dataset.receipt)); }catch(err){ toast(err.message||'Receipt failed'); } });
  $$('.btn[data-wa-receipt]').forEach(btn=> btn.onclick = async (e)=>{ e.stopPropagation(); try{ await whatsappReceipt(JSON.parse(btn.dataset.waReceipt)); }catch(err){ toast(err.message||'WhatsApp failed'); } });
  const search = $('#treated-search');
  if (search) { search.oninput = (e)=>{ state.search=e.target.value; render(); setTimeout(()=>{ const s=$('#treated-search'); if(s){ s.focus(); s.selectionStart=s.value.length; } }, 0); }; }
  const addExp = $('#btn-add-expense'); if(addExp) addExp.onclick = openAddExpense;
  const qa = $('#btn-queue-add'); if(qa) qa.onclick = openQueueAdd;
  $$('#screen-root [data-queue-status]').forEach(sel=> sel.onchange = async (e)=>{ try{ await apiData('queue.updateStatus',{id: e.target.dataset.queueStatus, status:e.target.value}); toast('Queue updated'); render(); }catch(err){ toast(err.message||'Update failed'); }});
  $$('#screen-root [data-appt-status]').forEach(sel=> sel.onchange = async (e)=>{ try{ await apiData('appointments.updateStatus',{id: e.target.dataset.apptStatus, status:e.target.value}); toast('Appointment updated'); render(); }catch(err){ toast(err.message||'Update failed'); }});
  const npSave = $('#np-save'); if(npSave) npSave.onclick = saveNewPatient;
  const cs = $('#btn-complete-session'); if(cs) cs.onclick = completeSession;
  const aq = $('#btn-add-queue'); if(aq) aq.onclick = addSelectedToQueue;
  const call=$('#btn-call'); if(call) call.onclick = ()=> openExternal(`tel:${(state.selectedPatient?.phone||'').replace(/[^0-9+]/g,'')}`);
  const wa=$('#btn-wa'); if(wa) wa.onclick = ()=> { const phone=(state.selectedPatient?.phone||'').replace(/\D/g,''); openExternal(`https://wa.me/${phone}`); };
  const g=$('#guide-search'); if(g) g.oninput=(e)=>{ state.args.q=e.target.value; render(); setTimeout(()=>{ const x=$('#guide-search'); if(x){x.focus(); x.selectionStart=x.value.length;} },0); };
  $$('#screen-root [data-protocol]').forEach(el=> el.onclick = ()=>{ state.selectedProtocol = state.protocols.find(p=>String(p.code)===el.dataset.protocol); render(); });
  const ej=$('#btn-export-json'); if(ej) ej.onclick = exportJson;
  const ee=$('#btn-export-encrypted'); if(ee) ee.onclick = exportEncrypted;
  const rb=$('#btn-restore'); if(rb) rb.onclick = restoreBackup;
  const lt=$('#btn-lock-today'); if(lt) lt.onclick = lockToday;
  const apptAdd = $('#btn-appt-add'); if(apptAdd) apptAdd.onclick = openAppointmentCreate;
  const ra = $('#btn-export-research-anon'); if(ra) ra.onclick = ()=>exportResearch(true);
  const rf = $('#btn-export-research-full'); if(rf) rf.onclick = ()=>exportResearch(false);
  const ad = $('#btn-discharge'); if(ad) ad.onclick = openDischarge;
  const ap = $('#btn-appt-for-patient'); if(ap) ap.onclick = openAppointmentCreate;
  $$('#btn-proto-edit').forEach(b=> b.onclick = openProtocolEditor);
  drawBodyScan();
  drawRushChart();
}

function drawBodyScan(){
  const c = $('#body-scan'); if(!c) return;
  const ctx=c.getContext('2d'); const w=c.width,h=c.height; ctx.clearRect(0,0,w,h);
  ctx.strokeStyle='rgba(51,246,255,.35)'; ctx.lineWidth=1.2; const cx=w/2;
  ctx.beginPath(); ctx.ellipse(cx,28,16,16,0,0,Math.PI*2); ctx.stroke();
  roundRect(ctx,cx-27,48,54,60,12); ctx.stroke();
  line(ctx,cx-27,55,cx-55,105); line(ctx,cx+27,55,cx+55,105); line(ctx,cx-12,108,cx-20,170); line(ctx,cx+12,108,cx+20,170);
  [[cx,78],[cx-55,105],[cx+55,105],[cx-16,140],[cx+16,140]].forEach(([x,y])=>{ ctx.fillStyle='rgba(51,246,255,.6)'; ctx.beginPath(); ctx.arc(x,y,3,0,Math.PI*2); ctx.fill(); });
  const area = ((state.selectedPatient?.diagnosis||'') + ' ' + (state.patientSessions?.[0]?.pain_area||'')).toLowerCase();
  let hx=cx,hy=86;
  if(area.includes('knee')) { hx=cx-18; hy=145; } else if(area.includes('shoulder')) { hx=cx+30; hy=58; } else if(area.includes('back')||area.includes('lumbar')) { hx=cx; hy=92; } else if(area.includes('neck')||area.includes('cervical')) { hx=cx; hy=48; }
  ctx.fillStyle='rgba(255,82,82,.18)'; ctx.beginPath(); ctx.arc(hx,hy,10,0,Math.PI*2); ctx.fill();
  ctx.fillStyle='rgba(255,82,82,.35)'; ctx.beginPath(); ctx.arc(hx,hy,6,0,Math.PI*2); ctx.fill();
  ctx.fillStyle='#ff5252'; ctx.beginPath(); ctx.arc(hx,hy,3,0,Math.PI*2); ctx.fill();
}
function line(ctx,x1,y1,x2,y2){ ctx.beginPath(); ctx.moveTo(x1,y1); ctx.lineTo(x2,y2); ctx.stroke(); }
function roundRect(ctx,x,y,w,h,r){ ctx.beginPath(); ctx.moveTo(x+r,y); ctx.arcTo(x+w,y,x+w,y+h,r); ctx.arcTo(x+w,y+h,x,y+h,r); ctx.arcTo(x,y+h,x,y,r); ctx.arcTo(x,y,x+w,y,r); ctx.closePath(); }

async function drawRushChart(){
  const c=$('#rush-chart'); if(!c) return;
  const rows = await apiData('rushBuckets.get',{}).catch(()=>[]);
  const buckets = {}; rows.forEach(r=>buckets[Number(r.hour)]=Number(r.count||0));
  const keys=[]; for(let h=8;h<=21;h++) keys.push(h);
  const maxV=Math.max(1,...keys.map(k=>buckets[k]||0));
  const ctx=c.getContext('2d'), w=c.width, h=c.height; ctx.clearRect(0,0,w,h);
  const padL=28,padB=20,padT=10,padR=10, iw=w-padL-padR, ih=h-padT-padB;
  ctx.strokeStyle='rgba(143,182,191,.3)'; line(ctx,padL,padT,padL,padT+ih); line(ctx,padL,padT+ih,padL+iw,padT+ih);
  ctx.beginPath();
  keys.forEach((k,i)=>{ const x=padL + (i/(keys.length-1))*iw; const v=buckets[k]||0; const y=padT+ih - (v/maxV)*ih; if(i===0) ctx.moveTo(x,y); else ctx.lineTo(x,y); });
  ctx.strokeStyle='#33f6ff'; ctx.lineWidth=1.8; ctx.stroke();
  keys.forEach((k,i)=>{ const x=padL + (i/(keys.length-1))*iw; const v=buckets[k]||0; const y=padT+ih - (v/maxV)*ih; ctx.fillStyle='#33f6ff'; ctx.beginPath(); ctx.arc(x,y,2.5,0,Math.PI*2); ctx.fill(); ctx.fillStyle='rgba(143,182,191,.8)'; ctx.font='9px sans-serif'; const label=(k>12?k-12:k)+(k>=12?'P':'A'); ctx.fillText(label,x-8,padT+ih+14); });
}

function openMenu(){
  const items = [
    {label:'Dashboard / Home', route:'dashboard'}, {label:"Today's Live Queue", route:'queue'}, {label:'125 Guide', route:'guide'},
    ...(canSeeProfit()?[{label:'Research & Analytics Lab', route:'research'},{label:'Financial Ledgers', route:'ledgers'},{label:'Audit Logs', route:'audit'}]:[]),
    ...(canSeeMoney()?[{label:'Outstanding Dues', route:'dues'}]:[]),
    ...(canSeeProfit()?[{label:'Cash Lock Archive', route:'cashLock'}]:[]),
    ...(state.role==='admin'||state.role==='receptionist'?[{label:'Appointments / Serial', route:'appointments'}]:[]),
    {label:'Backup (Encrypted)', action:'backup'}, {label:'Restore Backup', action:'restore'},
    {label:'Check App Update (Android OTA)', action:'otaApp'}, {label:'Update OTA Config', action:'otaConfig'},
    ...(state.role==='admin'?[{label:'Clear All Data (Fresh Start)', action:'clear'}]:[]),
    {label:'Logout / Switch Role', action:'role'}
  ];
  modal(`<h3>MENU</h3><div class="list">${items.map((it,idx)=>`<button class="btn block" data-menu-idx="${idx}" style="text-align:left">${esc(it.label)}</button>`).join('')}</div><div class="actions"><button class="btn" id="m-no">Close</button></div>`);
  $('#m-no').onclick=closeModal;
  $$('[data-menu-idx]').forEach(btn=>btn.onclick=async()=>{
    const it=items[Number(btn.dataset.menuIdx)]; closeModal();
    if(it.route) return route(it.route);
    if(it.action==='backup') return exportEncrypted();
    if(it.action==='restore') return restoreBackup();
    if(it.action==='otaApp') return checkUpdate();
    if(it.action==='otaConfig') return refreshOta();
    if(it.action==='role') { try{ await apiData('auth.logout',{});}catch(_){} try{AlsefaBridge.setToken('');}catch(_){} state.authed=false; state.role='guest'; localStorage.setItem('alsefa.role','guest'); return switchRole(true); }
    if(it.action==='clear') return clearAllData();
  });
}

function openLogin(force=false){ switchRole(force); }
function switchRole(force=false){
  const roles = (state.config?.roles||[{id:'admin',label:'ADMIN'},{id:'receptionist',label:'RECEPTIONIST'},{id:'therapist',label:'THERAPIST'}]);
  modal(`<h3>LOGIN</h3><div class="muted small">Enter your role PIN to continue.</div><div style="height:8px"></div><div class="field"><label>Role</label><select class="input" id="role-sel">${roles.map(r=>`<option value="${esc(r.id)}" ${r.id===state.role?'selected':''}>${esc(r.label||r.id.toUpperCase())}</option>`).join('')}</select></div><div style="height:8px"></div><div class="field"><label>PIN</label><input class="input" id="role-pin" type="password" inputmode="numeric" placeholder="Enter PIN"></div><div id="role-err" class="small danger-text"></div><div class="actions">${force?'':'<button class="btn" id="m-no">Cancel</button>'}<button class="btn gold" id="m-yes">LOGIN</button></div>`);
  if(!force) $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    const role=$('#role-sel').value; const pin=$('#role-pin').value.trim();
    try{
      const session = await apiData('auth.login',{role,pin});
      AlsefaBridge.setToken(session.token || '');
      state.role = session.role || role; state.authed = true; localStorage.setItem('alsefa.role', state.role);
      closeModal(); toast(`Role: ${state.role}`); await loadProtocols(); await render();
    }catch(e){ $('#role-err').textContent = (e && e.message) ? e.message : 'Incorrect PIN'; }
  };
}

function openAddExpense(){
  modal(`<h3>+ ADD EXPENSE</h3><div class="field"><label>Title</label><input class="input" id="ex-title"></div><div style="height:8px"></div><div class="field"><label>Category</label><input class="input" id="ex-cat" value="General"></div><div style="height:8px"></div><div class="field"><label>Amount</label><input class="input" id="ex-amt" type="number"></div><div style="height:8px"></div><div class="field"><label>Notes</label><textarea class="input" id="ex-notes"></textarea></div><div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn gold" id="m-yes">SAVE</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    const title=$('#ex-title').value.trim(); const amount=Number($('#ex-amt').value||0);
    if(!title || amount<=0){ toast('Title and amount required'); return; }
    try{ await apiData('expenses.add',{title, category:$('#ex-cat').value.trim()||'General', amount, notes:$('#ex-notes').value.trim()}); closeModal(); toast('Expense saved'); render(); }catch(e){ toast(e.message||'Save failed'); }
  };
}

function openPay(row){
  const due = Number(row.due_amount||row.due||0);
  modal(`<h3>COLLECT PAYMENT • ${esc(row.patient_code||'')}</h3><div class="muted">${esc(row.patient_name||'')} • Due ${money(due)}</div><div style="height:10px"></div><div class="field"><label>Amount</label><input class="input" id="pay-amt" type="number" value="${Math.round(due)}"></div><div style="height:8px"></div><div class="field"><label>Discount</label><input class="input" id="pay-disc" type="number" value="0"></div><div style="height:8px"></div><div class="field"><label>Method</label><select class="input" id="pay-method"><option value="cash">Cash</option><option value="bkash">bKash</option><option value="nagad">Nagad</option><option value="card">Card</option><option value="other">Other</option></select></div><div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn gold" id="m-yes">COLLECT</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    try{ await apiData('sessions.collectDue',{sessionId: row.id, amount:Number($('#pay-amt').value||0), discount:Number($('#pay-disc').value||0), method:$('#pay-method').value}); closeModal(); toast('Payment collected'); if(state.selectedPatient) state.patientSessions = await apiData('sessions.forPatient',{patientId:state.selectedPatient.id}).catch(()=>state.patientSessions); render(); }
    catch(e){ toast(e.message||'Payment failed'); }
  };
}

async function openQueueAdd(){
  const list = await apiData('patients.list',{q:''}).catch(()=>[]);
  modal(`<h3>ADD EXISTING PATIENT</h3><div class="field"><label>Search</label><input class="input" id="qa-search" placeholder="Name / code / phone"></div><div style="height:8px"></div><div class="list" id="qa-list" style="max-height:50vh;overflow:auto">${queuePatientOptions(list)}</div><div class="actions"><button class="btn" id="m-no">Close</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#qa-search').oninput = async (e)=>{ const rows = await apiData('patients.list',{q:e.target.value}).catch(()=>[]); $('#qa-list').innerHTML=queuePatientOptions(rows); bindQueueAdd(); };
  bindQueueAdd();
}
function queuePatientOptions(list){ return list.slice(0,60).map(p=>`<button class="btn block" data-qa="${esc(p.id)}" style="text-align:left">${esc(p.patient_code||'')} • ${esc(p.name||'')} <span class="muted">${esc(p.phone||'')}</span></button>`).join('') || '<div class="muted">No patients found.</div>'; }
function bindQueueAdd(){ $$('[data-qa]').forEach(btn=>btn.onclick=async()=>{ try{ await apiData('queue.add',{patientId:btn.dataset.qa}); closeModal(); toast('Added to queue'); render(); }catch(e){ toast(e.message||'Failed'); } }); }

async function saveNewPatient(){
  const payload = { name:$('#np-name').value.trim(), age:Number($('#np-age').value||0), gender:$('#np-gender').value, phone:$('#np-phone').value.trim(), address:$('#np-address').value.trim(), diagnosis:$('#np-diagnosis').value.trim(), protocolCode:$('#np-protocol').value, notes:$('#np-notes').value.trim() };
  if(!payload.name || !payload.phone){ toast('Name and phone required'); return; }
  try{
    const p = await apiData('patients.create', payload);
    modal(`<h3>PATIENT SAVED SUCCESSFULLY</h3><div class="muted">${esc(p.patient_code||'')} • ${esc(p.name||'')}<br>Profile is ready.</div><div class="actions"><button class="btn" id="m-no">Close</button><button class="btn gold" id="m-yes">OPEN PATIENT PROFILE</button></div>`);
    $('#m-no').onclick=()=>{ closeModal(); route('dashboard'); };
    $('#m-yes').onclick=()=>{ closeModal(); state.selectedPatient=p; route('profile',{patientId:p.id}); };
  }catch(e){ toast(e.message||'Save failed'); }
}

async function completeSession(){
  const p = state.selectedPatient; if(!p) return;
  try{
    const row = await apiData('sessions.complete',{ patientId:p.id, protocolCode:p.protocol_code||'', vas:Number($('#s-vas').value||0), recovery:Number($('#s-rec').value||0), painArea:$('#s-area').value.trim(), notes:$('#s-notes').value.trim(), bill:Number($('#s-bill').value||0), paid:Number($('#s-paid').value||0), discount:Number($('#s-discount').value||0), paymentMethod: ($('#s-method')?.value||'cash'), therapist: state.role });
    toast('Session completed');
    state.patientSessions = await apiData('sessions.forPatient',{patientId:p.id}).catch(()=>[]);
    await render();
    if(row && confirm('Save/share receipt now?')){ try{ await saveReceipt(row); }catch(_){ } }
  }catch(e){ toast(e.message||'Failed'); }
}
async function addSelectedToQueue(){
  const p = state.selectedPatient; if(!p) return;
  try{ await apiData('queue.add',{patientId:p.id}); toast('Added to queue'); render(); }catch(e){ toast(e.message||'Failed'); }
}

async function renderAppointments(){
  const rows = await apiData('appointments.list',{}).catch(()=>[]);
  return page('Appointments / Serial', `
    <div class="row" style="justify-content:space-between;align-items:center"><div class="muted small">Schedule and track appointments (admin/receptionist).</div>${(state.role==='admin'||state.role==='receptionist')?'<button class="btn gold" id="btn-appt-add">+ NEW APPOINTMENT</button>':''}</div>
    <div class="card"><div class="table-wrap"><table><thead><tr><th>DATE/TIME</th><th>PATIENT</th><th>REASON</th><th>STATUS</th></tr></thead><tbody>${rows.length?rows.map(r=>`<tr><td>${esc(r.appointment_date||'')}<div class="kv">${esc(r.appointment_time||'')}</div></td><td style="font-weight:800">${esc(r.patient_code||'')} • ${esc(r.patient_name||'')}</td><td>${esc(r.reason||'-')}</td><td>${(state.role==='admin'||state.role==='receptionist')?`<select class="input" data-appt-status="${esc(r.id)}"><option value="scheduled" ${(r.status||'')==='scheduled'?'selected':''}>scheduled</option><option value="arrived" ${(r.status||'')==='arrived'?'selected':''}>arrived</option><option value="completed" ${(r.status||'')==='completed'?'selected':''}>completed</option><option value="cancelled" ${(r.status||'')==='cancelled'?'selected':''}>cancelled</option></select>`:`<span class="pill">${esc(r.status||'')}</span>`}</td></tr>`).join(''):'<tr><td colspan="4" class="muted">No appointments.</td></tr>'}</tbody></table></div></div>`, 'var(--gold)');
}

async function renderAudit(){
  const rows = await apiData('audit.list',{limit:200}).catch(()=>[]);
  return page('Audit Logs', `
    <div class="card"><div class="muted small">Admin-only audit trail for login, billing, exports, appointments, discharge.</div></div>
    <div class="card"><div class="table-wrap"><table><thead><tr><th>TIME</th><th>ROLE</th><th>ACTION</th><th>ENTITY</th><th>DETAILS</th></tr></thead><tbody>${rows.length?rows.map(r=>`<tr><td>${esc(r.at||'')}</td><td>${esc(r.role||'')}</td><td style="font-weight:800">${esc(r.action||'')}</td><td>${esc((r.entity||'')+' '+(r.entity_id||''))}</td><td class="kv">${esc(typeof r.details==='string'?r.details:JSON.stringify(r.details||{}))}</td></tr>`).join(''):'<tr><td colspan="5" class="muted">No audit logs.</td></tr>'}</tbody></table></div></div>`, 'var(--amber)');
}

async function openAppointmentCreate(){
  const patients = await apiData('patients.list',{q:''}).catch(()=>[]);
  const presetPid = state.selectedPatient?.id || '';
  modal(`<h3>+ NEW APPOINTMENT</h3>
    <div class="field"><label>Patient</label><select class="input" id="ap-patient">${patients.map(p=>`<option value="${esc(p.id)}" ${p.id===presetPid?'selected':''}>${esc(p.patient_code||'')} • ${esc(p.name||'')}</option>`).join('')}</select></div>
    <div style="height:8px"></div><div class="row stack-mobile"><div class="field" style="flex:1"><label>Date</label><input class="input" id="ap-date" type="date" value="${today()}"></div><div class="field" style="flex:1"><label>Time</label><input class="input" id="ap-time" placeholder="10:30 AM" value="${timeNow()}"></div></div>
    <div style="height:8px"></div><div class="field"><label>Reason</label><input class="input" id="ap-reason" placeholder="Follow-up / assessment"></div>
    <div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn gold" id="m-yes">SAVE</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    try{
      await apiData('appointments.create',{patientId:$('#ap-patient').value, date:$('#ap-date').value, time:$('#ap-time').value.trim(), reason:$('#ap-reason').value.trim()});
      closeModal(); toast('Appointment saved'); render();
    }catch(e){ toast(e.message||'Save failed'); }
  };
}

async function openDischarge(){
  const p = state.selectedPatient; if(!p) return;
  modal(`<h3>DISCHARGE PATIENT</h3><div class="muted">${esc(p.patient_code||'')} • ${esc(p.name||'')}</div><div style="height:8px"></div><div class="field"><label>Reason / summary</label><textarea class="input" id="dc-reason" placeholder="Treatment completed / referred / stopped"></textarea></div><div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn danger" id="m-yes">DISCHARGE</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    try{ await apiData('patients.discharge',{patientId:p.id, reason:$('#dc-reason').value.trim()}); closeModal(); toast('Patient discharged'); route('dashboard'); }
    catch(e){ toast(e.message||'Discharge failed'); }
  };
}

async function exportResearch(anonymized){
  try{
    const format = ($('#rs-format')?.value || 'json');
    const fromDate = ($('#rs-from')?.value || '');
    const toDate = ($('#rs-to')?.value || '');
    let confirm = true;
    if(!anonymized){
      const typed = prompt('Type EXPORT FULL to confirm identifiable export:');
      confirm = typed === 'EXPORT FULL';
      if(!confirm){ toast('Full export cancelled'); return; }
    }
    const res = await apiData('research.export',{anonymized, format, fromDate, toDate, confirm});
    const name = `alsefa-research-${anonymized?'anon':'full'}-${today()}.${format==='csv'?'csv':'json'}`;
    const s = await apiStorage('saveTextDialog',{name, text: res.text || JSON.stringify(res.payload||res, null, 2)});
    if(s && s.ok===false) throw new Error('Save cancelled');
    toast('Research export ready');
  }catch(e){ toast(e.message||'Export failed'); }
}

async function openProtocolEditor(){
  if(state.role!=='admin'){ toast('Admin only'); return; }
  const p = state.selectedProtocol || {code:'',name_en:'',name_bn:'',region:'',indications:[],contraindications:[],steps:[],home_advice:[],tags:[]};
  modal(`<h3>ADD / EDIT CUSTOM PROTOCOL</h3>
    <div class="row stack-mobile"><div class="field" style="flex:1"><label>Code</label><input class="input" id="pr-code" value="${esc(p.code||'')}"></div><div class="field" style="flex:2"><label>Name (EN)</label><input class="input" id="pr-en" value="${esc(p.name_en||'')}"></div></div>
    <div style="height:8px"></div><div class="row stack-mobile"><div class="field" style="flex:1"><label>Name (BN)</label><input class="input" id="pr-bn" value="${esc(p.name_bn||'')}"></div><div class="field" style="flex:1"><label>Region</label><input class="input" id="pr-region" value="${esc(p.region||'')}"></div></div>
    <div style="height:8px"></div><div class="field"><label>Steps (one per line)</label><textarea class="input" id="pr-steps">${esc((p.steps||[]).join('\n'))}</textarea></div>
    <div style="height:8px"></div><div class="field"><label>Indications (comma separated)</label><input class="input" id="pr-ind" value="${esc((p.indications||[]).join(', '))}"></div>
    <div style="height:8px"></div><div class="field"><label>Contraindications (comma separated)</label><input class="input" id="pr-contra" value="${esc((p.contraindications||[]).join(', '))}"></div>
    <div style="height:8px"></div><div class="field"><label>Home advice (comma separated)</label><input class="input" id="pr-adv" value="${esc((p.home_advice||[]).join(', '))}"></div>
    <div class="actions"><button class="btn" id="m-no">Cancel</button><button class="btn gold" id="m-yes">SAVE</button></div>`);
  $('#m-no').onclick=closeModal;
  $('#m-yes').onclick=async()=>{
    const payload={code:$('#pr-code').value.trim(), name_en:$('#pr-en').value.trim(), name_bn:$('#pr-bn').value.trim(), region:$('#pr-region').value.trim(),
      steps:$('#pr-steps').value.split(/\n+/).map(s=>s.trim()).filter(Boolean),
      indications:$('#pr-ind').value.split(',').map(s=>s.trim()).filter(Boolean),
      contraindications:$('#pr-contra').value.split(',').map(s=>s.trim()).filter(Boolean),
      home_advice:$('#pr-adv').value.split(',').map(s=>s.trim()).filter(Boolean), tags:[]};
    if(!payload.code || !payload.name_en){ toast('Code and name required'); return; }
    try{ await apiData('protocols.save', payload); closeModal(); toast('Protocol saved'); await loadProtocols(); render(); }catch(e){ toast(e.message||'Save failed'); }
  };
}

async function exportJson(){
  try{ const payload = await apiData('backup.exportPlain',{}); const text = JSON.stringify(payload, null, 2); const r = await apiStorage('saveTextDialog',{name:`alsefa-backup-${today()}.json`, text}); if(r && r.ok===false) throw new Error('Save cancelled'); toast('Backup exported'); }
  catch(e){ toast(e.message||'Export failed'); }
}
async function exportEncrypted(){
  try{ const r = await apiData('backup.export', {password:'aspcenter'}); const s = await apiStorage('saveTextDialog',{name:`alsefa-backup-${today()}.alsefa`, text:r.text||''}); if(s && s.ok===false) throw new Error('Save cancelled'); toast('Encrypted backup exported'); }
  catch(e){ toast(e.message||'Backup failed'); }
}
async function restoreBackup(){
  try{
    const picked = await apiStorage('pickFile',{});
    if(!picked || picked.cancelled) return;
    const text = picked.text || '';
    let restored = 0;
    if(text.trim().startsWith('{')) { const payload=JSON.parse(text); const r = await apiData('backup.restorePlain',{payload}); restored=r.restored||0; }
    else { const r = await apiData('backup.restoreEncrypted',{text, password:'aspcenter'}); restored=r.restored||0; }
    closeModal(); toast(`Restored ${restored} records`); render();
  }catch(e){ toast(e.message||'Restore failed'); }
}

async function lockToday(){
  try{ const s=state.summary||{}; await apiData('cashLock.lock',{cash:Number(s.cash||0), expense:Number(s.expense||0), net:Number(s.net||0), note:$('#lock-note').value.trim()}); toast('Day locked'); render(); }catch(e){ toast(e.message||'Lock failed'); }
}

async function clearAllData(){
  if(state.role!=='admin'){ toast('Admin only'); return; }
  const typed = prompt('Type CLEAR ALL to delete all patients, sessions, queue, expenses, appointments and locks:');
  if(typed !== 'CLEAR ALL'){ toast('Cancelled'); return; }
  try{
    await apiData('db.clearAll',{confirm:true});
    toast('All data cleared');
    state.selectedPatient=null; state.patientSessions=[]; state.search='';
    await render();
  }catch(e){ toast(e.message||'Clear failed'); }
}

async function checkUpdate(){
  try{ const info = await apiSystem('update.check',{}); modal(`<h3>APP UPDATE</h3><div class="muted">Current: ${esc(String(info.currentCode||''))}<br>Latest: ${esc(String(info.latestTag||info.latestCode||''))}<br>Status: ${info.available?'Update available':'Up to date'}${info.error?`<br>Error: ${esc(info.error)}`:''}</div><div class="actions"><button class="btn" id="m-no">Close</button>${info.available?'<button class="btn gold" id="m-yes">Download & Install</button>':''}</div>`); $('#m-no').onclick=closeModal; const yes=$('#m-yes'); if(yes) yes.onclick=async()=>{ yes.disabled=true; yes.textContent='...'; const r=await apiSystem('update.install',{}); toast(r.status||'Done'); closeModal(); }; }
  catch(e){ toast(e.message||'Update check failed'); }
}
async function refreshOta(){
  try{
    await apiData('config.get',{forceRefresh:true});
    const ui = await apiSystem('ota.refreshUi',{forceRefresh:true}).catch(()=>null);
    if (ui && ui.ok) { toast('OTA config + UI refreshed'); setTimeout(()=>window.location.reload(), 500); return; }
    toast('OTA config refreshed');
    render();
  }catch(e){ toast(e.message||'Refresh failed'); }
}

async function openExternal(url){ if(!url) return; try{ await apiNav('openExternal',{url}); }catch(e){ window.open(url,'_blank'); } }

window.addEventListener('load', boot);
