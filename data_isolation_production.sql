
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

--using 
SET app.current_tenant = '22222222-2222-2222-2222-222222222222';
SELECT * FROM table_name;