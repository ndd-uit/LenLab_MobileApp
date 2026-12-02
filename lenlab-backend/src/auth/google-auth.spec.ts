import { describe, expect, it, vi } from 'vitest';
import { OAuth2Client } from 'google-auth-library';
import { AuthService } from './auth.service.js';

describe('Google authentication', () => {
  it('rejects an invalid token before accessing user records', async () => {
    const verifier = vi.spyOn(OAuth2Client.prototype, 'verifyIdToken').mockRejectedValueOnce(new Error('invalid'));
    const from = vi.fn();
    const auth = new AuthService({client:{from}} as any, {} as any, {} as any, {} as any, {get:()=> 'client-id'} as any);
    await expect(auth.google({token:'invalid'})).rejects.toThrow('Không thể xác minh tài khoản Google');
    expect(from).not.toHaveBeenCalled();
    verifier.mockRestore();
  });
  it('does not link an existing password account solely by email', async () => {
    const verifier = vi.spyOn(OAuth2Client.prototype, 'verifyIdToken').mockResolvedValueOnce({getPayload:()=>({sub:'google-sub',email:'test@example.com',email_verified:true})} as any);
    const maybeSingle = vi.fn().mockResolvedValueOnce({data:null,error:null}).mockResolvedValueOnce({data:{id:'existing'},error:null});
    const chain = {select:()=>chain,eq:()=>chain,maybeSingle};
    const auth = new AuthService({client:{from:()=>chain}} as any, {} as any, {} as any, {} as any, {get:()=> 'client-id'} as any);
    await expect(auth.google({token:'valid'})).rejects.toThrow('Email đã có tài khoản');
    verifier.mockRestore();
  });
});
