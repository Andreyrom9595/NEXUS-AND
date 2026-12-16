import { NEXUSAND_LUCI_APP_VERSION, NEXUSAND_UCI_PACKAGE } from '../../constants';
import { injectGlobalStyles } from '../../helpers/injectGlobalStyles';
import { coreService } from '../services/core.service';
import { loadCoreFeatures } from '../services/coreFeatures.service';
import { OverviewTab } from '../tabs/overview';
import { DashboardTab } from '../tabs/dashboard';
import { DiagnosticTab } from '../tabs/diagnostic';
import { LogsTab } from '../tabs/logs';
import { MonitoringTab } from '../tabs/monitoring';
import { DevicesTab } from '../tabs/devices';
import { mountTabOption } from '../tabs/mountTab';
import {
  configureSectionSection,
  createSectionContent,
} from '../tabs/sections';
import {
  configureServerSection,
  createServerContent,
  prepareAddedServer,
} from '../tabs/servers';
import { createSettingsContent } from '../tabs/settings';
import { configureGridSection } from './gridSection';
import { createPageStatus } from './pageStatus';
import { pageTitle } from './pageTitle';

// A tab that renders itself: one anonymous section holding the node its controller binds to.
function addMountedTab(
  map: CBIMap,
  type: string,
  title: string,
  tab: { render: () => HTMLElement; initController: () => unknown },
) {
  const section = map.section(form.TypedSection, type, title);
  section.anonymous = true;
  section.addremove = false;
  section.cfgsections = function () {
    return [type];
  };
  mountTabOption(section, type, tab);
}

export const NexusAndView = {
  // The forms offer only what the installed core can run, so its features load first.
  load() {
    return loadCoreFeatures().catch((error) => {
      console.warn('[CORE_FEATURES]', error);
    });
  },

  async render() {
    injectGlobalStyles();

    const nexusandMap = new form.Map(
      NEXUSAND_UCI_PACKAGE,
      pageTitle(NEXUSAND_LUCI_APP_VERSION, createPageStatus()),
    );
    nexusandMap.tabbed = true;

    addMountedTab(nexusandMap, 'overview', 'Главная', OverviewTab);

    const rulesSection = nexusandMap.section(
      form.GridSection,
      'section',
      _('Sections'),
      _('Routing rules are checked from top to bottom'),
    );
    configureGridSection(
      rulesSection,
      'section',
      _('Section'),
      _('Add a section'),
    );
    const renderRuleContents = rulesSection.renderContents;
    rulesSection.renderContents = function (...args: unknown[]) {
      const node = renderRuleContents.apply(this, args) as HTMLElement;
      const placeholder = node.querySelector?.('.placeholder em');
      if (placeholder) {
        placeholder.textContent = _('Add a section to configure routing');
      }
      return node;
    };
    configureSectionSection(rulesSection);
    createSectionContent(rulesSection);

    const serverSection = nexusandMap.section(
      form.GridSection,
      'server',
      _('VPN server'),
      _('The router itself becomes a proxy server for your devices'),
    );
    configureGridSection(
      serverSection,
      'server',
      _('Server'),
      _('Add a server inbound'),
      prepareAddedServer,
    );
    configureServerSection(serverSection);
    createServerContent(serverSection);

    const settingsSection = nexusandMap.section(
      form.TypedSection,
      'settings',
      _('Settings'),
    );
    settingsSection.anonymous = true;
    settingsSection.addremove = false;
    settingsSection.cfgsections = function () {
      return ['settings'];
    };
    createSettingsContent(settingsSection);

    addMountedTab(nexusandMap, 'diagnostic', _('Status'), DiagnosticTab);
    addMountedTab(nexusandMap, 'dashboard', _('Dashboard'), DashboardTab);
    addMountedTab(nexusandMap, 'monitoring', _('Monitoring'), MonitoringTab);
    addMountedTab(nexusandMap, 'devices', 'Устройства', DevicesTab);
    addMountedTab(nexusandMap, 'logs', _('Logs'), LogsTab);

    const rendered = await nexusandMap.render();
    rendered.classList.add("nexusand-design");
    const theme = document.createElement('select');
    theme.className = 'nx-theme-picker';
    theme.setAttribute('aria-label', 'Тема NEXUS-AND');
    for (const [value, label] of [['auto', '◐ Авто'], ['dark', '☾ Тёмная'], ['light', '☀ Светлая']]) {
      const option = document.createElement('option');
      option.value = value;
      option.textContent = label;
      theme.append(option);
    }
    let saved = 'auto';
    try { saved = localStorage.getItem('nexusand-theme') || 'auto'; } catch { /* storage unavailable */ }
    theme.value = ['auto', 'dark', 'light'].includes(saved) ? saved : 'auto';
    const applyTheme = () => {
      rendered.setAttribute('data-nx-theme', theme.value);
      try { localStorage.setItem('nexusand-theme', theme.value); } catch { /* storage unavailable */ }
    };
    theme.addEventListener('change', applyTheme);
    rendered.querySelector('h2')?.append(theme);
    applyTheme();
    coreService();

    return rendered;
  },
};
