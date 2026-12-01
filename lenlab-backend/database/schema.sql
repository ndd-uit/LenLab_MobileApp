-- Users
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(255) UNIQUE NOT NULL,
  password VARCHAR(255),
  full_name VARCHAR(255) NOT NULL,
  phone VARCHAR(20),
  birth_date DATE,
  gender VARCHAR(10),
  avatar TEXT,
  google_id VARCHAR(255),
  role VARCHAR(20) DEFAULT 'customer', -- customer | admin
  status VARCHAR(20) DEFAULT 'active', -- active | inactive
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Categories
CREATE TABLE categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(255) NOT NULL,
  slug VARCHAR(255) UNIQUE,
  parent_id UUID REFERENCES categories(id),
  image TEXT,
  status VARCHAR(20) DEFAULT 'active',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Products
CREATE TABLE products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID REFERENCES categories(id),
  name VARCHAR(255) NOT NULL,
  slug VARCHAR(255) UNIQUE,
  description TEXT,
  price DECIMAL(12,2) NOT NULL,
  type VARCHAR(20) DEFAULT 'physical', -- physical | digital
  status VARCHAR(20) DEFAULT 'active', -- active | hidden | deleted
  sold_count INT DEFAULT 0,
  avg_rating DECIMAL(2,1) DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Product Variants (biến thể: màu, size...)
CREATE TABLE product_variants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID REFERENCES products(id) ON DELETE CASCADE,
  name VARCHAR(255),
  sku VARCHAR(100) UNIQUE,
  price DECIMAL(12,2) NOT NULL,
  stock INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Product Images
CREATE TABLE product_images (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID REFERENCES products(id) ON DELETE CASCADE,
  url TEXT NOT NULL,
  is_primary BOOLEAN DEFAULT FALSE,
  sort_order INT DEFAULT 0
);

-- Digital Product Files
CREATE TABLE digital_product_files (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID REFERENCES products(id) ON DELETE CASCADE,
  file_url TEXT NOT NULL,
  file_type VARCHAR(20), -- pdf | video
  file_name VARCHAR(255),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Addresses
CREATE TABLE addresses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  recipient_name VARCHAR(255) NOT NULL,
  phone VARCHAR(20) NOT NULL,
  province VARCHAR(100) NOT NULL,
  district VARCHAR(100) NOT NULL,
  ward VARCHAR(100) NOT NULL,
  address_detail TEXT NOT NULL,
  is_default BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Cart Items
CREATE TABLE cart_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id),
  variant_id TEXT NOT NULL,
  quantity INT NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Vouchers
CREATE TABLE vouchers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code VARCHAR(50) UNIQUE NOT NULL,
  discount_type VARCHAR(20) NOT NULL, -- percent | fixed
  discount_value DECIMAL(12,2) NOT NULL,
  max_discount DECIMAL(12,2),
  min_order_amount DECIMAL(12,2),
  usage_limit INT NOT NULL,
  used_count INT DEFAULT 0,
  start_date TIMESTAMPTZ NOT NULL,
  end_date TIMESTAMPTZ NOT NULL,
  status VARCHAR(20) DEFAULT 'active',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Orders
CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  order_code VARCHAR(50) UNIQUE NOT NULL,
  address_id UUID REFERENCES addresses(id),
  voucher_code VARCHAR(50),
  payment_method VARCHAR(20) NOT NULL, -- cod | bank_transfer | vnpay
  shipping_method VARCHAR(50),
  subtotal DECIMAL(12,2) NOT NULL,
  discount DECIMAL(12,2) DEFAULT 0,
  shipping_fee DECIMAL(12,2) DEFAULT 0,
  total_amount DECIMAL(12,2) NOT NULL,
  status VARCHAR(20) DEFAULT 'pending',           -- pending | confirmed | shipping | delivered | completed | cancelled
  payment_status VARCHAR(20) DEFAULT 'pending',   -- pending | verifying | paid | vnpay_pending | vnpay_paid | vnpay_failed | cod | refunded
  cancel_reason TEXT,
  note TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Order Items
