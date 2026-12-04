import { BadRequestException } from '@nestjs/common';

export function adminListPage(value: string): number {
  if (typeof value !== 'string' || !/^\d+$/.test(value)) {
    throw new BadRequestException('Trang không hợp lệ.');
  }
  const page = Number(value);
  if (page < 1 || page > 2147483647) {
    throw new BadRequestException('Trang không hợp lệ.');
  }
  return page;
}

export function adminListSearch(value: string): string {
  if (typeof value !== 'string' || value.length > 255) {
    throw new BadRequestException('Từ khóa tìm kiếm không hợp lệ.');
  }
  return value.trim();
}

export function adminListFilter(value: string | undefined, allowed: string[]): string | null {
  if (value === undefined) return null;
  if (!allowed.includes(value)) throw new BadRequestException('Bộ lọc không hợp lệ.');
  return value;
}
