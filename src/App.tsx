import { useEffect, useState } from 'react';
import { supabase } from './lib/supabase';
import { LayoutDashboard, Users, CreditCard, ReceiptText, CalendarClock, Building2, Landmark, ChartNoAxesCombined, Settings, LogOut, Search, Bell, Plus, ArrowUpRight, ShieldCheck, FileText, Download } from 'lucide-react';

type Page = 'Dashboard'|'Customers'|'Cards'|'Transactions'|'Renewals & Due Dates'|'Consent Forms'|'Companies'|'Banks'|'Reports'|'Settings';
const nav: {name:Page; icon: any}[] = [
  {name:'Dashboard',icon:LayoutDashboard},{name:'Customers',icon:Users},{name:'Cards',icon:CreditCard},
  {name:'Transactions',icon:ReceiptText},{name:'Renewals & Due Dates',icon:CalendarClock},{name:'Consent Forms',icon:FileText},
  {name:'Companies',icon:Building2},{name:'Banks',icon:Landmark},{name:'Reports',icon:ChartNoAxesCombined},{name:'Settings',icon:Settings}
];

export default function App() {
  const [session,setSession] = useState<any>(null);
  const [email,setEmail] = useState('');
  const [password,setPassword] = useState('');
  const [page,setPage] = useState<Page>('Dashboard');
  const [error,setError] = useState('');
  const [loading,setLoading] = useState(true);

  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    supabase.auth.getSession().then(({data}) => setSession(data.session));
    const {data:{subscription}} = supabase.auth.onAuthStateChange((_event,next) => setSession(next));
    setLoading(false);
    return () => subscription.unsubscribe();
  },[]);

  async function signIn(e: React.FormEvent) {
    e.preventDefault(); setError('');
    if (!supabase) { setError('Add Supabase URL and publishable key to your .env file.'); return; }
    const {data,error} = await supabase.auth.signInWithPassword({email,password});
    if (error) { setError(error.message); return; }
    if (data.user?.app_metadata?.role !== 'admin') {
      await supabase.auth.signOut();
      setError('This account is not authorized as an administrator.');
    }
  }
  async function signOut() { await supabase?.auth.signOut(); }

  if (loading) return <div className="center">Loading Hakimi...</div>;
  if (!session) return <main className="login-wrap"><form className="login-card" onSubmit={signIn}>
    <div className="brand-mark">H</div><div className="eyebrow">HAKIMI</div><h1>Credit Card Management</h1>
    <p className="muted">Secure administrator access</p>
    <label>Admin email</label><input type="email" value={email} onChange={e=>setEmail(e.target.value)} required placeholder="admin@example.com"/>
    <label>Password</label><input type="password" value={password} onChange={e=>setPassword(e.target.value)} required placeholder="Enter password"/>
    {error && <div className="error">{error}</div>}
    <button className="primary full">Sign in securely</button>
    <p className="tiny"><ShieldCheck size={14}/> Admin-only access · INR · Asia/Kolkata</p>
  </form></main>;

  if (session.user?.app_metadata?.role !== 'admin') return <div className="center">Checking administrator permissions…</div>;

  return <div className="shell">
    <aside className="sidebar"><div className="brand"><div className="brand-mark small">H</div><div><b>HAKIMI</b><small>CREDIT CARD</small></div></div>
      <div className="nav-label">WORKSPACE</div>{nav.map(item=>{const Icon=item.icon;return <button key={item.name} className={'nav-item '+(page===item.name?'active':'')} onClick={()=>setPage(item.name)}><Icon size={18}/>{item.name}</button>})}
      <div className="sidebar-bottom"><div className="admin-pill"><ShieldCheck size={17}/><span>Administrator</span></div><button className="nav-item" onClick={signOut}><LogOut size={18}/>Sign out</button></div>
    </aside>
    <main className="main"><header className="topbar"><div><div className="eyebrow">HAKIMI / WORKSPACE</div><h2>{page}</h2></div><div className="top-actions"><div className="search"><Search size={16}/><input placeholder="Search customers, transactions..."/></div><button className="icon-btn" title="Notifications"><Bell size={19}/></button><div className="avatar">A</div></div></header>
      {page==='Dashboard' ? <Dashboard/> : page==='Reports' ? <Reports/> : page==='Consent Forms' ? <ConsentForms/> : <section className="panel"><div className="panel-head"><div><h3>{page}</h3><p className="muted">This module is scaffolded and ready for its next implementation step.</p></div><button className="primary"><Plus size={16}/> Add {page==='Customers'?'Customer':page==='Transactions'?'Transaction':page==='Cards'?'Card':'Record'}</button></div><div className="empty"><div className="empty-icon"><ReceiptText/></div><h3>{page} module</h3><p>Connect this screen to the secured Supabase tables after applying the migration.</p></div></section>}
      <footer>© {new Date().getFullYear()} Hakimi Credit Card Management <span>All amounts in INR (₹)</span></footer>
    </main>
  </div>;
}

