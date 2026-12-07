import { describe, it, expect, vi } from 'vitest';
import { PaymentsService } from './payments.service.js';

describe('SePay webhook', () => {
  const testAccount = 'TESTRECEIVINGACCOUNT';
  const reference = 'LL123456781234423482341234567890AB';
  function setup() {
    const rpc = vi.fn().mockResolvedValue({ data: 'confirmed', error: null });
    const values: Record<string, string> = { SEPAY_BANK_CODE: 'MB', SEPAY_BANK_ACCOUNT: testAccount, SEPAY_BANK_HOLDER: 'TEST', SEPAY_WEBHOOK_KEY: 'secret' };
    const config = { get: (key: string) => values[key] };
    const maybeSingle = vi.fn().mockResolvedValue({data: {order_code:'WOOL-12345678-1234-4234-8234-1234567890ab'}, error:null});
    const eq = vi.fn();
    eq.mockReturnValue({eq, maybeSingle});
    const select = vi.fn().mockReturnValue({eq});
    const from = vi.fn().mockReturnValue({select});
    const service = new PaymentsService({client: {rpc, from}} as any, {} as any, {} as any, {} as any, config as any);
    return {service, rpc, from, eq, maybeSingle};
  }
  const payload = { id: 123, accountNumber: testAccount, transferType: 'in', transferAmount: 50000, content: `Chuyen khoan ${reference}` };
  it('rejects an invalid key without changing orders', async () => {
    const {service, rpc} = setup();
    await expect(service.handleSepayWebhook('Apikey wrong', payload)).rejects.toThrow();
    expect(rpc).not.toHaveBeenCalled();
  });
  it('passes the transaction and exact order reference to the atomic database function', async () => {
    const {service, rpc} = setup();
    await expect(service.handleSepayWebhook('Apikey secret', payload)).resolves.toEqual({success:true});
    expect(rpc).toHaveBeenCalledWith('confirm_sepay_payment', {p_transaction_id:'123', p_order_code:'WOOL-12345678-1234-4234-8234-1234567890ab', p_amount:50000});
  });
  it('ignores transfers to another bank account', async () => {
    const {service, rpc} = setup();
    await service.handleSepayWebhook('Apikey secret', {...payload, accountNumber:'TESTOTHERACCOUNT'});
    expect(rpc).not.toHaveBeenCalled();
  });

  it('uses the short display code in the QR and returned transfer instructions', async () => {
    const {service, from, eq, maybeSingle} = setup();
    maybeSingle.mockResolvedValue({data: {
      display_code:'LEN-000123', payment_method:'bankTransfer', status:'pending',
      payment_status:'pending', total_amount:50000,
    } as any, error:null});
    const result = await service.getBankTransferInfo('WOOL-12345678-1234-4234-8234-1234567890ab', 'owner');
    expect(result.reference).toBe('LEN000123');
    expect(new URL(result.qrUrl).searchParams.get('des')).toBe('LEN000123');
    expect(from).toHaveBeenCalledWith('orders');
    expect(eq).toHaveBeenCalledWith('user_id', 'owner');
  });

  it('resolves a short reference to the original order before atomic confirmation', async () => {
    const {service, rpc, eq} = setup();
    await service.handleSepayWebhook('Apikey secret', {...payload, content:'Thanh toan LEN000123'});
    expect(eq).toHaveBeenCalledWith('display_code', 'LEN-000123');
    expect(rpc).toHaveBeenCalledWith('confirm_sepay_payment', {
      p_transaction_id:'123',p_order_code:'WOOL-12345678-1234-4234-8234-1234567890ab',p_amount:50000,
    });
  });

  it('rejects an expired order QR and includes the server deadline for a pending order', async () => {
    const {service, maybeSingle} = setup();
    const order = {
      display_code:'LEN-000123', payment_method:'bankTransfer', status:'pending',
      payment_status:'pending', total_amount:50000,
    };
    maybeSingle.mockResolvedValueOnce({data:{
      ...order, payment_expires_at:new Date(Date.now()-1000).toISOString(),
    } as any, error:null});
    await expect(service.getBankTransferInfo('WOOL-12345678-1234-4234-8234-1234567890ab', 'owner'))
      .rejects.toThrow('hết hạn thanh toán');
    const deadline = new Date(Date.now()+900000).toISOString();
    maybeSingle.mockResolvedValueOnce({data:{
      ...order, payment_expires_at:deadline,
    } as any, error:null});
    const info = await service.getBankTransferInfo('WOOL-12345678-1234-4234-8234-1234567890ab', 'owner');
    expect(info.expiresAt).toBe(deadline);
    expect(Number.isFinite(Date.parse(info.serverTime))).toBe(true);
  });

  it.each(['LEN000123 LEN000124', `LEN000123 ${reference}`, 'XLEN000123', 'LEN000123X', 'LEN123'])(
    'ignores ambiguous or malformed references %s', async content => {
      const {service, rpc, from} = setup();
      await service.handleSepayWebhook('Apikey secret', {...payload, content});
      expect(rpc).not.toHaveBeenCalled();
      expect(from).not.toHaveBeenCalled();
    },
  );

  it('ignores an unknown short code and retries lookup failures', async () => {
    const {service, rpc, maybeSingle} = setup();
    maybeSingle.mockResolvedValueOnce({data:null, error:null});
    await service.handleSepayWebhook('Apikey secret', {...payload,content:'LEN000123'});
    expect(rpc).not.toHaveBeenCalled();
    maybeSingle.mockResolvedValueOnce({data:null, error:{message:'offline'}});
    await expect(service.handleSepayWebhook('Apikey secret', {...payload,content:'LEN000123'})).rejects.toThrow('Không thể tra cứu');
    expect(rpc).not.toHaveBeenCalled();
  });
});
