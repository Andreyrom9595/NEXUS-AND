import { describe, expect, it } from 'vitest';

import { checksText, reportText } from '../report';
import type { IDiagnosticsChecksStoreItem, StoreType } from '../../../services';

const checks: IDiagnosticsChecksStoreItem[] = [
  {
    order: 2,
    code: 'TRAFFIC',
    title: 'Traffic',
    description: 'Issues detected',
    state: 'warning',
    items: [
      { state: 'success', key: 'Router', value: 'goes through NEXUS-AND' },
      {
        state: 'warning',
        key: 'This device',
        value: "does not use the router's DNS",
      },
    ],
  },
  {
    order: 0,
    code: 'SERVICE',
    title: 'Service',
    description: 'Checks passed',
    state: 'success',
    items: [{ state: 'success', key: 'NEXUS-AND', value: 'running for 2 h' }],
  },
  {
    order: 3,
    code: 'SECTIONS',
    title: 'Sections',
    description: 'Skipped: NEXUS-AND is not running',
    state: 'skipped',
    items: [],
  },
];

describe('the diagnostic report', () => {
  it('writes the checks as the page shows them, in their order', () => {
    expect(checksText(checks)).toBe(
      [
        '✓ Service — Checks passed',
        '    ✓ NEXUS-AND: running for 2 h',
        '! Traffic — Issues detected',
        '    ✓ Router: goes through NEXUS-AND',
        "    ! This device: does not use the router's DNS",
        '– Sections — Skipped: NEXUS-AND is not running',
        '',
      ].join('\n'),
    );
  });

  it('puts the system first and every attachment under a heading of its own', () => {
    const text = reportText(
      {
        generatedAt: new Date(2026, 9, 19, 17, 5),
        systemInfo: {
          nexusand_version: '1.0.6',
          sing_box_version: '1.14.4-r1',
          sing_box_variant: 'base',
          openwrt_version: 'OpenWrt 25.12.5 r33051-f5dae5ece4',
          device_model: 'Xiaomi Mi Router AX3000T',
        } as StoreType['diagnosticsSystemInfo'],
        luciVersion: '1.0.6',
        service: {
          running: true,
          uptime: 60,
          last_error: '',
          core: {
            installed: true,
            binary: '1.14.4-r1',
            version: '1.14.4-r1',
            variant: 'base',
            outdated: false,
            required: '1.14.4-r1',
            problem: '',
          },
          foreign_sing_box: [],
          conflicts: [],
          memory: { total_kb: 239540, available_kb: 45476 },
          router_uptime: 1902323,
        },
      },
      {
        checks: '✓ Service — OK\n',
        log: 'nexusand: [info] NEXUS-AND started\n',
        nexusand_config: "config settings 'settings'\n",
        nftables: '',
        ip_rules: '105: from all fwmark 0x4000000/0x4000000 lookup nexusand\n',
      },
    );

    expect(text.split('\n').slice(0, 6)).toEqual([
      'NEXUS-AND diagnostic report · 2026-10-19 17:05',
      '',
      '== System ==',
      'NEXUS-AND 1.0.6 · sing-box-forkop 1.14.4-r1 (base)',
      'OpenWrt 25.12.5 r33051-f5dae5ece4 · Xiaomi Mi Router AX3000T',
      'Router up for 22 d · Memory: 44 MB of 234 MB free',
    ]);
    for (const heading of [
      '== Checks ==\n✓ Service — OK\n',
      '== Log ==\nnexusand: [info] NEXUS-AND started\n',
      '== NEXUS-AND configuration ==',
      '== nftables ==\nempty\n',
      '== Routing rules ==',
    ]) {
      expect(text).toContain(heading);
    }
    expect(text).not.toContain('sing-box configuration');
  });
});
