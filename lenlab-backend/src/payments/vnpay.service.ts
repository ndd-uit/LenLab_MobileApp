import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as crypto from 'crypto';
import { format } from 'date-fns';

@Injectable()
export class VNPayService {
  private readonly logger = new Logger(VNPayService.name);

  constructor(private readonly config: ConfigService) {}

  createPaymentUrl(orderCode: string, amount: number, ipAddr = '127.0.0.1'): string {
    const tmnCode = this.config.get<string>('VNPAY_TMN_CODE') || 'DEMO1234';
    const secretKey = this.config.get<string>('VNPAY_HASH_SECRET') || 'SANDBOX_HASH_SECRET';
    const vnpUrl = this.config.get<string>('VNPAY_URL') || 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html';
    const returnUrl = this.config.get<string>('VNPAY_RETURN_URL') || 'http://localhost:3000/api/payments/vnpay/return';

    const date = new Date();
    const createDate = format(date, 'yyyyMMddHHmmss');

    const vnpParams: Record<string, string> = {
      vnp_Version: '2.1.0',
      vnp_Command: 'pay',
      vnp_TmnCode: tmnCode,
      vnp_Locale: 'vn',
      vnp_CurrCode: 'VND',
      vnp_TxnRef: orderCode,
      vnp_OrderInfo: `Thanh toan don hang ${orderCode}`,
      vnp_OrderType: 'other',
      vnp_Amount: String(Math.round(amount * 100)),
      vnp_ReturnUrl: returnUrl,
      vnp_IpAddr: ipAddr,
      vnp_CreateDate: createDate,
    };

    const sortedParams = this.sortObject(vnpParams);
    const signData = new URLSearchParams(sortedParams).toString();
    const hmac = crypto.createHmac('sha512', secretKey);
    const signed = hmac.update(Buffer.from(signData, 'utf-8')).digest('hex');

    sortedParams['vnp_SecureHash'] = signed;
    return `${vnpUrl}?${new URLSearchParams(sortedParams).toString()}`;
  }

  verifyIpn(query: Record<string, any>): { isValid: boolean; orderCode: string; rspCode: string; amount: number } {
    const secureHash = query['vnp_SecureHash'];
    const clonedQuery = { ...query };
    delete clonedQuery['vnp_SecureHash'];
    delete clonedQuery['vnp_SecureHashType'];

    const sortedParams = this.sortObject(clonedQuery);
    const signData = new URLSearchParams(sortedParams).toString();
    const secretKey = this.config.get<string>('VNPAY_HASH_SECRET') || 'SANDBOX_HASH_SECRET';
    const hmac = crypto.createHmac('sha512', secretKey);
    const checkSum = hmac.update(Buffer.from(signData, 'utf-8')).digest('hex');

    const isValid = secureHash === checkSum;
    const orderCode = query['vnp_TxnRef'] || '';
    const rspCode = query['vnp_ResponseCode'] || '';
    const amount = Number(query['vnp_Amount'] || 0) / 100;

    return { isValid, orderCode, rspCode, amount };
  }

  private sortObject(obj: Record<string, any>): Record<string, string> {
    const sorted: Record<string, string> = {};
    const keys = Object.keys(obj).sort();
    for (const key of keys) {
      if (obj[key] !== null && obj[key] !== undefined && obj[key] !== '') {
        sorted[key] = String(obj[key]);
      }
    }
    return sorted;
  }
}

