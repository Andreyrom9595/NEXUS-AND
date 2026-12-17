import { NEXUSAND_UCI_PACKAGE } from '../../../constants';
import { buildLocalDevices } from '../../cbi/localDevices';
import { normalizeOptionValues } from '../../cbi/listValues';
const hints = rpc.declare({object:'luci-rpc',method:'getHostHints',expect:{'':{}}});
const leases = rpc.declare({object:'luci-rpc',method:'getDHCPLeases',expect:{'':{}}});
const interfaces = rpc.declare({object:'network.interface',method:'dump',expect:{interface:[]}});
const radios = rpc.declare({object:'iwinfo',method:'devices',expect:{devices:[]}});
const assoc = rpc.declare({object:'iwinfo',method:'assoclist',params:['device'],expect:{results:[]}});
const accessState = rpc.declare({object:'nexusand.access',method:'state',expect:{'':{}}});
const accessSet = rpc.declare({object:'nexusand.access',method:'set',params:['mac','blocked'],expect:{'':{}}});
let changing = false;
let editing = false;
type Profile = { name: string; icon: string };
const profileKey = 'nexusand-device-profiles-v1';
const icons = ['💻','📱','📺','🎮','🖨️','🌐'];
function profiles(): Record<string, Profile> {
 try { const data = JSON.parse(localStorage.getItem(profileKey) || '{}'); return data && typeof data === 'object' && !Array.isArray(data) ? data : {}; } catch { return {}; }
}
function editProfile(mac: string, fallback: string, current?: Profile) {
 editing = true;
 try {
  const name = window.prompt(_('Device name'), current?.name || fallback);
  if (name === null) return;
  const icon = window.prompt(_('Device icon') + ': ' + icons.join(' '), current?.icon || icons[0]);
  if (icon === null) return;
  if (!icons.includes(icon)) { window.alert(_('Invalid device icon')); return; }
  const data = profiles();
  if (name.trim()) data[mac] = {name:name.trim().slice(0,80),icon}; else delete data[mac];
  localStorage.setItem(profileKey, JSON.stringify(data));
 } catch { window.alert(_('Could not save device profile')); }
 finally { editing = false; void refresh(); }
}
type Client = {mac:string;signal?:number;connected_time?:number;rx?:{bytes?:number};tx?:{bytes?:number}};
type Sample = {rx:number;tx:number;time:number;radio:string};
let panel: HTMLElement;
let timer: ReturnType<typeof setTimeout> | undefined;
let samples = new Map<string,Sample>();
function el(tag:string,text='') {const n=document.createElement(tag);n.textContent=text;return n;}
function render(){panel=el('div');panel.id='nexus-devices';panel.append(el('p','Загрузка устройств…'));return panel;}
async function refresh(){
 if(changing || editing)return;
 if(!panel?.isConnected || panel.offsetParent===null || document.hidden){samples.clear();return;}
 try {
 const [h,d,i,r]=await Promise.all([hints(),leases(),interfaces(),radios()]);
 const staticHosts=await uci.load('dhcp').then(()=>uci.sections('dhcp','host')).catch(()=>[]);
 const local=buildLocalDevices(h,d,i,staticHosts);
 const macs=new Map<string,string>();
 for(const [mac,hint] of Object.entries(h as Record<string,{ipaddrs?:string[]}>)) for(const ip of normalizeOptionValues(hint.ipaddrs)) macs.set(ip,mac.toLowerCase());
 for(const lease of ((d as {dhcp_leases?:{ipaddr:string;macaddr:string}[]}).dhcp_leases||[])) if(lease.macaddr) macs.set(lease.ipaddr,lease.macaddr.toLowerCase());
 const wifi=new Map<string,{client:Client;radio:string}>();
 await Promise.all((r as string[]).map(async radio=>{for(const client of await assoc(radio) as Client[]) wifi.set(client.mac.toLowerCase(),{client,radio});}));
 const access = await accessState().catch(()=>null) as {macs?:string[];active?:boolean;offload?:boolean;hardware?:boolean}|null;
 const blocked = new Set(access?.macs || []);
 const next=new Map<string,Sample>();const now=Date.now(); const savedProfiles=profiles();
 const table=el('table');table.className='table';const head=el('tr');for(const label of ['Устройство','IP','MAC','Подключение','Сигнал','↓ / ↑ Мбит/с (Wi-Fi)','Правила секций','Доступ']) head.append(el('th',label));table.append(head);
 const sections=uci.sections(NEXUSAND_UCI_PACKAGE,'section');
 const rows=local.order.filter(ip=>ip!=='@system').map(ip=>({ip,mac:macs.get(ip)||'',name:local.names[ip]||ip}));
 for(const mac of wifi.keys()) if(!rows.some(row=>row.mac===mac)) rows.push({ip:'—',mac,name:'Wi-Fi клиент'});
 for(const mac of blocked) if(!rows.some(row=>row.mac===mac)) rows.push({ip:'—',mac,name:'Сохранённое устройство'});
 for(const mac of Object.keys(savedProfiles)) if(/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/.test(mac) && !rows.some(row=>row.mac===mac)) rows.push({ip:'—',mac,name:mac});
 for(const row of rows){const profile=savedProfiles[row.mac];const w=wifi.get(row.mac);const tr=el('tr');let speed='—';
 if(w){const rx=w.client.rx?.bytes,tx=w.client.tx?.bytes;const prev=samples.get(row.mac);if(typeof rx==='number'&&typeof tx==='number'){next.set(row.mac,{rx,tx,time:now,radio:w.radio});if(prev&&prev.radio===w.radio&&rx>=prev.rx&&tx>=prev.tx&&now>prev.time){const k=8/((now-prev.time)*1000);speed=`${((tx-prev.tx)*k).toFixed(2)} / ${((rx-prev.rx)*k).toFixed(2)}`;}}}
 const matches=sections.flatMap(s=>['fully_routed_ips','source_ip_cidr'].filter(key=>normalizeOptionValues(s[key]).some(v=>v===row.ip||v===`${row.ip}/32`)).map(key=>`${s.label||s['.name']} (${key==='fully_routed_ips'?'весь трафик':'условия'})`));
 for(const value of [profile?.name?`${profile.icon || ''} ${profile.name}`:row.name,row.ip,row.mac||'—',w?`Wi-Fi · ${w.radio} · ${_('Online')}`:_('Presence unknown'),w?.client.signal==null?'—':`${w.client.signal} dBm`,speed,matches.join(', ')||'—'])tr.append(el('td',value));
 const edit=document.createElement('button');edit.type='button';edit.className='cbi-button';edit.textContent=_('Edit device profile');edit.disabled=!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/.test(row.mac);edit.onclick=()=>editProfile(row.mac,row.name,profile);tr.children[0].append(el('div'),edit);
 const cell=el('td'); const isBlocked=blocked.has(row.mac); const btn=document.createElement('button');
 btn.type='button';btn.className='cbi-button';btn.textContent=isBlocked?'Разблокировать':'Заблокировать';
 btn.disabled=!access || (!isBlocked && !!access.hardware) || !/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/.test(row.mac);
 cell.append(el('div',!access?'RPC недоступен':isBlocked?(access.active?'Блокировка задана':'Правило не активно'):'Разрешено'),btn);tr.append(cell);
 btn.onclick=async()=>{if(changing)return;if(!isBlocked&&!window.confirm('Заблокировать '+row.name+' ('+row.mac+')? Не выбирайте устройство, с которого управляете роутером. Доступ к роутеру также будет закрыт.'))return;
 changing=true;btn.disabled=true;try{const result=await accessSet(row.mac,!isBlocked) as {ok?:boolean;message?:string};if(!result.ok)window.alert(result.message||'Ошибка применения');}catch{window.alert('Ошибка RPC. Проверьте состояние правила.');}finally{changing=false;void refresh();}};
 if(w?.client.signal!=null)tr.children[4].setAttribute('style',`color:${w.client.signal>=-60?'#22a06b':w.client.signal>=-75?'#b8860b':'#d33'}`);table.append(tr);}
 const settings=el('div');settings.append(el('h3','Настройки блокировки'));
 settings.append(el('p',!access?'RPC недоступен':access.hardware?'Аппаратное ускорение пока не поддерживается для новых блокировок.':access.offload?'Программное ускорение включено. Блокировка доступна (тест).':'Ускорение отключено. Блокировка доступна.'));
 samples=next;const wrap=el('div');wrap.style.overflowX='auto';wrap.append(table);panel.replaceChildren(el('h3','Smart Devices'),el('p',_('Device profiles are saved in this browser only.')),settings,el('p','Wi-Fi: текущие ассоциации. Остальные записи DHCP/host hints не подтверждают онлайн. Скорость — по счётчикам Wi-Fi, не только интернет.'),wrap,el('p','Правила: показаны точные совпадения IP, не фактический маршрут. Для изменения откройте Секции → Весь трафик устройства; закрепите IP в DHCP.'));
 }catch{samples.clear();panel.replaceChildren(el('p','Не удалось получить данные устройств. Проверьте RPC и права доступа.'));}
}
function initController(){if(timer!==undefined)return;const tick=async()=>{try{await refresh();}finally{timer=setTimeout(()=>void tick(),5000);}};timer=setTimeout(()=>void tick(),0);}
export const DevicesTab={render,initController};
