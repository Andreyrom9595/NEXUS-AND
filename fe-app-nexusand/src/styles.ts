// language=CSS
import { ComponentsTab } from './nexusand/tabs/components';
import { DashboardTab } from './nexusand/tabs/dashboard';
import { DiagnosticTab } from './nexusand/tabs/diagnostic';
import { MonitoringTab } from './nexusand/tabs/monitoring';
import { LogsTab } from './nexusand/tabs/logs';
import { PartialStyles } from './partials';
import { NEXUSAND_UCI_PACKAGE as NEXUSAND_CBI_PREFIX } from './constants';
import { SPIN_PERIOD_MS } from './helpers/spinPhase';

export const GlobalStyles = `
${DashboardTab.styles}
${DiagnosticTab.styles}
${MonitoringTab.styles}
${LogsTab.styles}
${ComponentsTab.styles}
${PartialStyles}


/* The theme draws h2 small in its lowest text colour, nearly black on black in its dark variant. */
#cbi-${NEXUSAND_CBI_PREFIX} > h2 > small {
    color: var(--text-color-medium, #888);
    font-weight: normal;
}

.fkp_page-status {
    margin-left: 0.4em;
    white-space: nowrap;
}

.fkp_page-status__dot {
    display: inline-block;
    width: 0.55em;
    height: 0.55em;
    margin-right: 0.35em;
    border-radius: 50%;
    vertical-align: 0.1em;
}

.fkp_page-status--success .fkp_page-status__dot {
    background: var(--success-color-medium, green);
}

.fkp_page-status--error .fkp_page-status__dot {
    background: var(--error-color-medium, red);
}

.fkp_page-status--progress .fkp_page-status__dot {
    background: var(--warn-color-medium, #b8860b);
    animation: fkp_page-status-pulse 1.2s ease-in-out infinite;
}

@keyframes fkp_page-status-pulse {
    50% {
        opacity: 0.3;
    }
}

/* Hide extra H3 for settings tab */
#cbi-${NEXUSAND_CBI_PREFIX}-settings > h3 {
    display: none;
}

/* Hide extra H3 for rules tab */
#cbi-${NEXUSAND_CBI_PREFIX}-section > h3:nth-child(1) {
    display: none;
}

/* Rule reorder visuals */
#cbi-${NEXUSAND_CBI_PREFIX}-section {
    position: relative;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row {
    position: relative;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.placeholder {
    opacity: 1;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.placeholder em {
    font-style: italic;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.drag-over-above::after,
#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.drag-over-below::after {
    content: '';
    position: absolute;
    left: 10px;
    right: 10px;
    height: 2px;
    border-radius: 2px;
    background: var(--primary-color-high, #1976d2);
    pointer-events: none;
    z-index: 2;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.drag-over-above::after {
    top: -1px;
}

#cbi-${NEXUSAND_CBI_PREFIX}-section .cbi-section-table-row.drag-over-below::after {
    bottom: -1px;
}

/* Centered class helper */
.centered {
    display: flex;
    align-items: center;
    justify-content: center;
}

/* Spinners get an animation-delay that is a fraction of this period (helpers/spinPhase.ts). */
.rotate {
    animation: spin ${SPIN_PERIOD_MS}ms linear infinite;
}

@keyframes spin {
    from { transform: rotate(0deg); }
    to { transform: rotate(360deg); }
}

/* Skeleton styles*/
.skeleton {
    background-color: var(--background-color-low, #e0e0e0);
    border-radius: 4px;
    position: relative;
    overflow: hidden;
}

.skeleton::after {
    content: '';
    position: absolute;
    top: 0;
    left: -150%;
    width: 150%;
    height: 100%;
    background: linear-gradient(
            90deg,
            transparent,
            rgba(255, 255, 255, 0.4),
            transparent
    );
    animation: skeleton-shimmer 1.6s infinite;
}

@keyframes skeleton-shimmer {
    100% {
        left: 150%;
    }
}
/* Toast */
.toast-container {
    position: fixed;
    bottom: 30px;
    left: 50%;
    transform: translateX(-50%);
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 10px;
    z-index: 9999;
    font-family: system-ui, sans-serif;
}

.toast {
    opacity: 0;
    transform: translateY(10px);
    transition: opacity 0.3s ease, transform 0.3s ease;
    padding: 10px 16px;
    border-radius: 6px;
    color: #fff;
    font-size: 14px;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.2);
    min-width: 220px;
    max-width: 340px;
    text-align: center;
}

.toast-success {
    background-color: #28a745;
}

.toast-error {
    background-color: #dc3545;
}

.toast.visible {
    opacity: 1;
    transform: translateY(0);
}

/* NEXUS-AND DESIGN V3 */
.nexusand-design { --nx-accent: #38bdf8; }
.nexusand-design > h2 { padding: 14px 0 20px; }
.nexusand-design > .cbi-tabmenu { border: 1px solid #334155; border-radius: 14px; padding: 8px; gap: 5px; }
.nexusand-design > .cbi-tabmenu > li > a { border-radius: 9px; font-weight: 600; }
.nexusand-design > .cbi-tabmenu > li > a:hover, .nexusand-design > .cbi-tabmenu > .cbi-tab > a { color: #38bdf8; background: #203449; }
@media (min-width: 1000px) {
  .nexusand-design { display: grid !important; grid-template-columns: 220px minmax(0, 1fr); gap: 16px; align-items: start; }
  .nexusand-design > * { grid-column: 2; min-width: 0; }
  .nexusand-design > h2 { grid-column: 1 / -1; grid-row: 1; }
  .nexusand-design > .cbi-tabmenu { grid-column: 1; grid-row: 2 / span 20; float: none !important; width: 100%; display: flex !important; flex-direction: column; box-sizing: border-box; margin: 0; }
  .nexusand-design > .cbi-tabmenu > li { display: block; width: 100%; margin: 0; border: 0; }
  .nexusand-design > .cbi-tabmenu > li > a { display: block; padding: 13px 15px; text-align: left; }
  .nexusand-design > :not(.cbi-tabmenu):not(h2) { float: none !important; margin-left: 0 !important; width: auto; }
  .nexusand-design::before, .nexusand-design::after { display: none !important; }
}

/* Modern UI: scoped to the NEXUS-AND map, never the global LuCI shell. */
.nexusand-design {
 --nx-bg:#f1f5f9; --nx-card:#fff; --nx-text:#172033; --nx-muted:#52647a; --nx-border:#d5deea; --nx-brand:#1d4ed8; --nx-hover:#e2e8f0;
}
.nexusand-design[data-nx-theme="dark"] {
 --nx-bg:#0b1120; --nx-card:#131d2e; --nx-text:#e2e8f0; --nx-muted:#a5b4c8; --nx-border:#304057; --nx-brand:#7dd3fc; --nx-hover:#203049; color-scheme:dark;
}
@media (prefers-color-scheme: dark) {
 .nexusand-design[data-nx-theme="auto"] { --nx-bg:#0b1120; --nx-card:#131d2e; --nx-text:#e2e8f0; --nx-muted:#a5b4c8; --nx-border:#304057; --nx-brand:#7dd3fc; --nx-hover:#203049; color-scheme:dark; }
}
.nexusand-design[data-nx-theme="light"] {color-scheme:light;}
.nexusand-design {
 background:var(--nx-bg);color:var(--nx-text);padding:16px;border:1px solid var(--nx-border);border-radius:18px;box-sizing:border-box;
 --background-color-low:var(--nx-card);--background-color-medium:var(--nx-bg);--text-color-high:var(--nx-text);--text-color-medium:var(--nx-muted);
}
.nexusand-design h2,.nexusand-design h3,.nexusand-design h4 {color:var(--nx-text);}
.nexusand-design > h2 {display:flex;align-items:center;flex-wrap:wrap;gap:12px;margin:0;padding:4px 0 16px;}
.nexusand-design > h2 > small {color:var(--nx-muted);}
.nexusand-design .nx-theme-picker {margin-left:auto;width:auto;min-width:100px;}
.nexusand-design > .cbi-tabmenu {background:var(--nx-card);border-color:var(--nx-border);border-radius:14px;}
.nexusand-design > .cbi-tabmenu > li > a {color:var(--nx-text);border:0;}
.nexusand-design > .cbi-tabmenu > li > a:hover {background:var(--nx-hover);color:var(--nx-brand);}
.nexusand-design > .cbi-tabmenu > .cbi-tab > a {background:#2563eb;color:#fff;}
.nexusand-design .cbi-section,.nexusand-design .cbi-section-node {background:var(--nx-card);color:var(--nx-text);border-color:var(--nx-border);border-radius:12px;}
.nexusand-design .table,.nexusand-design table {background:var(--nx-card);color:var(--nx-text);border-color:var(--nx-border);}
.nexusand-design .tr,.nexusand-design tr,.nexusand-design .td,.nexusand-design td,.nexusand-design .th,.nexusand-design th {border-color:var(--nx-border);color:inherit;}
.nexusand-design .table .tr:hover,.nexusand-design table tr:hover {background:var(--nx-hover);}
.nexusand-design input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=button]):not([type=submit]),.nexusand-design select,.nexusand-design textarea,.nexusand-design .cbi-dropdown {background:var(--nx-card);color:var(--nx-text);border:1px solid var(--nx-border);border-radius:8px;}
.nexusand-design button,.nexusand-design .btn,.nexusand-design .cbi-button {border-radius:8px;}
.nexusand-design :focus-visible {outline:2px solid #3b82f6;outline-offset:2px;}
.nexusand-design .nx-overview {padding:12px;}
.nexusand-design .nx-metrics {display:grid;grid-template-columns:repeat(auto-fit,minmax(155px,1fr));gap:12px;}
.nexusand-design .nx-metric {background:var(--nx-bg);border:1px solid var(--nx-border);border-radius:14px;padding:16px;min-width:0;}
.nexusand-design .nx-metric small {color:var(--nx-muted);font-weight:600;}
.nexusand-design .nx-metric-value {font-size:1.55em;font-weight:700;line-height:1.3;margin-top:8px;overflow-wrap:anywhere;font-variant-numeric:tabular-nums;}
.nexusand-design .nx-metric:nth-child(1) .nx-metric-value {color:#0d9488;}
.nexusand-design .nx-metric:nth-child(2) .nx-metric-value {color:var(--nx-brand);}
.nexusand-design .nx-traffic {background:var(--nx-bg);color:var(--nx-muted);border:1px solid var(--nx-border);border-radius:12px;padding:12px;box-sizing:border-box;}
.nexusand-design .nx-overview p {color:var(--nx-muted);font-size:.9em;}
@media(max-width:700px){.nexusand-design{padding:10px;}.nexusand-design > .cbi-tabmenu{display:flex;flex-wrap:wrap;gap:4px;}.nexusand-design > .cbi-tabmenu > li{margin:0;}.nexusand-design .nx-metrics{grid-template-columns:repeat(auto-fit,minmax(125px,1fr));}.nexusand-design .nx-overview{padding:4px;}.nexusand-design .nx-metric{padding:12px;}.nexusand-design .nx-metric-value{font-size:1.25em;}}

/* NEXUS-AND THEME FIX */
.nexusand-design > .cbi-tabmenu {
 display:flex !important;
 position:static !important;
 flex-wrap:wrap !important;
 align-items:stretch !important;
 gap:6px !important;
 height:auto !important;
 min-height:0 !important;
 max-height:none !important;
 width:100% !important;
 box-sizing:border-box !important;
 overflow:visible !important;
 float:none !important;
 list-style:none !important;
}
.nexusand-design > .cbi-tabmenu > li {
 position:static !important;
 display:block !important;
 float:none !important;
 flex:0 0 auto !important;
 height:auto !important;
 min-height:0 !important;
 margin:0 !important;
 padding:0 !important;
 border:0 !important;
 transform:none !important;
}
.nexusand-design > .cbi-tabmenu > li > a {
 position:static !important;
 display:block !important;
 float:none !important;
 width:100% !important;
 height:auto !important;
 box-sizing:border-box !important;
 padding:12px 14px !important;
 margin:0 !important;
 line-height:1.4 !important;
 white-space:normal !important;
 overflow-wrap:anywhere !important;
 transform:none !important;
}
.nexusand-design > .cbi-tabmenu::before,
.nexusand-design > .cbi-tabmenu::after,
.nexusand-design > .cbi-tabmenu > li::before,
.nexusand-design > .cbi-tabmenu > li::after {
 display:none !important;
}
@media(min-width:1000px) {
 .nexusand-design > .cbi-tabmenu {
  flex-direction:column !important;
  flex-wrap:nowrap !important;
 }
 .nexusand-design > .cbi-tabmenu > li {
  width:100% !important;
 }
}
@media(max-width:999px) {
 .nexusand-design > .cbi-tabmenu {
  flex-direction:row !important;
 }
 .nexusand-design > .cbi-tabmenu > li {
  width:auto !important;
  max-width:100% !important;
 }
}

/* NEXUS-AND FULL WIDTH MENU */
.nexusand-design > .cbi-tabmenu > li {box-sizing:border-box!important;max-width:none!important;background:transparent!important;}
.nexusand-design > .cbi-tabmenu > li > a {max-width:none!important;min-width:0!important;background:transparent!important;color:var(--nx-text)!important;border:0!important;border-radius:9px!important;box-shadow:none!important;font-size:14px!important;word-break:normal!important;overflow-wrap:normal!important;}
.nexusand-design > .cbi-tabmenu > li > a:hover {background:var(--nx-hover)!important;}
.nexusand-design > .cbi-tabmenu > .cbi-tab > a {background:#2563eb!important;color:#fff!important;}
@media(min-width:1000px){.nexusand-design > .cbi-tabmenu > li,.nexusand-design > .cbi-tabmenu > li > a {width:100%!important;max-width:100%!important;white-space:nowrap!important;}}
`;
