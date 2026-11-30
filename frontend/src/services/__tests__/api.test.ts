import { afterEach, describe, expect, it, vi } from 'vitest';

async function freshApi() {
  vi.resetModules();
  const values = new Map<string, string>();
  vi.stubGlobal('sessionStorage', {
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => values.set(key, value)
  });
  return (await import('../api')).api;
}

afterEach(() => { vi.unstubAllGlobals(); vi.restoreAllMocks(); });

describe('guest session initialization', () => {
  it('shares one request across simultaneous callers and keeps identity consistent', async () => {
    const api = await freshApi();
    const fetchMock = vi.fn(async () => ({
      ok: true, json: async () => ({ guest_token: 'only-token' })
    }));
    vi.stubGlobal('fetch', fetchMock);
    expect(await Promise.all([api.getGuestToken(), api.getGuestToken(), api.getGuestToken()]))
      .toEqual(['only-token', 'only-token', 'only-token']);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(await api.getGuestToken()).toBe('only-token');
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('permits retrying after a failed guest initialization', async () => {
    const api = await freshApi();
    const fetchMock = vi.fn()
      .mockResolvedValueOnce({ ok: false })
      .mockResolvedValueOnce({ ok: true, json: async () => ({ guest_token: 'retry-token' }) });
    vi.stubGlobal('fetch', fetchMock);
    await expect(api.getGuestToken()).rejects.toThrow();
    expect(await api.getGuestToken()).toBe('retry-token');
  });
});
