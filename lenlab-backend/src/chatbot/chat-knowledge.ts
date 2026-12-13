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
            ].includes(w),
        ),
    ),
  ];
  return rows
    .map((doc) => {
      const title = new Set(normalized(doc.title).split(' '));
      const body = new Set(normalized(doc.body).split(' '));
      const lexical =
        words.reduce(
          (s, w) => s + (title.has(w) ? 1 : body.has(w) ? 0.55 : 0),
          0,
        ) / Math.max(1, words.length);
      const semantic = Math.max(0, (doc.similarity ?? 0) - 0.45);
      return { doc, score: lexical + semantic * 2 };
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
