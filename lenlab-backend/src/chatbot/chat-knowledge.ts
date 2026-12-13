import { guidance } from './guidance.js';
import { GoogleGenAI } from '@google/genai';
import {
  Injectable,
  Logger,
  type OnModuleDestroy,
  type OnModuleInit,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { SupabaseService } from '../supabase/supabase.service.js';
import { normalized } from './chatbot-context.js';

export type DocumentRow = {
  kind: 'product' | 'faq';
  source_id: string;
  title: string;
  body: string;
  fingerprint: string;
  similarity: number | null;
};

export function rankDocuments(rows: DocumentRow[], query: string) {
  const words = [
    ...new Set(
      normalized(query)
        .split(' ')
        .filter(
          (w) =>
            w.length > 1 &&
            ![
              'toi',
              'minh',
              'cho',
              'muon',
              'mua',
              'tim',
              'co',
              'khong',
              'nao',
              'voi',
              'ban',
              'gi',
              'mot',
              'shop',
              'dang',
              'lien',
              'quan',
              'mon',
            ].includes(w),
        ),
    ),
  ];
  const frequency = new Map<string, number>();
  const phrase = normalized(query);
  const indexed = rows.map((doc) => {
    const title = new Set(normalized(doc.title).split(' '));
    const info = doc.kind === 'product' ? guidance.get(doc.title) : undefined;
    const text = normalized(
      [
        doc.title,
        doc.body,
        info?.kind,
        info?.colors.join(' '),
        info?.features.join(' '),
        info?.tags,
      ].join(' '),
    );
    const body = new Set(text.split(' '));
    for (const w of words)
      if (body.has(w)) frequency.set(w, (frequency.get(w) ?? 0) + 1);
    return { doc, text, title, body };
  });
  return indexed
    .map(({ doc, text, title, body }) => {
      const exactPhrase =
        words.length &&
        phrase.includes(' ') &&
        (' ' + text + ' ').includes(' ' + phrase + ' ')
          ? 0.35
          : 0;
      const lexical =
        words.reduce((s, w) => {
          if (!body.has(w)) return s;
          // Distinctive terms such as "hoodie" should outweigh common words like "phối".
          const rarity = Math.log(
            (1 + rows.length) / (1 + (frequency.get(w) ?? 0)),
          );
          return s + (title.has(w) ? 1 : 0.55) + 0.16 * rarity;
        }, 0) / Math.max(1, words.length);
      const semantic = Math.max(0, (doc.similarity ?? 0) - 0.45);
      return { doc, score: exactPhrase + lexical + semantic * 2 };
    })
    .filter((r) => r.score > 0.15)
    .sort((a, b) => b.score - a.score)
    .map((r) => r.doc);
}

@Injectable()
export class ChatKnowledge implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger(ChatKnowledge.name);
  private timer?: ReturnType<typeof setInterval>;
  private client?: GoogleGenAI;
  private running = false;
  private retryAfter = 0;
  private readonly model: string;
  constructor(
    private readonly db: SupabaseService,
    config: ConfigService,
  ) {
    this.model =
      config.get<string>('GEMINI_EMBEDDING_MODEL') || 'gemini-embedding-2';
    const key = config.get<string>('GEMINI_API_KEY');
    if (key && config.get('CHAT_EMBEDDINGS') !== 'false')
      this.client = new GoogleGenAI({
        apiKey: key,
        httpOptions: { retryOptions: { attempts: 1 } },
      });
  }

  onModuleInit() {
    if (!this.client || process.env.NODE_ENV === 'test') return;
    void this.sync();
    this.timer = setInterval(() => void this.sync(), 5 * 60_000);
    this.timer.unref();
  }

  onModuleDestroy() {
    clearInterval(this.timer);
  }

  private async embed(text: string, query: boolean) {
    if (!this.client || Date.now() < this.retryAfter) return;
    const modern = this.model === 'gemini-embedding-2';
    try {
      const result = await this.client.models.embedContent({
        model: this.model,
        contents: modern
          ? (query
              ? 'task: search result | query: '
              : 'title: LENLAB | text: ') + text
          : text,
        config: {
          outputDimensionality: 768,
          ...(modern
            ? {}
            : { taskType: query ? 'RETRIEVAL_QUERY' : 'RETRIEVAL_DOCUMENT' }),
          httpOptions: { timeout: query ? 2200 : 8000 },
        },
      });
      const values = result.embeddings?.[0]?.values;
      if (
        values?.length !== 768 ||
        !values.every(Number.isFinite) ||
        !values.some((x) => x !== 0)
      )
        throw new Error('Invalid vector');
      return values;
    } catch {
      this.retryAfter = Date.now() + 60000;
      this.log.warn('Embedding unavailable. Using keyword retrieval.');
    }
  }

  async sync() {
    if (this.running || !this.client) return;
    this.running = true;
    try {
      const [sources, cache] = await Promise.all([
        this.db.client
          .from('chat_sources')
          .select('*')
          .order('source_id')
          .abortSignal(AbortSignal.timeout(8000)),
        this.db.client
          .from('chat_knowledge')
          .select('kind,source_id,fingerprint')
          .eq('model', this.model)
          .abortSignal(AbortSignal.timeout(8000)),
      ]);
      if (sources.error || cache.error) throw new Error();
      const key = (r: {
        kind: string;
        source_id: string;
        fingerprint: string;
      }) => [r.kind, r.source_id, r.fingerprint].join(':');
      const known = new Set(cache.data.map(key));
      for (const doc of sources.data) {
        if (known.has(key(doc))) continue;
        const embedding = await this.embed(doc.body, false);
        if (!embedding) break;
        const { error } = await this.db.client
          .from('chat_knowledge')
          .upsert(
            {
              kind: doc.kind,
              source_id: doc.source_id,
              fingerprint: doc.fingerprint,
              model: this.model,
              embedding,
              indexed_at: new Date().toISOString(),
            },
            { onConflict: 'kind,source_id' },
          )
          .abortSignal(AbortSignal.timeout(8000));
        if (error) throw new Error();
      }
    } catch {
      this.log.warn('Knowledge sync incomplete. Will retry on next cycle.');
    } finally {
      this.running = false;
    }
  }

  async search(text: string, signal: AbortSignal): Promise<DocumentRow[]> {
    try {
      const vector = await this.embed(text, true);
      const { data, error } = await this.db.client
        .rpc('chat_candidates', {
          q: vector ?? null,
          embedding_model: this.model,
        })
        .abortSignal(AbortSignal.any([signal, AbortSignal.timeout(3000)]));
      if (error) throw new Error();
      return rankDocuments(data, text);
    } catch {
      this.log.warn('Knowledge search unavailable. Using catalog tools.');
      return [];
    }
  }
}
