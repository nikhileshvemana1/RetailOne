-- RetailOne - Phase 1 sample data (all fictional)
-- Run after schema.sql:  psql -U postgres -d retailone -f sql/seed_sample.sql

SET search_path TO retail;
BEGIN;

-- Tenants -------------------------------------------------------
INSERT INTO tenant (tenant_code, name, retail_vertical) VALUES
  ('FRESHCART',  'FreshCart Grocers',   'grocery'),
  ('THREADLINE', 'Threadline Apparel',  'fashion'),
  ('VOLTBOX',    'VoltBox Electronics', 'electronics');

-- Stores --------------------------------------------------------
INSERT INTO store (tenant_id, store_code, name, store_type, city, state, country)
SELECT t.tenant_id, s.store_code, s.name, s.store_type, s.city, 'TX', 'US'
FROM (VALUES
  ('FRESHCART',  'FC-001', 'Ocean Drive',  'physical',  'Corpus Christi'),
  ('FRESHCART',  'FC-002', 'Saratoga',     'physical',  'Corpus Christi'),
  ('THREADLINE', 'TL-001', 'Downtown',     'physical',  'Corpus Christi'),
  ('THREADLINE', 'TL-WEB', 'Online store', 'online',    NULL),
  ('VOLTBOX',    'VB-001', 'Airline Rd',   'physical',  'Corpus Christi'),
  ('VOLTBOX',    'VB-WH',  'Warehouse',    'warehouse', 'Robstown')
) AS s(tenant_code, store_code, name, store_type, city)
JOIN tenant t USING (tenant_code);

-- Suppliers -----------------------------------------------------
INSERT INTO supplier (tenant_id, supplier_code, name, default_lead_time_days)
SELECT t.tenant_id, s.code, s.name, s.lead
FROM (VALUES
  ('FRESHCART',  'SUP-HCF',  'Hill Country Farms',     2),
  ('FRESHCART',  'SUP-GULF', 'Gulf Produce Co.',       1),
  ('THREADLINE', 'SUP-LOOM', 'Loomworks Garments',    21),
  ('VOLTBOX',    'SUP-NV',   'Nordvolt Distribution', 10)
) AS s(tenant_code, code, name, lead)
JOIN tenant t USING (tenant_code);

-- Categories ----------------------------------------------------
INSERT INTO product_category (tenant_id, category_code, name)
SELECT t.tenant_id, c.code, c.name
FROM (VALUES
  ('FRESHCART',  'DAIRY',   'Dairy'),
  ('FRESHCART',  'PRODUCE', 'Produce'),
  ('THREADLINE', 'TOPS',    'Tops'),
  ('VOLTBOX',    'AUDIO',   'Audio')
) AS c(tenant_code, code, name)
JOIN tenant t USING (tenant_code);

-- Attribute definitions per vertical ----------------------------
INSERT INTO attribute_definition (tenant_id, attribute_code, label, data_type, is_required, allowed_values)
SELECT t.tenant_id, a.code, a.label, a.dtype, a.req, a.allowed
FROM (VALUES
  ('FRESHCART',  'brand',           'Brand',           'text',    false, NULL::text[]),
  ('FRESHCART',  'pack_size',       'Pack size',       'text',    true,  NULL),
  ('FRESHCART',  'storage',         'Storage',         'text',    true,  ARRAY['ambient','chilled','frozen']),
  ('FRESHCART',  'is_perishable',   'Perishable',      'boolean', true,  NULL),
  ('FRESHCART',  'shelf_life_days', 'Shelf life days', 'number',  false, NULL),
  ('THREADLINE', 'size',            'Size',            'text',    true,  ARRAY['XS','S','M','L','XL','XXL']),
  ('THREADLINE', 'color',           'Colour',          'text',    true,  NULL),
  ('THREADLINE', 'material',        'Material',        'text',    false, NULL),
  ('THREADLINE', 'season',          'Season',          'text',    false, NULL),
  ('THREADLINE', 'department',      'Department',      'text',    false, ARRAY['women','men','kids','unisex']),
  ('VOLTBOX',    'brand',           'Brand',           'text',    true,  NULL),
  ('VOLTBOX',    'model_number',    'Model number',    'text',    true,  NULL),
  ('VOLTBOX',    'serial_tracked',  'Serial tracked',  'boolean', true,  NULL),
  ('VOLTBOX',    'warranty_months', 'Warranty months', 'number',  false, NULL),
  ('VOLTBOX',    'color',           'Colour',          'text',    false, NULL)
) AS a(tenant_code, code, label, dtype, req, allowed)
JOIN tenant t USING (tenant_code);

