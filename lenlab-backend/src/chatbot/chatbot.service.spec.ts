import { careFaq } from './guidance.js';
import { checkoutMethods } from './support-intent.js';
import { ServiceUnavailableException } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import { ChatbotService } from './chatbot.service.js';
import { catalogContext, faqMatch } from './chatbot-context.js';
import { ChatRepository, decodeCursor } from './chat.repository.js';
import { ChatTools } from './chat.tools.js';

const hat = {
  id: 'hat',
  name: 'Mũ xanh',
  status: 'active',
  type: 'physical',
  price: 999999,
  categories: { name: 'Mũ len' },
  product_images: [{ url: 'https://images.test/hat.webp', is_primary: true }],
  product_variants: [
    { name: 'Xanh', price: 66000, stock: 4 },
    { name: 'Đen', price: 80000, stock: 0 },
  ],
};

function setup() {
  const reads: any[] = [];
  const inserts: any[] = [];
  const state = {
    faq: [] as any[],
    products: [hat] as any[],
    history: [] as any[],
    catalogError: false,
    historyError: false,
    insertError: false,
  };
  const from = vi.fn((table: string) => {
    const read: any = { table, filters: [], orders: [] };
    reads.push(read);
    const query: any = {
      select: (fields: string) => {
        read.fields = fields;
        return query;
      },
      eq: (key: string, value: any) => {
        read.filters.push([key, value]);
        return query;
      },
      in: (key: string, value: any) => {
        read.filters.push([key, value]);
        return query;
      },
      range: () => query,
      gt: () => query,
      abortSignal: () => query,
      gte: () => query,
      lte: () => query,
      ilike: (key: string, value: string) => {
        read.filters.push([key, value]);
        return query;
      },
      or: (value: string) => {
        read.or = value;
        return query;
      },
      order: (key: string, opts: any) => {
        read.orders.push([key, opts]);
        return query;
      },
      limit: (limit: number) => {
        read.limit = limit;
        return query;
      },
      insert: (rows: any) => {
        inserts.push(rows);
        return {
          select: () => ({
            abortSignal: async () => ({
              data: rows.map((row: any, i: number) => ({
                ...row,
                id: 'new-' + i,
              })),
              error: state.insertError ? {} : null,
            }),
          }),
        };
      },
      then: (resolve: any, reject: any) => {
        const data =
          table === 'faq_items'
            ? state.faq.map((row, index) => ({ id: String(index), is_active: true, ...row }))
            : table === 'products'
              ? state.products
              : state.history;
        const error =
          table === 'products'
            ? state.catalogError
            : table === 'chat_messages'
              ? state.historyError
              : false;
        return Promise.resolve({
          data: read.limit ? data.slice(0, read.limit) : data,
          error: error ? {} : null,
        }).then(resolve, reject);
      },
    };
    return query;
  });
  const generateAnswer = vi.fn().mockResolvedValue({
    reply: 'Mũ xanh giá 66.000đ.',
    productIds: ['hat', 'fake'],
  });
  const plan = vi
    .fn()
    .mockResolvedValue([{ name: 'searchProducts', args: { query: 'mũ' } }]);
  const repository = new ChatRepository({ client: { from } } as any);
  return {
    service: new ChatbotService(
      repository,
      { generateAnswer, plan } as any,
      new ChatTools(repository),
    ),
    repository,
    plan,
    state,
    reads,
    inserts,
    generateAnswer,
  };
}