function Dashboard(){
 const stats=[['Today’s Transactions','0','No entries yet'],['Transaction Volume','₹0.00','Today'],['Net Profit','₹0.00','Today'],['Pending Settlements','₹0.00','Awaiting reconciliation']];
 return <><section className="welcome"><div><div className="eyebrow gold">BUSINESS OVERVIEW</div><h1>Good day. Here’s your business at a glance.</h1><p>Track customers, transactions, settlements and upcoming reminders.</p></div><button className="primary"><Plus size={17}/> New transaction</button></section>
 <section className="stats">{stats.map(([label,value,sub])=><div className="stat" key={label}><span>{label}</span><strong>{value}</strong><small>{sub}</small></div>)}</section>
 <section className="grid-two"><div className="panel"><div className="panel-head"><div><h3>Upcoming reminders</h3><p className="muted">Renewals and card bill due dates</p></div><button className="text-btn">View calendar <ArrowUpRight size={15}/></button></div><div className="empty compact"><CalendarClock size={25}/><p>No reminders due. Upcoming reminders will appear here.</p></div></div>
 <div className="panel"><div className="panel-head"><div><h3>Quick actions</h3><p className="muted">Common business tasks</p></div></div><div className="quick"><button><Users/>Add customer</button><button><CreditCard/>Add card</button><button><ReceiptText/>New transaction</button><button><CalendarClock/>Schedule reminder</button></div></div></section>
 <section className="panel"><div className="panel-head"><div><h3>Recent transactions</h3><p className="muted">Latest recorded business activity</p></div><button className="text-btn">View all <ArrowUpRight size={15}/></button></div><div className="table-empty">No transactions recorded yet.</div></section></>;
}


