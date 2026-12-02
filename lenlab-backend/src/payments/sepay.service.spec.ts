import { describe, it, expect, vi } from 'vitest';
import { PaymentsService } from './payments.service.js';

describe('SePay webhook', () => {
  const testAccount = 'TESTRECEIVINGACCOUNT';
  const reference = 'LL123456781234423482341234567890AB';
  function setup() {
    const rpc = vi.fn().mockResolvedValue({ data: 'confirmed', error: null });
    const values: Record<string, string> = { SEPAY_BANK_CODE: 'MB', SEPAY_BANK_ACCOUNT: testAccount, SEPAY_BANK_HOLDER: 'TEST', SEPAY_WEBHOOK_KEY: 'secret' };
    const config = { get: (key: string) => values[key] };
    const service = new PaymentsService({client: {rpc}} as any, {} as any, {} as any, {} as any, config as any);
    return {service, rpc};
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
});
