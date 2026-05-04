CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE DATABASE demo_sql;

CREATE TABLE tenants (
    tenant_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_name TEXT NOT NULL,
    domain TEXT UNIQUE,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE users(
    user_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id) ON DELETE CASCADE,
    user_name TEXT NOT NULL,
    email TEXT NOT NULL,
    password TEXT NOT NULL,
    role TEXT CHECK (role IN ('admin', 'customer')),
    created_at TIMESTAMPTZ DEFAULT now(),

    UNIQUE(tenant_id, email)
);

CREATE TABLE categories (
    category_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id) ON DELETE CASCADE,
    category_name TEXT NOT NULL
);

CREATE TABLE products (
    product_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id) ON DELETE CASCADE,
    category_id UUID REFERENCES categories(category_id),
    product_name TEXT NOT NULL,
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    stock INT DEFAULT 0 CHECK (stock >= 0),
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE orders (
    order_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(user_id),
    total_amount NUMERIC(12,2),
    status TEXT CHECK (status IN ('pending', 'completed', 'cancelled')),
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE order_items (
    order_item_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL,
    order_id UUID REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id UUID REFERENCES products(product_id),
    quantity INT CHECK (quantity > 0),
    price NUMERIC(12,2)
);

-- ================
 INSERT INTO tenants (tenant_id, tenant_name, domain) VALUES
('11111111-1111-1111-1111-111111111111', 'Shop A', 'shopa.com'),
('22222222-2222-2222-2222-222222222222', 'Shop B', 'shopb.com');


INSERT INTO users (tenant_id, user_name, email, password, role)
SELECT 
    CASE WHEN i % 2 = 0 
        THEN '11111111-1111-1111-1111-111111111111'::UUID
        ELSE '22222222-2222-2222-2222-222222222222'::UUID
    END,
    'user_' || i,
    'user_' || i || '@mail.com',
    '123456',
    CASE WHEN i % 5 = 0 THEN 'admin' ELSE 'customer' END
FROM generate_series(1,50) i;

INSERT INTO categories (tenant_id, category_name)
SELECT 
    CASE WHEN i % 2 = 0 
        THEN '11111111-1111-1111-1111-111111111111'::UUID
        ELSE '22222222-2222-2222-2222-222222222222'::UUID
    END,
    'Category_' || i
FROM generate_series(1,50) i;


INSERT INTO products (tenant_id, category_id, product_name, price, stock)
SELECT 
    c.tenant_id,
    c.category_id,
    'Product_' || i,
    (random() * 1000)::numeric(12,2),
    (random() * 100)::int
FROM generate_series(1,50) i
JOIN LATERAL (
    SELECT category_id, tenant_id 
    FROM categories 
    ORDER BY random() 
    LIMIT 1
) c ON true;


INSERT INTO orders (tenant_id, user_id, total_amount, status)
SELECT 
    u.tenant_id,
    u.user_id,
    (random() * 2000)::numeric(12,2),
    (ARRAY['pending','completed','cancelled'])[floor(random()*3+1)]
FROM generate_series(1,50)
JOIN LATERAL (
    SELECT user_id, tenant_id 
    FROM users 
    ORDER BY random() 
    LIMIT 1
) u ON true;


INSERT INTO order_items (tenant_id, order_id, product_id, quantity, price)
SELECT 
    o.tenant_id,
    o.order_id,
    p.product_id,
    (random() * 5 + 1)::int,
    p.price
FROM generate_series(1,50)
JOIN LATERAL (
    SELECT order_id, tenant_id 
    FROM orders 
    ORDER BY random() 
    LIMIT 1
) o ON true
JOIN LATERAL (
    SELECT product_id, price 
    FROM products 
    WHERE tenant_id = o.tenant_id
    ORDER BY random() 
    LIMIT 1
) p ON true;


INSERT INTO users (tenant_id, user_name, email, password, role) VALUES
('11111111-1111-1111-1111-111111111111', 'admin_52', 'admin_52@company.com', '123456', 'admin');



UPDATE users
SET email = 'new_email1@mail.com'
WHERE tenant_id = '11111111-1111-1111-1111-111111111111'
  AND user_name = 'user_4';

-- ======================================
-- truy vấn without tenant_id 
SELECT * FROM users;
SELECT * FROM users where tenant_id = '22222222-2222-2222-2222-222222222222';

-----------------truy vấn áp dụng RLS----------------------------
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
-- truy vấn tắt RLS
ALTER TABLE users DISABLE ROW LEVEL SECURITY;

-- cách để check là đã bật RLS hay chưa
SELECT relname, relrowsecurity
FROM pg_class
WHERE relname = 'users';

-- tạo policy để quyết định row nào được select row nào được update, insert, delete
--tạo role để gán vào policy
CREATE ROLE user_normal;
SET app.current_tenant = '11111111-1111-1111-1111-111111111111';
SET app.current_tenant = '22222222-2222-2222-2222-222222222222';
--cách để reset ghi nhớ là sau khi query set xong thì phải reset lại nhớ
RESET app.current_tenant;
----------------- tạo policy ------------------------
--policy chạy trước where áp dụng từng row và với user hiện tại
CREATE POLICY user_policy_read ON users FOR SELECT TO user_normal01 
USING (tenant_id = current_setting('app.current_tenant', true)::uuid)
--USING là row nào được thấy or thao tác
--with check là row nào được phép insert/update (nếu không có with check mặc định giống using)
CREATE POLICY user_policy_update ON users FOR UPDATE TO user_normal01 
USING (tenant_id = current_setting('app.current_tenant', true)::uuid)
WITH CHECK (tenant_id = current_setting('app.current_tenant', true)::uuid)

CREATE POLICY user_policy_insert ON users FOR INSERT TO user_normal01 
WITH CHECK (tenant_id = current_setting('app.current_tenant', true)::uuid)

CREATE POLICY user_policy_delete ON users FOR DELETE TO user_normal01 
USING (tenant_id = current_setting('app.current_tenant', true)::uuid)

----------- xóa policy --------------------
DROP POLICY user_policy_read ON users;
DROP POLICY user_policy_insert ON users;
DROP POLICY user_restrict_email ON users;

---TẠO RESTRICTIVE POLICY----
CREATE POLICY user_restrict_email ON users AS RESTRICTIVE FOR SELECT TO user_normal01
USING (email LIKE '%@company.com')

-- kết quả sẽ là (permissive OR permissive ...) and (restrictive and restrictive ...)

--xem các roles
SELECT rolname FROM pg_roles;
-- xem role hiện tại
SELECT * from current_user;
--IN PGSQL THI DUNG /du
-- cách tạo role với login 
CREATE ROLE user_app LOGIN PASSWORD '1234'
--cách gán role 
GRANT SELECT, UPDATE, DELETE, INSERT on ALL TABLES IN SCHEMA public to user_app;
--chuyển role 
SET ROLE user_app;
-- xóa role 
DROP ROLE user_normal;

--đảm bảo rằng owner cũng không có quyền nếu chưa được set role 
ALTER TABLE orders FORCE ROW LEVEL SECURITY;


--- chuẩn in production 
--tạo role dùng chung
CREATE ROLE user_app LOGIN PASSWORD '1234'
GRANT SELECT, UPDATE, DELETE, INSERT on ALL TABLES IN SCHEMA public to user_app;
--chuyển role 
SET ROLE user_app;

  --tạo policy tương ứng với từng bảng
CREATE POLICY tenant_all_policy 
ON users
FOR ALL
TO user_app
USING (
  tenant_id = current_setting('app.current_tenant', true)::uuid
)
WITH CHECK (
  tenant_id = current_setting('app.current_tenant', true)::uuid
);