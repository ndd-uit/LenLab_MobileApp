import { describe, it, expect, vi } from 'vitest';
import {
  ChatKnowledge,
  rankDocuments,
  type DocumentRow,
} from './chat-knowledge.js';

const doc: DocumentRow = {
  kind: 'product',
  title: 'Móc khóa dâu tây',
  source_id: 'a',
  body: 'Quà tặng dễ thương',
  fingerprint: 'hash',
  similarity: null,
};
describe('Knowledge sync', () => {
  it('indexes only changed sources and never writes to the catalog', async () => {
    const upsert = vi.fn(() => ({
      abortSignal: async () => ({ error: null }),
    }));
    const from = vi.fn((table: string) => {
      const q = {
        select: () => q,
        order: () => q,
        eq: () => q,
        abortSignal: async () => ({
          data:
            table === 'chat_sources'
              ? [doc, { ...doc, source_id: 'b' }]
              : [doc],
        }),
        upsert,
      };
      return q;
    });
    const service = new ChatKnowledge(
      { client: { from } } as any,
      { get: () => undefined } as any,
    );
    const embedContent = vi.fn(async () => ({
      embeddings: [{ values: Array(768).fill(0.01) }],
    }));
    Object.assign(service, { client: { models: { embedContent } } });
    await service.sync();
    expect(embedContent).toHaveBeenCalledTimes(1);
    expect(upsert).toHaveBeenCalledWith(
      expect.objectContaining({ source_id: 'b' }),
      expect.anything(),
    );
    expect(from.mock.calls.map((c) => c[0])).toEqual([
      'chat_sources',
      'chat_knowledge',
      'chat_knowledge',
    ]);
  });
  it('keeps Vietnamese keyword results without embeddings', async () => {
    const rpc = vi.fn(() => ({ abortSignal: async () => ({ data: [doc] }) }));
    const service = new ChatKnowledge(
      { client: { rpc } } as any,
      { get: () => undefined } as any,
    );
    expect(await service.search('moc khoa', AbortSignal.timeout(500))).toEqual([
      doc,
    ]);
    expect(rpc).toHaveBeenCalledWith(
      'chat_candidates',
      expect.objectContaining({ q: null }),
    );
  });
  it('finds a related document without an exact keyword', () => {
    const semantic = { ...doc, similarity: 0.85 };
    expect(rankDocuments([doc, semantic], 'phụ kiện cặp sách')).toEqual([
      semantic,
    ]);
  });
});
