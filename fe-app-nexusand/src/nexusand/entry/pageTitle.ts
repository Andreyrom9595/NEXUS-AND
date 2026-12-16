import { normalizeCompiledVersion } from '../../helpers/normalizeCompiledVersion';

export function pageTitle(
    compiledVersion: string,
    status: HTMLElement
) {
    const version = normalizeCompiledVersion(compiledVersion);

    const brand = document.createElement('span');
    brand.style.cssText =
        'display:inline-flex;align-items:center;gap:12px;vertical-align:middle;';

    const logo = document.createElement('span');
    logo.innerHTML = `
        <svg width="48" height="48" viewBox="0 0 64 64">
          <rect x="1" y="1" width="62" height="62"
            rx="14" fill="#2563eb" stroke="#60a5fa"/>
          <path d="M15 48V16L49 48V16"
            stroke="#ffffff" stroke-width="5"
            stroke-linecap="round"
            stroke-linejoin="round" fill="none"/>
          <path d="M30 16H49V32"
            stroke="#2dd4bf" stroke-width="3"
            fill="none"/>
        </svg>`;

    const name = document.createElement('span');
    name.style.cssText =
        'display:flex;flex-direction:column;';

    const title = document.createElement('strong');
    title.textContent = 'NEXUS-AND';
    title.style.cssText =
        'color:var(--nx-brand,#38bdf8);font-size:26px;font-weight:800;';

    const subtitle = document.createElement('span');
    subtitle.textContent = 'NETWORK CONTROL CENTER';
    subtitle.style.cssText =
        'color:#94a3b8;font-size:10px;letter-spacing:3px;';

    name.append(title, subtitle);
    brand.append(logo, name);

    if (version === 'dev') {
        return [brand, ' ', status];
    }

    const small = document.createElement('small');
    small.textContent = version;

    return [brand, ' ', small, ' ', status];
}