function Reports(){
 const [from,setFrom]=useState(new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Kolkata'}));
 const [to,setTo]=useState(new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Kolkata'}));
 const [type,setType]=useState('');
 const [method,setMethod]=useState('');
 const [status,setStatus]=useState('');
 const [groupBy,setGroupBy]=useState('day');
 const [trend,setTrend]=useState<any[]>([]);
 const [cardStats,setCardStats]=useState<any[]>([]);
 const [bank,setBank]=useState('');
 const [card,setCard]=useState('');
 const [company,setCompany]=useState('');
 const [banks,setBanks]=useState<any[]>([]);
 const [cards,setCards]=useState<any[]>([]);
 const [companies,setCompanies]=useState<any[]>([]);
 const [report,setReport]=useState<any>(null);
 const [error,setError]=useState('');
 const [busy,setBusy]=useState(false);

 useEffect(()=>{ if(!supabase)return;
   Promise.all([
    supabase.from('banks').select('id,bank_name').eq('is_active',true).order('bank_name'),
    supabase.from('customer_cards').select('id,last_four,bank_id,card_holder_name').order('created_at',{ascending:false}),
    supabase.from('processing_companies').select('id,company_name').eq('is_active',true).order('company_name')
   ]).then(([b,c,co])=>{setBanks(b.data||[]);setCards(c.data||[]);setCompanies(co.data||[]);});
 },[]);
 async function runReport(){
   if(!supabase)return;
   setBusy(true);setError('');
   const {data,error}=await supabase.rpc('get_business_report',{
     p_from:from,p_to:to,p_bank_id:bank||null,p_card_id:card||null,
     p_company_id:company||null,p_transaction_type:type||null,
     p_processing_method:method||null,p_transaction_status:status||null
   });
   if(error)setError(error.message);else setReport(data?.[0]||null);
   const {data:trendData,error:trendError}=await supabase.rpc('get_business_report_trend',{
     p_from:from,p_to:to,p_group_by:groupBy,p_bank_id:bank||null,p_card_id:card||null,
     p_company_id:company||null,p_transaction_type:type||null,
     p_processing_method:method||null,p_transaction_status:status||null
   });
   if(trendError)setError(trendError.message);else setTrend(trendData||[]);
   const {data:cardData,error:cardError}=await supabase.rpc('get_card_performance_report',{
     p_from:from,p_to:to,p_bank_id:bank||null,p_company_id:company||null
   });
   if(cardError)setError(cardError.message);else setCardStats(cardData||[]);
   setBusy(false);
 }
 function quick(v:string){
   const now=new Date();
   const fmt=(d:Date)=>new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Kolkata',year:'numeric',month:'2-digit',day:'2-digit'}).format(d);
   const today=fmt(now);let a=new Date(now);
   if(v==='today'){setFrom(today);setTo(today);}
   if(v==='week'){a.setDate(a.getDate()-6);setFrom(fmt(a));setTo(today);}
   if(v==='month'){a.setDate(1);setFrom(fmt(a));setTo(today);}
   if(v==='year'){a.setMonth(0,1);setFrom(fmt(a));setTo(today);}
 }
 const downloadCsv=(filename:string, rows:any[][])=>{
   const csv=rows.map(row=>row.map(value=>`"${String(value??'').replace(/"/g,'""')}"`).join(',')).join('\r\n');
   const blob=new Blob(['\ufeff'+csv],{type:'text/csv;charset=utf-8;'});
   const url=URL.createObjectURL(blob);const a=document.createElement('a');
   a.href=url;a.download=filename;a.click();URL.revokeObjectURL(url);
 };
 const money=(v:any)=>'₹'+Number(v||0).toLocaleString('en-IN',{minimumFractionDigits:2,maximumFractionDigits:2});
 const fields=[['Total Transactions',report?.total_transactions??'—'],['Successful Transactions',report?.successful_transactions??'—'],['Failed Transactions',report?.failed_transactions??'—'],['Transaction Volume',report?money(report.transaction_volume):'—'],['Customer Charges',report?money(report.customer_charges):'—'],['Commission Earned',report?money(report.commission_income):'—'],['Processing Fees',report?money(report.processing_fees):'—'],['Other Costs',report?money(report.other_costs):'—'],['Tax Expense',report?money(report.tax_expense):'—'],['Net Profit',report?money(report.net_profit):'—'],['Pending Settlement Count',report?.pending_settlement_count??'—'],['Pending Settlement Volume',report?money(report.pending_settlement_amount):'—']];
 return <div className="report-page">
  <section className="panel">
   <div className="panel-head"><div><h3>Advanced Reports & Analytics</h3><p className="muted">Filter business activity by date, bank, card, company and transaction status.</p></div><button className="primary" onClick={runReport} disabled={busy}><ChartNoAxesCombined size={16}/>{busy?'Generating…':'Generate Report'}</button></div>
   <div className="report-quick">
    <button onClick={()=>quick('today')}>Today</button><button onClick={()=>quick('week')}>Last 7 Days</button><button onClick={()=>quick('month')}>This Month</button><button onClick={()=>quick('year')}>This Year</button>
   </div>
   <div className="filters">
    <label>From date<input type="date" value={from} onChange={e=>setFrom(e.target.value)}/></label>
    <label>To date<input type="date" value={to} onChange={e=>setTo(e.target.value)}/></label>
    <label>Bank<select value={bank} onChange={e=>setBank(e.target.value)}><option value="">All banks</option>{banks.map(x=><option key={x.id} value={x.id}>{x.bank_name}</option>)}</select></label>
    <label>Card<select value={card} onChange={e=>setCard(e.target.value)}><option value="">All cards</option>{cards.map(x=><option key={x.id} value={x.id}>{x.card_holder_name||'Card'} •••• {x.last_four||'----'}</option>)}</select></label>
    <label>Company<select value={company} onChange={e=>setCompany(e.target.value)}><option value="">All companies</option>{companies.map(x=><option key={x.id} value={x.id}>{x.company_name}</option>)}</select></label>
    <label>Transaction type<select value={type} onChange={e=>setType(e.target.value)}><option value="">All types</option><option value="cash_withdrawal">Cash withdrawal</option><option value="bank_transfer">Bank transfer</option><option value="bill_payment">Bill payment</option><option value="renewal">Renewal</option><option value="charges_only">Charges only</option><option value="other">Other</option></select></label>
    <label>Method<select value={method} onChange={e=>setMethod(e.target.value)}><option value="">All methods</option><option value="swipe">Swipe</option><option value="qr">QR</option><option value="otp_authorized">OTP-based (authorized)</option><option value="other">Other</option></select></label>
    <label>Group report by<select value={groupBy} onChange={e=>setGroupBy(e.target.value)}><option value="day">Daily</option><option value="week">Weekly</option><option value="month">Monthly</option></select></label>
    <label>Status<select value={status} onChange={e=>setStatus(e.target.value)}><option value="">All statuses</option><option value="successful">Successful</option><option value="pending">Pending</option><option value="processing">Processing</option><option value="failed">Failed</option><option value="reversed">Reversed</option><option value="refunded">Refunded</option></select></label>
   </div>
   {error&&<div className="error">{error}</div>}
  </section>
  <section className="report-grid">{fields.map(([label,value])=><div className="stat" key={String(label)}><span>{label}</span><strong>{value}</strong></div>)}</section>
  <section className="panel"><div className="panel-head"><div><h3>Report details</h3><p className="muted">The totals above are calculated from the selected filters.</p></div><div className="export-actions"><button className="text-btn" onClick={()=>downloadCsv('hakimi-date-wise-report.csv',[['Period','Transactions','Volume','Customer Charges','Commission','Net Profit'],...trend.map(r=>[r.period_start,r.total_transactions,r.transaction_volume,r.customer_charges,r.commission_income,r.net_profit])])}><Download size={15}/> Export Date-wise CSV</button><button className="text-btn" onClick={()=>downloadCsv('hakimi-card-wise-report.csv',[['Bank','Card Holder','Last Four','Transactions','Volume','Charges','Commission','Profit'],...cardStats.map(r=>[r.bank_name,r.card_holder_name,r.last_four,r.total_transactions,r.transaction_volume,r.customer_charges,r.commission_income,r.net_profit])])}><Download size={15}/> Export Card CSV</button><button className="text-btn" onClick={()=>window.print()}>Print / Save PDF</button></div></div><div className="table-wrap"><table className="report-table"><thead><tr><th>Period</th><th>Transactions</th><th>Volume</th><th>Customer Charges</th><th>Commission</th><th>Net Profit</th></tr></thead><tbody>{trend.map((r,i)=><tr key={i}><td>{r.period_start}</td><td>{r.total_transactions}</td><td>{money(r.transaction_volume)}</td><td>{money(r.customer_charges)}</td><td>{money(r.commission_income)}</td><td>{money(r.net_profit)}</td></tr>)}{trend.length===0&&<tr><td colSpan={6} className="muted">Generate a report to view the date-wise breakdown.</td></tr>}</tbody></table></div><h3 className="subheading">Card-wise performance</h3><div className="table-wrap"><table className="report-table"><thead><tr><th>Bank</th><th>Card Holder</th><th>Last 4</th><th>Transactions</th><th>Volume</th><th>Charges</th><th>Commission</th><th>Profit</th></tr></thead><tbody>{cardStats.map((r,i)=><tr key={i}><td>{r.bank_name||'—'}</td><td>{r.card_holder_name||'—'}</td><td>•••• {r.last_four||'----'}</td><td>{r.total_transactions}</td><td>{money(r.transaction_volume)}</td><td>{money(r.customer_charges)}</td><td>{money(r.commission_income)}</td><td>{money(r.net_profit)}</td></tr>)}{cardStats.length===0&&<tr><td colSpan={8} className="muted">No card transactions in this date range.</td></tr>}</tbody></table></div><p className="muted report-note">Select a bank or company to narrow this card comparison. Print / Save PDF exports the displayed report.</p></section>
 </div>;
}


function ConsentForms(){
 const [customers,setCustomers]=useState<any[]>([]);
 const [customerId,setCustomerId]=useState('');
 const [transactionType,setTransactionType]=useState('bank_transfer');
 const [bank,setBank]=useState('');
 const [lastFour,setLastFour]=useState('');
 const [amount,setAmount]=useState('');
 const [percent,setPercent]=useState('');
 const [charge,setCharge]=useState('');
 const [renewalCharges,setRenewalCharges]=useState('');
 const [documentType,setDocumentType]=useState('');
 const [documentNumber,setDocumentNumber]=useState('');
 const [consent,setConsent]=useState(false);
 const [identityConsent,setIdentityConsent]=useState(false);
 const [consentedBy,setConsentedBy]=useState('');
 const [message,setMessage]=useState('');
 const [saved,setSaved]=useState<any>(null);
 useEffect(()=>{supabase?.from('customers').select('id,full_name,mobile').eq('customer_status','active').order('full_name').then(({data})=>setCustomers(data||[]));},[]);
 const isRenewal=transactionType==='renewal';
 async function save(){
  setMessage('');setSaved(null);
  if(!supabase||!customerId||!consent){setMessage('Select a customer and record customer consent first.');return;}\n  if(documentNumber && !identityConsent){setMessage('Separate consent is required to collect the identity document number.');return;}
  if(documentNumber && documentNumber.replace(/\s/g,'').length<4){setMessage('Check the selected document number.');return;}
  const customer=customers.find(c=>c.id===customerId);
  const payload={
   customer_id:customerId,customer_name_snapshot:customer.full_name,mobile_snapshot:customer.mobile,
   bank_name_snapshot:bank||null,card_last_four:lastFour||null,transaction_type:transactionType,
   transaction_amount:isRenewal?null:Number(amount||0),
   customer_charge_percent:isRenewal?null:Number(percent||0),
   customer_charge_amount:isRenewal?Number(renewalCharges||0):Number(charge||0),
   renewal_charges:isRenewal?Number(renewalCharges||0):null,
   document_type:documentType||null,
   document_number_last4:documentNumber?documentNumber.replace(/\s/g,'').slice(-4):null,
   consent_given:true,consented_by_name:consentedBy||customer.full_name,consented_at:new Date().toISOString()
  };
  const {data,error}=await supabase.functions.invoke('save-customer-consent',{body:{...payload,document_number:documentNumber,identity_data_consent:identityConsent}});
  if(error){setMessage(error.message);return;}
  setSaved(data);setMessage('Consent record saved. You can now print the customer copy.');
  setDocumentNumber('');
 }
 return <div className="consent-layout">
  <section className="panel">
   <div className="panel-head"><div><h3>Customer Consent Form</h3><p className="muted">Customer-facing record. Internal commission and payout details are excluded.</p></div><FileText color="#a78750"/></div>
   <div className="filters">
    <label className="wide">Customer<select value={customerId} onChange={e=>setCustomerId(e.target.value)}><option value="">Select customer</option>{customers.map(c=><option key={c.id} value={c.id}>{c.full_name} — {c.mobile}</option>)}</select></label>
    <label>Bank name<input value={bank} onChange={e=>setBank(e.target.value)} placeholder="Bank name"/></label>
    <label>Card last 4 digits<input maxLength={4} value={lastFour} onChange={e=>setLastFour(e.target.value.replace(/\D/g,''))} placeholder="1234"/></label>
    <label>Transaction type<select value={transactionType} onChange={e=>setTransactionType(e.target.value)}><option value="bank_transfer">Bank transfer</option><option value="cash_withdrawal">Cash transaction</option><option value="bill_payment">Bill payment</option><option value="renewal">Renewal</option><option value="charges_only">Charges only</option><option value="other">Other</option></select></label>
    {!isRenewal&&<><label>Transaction amount (₹)<input type="number" min="0" value={amount} onChange={e=>{setAmount(e.target.value);setCharge(((Number(e.target.value||0)*Number(percent||0))/100).toFixed(2));}}/></label><label>Customer charge (%)<input type="number" min="0" max="100" step="0.01" value={percent} onChange={e=>{setPercent(e.target.value);setCharge(((Number(amount||0)*Number(e.target.value||0))/100).toFixed(2));}}/></label><label>Customer charges (₹)<input type="number" min="0" value={charge} readOnly/></label></>}
    {isRenewal&&<label>Renewal charges only (₹)<input type="number" min="0" value={renewalCharges} onChange={e=>setRenewalCharges(e.target.value)}/></label>}
    <label>Identity document<select value={documentType} onChange={e=>setDocumentType(e.target.value)}><option value="">Not provided</option><option value="aadhaar">Aadhaar</option><option value="pan">PAN</option></select></label>
    {documentType&&<label>Document number<input value={documentNumber} onChange={e=>setDocumentNumber(e.target.value)} placeholder={documentType==='aadhaar'?'Enter Aadhaar number':'Enter PAN number'}/></label>}
    <label className="wide">Consent received from<input value={consentedBy} onChange={e=>setConsentedBy(e.target.value)} placeholder="Customer / authorized person name"/></label>
   </div>
   <label className="consent-check"><input type="checkbox" checked={consent} onChange={e=>setConsent(e.target.checked)}/> Customer has read and agreed to the service details and applicable charges.</label>
   {message&&<div className={saved?'success':'error'}>{message}</div>}
   <button className="primary" onClick={save}>Save Consent Record</button>
   <p className="tiny">Privacy: the entered identity number is not saved in plaintext. Only its last four characters are retained in this starter. Full Aadhaar/PAN storage requires a separately secured encryption service and a verified lawful need.</p>
  </section>
  {saved&&<section className="panel print-consent">
   <div className="panel-head"><div><h3>Customer Copy</h3><p className="muted">Consent reference: {saved.consent_code}</p></div><button className="text-btn" onClick={()=>window.print()}>Print / Save PDF</button></div>
   <div className="consent-paper"><div className="consent-brand">HAKIMI CREDIT CARD SERVICES</div><h2>Customer Service Consent</h2><p>Customer Name: <b>{saved.customer_name_snapshot}</b></p><p>Mobile: <b>{saved.mobile_snapshot}</b></p><p>Bank: <b>{saved.bank_name_snapshot||'—'}</b></p><p>Card: <b>•••• {saved.card_last_four||'----'}</b></p><p>Service: <b>{saved.transaction_type.replace(/_/g,' ')}</b></p>
    {saved.transaction_type==='renewal'?<p>Renewal Charges: <b>₹{Number(saved.renewal_charges||0).toFixed(2)}</b></p>:<><p>Transaction Amount: <b>₹{Number(saved.transaction_amount||0).toFixed(2)}</b></p><p>Customer Charges: <b>{Number(saved.customer_charge_percent||0)}% / ₹{Number(saved.customer_charge_amount||0).toFixed(2)}</b></p></>}
    <p>Identity Document: <b>{saved.document_type?.toUpperCase()||'Not provided'} {saved.document_number_last4?'•••• '+saved.document_number_last4:''}</b></p>
    <div className="consent-declaration">I confirm that the details and applicable service charges shown above have been explained to me and I agree to proceed with the selected service. I understand that processing is subject to the relevant bank and authorized service provider's terms.</div><p>Consent recorded: <b>{new Date(saved.consented_at).toLocaleString('en-IN')}</b></p><p>Customer / Authorized Person: ____________________</p><p>Signature: ____________________</p></div>
  </section>}
 </div>;
}