CREATE TABLE order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id),
  variant TEXT NOT NULL,
  quantity INT NOT NULL,
  unit_price DECIMAL(12,2) NOT NULL
);

-- Payment Transactions
CREATE TABLE payment_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES orders(id),
  method VARCHAR(20) NOT NULL,
  txn_ref VARCHAR(100),
  amount DECIMAL(12,2) NOT NULL,
  status VARCHAR(20) DEFAULT 'pending', -- pending | success | failed | cancelled
  vnpay_transaction_no VARCHAR(100),
  bank_code VARCHAR(20),
  paid_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Reviews
CREATE TABLE reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  product_id UUID REFERENCES products(id),
  rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  content TEXT,
  images TEXT[], -- array of image URLs
  is_visible BOOLEAN DEFAULT TRUE,
  admin_reply TEXT,
  admin_reply_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Custom Product Requests
CREATE TABLE custom_product_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  product_type VARCHAR(100),
  description TEXT NOT NULL,
  reference_images TEXT[], -- ảnh mẫu (KHÔNG phải biên lai)
  status VARCHAR(20) DEFAULT 'pending', -- pending | quoted | confirmed | in_progress | completed | rejected | cancelled
  quoted_price DECIMAL(12,2),
  estimated_days INT,
  admin_note TEXT,
  reject_reason TEXT,
  payment_status VARCHAR(20) DEFAULT 'pending',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Chat Messages
CREATE TABLE chat_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  session_id UUID,
  content TEXT NOT NULL,
  sender_type VARCHAR(10) NOT NULL, -- user | bot | admin
  intent VARCHAR(50), -- FAQ | MATERIAL_ESTIMATE | CUSTOM_ORDER | GENERAL
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- FAQ Items
CREATE TABLE faq_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  question TEXT NOT NULL,
  answer TEXT NOT NULL,
  keywords TEXT[],
  category VARCHAR(50),
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Chat Support Logs
CREATE TABLE chat_support_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID NOT NULL,
  user_id UUID REFERENCES users(id),
  admin_id UUID REFERENCES users(id),
  message TEXT NOT NULL,
  sender_type VARCHAR(10) NOT NULL, -- user | admin
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Blogs
CREATE TABLE blogs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title VARCHAR(500) NOT NULL,
  slug VARCHAR(500) UNIQUE,
  content TEXT NOT NULL,
  thumbnail TEXT,
  status VARCHAR(20) DEFAULT 'published',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Blog - Product (CTA mua nhanh)
CREATE TABLE blog_products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  blog_id UUID REFERENCES blogs(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id) ON DELETE CASCADE
);

-- Fields used by the current NestJS API. Run this script on a new database.
ALTER TABLE orders ADD COLUMN recipient_name TEXT NOT NULL;
ALTER TABLE orders ADD COLUMN phone TEXT NOT NULL;
ALTER TABLE orders ADD COLUMN address TEXT NOT NULL;
ALTER TABLE reviews ADD COLUMN order_id UUID NOT NULL REFERENCES orders(id);
ALTER TABLE reviews ADD COLUMN comment TEXT NOT NULL DEFAULT '';
ALTER TABLE reviews ADD COLUMN photos TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE reviews ADD CONSTRAINT reviews_order_product_unique UNIQUE (user_id, order_id, product_id);
ALTER TABLE custom_product_requests ADD COLUMN custom_code TEXT UNIQUE NOT NULL;
ALTER TABLE custom_product_requests ADD COLUMN title TEXT NOT NULL;
ALTER TABLE custom_product_requests ADD COLUMN image TEXT;
ALTER TABLE custom_product_requests ADD COLUMN state TEXT NOT NULL DEFAULT 'waiting';
ALTER TABLE custom_product_requests ADD COLUMN price NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE custom_product_requests ADD COLUMN internal_note TEXT;

-- Only the backend's service role can use the Data API for these tables.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['users','categories','products','product_variants','product_images',
    'digital_product_files','addresses','cart_items','vouchers','orders','order_items',
    'payment_transactions','reviews','custom_product_requests','chat_messages','faq_items',
    'chat_support_logs','blogs','blog_products'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon, authenticated', t);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.%I TO service_role', t);
  END LOOP;
END $$;


