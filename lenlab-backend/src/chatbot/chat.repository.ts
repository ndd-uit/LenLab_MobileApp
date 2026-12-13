import {
  deliveredStatuses,
  salesProjection,
} from '../products/delivered-sales.js';
import {
  BadRequestException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import {
  chatProductFields,
  productCard,
  saleable,
  type ChatTurn,
  type ChatResponse,
  type ChatProductCard,
} from './chatbot-context.js';

export interface HistoryCursor {
  created_at: string;
  id: string;
}
export interface ChatMessageRow extends HistoryCursor {
  sender_type: 'user' | 'bot';
  content: string;
  product_ids: string[];
}
const messageFields = 'id,sender_type,content,product_ids,created_at';
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export type ChatClaim =
  | { status: 'claimed' | 'pending' | 'conflict' }
  | { status: 'completed'; response: ChatResponse };

export function decodeCursor(raw?: string): HistoryCursor | undefined {
  if (!raw) return undefined;
  try {
    if (raw.length > 256 || !/^[A-Za-z0-9_-]+$/.test(raw)) throw new Error();
    const value = JSON.parse(Buffer.from(raw, 'base64url').toString('utf8'));
    if (
      !uuid.test(value.id) ||
      typeof value.created_at !== 'string' ||
      !/^\d{4}-\d{2}-\d{2}T[\d:.]+(?:Z|\+00:00)$/.test(value.created_at) ||
      !Number.isFinite(Date.parse(value.created_at))
    )
      throw new Error();
    return { id: value.id, created_at: value.created_at };
  } catch {
    throw new BadRequestException(
      'Mốc lịch sử không hợp lệ. Vui lòng tải lại hội thoại.',
    );
  }
}

@Injectable()
export class ChatRepository {
  constructor(private readonly supabase: SupabaseService) {}

  async claimRequest(
    userId: string,
    requestId: string,
    message: string,
    ownerId: string,
    signal = AbortSignal.timeout(8000),
  ): Promise<ChatClaim> {
    const { data, error } = await this.supabase.client
      .rpc('claim_chatbot_request', {
        p_user_id: userId,
        p_request_id: requestId,
        p_message: message,
        p_owner_id: ownerId,
      })
      .abortSignal(signal);
    if (
      error ||
      !data ||
      !['claimed', 'pending', 'conflict', 'completed'].includes(data.status)
    )
      throw new ServiceUnavailableException(
        'Không thể kiểm tra lần gửi. Vui lòng thử lại.',
      );
    return data as ChatClaim;
  }

  async releaseRequest(userId: string, requestId: string, ownerId: string) {
    const { error } = await this.supabase.client
      .rpc('release_chatbot_request', {
        p_user_id: userId,
        p_request_id: requestId,
        p_owner_id: ownerId,
      })
      .abortSignal(AbortSignal.timeout(5000));
    if (error)
      throw new ServiceUnavailableException('Không thể giải phóng lần gửi.');
  }

  async completeRequest(
    userId: string,
    requestId: string,
    ownerId: string,
    reply: string,
    ids: string[],
    products: ChatProductCard[],
    source: 'faq' | 'gemini',
    signal = AbortSignal.timeout(8000),
  ): Promise<ChatResponse> {
    const { data, error } = await this.supabase.client
      .rpc('complete_chatbot_request', {
        p_user_id: userId,
        p_request_id: requestId,
        p_owner_id: ownerId,
        p_reply: reply,
        p_product_ids: ids,
        p_products: products,
        p_source: source,
      })
      .abortSignal(signal);
    if (
      error ||
      !data ||
      typeof data.reply !== 'string' ||
      data.messages?.length !== 2
    )
      throw new ServiceUnavailableException(
        'Không lưu được hội thoại. Vui lòng thử lại.',
      );
    return data as ChatResponse;
  }

  async faq(signal = AbortSignal.timeout(8000)) {
    const { data, error } = await this.supabase.client
      .from('faq_items')
      .select('question,answer,keywords')
      .eq('is_active', true)
      .order('question')
      .limit(100)
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException('Không thể tải dữ liệu hỗ trợ');
    return data ?? [];
  }

  async searchProducts(
    query: string,
    minPrice = 0,
    maxPrice = 1_000_000_000,
    signal = AbortSignal.timeout(8000),
  ) {
    // Inner join excludes products with no available, correctly priced option before LIMIT.
    let request = this.supabase.client
      .from('products')
      .select(
        chatProductFields
          .replace('product_variants(', 'product_variants!inner(')
          .replace(',product_images(id,url,is_primary,sort_order)', ''),
      )
      .eq('status', 'active')
      .or('type.eq.physical,type.is.null')
      .gt('product_variants.stock', 0)
      .gte('product_variants.price', minPrice)
      .lte('product_variants.price', maxPrice);
    // Toy names typically start with the animal (thỏ bông, gấu bông…).
    if (query === 'thú bông') query = 'bông';
    if (query)
      request = request.ilike('name', `%${query.replace(/[\\%_]/g, '\\$&')}%`);
    const { data, error } = await request
      .order('name')
      .order('id')
      .limit(query ? 8 : 24)
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException(
        'Không tải được sản phẩm để tư vấn. Vui lòng thử lại.',
      );
    return (data ?? []).filter(saleable);
  }

  async products(ids: string[], signal = AbortSignal.timeout(8000)) {
    if (!ids.length) return [];
    const { data, error } = await this.supabase.client
      .from('products')
      .select(`${chatProductFields},${salesProjection}` as const)
      .in('sales.orders.status', deliveredStatuses)
      .in('id', ids)
      .eq('status', 'active')
      .or('type.eq.physical,type.is.null')
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException(
        'Không thể tải sản phẩm gợi ý. Vui lòng thử lại.',
      );
    return (data ?? []).filter(saleable);
  }

  async cards(ids: string[], signal = AbortSignal.timeout(8000)) {
    const rows = new Map(
      (await this.products(ids, signal)).map((row) => [row.id, row]),
    );
    return ids
      .filter((id) => rows.has(id))
      .map((id) => productCard(rows.get(id)));
  }

  async recentHistory(
    userId: string,
    signal = AbortSignal.timeout(8000),
  ): Promise<ChatTurn[]> {
    const { data, error } = await this.supabase.client
      .from('chat_messages')
      .select(messageFields)
      .eq('user_id', userId)
      .in('sender_type', ['user', 'bot'])
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .limit(12)
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException(
        'Không thể tải ngữ cảnh trò chuyện. Vui lòng thử lại.',
      );
    const turns: ChatTurn[] = (data ?? [])
      .slice()
      .reverse()
      .filter((row) => typeof row.content === 'string' && row.content.trim())
      .map((row) => ({
        role: row.sender_type === 'user' ? 'user' : 'model',
        text:
          row.content.slice(0, 3000) +
          (row.sender_type === 'bot' && row.product_ids?.length
            ? `\nID sản phẩm đã gợi ý: ${row.product_ids.join(', ')}`
            : ''),
      }));
    while (turns[0]?.role === 'model') turns.shift();
    return turns;
  }

  async savePair(
    userId: string,
    message: string,
    reply: string,
    ids: string[],
    signal = AbortSignal.timeout(8000),
  ) {
    const now = Date.now();
    const { data, error } = await this.supabase.client
      .from('chat_messages')
      .insert([
        {
          user_id: userId,
          sender_type: 'user',
          content: message,
          product_ids: [],
          created_at: new Date(now).toISOString(),
        },
        {
          user_id: userId,
          sender_type: 'bot',
          content: reply,
          product_ids: ids,
          created_at: new Date(now + 1).toISOString(),
        },
      ])
      .select(messageFields)
      .abortSignal(signal);
    if (error || data?.length !== 2)
      throw new ServiceUnavailableException(
        'Không lưu được hội thoại. Vui lòng thử lại.',
      );
    return (data as ChatMessageRow[]).sort((a, b) =>
      a.created_at.localeCompare(b.created_at),
    );
  }

  async history(userId: string, before?: string) {
    const signal = AbortSignal.timeout(10000);
    const cursor = decodeCursor(before);
    let query = this.supabase.client
      .from('chat_messages')
      .select(messageFields)
      .eq('user_id', userId)
      .in('sender_type', ['user', 'bot']);
    if (cursor)
      query = query.or(
        `created_at.lt.${cursor.created_at},and(created_at.eq.${cursor.created_at},id.lt.${cursor.id})`,
      );
    const { data, error } = await query
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .limit(31)
      .abortSignal(signal);
    if (error)
      throw new ServiceUnavailableException('Không thể tải lịch sử trò chuyện');
    const rows = (data ?? []).slice(0, 30) as ChatMessageRow[];
    const oldest = rows.at(-1);
    const nextCursor =
      (data?.length ?? 0) > 30 && oldest
        ? Buffer.from(
            JSON.stringify({ created_at: oldest.created_at, id: oldest.id }),
          ).toString('base64url')
        : null;
    const ids = [
      ...new Set(
        rows.flatMap((row) =>
          row.sender_type === 'bot' ? (row.product_ids ?? []) : [],
        ),
      ),
    ];
    const cards = new Map(
      (await this.cards(ids, signal)).map((card) => [card.id, card]),
    );
    return {
      messages: rows.reverse().map((row) => ({
        ...row,
        products:
          row.sender_type === 'bot'
            ? (row.product_ids ?? [])
                .filter((id) => cards.has(id))
                .map((id) => cards.get(id))
            : [],
      })),
      nextCursor,
    };
  }
}