describe('grounded chatbot', () => {
  it.each([
    'Shop có hỗ trợ thanh toán khi nhận hàng không?',
    'Mình có thể trả tiền mặt khi nhận hàng không?',
    'Shop có những phương thức thanh toán nào?',
    'Shop co ship COD k?',
    'Nhận hàng rồi mới trả tiền được ko?',
    'Mua thỏ bông trả tiền khi nhận hàng được không?',
    'Bắt buộc phải chuyển khoản à?',
    'Có cần thanh toán trước không?',
    'thanh toan bang gi',
    'Thu hộ được không?',
  ])('answers checkout methods without Gemini or a conflicting FAQ: %s', async (message) => {
    const t = setup();
    t.state.faq = [{ question: message, answer: 'Chỉ chuyển khoản' }];
    const result = await t.service.processMessage(null, { message });
    expect(result).toMatchObject({ source: 'faq', resolution: 'faq', products: [] });
    expect(result.reply).toContain('thanh toán khi nhận hàng (COD)');
    expect(result.reply).toContain('chuyển khoản ngân hàng bằng mã QR');
    expect(t.plan).not.toHaveBeenCalled();
    expect(t.generateAnswer).not.toHaveBeenCalled();
  });

  it.each([
    'Tôi thanh toán bằng mã QR như thế nào?',
    'Đã chuyển khoản rồi mà vẫn chờ xác nhận, có phải chuyển khoản lại?',
    'Hủy đơn COD như thế nào?',
    'Đổi phương thức thanh toán sau khi đặt rồi?',
    'Được kiểm hàng trước khi trả tiền mặt không?',
    'Mình muốn mua thú bông len tặng bạn gái dưới 200k, có mẫu thỏ nào không?',
  ])('does not override other intents: %s', (message) => {
    expect(checkoutMethods(message)).toBeUndefined();
  });
  it('finds stitch markers by purpose and checks stock', async () => {
    const t = setup();
    t.state.products = [{ ...hat, name: 'Ghim đánh dấu mũi nhiều màu' }];
    const message = 'Có món nào liên quan đến tăng giảm mũi không?';
    const result = await t.service.processMessage(null, { message });
    expect(result.reply).toContain('Kẹp ghim');
    expect(result.products[0]?.name).toContain('Ghim');
    t.state.products = [];
    expect(
      (await t.service.processMessage(null, { message })).products,
    ).toHaveLength(0);
  });
  it('keeps price comparison for different stitch marker packs', async () => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Ghim đánh dấu mũi',
        product_variants: [
          { name: 'A', size: '10 chiếc', stock: 5, price: 10000 },
          { name: 'B', size: '20 chiếc', stock: 5, price: 18000 },
        ],
      },
    ];
    const result = await t.service.processMessage(null, {
      message: 'Ghim đánh dấu mũi mua 2 gói 10 cái hay 1 gói 20 cái lợi hơn?',
    });
    expect(result.reply).toContain('tiết kiệm 2.000đ');
  });
  it('keeps a birthday recipient during provider failures', async () => {
    const t = setup();
    t.state.products = [{ ...hat, name: 'Găng tay len xám đậm' }];
    t.plan.mockRejectedValue(new ServiceUnavailableException());
    const result = await t.service.processMessage(null, {
      message:
        'Sinh nhật bạn nam 20t, hay chạy xe đi học sáng sớm lạnh tay. Em còn có 95k thôi',
    });
    expect(result.reply).toContain('Găng tay');
    expect(result.reply).not.toContain('tặng ai');
  });
  it('compares the current bag details and prices', async () => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Túi đeo vai hoa cúc',
        description: 'Quai ngắn, hoa trắng.',
      },
      {
        ...hat,
        id: 'tote',
        name: 'Túi tote len hoa cúc',
        description: 'Hai quai dài, hoa nhiều màu.',
      },
    ];
    const result = await t.service.processMessage(null, {
      message: 'Túi đeo vai hoa cúc với túi tote hoa cúc có cùng một mẫu ko?',
    });
    expect(result.reply).toContain('Quai ngắn, hoa trắng');
    expect(result.reply).toContain('Hai quai dài, hoa nhiều màu');
    expect(result.products).toHaveLength(2);
  });
  it('avoids obsolete payment controls even for an exact FAQ match', async () => {
    const t = setup();
    const message = 'Tôi đã chuyển khoản nhưng đơn vẫn chờ xác nhận thì sao?';
    t.state.faq = [
      {
        question: message,
        answer: 'Mở chi tiết đơn và chọn Kiểm tra thanh toán.',
      },
    ];
    const result = await t.service.processMessage(null, { message });
    expect(result.reply).toContain('Đơn hàng của tôi');
    expect(result.reply).not.toContain('Kiểm tra thanh toán');
  });
  it('uses one generation for simple discovery with retrieval', async () => {
    const t = setup();
    const search = vi
      .fn()
      .mockResolvedValue([{ kind: 'product', source_id: 'hat' }]);
    Object.assign(t.service, { knowledge: { search } });
    const result = await t.service.processMessage(null, {
      message: 'Mình đang tìm mẫu mũ xanh để đi chơi',
    });
    expect(t.plan).not.toHaveBeenCalled();
    expect(search).toHaveBeenCalledOnce();
    expect(t.generateAnswer).toHaveBeenCalledOnce();
    expect(result.resolution).toBe('gemini');
  });
  it('distinguishes an unavailable provider from a verified no-match', async () => {
    const t = setup();
    t.plan.mockRejectedValue(new ServiceUnavailableException());
    expect(
      await t.service.processMessage(null, {
        message: 'Khi nào bên bạn nghỉ Tết?',
      }),
    ).toMatchObject({ resolution: 'unavailable', products: [] });
  });
  it('keeps the requested shade, stock and colloquial budget on one option', async () => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Túi rút',
        product_variants: [
          { name: 'Hồng', color: 'Hồng', price: 89000, stock: 4 },
          { name: 'Tím', color: 'Tím', price: 99000, stock: 1 },
        ],
      },
    ];
    const message = 'Tặng bạn mê màu tím tầm 1 xị';
    expect(
      (await t.service.processMessage(null, { message })).products[0]?.price,
    ).toBe(99000);
    t.state.products[0].product_variants[1].stock = 0;
    expect(
      (await t.service.processMessage(null, { message })).products,
    ).toEqual([]);
    t.state.catalogError = true;
    await expect(t.service.processMessage(null, { message })).rejects.toThrow(
      ServiceUnavailableException,
    );
  });
  it('respects shade exclusions and strict caps', async () => {
    const t = setup();
    t.state.products = ['đậm', 'nhạt'].map((shade, i) => ({
      ...hat,
      id: String(i),
      name: 'Găng tay xám ' + shade,
      product_variants: [{ name: 'M', price: 89000 + i * 10000, stock: 2 }],
    }));
    const message = 'Bao tay xám, đừng lấy màu đậm';
    expect(
      (await t.service.processMessage(null, { message })).products[0]?.id,
    ).toBe('1');
    expect(
      (await t.service.processMessage(null, { message: message + ' dưới 99k' }))
        .products,
    ).toEqual([]);
  });

  it.each(['plan', 'answer'])(
    'recovers a grounded search after %s fails',
    async (stage) => {
      const t = setup();
      t.state.products = [{ ...hat, name: 'Túi có quai thêu nổi' }];
      Object.assign(t.service, {
        knowledge: {
          search: async () => [{ kind: 'product', source_id: 'hat' }],
        },
      });
      if (stage === 'plan')
        t.plan.mockRejectedValueOnce(new ServiceUnavailableException());
      else {
        t.plan.mockResolvedValueOnce([
          { name: 'searchProducts', args: { query: '' } },
        ]);
        t.generateAnswer.mockRejectedValueOnce(
          new ServiceUnavailableException(),
        );
      }
      const result = await t.service.processMessage(null, {
        message: 'Bạn tư vấn giúp mình một món có quai thêu nổi',
      });
      expect(t.plan).toHaveBeenCalledOnce();
      expect(result.resolution).toBe('fallback');
      expect(result.products.map((p) => p.id)).toEqual(['hat']);
      expect(result.reply).toContain('66.000đ');
    },
  );
  const careCases = [
    [
      'Nên phơi áo len thế nào để không bị giãn?',
      'shop ơi phơi áo len thế nào ạ?',
      'phoi do len sao cho đúng?',
    ],
    [
      'Có nên dùng máy sấy cho đồ len?',
      'shop ơi sấy đồ len thế nào ạ?',
      'say ao len sao cho đúng?',
    ],
    [
      'Cất áo len lâu ngày thế nào?',
      'shop ơi cất áo len thế nào ạ?',
      'bao quan ao len sao cho đúng?',
    ],
    [
      'Làm sao xử lý chỗ len bị xù?',
      'shop ơi xử lý len bị xù thế nào ạ?',
      'tay xu len sao cho đúng?',
    ],
    [
      'Làm gì khi áo len bị móc sợi?',
      'shop ơi áo len bị móc sợi thế nào ạ?',
      'ao len bi rut soi sao cho đúng?',
    ],
    [
      'Có nên vắt xoắn khăn len không?',
      'shop ơi vắt khăn len thế nào ạ?',
      'vat ao len sao cho đúng?',
    ],
    [
      'Vệ sinh túi móc thế nào?',
      'shop ơi vệ sinh túi móc thế nào ạ?',
      'lam sach tui len sao cho đúng?',
    ],
    [
      'Vệ sinh thú bông len thế nào?',
      'shop ơi vệ sinh thú bông thế nào ạ?',
      'giat thu bong sao cho đúng?',
    ],
    [
      'Đo vòng đầu để chọn mũ thế nào?',
      'shop ơi đo vòng đầu thế nào ạ?',
      'do size mu sao cho đúng?',
    ],
    [
      'Chọn cỡ áo khi mua online thế nào?',
      'shop ơi đo áo len thế nào ạ?',
      'so size ao sao cho đúng?',
    ],
    [
      'Làm sao biết túi có vừa điện thoại?',
      'shop ơi túi có vừa điện thoại thế nào ạ?',
      'do tui dien thoai sao cho đúng?',
    ],
    [
      'Mới học móc len nên bắt đầu từ đâu?',
      'shop ơi mới học móc len thế nào ạ?',
      'bat dau hoc moc sao cho đúng?',
    ],
    [
      'Chọn cỡ kim móc theo sợi thế nào?',
      'shop ơi chọn cỡ kim móc thế nào ạ?',
      'chon kim theo soi sao cho đúng?',
    ],
    [
      'Ghim đánh dấu mũi dùng để làm gì?',
      'shop ơi ghim đánh dấu mũi dùng thế nào ạ?',
      'ghim mui de lam gi sao cho đúng?',
    ],
    [
      'Đan len và móc len khác nhau thế nào?',
      'shop ơi đan len và móc len thế nào ạ?',
      'phan biet dan va moc sao cho đúng?',
    ],
    [
      'Vì sao cần đan thử một ô nhỏ?',
      'shop ơi đan thử một ô thế nào ạ?',
      'moc thu mot o sao cho đúng?',
    ],
    [
      'Vì sao cùng mã màu sợi vẫn có thể lệch tông?',
      'shop ơi lệch màu sợi thế nào ạ?',
      'lo nhuom sao cho đúng?',
    ],
    [
      'Đọc nhãn cuộn len như thế nào?',
      'shop ơi đọc nhãn len thế nào ạ?',
      'doc nhan cuon len sao cho đúng?',
    ],
    [
      'Vì sao ảnh sản phẩm có thể khác màu thực tế?',
      'shop ơi màu trên ảnh thế nào ạ?',
      'mau thuc te sao cho đúng?',
    ],
    [
      'Vì sao chọn màu rồi không chọn được size?',
      'shop ơi không chọn được size thế nào ạ?',
      'khong chon duoc kich thuoc sao cho đúng?',
    ],
  ];
  for (const [question, ...phrases] of careCases) {
    it.each([question, ...phrases])(
      'answers ' + question + ' for %s without a model call',
      async (message) => {
        const t = setup();
        const result = await t.service.processMessage('a', { message });
        expect(result.source).toBe('faq');
        expect(result.reply).toBe(
          careFaq.find((row) => row.question === question)?.answer,
        );
        expect(t.plan).not.toHaveBeenCalled();
      },
    );
  }
  it.each([
    'móc khóa',
    'áo len',
    'khăn',
    'mũ',
    'túi',
    'thú bông',
    'kim móc',
    'tất len',
    'găng tay',
    'sợi',
  ])(
    'changes the budget without changing %s or repeating sold-out cards',
    async (kind) => {
      const t = setup();
      t.state.history = [
        { sender_type: 'bot', content: 'Chưa có mẫu phù hợp' },
        { sender_type: 'user', content: 'mua ' + kind + ' dưới 30k' },
      ];
      t.state.products = [
        { ...hat, name: kind + ' A' },
        {
          ...hat,
          id: 'sold',
          name: kind + ' B',
          product_variants: [{ name: 'B', price: 40000, stock: 0 }],
        },
      ];
      const r = await t.service.processMessage('a', {
        message: 'vậy 70k thì sao',
      });
      expect(r.products.map((p) => p.id)).toEqual(['hat']);
    },
  );
  it.each([
    'móc khóa',
    'áo len',
    'khăn',
    'mũ',
    'túi',
    'thú bông',
    'kim móc',
    'tất len',
    'găng tay',
    'sợi',
  ])('changes from %s to another kind with a fresh budget', async (kind) => {
    const t = setup();
    const next = kind === 'túi' ? 'khăn' : 'túi';
    t.state.history = [
      { sender_type: 'bot', content: 'Không có mẫu' },
      { sender_type: 'user', content: kind + ' dưới 20k' },
    ];
    t.state.products = [
      { ...hat, name: kind + ' cũ' },
      { ...hat, id: 'next', name: next + ' mới' },
    ];
    const r = await t.service.processMessage('a', {
      message: 'đổi sang ' + next + ' dưới 100k',
    });
    expect(r.products.map((p) => p.id)).toEqual(['next']);
  });
  it('keeps the shopping purpose, changes budget and kind, recalls a card across FAQ', async () => {
    const t = setup();
    t.state.faq = [
      { question: 'Chính sách đổi trả thế nào?', answer: 'Liên hệ hỗ trợ' },
    ];
    t.state.products = [
      'Móc khóa hoa',
      'Móc khóa dâu',
      'Móc khóa cà rốt',
      'Móc khóa heo',
      'Găng tay len',
      'Áo len cổ lọ',
      'Áo len xanh',
      'Khăn len',
      'Thỏ bông quàng khăn hồng',
    ].map((name, i) => ({
      ...hat,
      id: 'p' + i,
      name,
      product_variants: [
        {
          name: 'A',
          stock: 1,
          price: [23, 29, 45, 55, 89, 350, 390, 180, 119][i] * 1000,
        },
      ],
    }));
    const messages = [
      'Mình muốn mua quà tặng bạn gái dưới 50k, để treo balo',
      'còn cái khác k',
      'tăng lên 100k thì sao',
      'Thôi đổi sang áo len tầm 50k',
      'vậy 400k thì sao',
      'có mẫu khác không',
      'Đổi sang khăn len dưới 200k',
      'Chính sách đổi trả thế nào?',
      'cái khăn lúc nãy giá bao nhiêu?',
    ];
    const expected = [
      ['p0', 'p1', 'p2'],
      [],
      ['p3'],
      [],
      ['p5'],
      ['p6'],
      ['p7'],
      [],
      ['p7'],
    ];
    for (const [i, message] of messages.entries()) {
      const r = await t.service.processMessage('qa', { message });
      const ids = r.products.map((p) => p.id);
      expect(ids, message + ' ' + r.reply).toEqual(expected[i]);
      if (i === 1) expect(r.reply).toContain('55.000đ');
      if (i === 3) expect(r.reply).toContain('350.000đ');
      if (i === 7) expect(r.source).toBe('faq');
      t.state.history.unshift(
        { sender_type: 'bot', content: r.reply, product_ids: ids },
        { sender_type: 'user', content: message },
      );
    }
  });
  it('rejects an unrelated hat from a semantic scarf search', async () => {
    const t = setup();
    t.generateAnswer.mockResolvedValueOnce({
      reply: 'ok',
      productIds: ['hat'],
      mode: 'recommend',
    });
    const r = await t.service.processMessage('qa', {
      message: 'tư vấn khăn len đi chơi',
    });
    expect(r.products).toEqual([]);
  });
  it('grounds a gift follow-up in semantic matches and known preferences', async () => {
    const t = setup();
    const search = vi.fn(async () => [
      { kind: 'product', source_id: 'hat', title: hat.name },
    ]);
    Object.assign(t.service, { knowledge: { search } });
    vi.spyOn(t.repository, 'searchProducts').mockResolvedValue([]);
    t.state.history = [
      { sender_type: 'bot', content: 'Thích kiểu nào?' },
      { sender_type: 'user', content: 'Quà tặng bạn gái dưới 150k' },
    ];
    t.generateAnswer.mockResolvedValueOnce({
      reply: 'Gợi ý',
      productIds: ['hat', 'fake'],
      mode: 'recommend',
      ask: 'budget',
    });
    const result = await t.service.processMessage('a', {
      message: 'kiểu nhẹ nhàng để đi chơi',
    });
    expect(search).toHaveBeenCalledOnce();
    expect(
      JSON.parse(t.generateAnswer.mock.calls[0][1]).preferences,
    ).toMatchObject({ maxPrice: 149999, recipient: 'ban gai' });
    expect(result.products.map((p) => p.id)).toEqual(['hat']);
    expect(result.reply).not.toContain('chi tối đa');
  });
  const budgets: [string, number][] = [
    ['tầm 50k', 50000],
    ['với tầm giá 5 chục', 50000],
    ['dưới 100k', 99999],
    ['tối đa 150 nghìn', 150000],
    ['khoảng 200.000đ', 200000],
    ['giá 100000', 100000],
    ['1 triệu', 1000000],
    ['ngân sách 250 ngàn', 250000],
    ['dưới 1 triệu', 999999],
    ['tầm 75k thôi', 75000],
  ];
  for (const kind of [
    'áo len',
    'mũ',
    'túi',
    'khăn',
    'găng tay',
    'tất len',
    'móc khóa',
    'thú bông',
    'sợi',
    'kim móc',
  ]) {
    it.each(budgets)(
      'keeps ' + kind + ' in budget %s across a change of subject',
      async (label, cap) => {
        const t = setup();
        t.state.history = [
          { sender_type: 'bot', content: 'Mẫu khác?' },
          { sender_type: 'user', content: 'mua quà cho mẹ dưới 10k' },
        ];
        t.state.products = [cap + 1, cap, cap - 1].map((price, i) => ({
          ...hat,
          name: kind + ' ' + i,
          id: 'item' + i,
          product_variants: [{ name: 'A', price, stock: i === 2 ? 0 : 1 }],
        }));
        const reply = await t.service.processMessage('test', {
          message: 'tôi muốn mua ' + kind + ' ' + label,
        });
        expect(reply.products.map((p) => p.id)).toEqual(['item1']);
        expect(reply.reply).not.toContain('chi tối đa');
        expect(t.plan).not.toHaveBeenCalled();
      },
    );
  }

  it('keeps the budget and skips all previous cards on consecutive alternative requests', async () => {
    const t = setup();
    t.state.history = [
      {
        sender_type: 'bot',
        content: 'Móc khóa dâu tây',
        product_ids: ['berry'],
      },
      { sender_type: 'user', content: 'còn cái khác k' },
      {
        sender_type: 'bot',
        content: 'Móc khóa cà rốt mini',
        product_ids: ['carrot'],
      },
      { sender_type: 'user', content: 'móc khóa tầm 50k' },
    ];
    t.state.products = ['carrot', 'berry', 'flower', 'pig'].map((id, i) => ({
      ...hat,
      id,
      name: 'Móc khóa ' + id,
      product_variants: [
        { name: 'A', price: [45000, 29000, 23000, 55000][i], stock: 1 },
      ],
    }));
    const reply = await t.service.processMessage('a', {
      message: 'còn cái khác k',
    });
    expect(reply.products.map((p) => p.id)).toEqual(['flower']);
    expect(reply.reply).not.toContain('chi tối đa');
    expect(t.plan).not.toHaveBeenCalled();
    t.state.history.unshift(
      { sender_type: 'bot', content: reply.reply, product_ids: ['flower'] },
      { sender_type: 'user', content: 'còn cái khác k' },
    );
    const exhausted = await t.service.processMessage('a', {
      message: 'còn mẫu nào khác không?',
    });
    expect(exhausted.products).toEqual([]);
    expect(exhausted.reply).toContain('móc khóa');
  });
  it.each([
    'toi muon mua ao len voi tam gia 5 chuc',
    'áo len tầm 50k',
    'áo len 50.000đ',
    '50k',
  ])(
    'acknowledges the budget and quotes only live prices: %s',
    async (message) => {
      const t = setup();
      t.state.history = [
        { sender_type: 'bot', content: 'Ngân sách?' },
        { sender_type: 'user', content: 'Tôi muốn mua áo len' },
      ];
      t.state.products = [
        {
          ...hat,
          name: 'Áo len cổ lọ',
          product_variants: [
            { name: 'A', stock: 1, price: 350000 },
            { name: 'B', stock: 0, price: 100000 },
          ],
        },
      ];
      const result = await t.service.processMessage('a', { message });
      expect(result.products).toEqual([]);
      expect(result.reply).toContain('50.000đ');
      expect(result.reply).toContain('350.000đ');
      expect(result.reply).not.toContain('chi tối đa');
      expect(t.plan).not.toHaveBeenCalled();
    },
  );
  it('suggests affordable products without asking for the same budget', async () => {
    const t = setup();
    const result = await t.service.processMessage('a', {
      message: 'mũ tầm 66k',
    });
    expect(result.products.map((p) => p.id)).toEqual(['hat']);
    expect(result.reply).not.toContain('chi tối đa');
  });
  it.each(['tôi muốn mua áo len', 'minh muon mua ao len', 'Áo len'])(
    'starts a fresh catalog lookup after a different topic: %s',
    async (message) => {
      const t = setup();
      t.state.history = [
        { sender_type: 'bot', content: 'Bạn muốn chi tối đa bao nhiêu?' },
        { sender_type: 'user', content: 'trang trí' },
      ];
      t.state.products = [
        hat,
        { ...hat, id: 'sweater', name: 'Áo len xanh đậm' },
      ];
      t.plan.mockResolvedValueOnce([
        { name: 'searchProducts', args: { query: 'trang trí' } },
      ]);
      t.generateAnswer.mockResolvedValueOnce({
        reply: 'Không có',
        productIds: [],
      });
      const result = await t.service.processMessage('a', { message });
      expect(
        t.reads.find((r) => r.table === 'products').filters,
      ).toContainEqual(['name', '%áo len%']);
      expect(result.products.map((p) => p.id)).toEqual(['sweater']);
      expect(result.reply).toContain('Áo len xanh đậm');
      expect(result.reply).not.toContain('đồ trang trí');
      expect(t.inserts[0][0].content).toBe(message);
    },
  );

  it('does not substitute other products for unavailable sweaters', async () => {
    const t = setup();
    t.state.products = [
      hat,
      { ...hat, id: 'sweater', name: 'Áo len', product_variants: [] },
    ];
    const result = await t.service.processMessage('a', {
      message: 'tôi muốn mua áo len',
    });
    expect(result.products).toEqual([]);
    expect(result.reply).not.toContain('đồ trang trí');
  });

  it('greets without looking up products from earlier turns', async () => {
    const t = setup();
    const result = await t.service.processMessage('a', { message: 'hellô!' });
    expect(result.reply).toContain('Chào bạn');
    expect(result.products).toEqual([]);
    expect(t.plan).not.toHaveBeenCalled();
  });

  it('suggests available gifts even when the model searches for a literal occasion', async () => {
    const t = setup();
    t.plan.mockResolvedValueOnce([
      { name: 'searchProducts', args: { query: 'quà tặng' } },
    ]);
    t.generateAnswer.mockResolvedValueOnce({
      reply: 'Chưa rõ',
      productIds: [],
    });
    const result = await t.service.processMessage('a', {
      message: 'có cái nào phù hợp để làm quà tặng không',
    });
    expect(
      t.reads.find((r) => r.table === 'products').filters,
    ).not.toContainEqual(['name', '%quà tặng%']);
    expect(result.reply).toContain('Mũ xanh');
    expect(result.products[0].id).toBe('hat');
  });

  it('keeps the selected guidance but never repeats invented model claims', async () => {
    const t = setup();
    t.generateAnswer.mockResolvedValueOnce({
      mode: 'gift',
      ask: 'budget',
      productIds: ['hat'],
      reply: 'Mũ chỉ 1đ miễn ship',
    });
    const result = await t.service.processMessage('a', {
      message: 'Tặng bạn gái một chiếc mũ',
    });
    expect(result.reply).toContain('hoodie');
    expect(result.reply).toContain('chi tối đa');
    expect(result.reply).not.toMatch(/tặng ai|miễn ship|1đ/);
  });
  it('excludes the last card before suggesting an alternative', async () => {
    const t = setup();
    t.state.history = [
      { sender_type: 'bot', content: 'Mũ xanh', product_ids: ['hat'] },
      { sender_type: 'user', content: 'Tìm mũ' },
    ];
    t.state.products.push({ ...hat, id: 'be', name: 'Mũ be' });
    t.generateAnswer.mockResolvedValueOnce({
      productIds: ['hat', 'be'],
      reply: 'OK',
    });
    const result = await t.service.processMessage('a', {
      message: 'Còn mẫu nào khác không?',
    });
    expect(result.products.map((p) => p.id)).toEqual(['be']);
    expect(result.reply).toContain('Tông be');
  });
  it.each(['66k', '66.000đ', '66000'])(
    'honors strict price limits during provider outages %s',
    async (limit) => {
      const t = setup();
      t.plan.mockRejectedValueOnce(new ServiceUnavailableException());
      const result = await t.service.processMessage('a', {
        message: 'Có mũ dưới ' + limit + ' không?',
      });
      expect(result.products).toEqual([]);
    },
  );
  it.each([
    ['khăn len dưới 200k', 'scarf'],
    ['thu bong duoi 180k', 'toy'],
  ])('distinguishes accessories from toys for %s', async (message, id) => {
    const t = setup();
    t.state.products = [
      { ...hat, name: 'Thỏ bông quàng khăn hồng', id: 'toy' },
      { ...hat, name: 'Khăn len', id: 'scarf' },
    ];
    const answer = await t.service.processMessage('qa', { message });
    expect(answer.products.map((p) => p.id)).toEqual([id]);
  });
  it.each([
    ['đen', 'M', 100000, 1],
    ['đen', 'L', 100000, 0],
    ['trắng', 'L', 90000, 1],
    ['trắng', 'L', 89999, 0],
  ])('matches the same live option %s %s %i', async (color, size, cap, n) => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Áo len',
        product_variants: [
          { name: 'A', color: 'đen', size: 'M', price: 100000, stock: 1 },
          { name: 'B', color: 'trắng', size: 'L', price: 90000, stock: 1 },
          { name: 'C', color: 'đen', size: 'L', price: 90000, stock: 0 },
        ],
      },
    ];
    const r = await t.service.processMessage('qa', {
      message: 'Áo len ' + color + ' size ' + size + ' tối đa ' + cap + 'đ',
    });
    expect(r.products).toHaveLength(Number(n));
    if (n) expect(r.products[0].variants).toMatchObject([{ color, size }]);
  });
  it('quotes only eligible options for a budget even when other options are in stock', async () => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Túi hoa',
        product_variants: [
          { name: 'A', price: 89000, stock: 1 },
          { name: 'B', price: 99000, stock: 1 },
        ],
      },
    ];
    const r = await t.service.processMessage('qa', {
      message: 'túi tối đa 89.000đ',
    });
    expect(r.products[0].maxPrice).toBe(89000);
    expect(r.reply).not.toContain('99.000');
  });
  it('remembers knitting as a hobby while shopping for gifts', async () => {
    const t = setup();
    t.state.products = [hat, { ...hat, id: 'yarn', name: 'Sợi milk cotton' }];
    const r = await t.service.processMessage('qa', {
      message: 'Tư vấn quà cho mẹ khoảng 200k, mẹ thích đan len',
    });
    expect(r.products.map((p) => p.id)).toEqual(['yarn']);
  });
  it('never combines color and size across options in fallback', async () => {
    const t = setup();
    t.state.products = [
      {
        ...hat,
        name: 'Áo len',
        product_variants: [
          { name: 'A', color: 'đen', size: 'M', price: 100000, stock: 1 },
          { name: 'B', color: 'trắng', size: 'L', price: 90000, stock: 1 },
        ],
      },
    ];
    t.generateAnswer.mockRejectedValueOnce(new ServiceUnavailableException());
    const result = await t.service.processMessage('a', {
      message: 'Áo len đen size L',
    });
    expect(result.products).toEqual([]);
  });
  it('replaces invented prose with fresh database names, prices and available options', async () => {
    const t = setup();
    t.generateAnswer.mockImplementationOnce(async () => {
      t.state.products = [
        {
          ...hat,
          name: 'Mũ mới',
          product_variants: [{ name: 'Be', price: 72000, stock: 2 }],
        },
      ];
      return {
        reply: 'Mũ giả giá 1đ, miễn phí vận chuyển!',
        productIds: ['hat', 'fake'],
      };
    });
    const result = await t.service.processMessage('a', { message: 'Tìm mũ' });
    expect(result.reply).toContain('Mũ mới — 72.000đ');
    expect(result.reply).toContain('Be: 72.000đ');
    expect(result.reply).not.toMatch(/Mũ giả|1đ|miễn phí/);
    expect(result.products[0].price).toBe(72000);
    expect(t.inserts[0][1].content).toBe(result.reply);
  });

  it('does not repeat an invented product when the suggested item disappeared', async () => {
    const t = setup();
    t.generateAnswer.mockImplementationOnce(async () => {
      t.state.products = [];
      return { reply: 'Mũ giả chỉ 1đ', productIds: ['hat'] };
    });
    const result = await t.service.processMessage('a', { message: 'Tìm mũ' });
    expect(result.products).toEqual([]);
    expect(result.reply).toContain('liên hệ nhân viên qua Trung tâm hỗ trợ');
    expect(t.inserts[0][1].content).toBe(result.reply);
    expect(result.reply).not.toContain('1đ');
  });

  it('replays a committed response after service restart without provider calls or inserts', async () => {
    const t = setup();
    const cached = { reply: 'Đã lưu', messages: [{ id: 'u' }, { id: 'b' }] };
    vi.spyOn(t.repository, 'claimRequest').mockResolvedValue({
      status: 'completed',
      response: cached as any,
    });
    const result = await t.service.processMessage('a', {
      message: 'Tìm mũ',
      requestId: 'retry-key',
    });
    expect(result).toBe(cached);
    expect(t.plan).not.toHaveBeenCalled();
    expect(t.inserts).toHaveLength(0);
  });

  it.each(['pending', 'conflict'] as const)(
    'blocks a %s request before invoking Gemini',
    async (status) => {
      const t = setup();
      vi.spyOn(t.repository, 'claimRequest').mockResolvedValue({ status });
      await expect(
        t.service.processMessage('a', { message: 'Tìm mũ', requestId: 'key' }),
      ).rejects.toThrow();
      expect(t.plan).not.toHaveBeenCalled();
    },
  );

  it('uses atomic completion and releases only its processing lease on failure', async () => {
    const t = setup();
    vi.spyOn(t.repository, 'claimRequest').mockResolvedValue({
      status: 'claimed',
    });
    const release = vi
      .spyOn(t.repository, 'releaseRequest')
      .mockResolvedValue();
    const complete = vi
      .spyOn(t.repository, 'completeRequest')
      .mockRejectedValueOnce(new Error('Lost HTTP response'));
    await expect(
      t.service.processMessage('a', { message: 'Tìm mũ', requestId: 'key' }),
    ).rejects.toThrow('Lost HTTP');
    expect(complete).toHaveBeenCalledOnce();
    expect(release).toHaveBeenCalledWith('a', 'key', expect.any(String));
    expect(t.inserts).toHaveLength(0);
  });
  it('uses live variant price and owned chronological history; persists only valid cards', async () => {
    const t = setup();
    t.state.products.push(
      { ...hat, id: 'hidden', status: 'inactive' },
      {
        ...hat,
        id: 'empty',
        product_variants: [{ name: 'X', price: 1, stock: 0 }],
      },
    );
    t.state.history = [
      { sender_type: 'bot', content: 'Mũ xanh', product_ids: ['hat'] },
      { sender_type: 'user', content: 'Tìm mũ len' },
      { sender_type: 'bot', content: 'Old reply outside bounded pair' },
    ];
    const result = await t.service.processMessage('customer-a', {
      message: 'Màu nào?',
    });
    const [message, context, history, ids] = t.generateAnswer.mock.calls[0];
    expect(message).toBe('Màu nào?');
    expect(JSON.parse(context).toolResults[0].products).toHaveLength(1);
    expect(JSON.parse(context).toolResults[0].products[0]).toMatchObject({
      minPriceVnd: 66000,
      maxPriceVnd: 66000,
    });
    expect(context).not.toContain('999999');
    expect(history).toEqual([
      { role: 'user', text: 'Tìm mũ len' },
      { role: 'model', text: 'Mũ xanh\nID sản phẩm đã gợi ý: hat' },
    ]);
    expect(ids).toEqual(['hat']);
    expect(
      t.reads.find((r) => r.table === 'chat_messages').filters,
    ).toContainEqual(['user_id', 'customer-a']);
    expect(t.reads.find((r) => r.table === 'chat_messages').limit).toBe(12);
    expect(result.products).toHaveLength(1);
    expect(result.products[0]).toMatchObject({ id: 'hat', price: 66000 });
    expect(t.inserts[0][1]).toMatchObject({
      user_id: 'customer-a',
      product_ids: ['hat'],
    });
    expect(t.inserts[0][0].product_ids).toEqual([]);
    expect(t.inserts[0][0].created_at < t.inserts[0][1].created_at).toBe(true);
  });

  it('does not restore a hidden care answer and uses the new content after publishing', async () => {
    const t = setup();
    const question = careFaq[0].question;
    t.state.faq = [{ id: 'custom', question, is_active: false, answer: 'Nội dung chưa công bố.' }];
    const hidden = await t.service.processMessage('a', { message: question });
    expect(hidden.reply).not.toContain(t.state.faq[0].answer);
    expect(hidden.reply).not.toBe(careFaq[0].answer);
    t.state.faq = [{ id: 'custom', question, is_active: true, answer: 'Phơi ngang trong bóng râm.' }];
    const published = await t.service.processMessage('b', { message: question });
    expect(published).toMatchObject({ source: 'faq', reply: t.state.faq[0].answer });
  });

  it('answers an approved FAQ without requiring catalog or Gemini', async () => {
    const t = setup();
    t.state.faq = [
      {
        question: 'Giặt len thế nào?',
        answer: 'Giặt tay nhẹ.',
        keywords: ['giặt len'],
      },
    ];
    const result = await t.service.processMessage('a', {
      message: 'Cách giặt len?',
    });
    expect(result).toMatchObject({
      source: 'faq',
      reply: 'Giặt tay nhẹ.',
      products: [],
    });
    expect(t.generateAnswer).not.toHaveBeenCalled();
    expect(t.reads.some((r) => r.table === 'products')).toBe(false);
    expect(
      faqMatch('giao hàng thế nào', [{ question: 'Giá?', keywords: ['giá'] }]),
    ).toBeUndefined();
  });

  it('public chat never reads or persists private history', async () => {
    const t = setup();
    await t.service.processMessage(null, { message: 'Tìm mũ' });
    expect(t.reads.some((r) => r.table === 'chat_messages')).toBe(false);
    expect(t.inserts).toHaveLength(0);
    expect(t.generateAnswer.mock.calls[0][2]).toEqual([]);
  });

  it('refreshes cards on history reload and removes unavailable products', async () => {
    const t = setup();
    t.state.history = [
      {
        id: 'm',
        sender_type: 'bot',
        content: 'Mũ xanh',
        product_ids: ['hat', 'hidden', 'empty'],
      },
    ];
    t.state.products = [
      { ...hat, product_variants: [{ name: 'Xanh', price: 70000, stock: 1 }] },
      { ...hat, id: 'hidden', status: 'inactive' },
      { ...hat, id: 'empty', product_variants: [] },
    ];
    const page = await t.service.getChatHistory('a');
    expect(page.messages[0].products).toHaveLength(1);
    expect(page.messages[0].products?.[0]?.price).toBe(70000);
    expect(t.reads[0].filters).toContainEqual(['user_id', 'a']);
  });

  it.each(['catalogError', 'historyError'] as const)(
    'does not hallucinate or write after %s',
    async (key) => {
      const t = setup();
      t.state[key] = true;
      await expect(
        t.service.processMessage('a', { message: 'Tìm mũ' }),
      ).rejects.toThrow();
      expect(t.generateAnswer).not.toHaveBeenCalled();
      expect(t.inserts).toHaveLength(0);
    },
  );

  it('releases the account lock after errors and blocks overlapping sends', async () => {
    const t = setup();
    let finish!: (value: unknown) => void;
    t.generateAnswer.mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          finish = resolve;
        }),
    );
    const first = t.service.processMessage('a', { message: 'Tìm mũ' });
    await vi.waitFor(() => expect(t.generateAnswer).toHaveBeenCalledOnce());
    await expect(
      t.service.processMessage('a', { message: 'Again' }),
    ).rejects.toThrow('đang trả lời');
    finish({ reply: 'Mũ xanh', productIds: [] });
    await first;
    t.state.insertError = true;
    await expect(
      t.service.processMessage('a', { message: 'Again' }),
    ).rejects.toThrow('Không lưu');
    t.state.insertError = false;
    await expect(
      t.service.processMessage('a', { message: 'Again' }),
    ).resolves.toMatchObject({ sender: 'bot' });
  });

  it('never exposes internal fields and excludes hidden/digital/unstocked variants', () => {
    expect(
      catalogContext([
        { ...hat, password: 'private', sku: 'internal' },
        { ...hat, type: 'digital' },
        { ...hat, status: 'draft' },
      ]),
    ).toEqual([
      expect.objectContaining({
        id: 'hat',
        options: [{ name: 'Xanh', priceVnd: 66000, stock: 4 }],
      }),
    ]);
    expect(
      JSON.stringify(catalogContext([{ ...hat, password: 'private' }])),
    ).not.toContain('private');
  });

  it('loads latest 30 messages and uses a stable owned keyset cursor', async () => {
    const t = setup();
    t.state.history = Array.from({ length: 31 }, (_, i) => ({
      id: '00000000-0000-4000-8000-' + String(100 - i).padStart(12, '0'),
      created_at: new Date(Date.UTC(2026, 11, 11, 0, 0, 100 - i)).toISOString(),
      sender_type: 'user',
      content: 'message-' + i,
      product_ids: [],
    }));
    const page = await t.service.getChatHistory('owner');
    expect(page.messages).toHaveLength(30);
    expect(page.messages.at(-1)?.content).toBe('message-0');
    const cursor = decodeCursor(page.nextCursor!);
    expect(cursor?.id).toBe(t.state.history[29].id);
    await t.service.getChatHistory('owner', page.nextCursor!);
    const read = t.reads.filter((r) => r.table === 'chat_messages').at(-1);
    expect(read.filters).toContainEqual(['user_id', 'owner']);
    expect(read.limit).toBe(31);
    expect(read.or).toContain('id.lt.' + cursor?.id);
    expect(() => decodeCursor('bad,filter')).toThrow('không hợp lệ');
    const hostile = Buffer.from(
      JSON.stringify({
        id: cursor?.id,
        created_at: '2026-01-01),user_id.neq.x',
      }),
    ).toString('base64url');
    expect(() => decodeCursor(hostile)).toThrow('không hợp lệ');
  });

  it('keeps product intent when FAQ keywords also match and rejects unknown/write tools', async () => {
    const t = setup();
    t.state.faq = [
      { question: 'Giặt len?', answer: 'Giặt tay.', keywords: ['giặt len'] },
    ];
    await t.service.processMessage('a', { message: 'Tìm mũ và cách giặt len' });
    expect(t.plan).toHaveBeenCalledOnce();
    await t.service.processMessage('a', {
      message: 'Mua một chiếc mũ và cách giặt len',
    });
    expect(t.plan).toHaveBeenCalledTimes(2);
    t.plan.mockResolvedValueOnce([
      { name: 'cancelOrder', args: { id: 'order' } },
    ]);
    await expect(
      t.service.processMessage('a', { message: 'Hủy đơn' }),
    ).rejects.toThrow('hỏi rõ hơn');
    expect(t.inserts).toHaveLength(2);
    t.plan.mockResolvedValueOnce([
      { name: 'searchProducts', args: { query: 'mũ', maxPrice: -1 } },
    ]);
    await expect(
      t.service.processMessage('a', { message: 'Tìm mũ' }),
    ).rejects.toThrow();
  });

  it('caps concurrency across users and guests and releases slots after failures', async () => {
    const t = setup();
    let finish!: (value: unknown) => void;
    const pending = new Promise((resolve) => {
      finish = resolve;
    });
    t.generateAnswer.mockImplementation(() => pending);
    const running = ['a', 'b', 'c', 'd'].map((id) =>
      t.service.processMessage(id, { message: 'Tìm mũ' }),
    );
    await vi.waitFor(() => expect(t.generateAnswer).toHaveBeenCalledTimes(4));
    await expect(
      t.service.processMessage(null, { message: 'Tìm mũ' }, 'guest:1'),
    ).rejects.toThrow('đang bận');
    finish({ reply: 'Mũ xanh', productIds: [] });
    await Promise.all(running);
    await expect(
      t.service.processMessage(null, { message: 'Tìm mũ' }, 'guest:1'),
    ).resolves.toMatchObject({ sender: 'bot' });
  });
});
