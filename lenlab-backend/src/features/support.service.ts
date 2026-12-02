import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
@Injectable()
export class SupportService {
  constructor(private readonly db: SupabaseService) {}
  async history(userId: string) {
    const { data, error } = await this.db.client
      .from('chat_support_logs')
      .select('id,user_id,admin_id,message,sender_type,created_at')
      .eq('user_id', userId)
      .order('created_at')
      .limit(500);
    if (error) throw new ServiceUnavailableException('Không thể tải hội thoại');
    return data ?? [];
  }
  async send(
    userId: string,
    senderId: string,
    type: 'admin' | 'user',
    message: string,
  ) {
    const { data, error } = await this.db.client
      .from('chat_support_logs')
      .insert({
        user_id: userId,
        session_id: userId,
        admin_id: type === 'admin' ? senderId : null,
        sender_type: type,
        message: message.trim(),
      })
      .select('id,user_id,admin_id,message,sender_type,created_at')
      .single();
    if (error) throw new ServiceUnavailableException('Không gửi được tin nhắn');
    return data;
  }
}
