import {
  BadRequestException,
  ConflictException,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { careFaq, currentFaq } from '../chatbot/guidance.js';
import type { SupabaseService } from '../supabase/supabase.service.js';

type Faq = {
  id: string;
  question: string;
  answer: string;
  category: string | null;
  keywords: string[] | null;
  is_active: boolean;
};

// Built-in care IDs stay stable even when a shop renames a question.
// Only the first explicit edit creates a row. Reads never seed the database.
const overrides = new Map(
  careFaq.map((item) => [
    item.id,
    'faca0000-4c45-4e4c-8042-' + item.id.slice(5).padStart(12, '0'),
  ]),
);
const defaultsById = new Map(
  careFaq.map((item) => [overrides.get(item.id)!, item.id]),
);
const title = (question: string) =>
  question.normalize('NFC').trim().replace(/\s+/g, ' ').toLowerCase();

export async function readFaqCatalog(
  db: SupabaseService,
  signal = AbortSignal.timeout(8000),
) {
  const stored: Faq[] = [];
  const batch = 500;
  for (let start = 0; ; start += batch) {
    const { data, error } = await db.client
      .from('faq_items')
      .select('id,question,answer,category,keywords,is_active')
      .order('created_at')
      .order('id')
      .range(start, start + batch - 1)
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException(
        'Không tải được câu hỏi thường gặp',
      );
    stored.push(...(data ?? []));
    if ((data?.length ?? 0) < batch) break;
  }
  const ids = new Set(stored.map((row) => row.id));
  const titles = new Set(stored.map((row) => title(row.question)));
  // Resolve overrides before filtering visibility so hiding a default never revives it.
  const rows: Faq[] = [];
  const edited = new Map<string, Faq>();
  for (const row of stored) {
    const originalId = defaultsById.get(row.id);
    if (originalId) {
      edited.set(originalId, currentFaq({ ...row, id: originalId }));
    } else {
      rows.push(currentFaq(row));
    }
  }
  // Keep each built-in on the same page when its first override is saved.
  for (const item of careFaq) {
    const override = edited.get(item.id);
    if (override) rows.push(override);
    else if (!titles.has(title(item.question))) {
      rows.push({ ...item, is_active: true });
    }
  }
  return { rows, ids };
}

export async function prepareFaqWrite(
  db: SupabaseService,
  id: string | undefined,
  patch: Record<string, unknown>,
) {
  const { rows, ids } = await readFaqCatalog(db);
  const previous = rows.find((row) => row.id === id);
  if (id && !previous) throw new NotFoundException('Câu hỏi không còn tồn tại');
  if ('is_active' in patch && typeof patch.is_active !== 'boolean') {
    throw new BadRequestException('Trạng thái không hợp lệ');
  }
  if (typeof patch.question === 'string') {
    const key = title(patch.question);
    if (
      rows.some((row) => row.id !== id && title(row.question) === key) ||
      careFaq.some(
        (item) =>
          item.id !== id &&
          title(item.question) === key &&
          (!previous || title(previous.question) !== key),
      )
    ) {
      throw new ConflictException('Câu hỏi đã tồn tại. Hãy sửa câu hỏi cũ.');
    }
  }
  if (Array.isArray(patch.keywords)) {
    patch.keywords = [
      ...new Set(patch.keywords.map((s: string) => s.trim()).filter(Boolean)),
    ];
  }
  if (!id) return { id, data: { is_active: false, ...patch } };
  const storageId = overrides.get(id);
  if (!storageId || ids.has(storageId))
    return { id: storageId ?? id, data: patch };
  return { id: undefined, data: { ...previous, ...patch, id: storageId } };
}
