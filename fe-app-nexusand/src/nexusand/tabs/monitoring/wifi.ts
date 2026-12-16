const devices = rpc.declare({ object: 'iwinfo', method: 'devices', expect: { devices: [] } });
const info = rpc.declare({ object: 'iwinfo', method: 'info', params: ['device'], expect: { '': {} } });
const assoc = rpc.declare({ object: 'iwinfo', method: 'assoclist', params: ['device'], expect: { results: [] } });
type Rate = { rate?: number; bytes?: number; retries?: number; failed?: number };
type Client = { mac: string; signal?: number; noise?: number; rx?: Rate; tx?: Rate; connected_time?: number };
let generation = 0;
let timer: ReturnType<typeof setTimeout> | undefined;
function node(tag: string, value = '') {
  const el = document.createElement(tag); el.textContent = value; return el;
}
function number(value: number | undefined, scale = 1, unit = '') {
  return typeof value === 'number' && Number.isFinite(value) ? (value / scale).toFixed(scale === 1 ? 0 : 1) + unit : '—';
}
export function stopWifi() { generation++; if (timer !== undefined) clearTimeout(timer); timer = undefined; }
export function startWifi() {
  stopWifi(); const token = generation;
  async function update() {
    const panel = document.getElementById('nexus-wifi');
    if (!panel || token !== generation) return;
    try {
      const names = await devices() as string[];
      const radios = await Promise.all(names.map(async device => {
        try { return { device, details: await info(device) as { ssid?: string; channel?: number; frequency?: number }, clients: await assoc(device) as Client[] }; }
        catch { return { device, details: {} as { ssid?: string; channel?: number }, clients: null }; }
      }));
      if (token !== generation) return;
      const content = node('div');
      if (!radios.length) content.append(node('p', 'Нет активных Wi-Fi интерфейсов'));
      for (const radio of radios) {
        const card = node('section'); card.className = 'nexus-wifi-card';
        card.append(node('h4', `${radio.details.ssid || radio.device} · ${radio.device} · канал ${radio.details.channel ?? '—'}`));
        if (!radio.clients) { card.append(node('p', 'Ошибка получения статистики')); content.append(card); continue; }
        card.append(node('p', `Клиенты: ${radio.clients.length}`));
        const table = node('table'); table.className = 'table';
        const header = node('tr');
        for (const label of ['MAC', 'Сигнал', 'Шум', 'RX PHY', 'TX PHY', 'RX / TX (МБ)', 'Повторы / ошибки', 'Онлайн (мин)']) header.append(node('th', label));
        table.append(header);
        for (const c of radio.clients) {
          const row = node('tr');
          for (const value of [c.mac, number(c.signal, 1, ' dBm'), number(c.noise, 1, ' dBm'), number(c.rx?.rate, 1000, ' Мбит/с'), number(c.tx?.rate, 1000, ' Мбит/с'), `${number(c.rx?.bytes, 1000000)} / ${number(c.tx?.bytes, 1000000)}`, `${number(c.tx?.retries)} / ${number(c.tx?.failed)}`, number(c.connected_time, 60)]) row.append(node('td', value));
          table.append(row);
        }
        card.append(table); content.append(card);
      }
      panel.replaceChildren(content);
    } catch { if (token === generation) panel.textContent = 'Wi-Fi: ошибка RPC или недостаточно прав'; }
    finally { if (token === generation) timer = setTimeout(() => { void update(); }, 5000); }
  }
  void update();
}
