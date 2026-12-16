import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({ callUbus: vi.fn() }));

vi.mock('../../../helpers/callUbus', () => ({
  callUbus: mocks.callUbus,
}));

async function freshFeed() {
  vi.resetModules();
  return import('../nexusandLogFeed.service');
}

const gone = { success: false, message: 'Object not found', unavailable: true };

beforeEach(() => {
  mocks.callUbus.mockReset();
});

describe('the log feed', () => {
  it('starts from where the log stands and takes only the lines after it', async () => {
    mocks.callUbus.mockResolvedValue({ success: true, data: { cursor: 3 } });
    const feed = await freshFeed();

    const lines: string[] = [];
    feed.startNexusAndLogFeed((line) => lines.push(line));
    feed.takeNexusAndLogLines({ cursor: 3, lines: ['nexusand: old'] });
    await feed.placeNexusAndLogFeed();
    feed.takeNexusAndLogLines({ cursor: 4, lines: ['nexusand: new'] });

    expect(lines).toEqual(['nexusand: new']);
    expect(feed.getNexusAndLogCursor()).toBe(4);
  });

  it('goes on from the cursor of the page it took over from', async () => {
    const feed = await freshFeed();

    feed.startNexusAndLogFeed(() => {}, 7);
    await feed.placeNexusAndLogFeed();

    expect(feed.getNexusAndLogCursor()).toBe(7);
    expect(mocks.callUbus).not.toHaveBeenCalled();
  });

  it('asks where the log stands again once the state service is back', async () => {
    mocks.callUbus
      .mockResolvedValueOnce(gone)
      .mockResolvedValueOnce({ success: true, data: { cursor: 5 } });
    const feed = await freshFeed();

    feed.startNexusAndLogFeed(() => {});
    await feed.placeNexusAndLogFeed();
    expect(feed.getNexusAndLogCursor()).toBeUndefined();

    await feed.placeNexusAndLogFeed();
    expect(feed.getNexusAndLogCursor()).toBe(5);
  });
});
