import { Injectable } from '@nestjs/common';

export interface DemoUser {
  id: string;
  email: string;
  password: string;
  full_name: string;
  phone: string | null;
  role: string;
  status: string;
  avatar: string | null;
}

export interface DemoProduct {
  id: string;
  name: string;
  price: number;
  oldPrice?: number;
  image: string;
  category: string;
  sku: string;
  stock: number;
  published: boolean;
  description: string;
  detail: string;
  rating: number;
}

export interface DemoAddress {
  id: string;
  user_id: string;
  recipient_name: string;
  phone: string;
  province: string;
  district: string;
  ward: string;
  address_detail: string;
  is_default: boolean;
}

export interface DemoCartItem {
  id: string;
  user_id: string;
  product_id: string;
  variant_id: string;
  quantity: number;
}

export interface DemoOrder {
  id: string;
  user_id: string;
  order_code: string;
  recipient_name: string;
  phone: string;
  address: string;
  payment_method: string;
  shipping_fee: number;
  discount: number;
  subtotal: number;
  total_amount: number;
  status: string;
  payment_status: string;
  note: string;
  cancel_reason?: string;
  created_at: string;
  order_items: Array<{
    id: string;
    product_id: string;
    variant: string;
    quantity: number;
    unit_price: number;
    products: DemoProduct;
  }>;
}

export interface DemoCustomOrder {
  id: string;
  user_id: string;
  custom_code: string;
  title: string;
  description: string;
  image: string;
  state: string;
  price: number;
  internal_note?: string;
  created_at: string;
}

@Injectable()
export class DemoStore {
  readonly products: DemoProduct[] = [
    {
      id: 'sweater',
      name: 'Ao len cardigan hoa tulip',
      price: 450000,
      oldPrice: 520000,
      image: 'https://images.unsplash.com/photo-1583743814966-8936f5b7be1a?auto=format&fit=crop&w=600&q=80',
      category: 'clothing',
      sku: 'LEN-CARD-01',
      stock: 45,
      published: true,
      description: 'Ao len dan tay thu cong tu len Milk Cotton mem mai.',
      detail: 'Chat lieu: Len Milk Cotton 50g.',
      rating: 4.9,
    },
    {
      id: 'gloves',
      name: 'Gang tay len ho ngon',
      price: 120000,
      oldPrice: 150000,
      image: 'https://images.unsplash.com/photo-1516762689617-e1cffcef479d?auto=format&fit=crop&w=600&q=80',
      category: 'accessories',
      sku: 'LEN-GLOV-02',
      stock: 30,
      published: true,
      description: 'Gang tay len giu am tien loi.',
      detail: 'Chat lieu: Len cuu pha acrylic.',
      rating: 4.8,
    },
    {
      id: 'sheep',
      name: 'Cuu len nh oi bong handmade',
      price: 180000,
      oldPrice: 220000,
      image: 'https://images.unsplash.com/photo-1559454403-b8fb88521f11?auto=format&fit=crop&w=600&q=80',
      category: 'dolls',
      sku: 'LEN-DOLL-03',
      stock: 25,
      published: true,
      description: 'Thu bong cuu len dang yeu.',
      detail: 'Kich thuoc: 15cm x 12cm.',
      rating: 5,
    },
    {
      id: 'carrot',
      name: 'Moc khoa ca rot mini',
      price: 45000,
      oldPrice: 60000,
      image: 'https://images.unsplash.com/photo-1618354691373-d851c5c3a990?auto=format&fit=crop&w=600&q=80',
      category: 'accessories',
      sku: 'LEN-KEY-04',
      stock: 80,
      published: true,
      description: 'Phu kien moc khoa dang yeu.',
      detail: 'Phu kien kim loai chong gi.',
      rating: 4.7,
    },
    {
      id: 'tote',
      name: 'Tui tote len dan tay Vintage',
      price: 260000,
      oldPrice: 310000,
      image: 'https://images.unsplash.com/photo-1544816155-12df9643f363?auto=format&fit=crop&w=600&q=80',
      category: 'bags',
      sku: 'LEN-BAG-05',
      stock: 18,
      published: true,
      description: 'Tui xach phong cach vintage.',
      detail: 'Kich thuoc: 35cm x 38cm.',
      rating: 4.9,
    },
  ];