-- Products ------------------------------------------------------
INSERT INTO product (tenant_id, sku, name, category_id, primary_supplier_id, style_code,
                     unit_of_measure, unit_cost, list_price, attributes)
SELECT t.tenant_id, p.sku, p.name, c.category_id, s.supplier_id, p.style,
       p.uom, p.cost, p.price, p.attrs::jsonb
FROM (VALUES
  ('FRESHCART',  'FC-MILK-WHL-1G', 'Whole milk, 1 gal',   'DAIRY',   'SUP-HCF',  NULL,         'EA',  2.6500,  4.29,
     '{"brand":"Hill Country Farms","pack_size":"1 gal","storage":"chilled","is_perishable":true,"shelf_life_days":10}'),
  ('FRESHCART',  'FC-BAN-KG',      'Bananas, loose',      'PRODUCE', 'SUP-GULF', NULL,         'KG',  0.5800,  1.29,
     '{"pack_size":"loose","storage":"ambient","is_perishable":true,"shelf_life_days":5}'),
  ('THREADLINE', 'TL-TEE-BLK-M',   'Crew tee, black, M',  'TOPS',    'SUP-LOOM', 'TL-TEE-BLK', 'EA',  6.2000, 24.00,
     '{"size":"M","color":"Black","material":"100% cotton","season":"FW26","department":"unisex"}'),
  ('THREADLINE', 'TL-TEE-BLK-L',   'Crew tee, black, L',  'TOPS',    'SUP-LOOM', 'TL-TEE-BLK', 'EA',  6.2000, 24.00,
     '{"size":"L","color":"Black","material":"100% cotton","season":"FW26","department":"unisex"}'),
  ('VOLTBOX',    'VB-NV-HP200-GR', 'Wireless headphones', 'AUDIO',   'SUP-NV',   NULL,         'EA', 41.0000, 89.99,
     '{"brand":"Nordvolt","model_number":"NV-HP200","serial_tracked":true,"warranty_months":12,"color":"Graphite"}')
) AS p(tenant_code, sku, name, cat, sup, style, uom, cost, price, attrs)
JOIN tenant t           USING (tenant_code)
JOIN product_category c ON c.tenant_id = t.tenant_id AND c.category_code = p.cat
JOIN supplier s         ON s.tenant_id = t.tenant_id AND s.supplier_code = p.sup;

-- One sale with a sale line and a return line (Threadline) -------
INSERT INTO sale (tenant_id, store_id, sale_number, sold_at, channel)
SELECT t.tenant_id, st.store_id, 'R-100245', '2026-11-28 15:42:00-06', 'in_store'
FROM tenant t JOIN store st ON st.tenant_id = t.tenant_id AND st.store_code = 'TL-001'
WHERE t.tenant_code = 'THREADLINE';

INSERT INTO sale_line (tenant_id, sale_id, line_number, product_id, quantity, unit_price)
SELECT sa.tenant_id, sa.sale_id, l.line_no, p.product_id, l.qty, l.price
FROM (VALUES (1, 'TL-TEE-BLK-M', 2, 24.00), (2, 'TL-TEE-BLK-L', -1, 24.00)) AS l(line_no, sku, qty, price)
JOIN sale sa     ON sa.sale_number = 'R-100245'
JOIN product p   ON p.tenant_id = sa.tenant_id AND p.sku = l.sku;

-- Inventory snapshots -------------------------------------------
INSERT INTO inventory_snapshot (tenant_id, store_id, product_id, snapshot_date, on_hand_qty, reorder_point)
SELECT p.tenant_id, st.store_id, p.product_id, DATE '2026-11-30', i.on_hand, i.rop
FROM (VALUES
  ('FC-001', 'FC-MILK-WHL-1G', 18, 24),
  ('FC-001', 'FC-BAN-KG',      42, 20),
  ('TL-001', 'TL-TEE-BLK-M',   11,  6),
  ('TL-001', 'TL-TEE-BLK-L',    3,  6),
  ('VB-001', 'VB-NV-HP200-GR',  7,  4)
) AS i(store_code, sku, on_hand, rop)
JOIN product p ON p.sku = i.sku
JOIN store st  ON st.tenant_id = p.tenant_id AND st.store_code = i.store_code;

COMMIT;

-- Quick check: one row per tenant with counts
SELECT t.tenant_code,
       (SELECT count(*) FROM store s   WHERE s.tenant_id = t.tenant_id) AS stores,
       (SELECT count(*) FROM product p WHERE p.tenant_id = t.tenant_id) AS products,
       (SELECT count(*) FROM inventory_snapshot i WHERE i.tenant_id = t.tenant_id) AS snapshots
FROM tenant t ORDER BY t.tenant_code;