  private readonly users = new Map<string, DemoUser>([
    [
      'demo-customer',
      {
        id: 'demo-customer',
        email: 'demo@lenlab.local',
        password: 'demo123',
        full_name: 'Demo Customer',
        phone: '0900000000',
        role: 'customer',
        status: 'active',
        avatar: null,
      },
    ],
  ]);
  private readonly carts = new Map<string, DemoCartItem[]>();
  private readonly addresses = new Map<string, DemoAddress[]>();
  private readonly orders = new Map<string, DemoOrder[]>();
  private readonly customOrders = new Map<string, DemoCustomOrder[]>();
  private nextId = 1;

  findUser(identity: string): DemoUser | undefined {
    const normalized = identity.trim().toLowerCase();
    return [...this.users.values()].find(
      (user) => user.email.toLowerCase() === normalized || user.phone === normalized,
    );
  }

  getUser(id: string): DemoUser | undefined {
    return this.users.get(id);
  }

  updateUser(id: string, updates: Partial<DemoUser>): DemoUser | undefined {
    const user = this.users.get(id);
    if (!user) return undefined;
    Object.assign(user, updates);
    return user;
  }

  addUser(input: Omit<DemoUser, 'id' | 'role' | 'status' | 'avatar'>): DemoUser {
    const user: DemoUser = {
      ...input,
      id: `demo-user-${this.nextId++}`,
      role: 'customer',
      status: 'active',
      avatar: null,
    };
    this.users.set(user.id, user);
    return user;
  }

  getProducts(query: {
    keyword?: string;
    category?: string;
    minPrice?: number;
    maxPrice?: number;
    sortBy?: string;
    order?: 'asc' | 'desc';
    page: number;
    limit: number;
  }): { data: DemoProduct[]; total: number; page: number; limit: number } {
    let products = this.products.filter((product) => product.published);
    if (query.keyword) {
      const keyword = query.keyword.toLowerCase();
      products = products.filter((product) => product.name.toLowerCase().includes(keyword));
    }
    if (query.category) products = products.filter((product) => product.category === query.category);
    if (query.minPrice !== undefined) products = products.filter((product) => product.price >= query.minPrice!);
    if (query.maxPrice !== undefined) products = products.filter((product) => product.price <= query.maxPrice!);
    if (query.sortBy === 'price' || query.sortBy === 'name') {
      products.sort((left, right) => {
        const a = query.sortBy === 'price' ? left.price : left.name;
        const b = query.sortBy === 'price' ? right.price : right.name;
        const result = a < b ? -1 : a > b ? 1 : 0;
        return query.order === 'asc' ? result : -result;
      });
    }
    const start = (query.page - 1) * query.limit;
    return {
      data: products.slice(start, start + query.limit),
      total: products.length,
      page: query.page,
      limit: query.limit,
    };
  }

  getProduct(id: string): DemoProduct | undefined {
    return this.products.find((product) => product.id === id);
  }

  getCart(userId: string): DemoCartItem[] {
    return this.carts.get(userId) ?? [];
  }

  saveCart(userId: string, items: DemoCartItem[]): void {
    this.carts.set(userId, items);
  }

  getAddresses(userId: string): DemoAddress[] {
    const existing = this.addresses.get(userId);
    if (existing) return existing;
    const initial: DemoAddress[] = [
      {
        id: `${userId}-address-1`,
        user_id: userId,
        recipient_name: 'Demo Customer',
        phone: '0900000000',
        province: 'Ho Chi Minh City',
        district: 'District 1',
        ward: 'Ben Nghe Ward',
        address_detail: '123 Demo Street',
        is_default: true,
      },
    ];
    this.addresses.set(userId, initial);
    return initial;
  }

  saveAddresses(userId: string, addresses: DemoAddress[]): void {
    this.addresses.set(userId, addresses);
  }

  getOrders(userId: string): DemoOrder[] {
    return this.orders.get(userId) ?? [];
  }

  saveOrders(userId: string, orders: DemoOrder[]): void {
    this.orders.set(userId, orders);
  }

  ordersForAllUsers(): DemoOrder[][] {
    return [...this.orders.values()];
  }

  getCustomOrders(userId: string): DemoCustomOrder[] {
    return this.customOrders.get(userId) ?? [];
  }

  customOrdersForAllUsers(): DemoCustomOrder[][] {
    return [...this.customOrders.values()];
  }

  saveCustomOrders(userId: string, orders: DemoCustomOrder[]): void {
    this.customOrders.set(userId, orders);
  }

  id(prefix: string): string {
    return `${prefix}-${this.nextId++}`;
  }
}
