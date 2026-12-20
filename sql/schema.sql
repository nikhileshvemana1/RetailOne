-- RetailOne - Phase 1 schema
-- PostgreSQL 13+ (gen_random_uuid() is built in from 13 onward)
-- Run in an empty database:  psql -U postgres -d retailone -f sql/schema.sql
-- Re-running drops and recreates the whole "retail" schema.

DROP SCHEMA IF EXISTS retail CASCADE;
CREATE SCHEMA retail;
SET search_path TO retail;

-- ---------------------------------------------------------------
-- Tenant: one row per retailer. Every other table points here.
-- ---------------------------------------------------------------
CREATE TABLE tenant (
    tenant_id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_code      text NOT NULL UNIQUE,
    name             text NOT NULL,
    retail_vertical  text NOT NULL CHECK (retail_vertical IN ('grocery','fashion','electronics','general')),
    base_currency    char(3) NOT NULL DEFAULT 'USD',
    time_zone        text NOT NULL DEFAULT 'America/Chicago',
    created_at       timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------
-- Reference data
-- ---------------------------------------------------------------
CREATE TABLE store (
    store_id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id   uuid NOT NULL REFERENCES tenant,
    store_code  text NOT NULL,
    name        text NOT NULL,
    store_type  text NOT NULL DEFAULT 'physical' CHECK (store_type IN ('physical','online','warehouse')),
    city        text,
    state       text,
    country     text,
    is_active   boolean NOT NULL DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, store_code),
    UNIQUE (tenant_id, store_id)            -- lets child tables enforce same-tenant FKs
);

CREATE TABLE supplier (
    supplier_id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id               uuid NOT NULL REFERENCES tenant,
    supplier_code           text NOT NULL,
    name                    text NOT NULL,
    contact_email           text,
    default_lead_time_days  integer NOT NULL DEFAULT 7 CHECK (default_lead_time_days BETWEEN 0 AND 365),
    is_active               boolean NOT NULL DEFAULT true,
    created_at              timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, supplier_code),
    UNIQUE (tenant_id, supplier_id)
);

CREATE TABLE product_category (
    category_id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id           uuid NOT NULL REFERENCES tenant,
    category_code       text NOT NULL,
    name                text NOT NULL,
    parent_category_id  uuid,
    created_at          timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, category_code),
    UNIQUE (tenant_id, category_id),
    FOREIGN KEY (tenant_id, parent_category_id) REFERENCES product_category (tenant_id, category_id)
);

CREATE TABLE attribute_definition (
    attribute_id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       uuid NOT NULL REFERENCES tenant,
    attribute_code  text NOT NULL,
    label           text NOT NULL,
    data_type       text NOT NULL CHECK (data_type IN ('text','number','date','boolean')),
    is_required     boolean NOT NULL DEFAULT false,
    allowed_values  text[],
    created_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, attribute_code)
);

CREATE TABLE product (
    product_id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id            uuid NOT NULL REFERENCES tenant,
    sku                  text NOT NULL CHECK (sku ~ '^[A-Z0-9-]{3,40}$'),
    name                 text NOT NULL,
    category_id          uuid NOT NULL,
    primary_supplier_id  uuid,
    style_code           text,
    barcode              text,
    unit_of_measure      text NOT NULL DEFAULT 'EA' CHECK (unit_of_measure IN ('EA','KG','LB','L','PK')),
    unit_cost            numeric(12,4) NOT NULL DEFAULT 0 CHECK (unit_cost >= 0),
    list_price           numeric(12,2) NOT NULL DEFAULT 0 CHECK (list_price >= 0),
    attributes           jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(attributes) = 'object'),
    is_active            boolean NOT NULL DEFAULT true,
    created_at           timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, sku),
    UNIQUE (tenant_id, product_id),
    FOREIGN KEY (tenant_id, category_id)         REFERENCES product_category (tenant_id, category_id),
    FOREIGN KEY (tenant_id, primary_supplier_id) REFERENCES supplier (tenant_id, supplier_id)
);

-- ---------------------------------------------------------------
-- Import audit trail (created before the tables that reference it)
-- ---------------------------------------------------------------
CREATE TABLE import_batch (
    import_batch_id   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES tenant,
    file_type         text NOT NULL CHECK (file_type IN ('products','suppliers','sales','inventory')),
    source_file_name  text NOT NULL,
    file_hash         text NOT NULL,          -- SHA-256 of the file contents
    status            text NOT NULL DEFAULT 'received' CHECK (status IN ('received','validated','loaded','failed')),
    rows_total        integer NOT NULL DEFAULT 0,
    rows_loaded       integer NOT NULL DEFAULT 0,
    rows_rejected     integer NOT NULL DEFAULT 0,
    started_at        timestamptz NOT NULL DEFAULT now(),
    finished_at       timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, file_hash),            -- the same file can never load twice
    UNIQUE (tenant_id, import_batch_id)
);

CREATE TABLE import_error (
    import_error_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tenant_id        uuid NOT NULL,
    import_batch_id  uuid NOT NULL,
    row_number       integer NOT NULL,
    column_name      text,
    error_code       text NOT NULL,
    message          text NOT NULL,
    raw_row          jsonb,
    created_at       timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (tenant_id, import_batch_id) REFERENCES import_batch (tenant_id, import_batch_id) ON DELETE CASCADE
);

-- ---------------------------------------------------------------
-- Sales
-- ---------------------------------------------------------------
CREATE TABLE sale (
    sale_id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id        uuid NOT NULL REFERENCES tenant,
    store_id         uuid NOT NULL,
    sale_number      text NOT NULL,
    sold_at          timestamptz NOT NULL,
    channel          text NOT NULL DEFAULT 'in_store' CHECK (channel IN ('in_store','online')),
    import_batch_id  uuid,
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, store_id, sale_number),
    UNIQUE (tenant_id, sale_id),
    FOREIGN KEY (tenant_id, store_id)        REFERENCES store (tenant_id, store_id),
    FOREIGN KEY (tenant_id, import_batch_id) REFERENCES import_batch (tenant_id, import_batch_id)
);

CREATE TABLE sale_line (
    sale_line_id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id        uuid NOT NULL,
    sale_id          uuid NOT NULL,
    line_number      integer NOT NULL CHECK (line_number > 0),
    product_id       uuid NOT NULL,
    quantity         numeric(12,3) NOT NULL CHECK (quantity <> 0),   -- negative = return
    unit_price       numeric(12,2) NOT NULL CHECK (unit_price >= 0),
    discount_amount  numeric(12,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    line_total       numeric(12,2) GENERATED ALWAYS AS (round(quantity * unit_price - discount_amount, 2)) STORED,
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (sale_id, line_number),
    FOREIGN KEY (tenant_id, sale_id)    REFERENCES sale (tenant_id, sale_id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, product_id) REFERENCES product (tenant_id, product_id)
);

-- ---------------------------------------------------------------
-- Inventory
-- ---------------------------------------------------------------
CREATE TABLE inventory_snapshot (
    snapshot_id      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id        uuid NOT NULL,
    store_id         uuid NOT NULL,
    product_id       uuid NOT NULL,
    snapshot_date    date NOT NULL,
    on_hand_qty      numeric(12,3) NOT NULL CHECK (on_hand_qty >= 0),
    on_order_qty     numeric(12,3) NOT NULL DEFAULT 0 CHECK (on_order_qty >= 0),
    reorder_point    numeric(12,3) CHECK (reorder_point >= 0),
    import_batch_id  uuid,
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, store_id, product_id, snapshot_date),
    FOREIGN KEY (tenant_id, store_id)        REFERENCES store (tenant_id, store_id),
    FOREIGN KEY (tenant_id, product_id)      REFERENCES product (tenant_id, product_id),
    FOREIGN KEY (tenant_id, import_batch_id) REFERENCES import_batch (tenant_id, import_batch_id)
);

-- ---------------------------------------------------------------
-- Purchasing
-- ---------------------------------------------------------------
CREATE TABLE purchase_order (
    po_id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id    uuid NOT NULL REFERENCES tenant,
    po_number    text NOT NULL,
    supplier_id  uuid NOT NULL,
    store_id     uuid NOT NULL,                -- ship-to location
    status       text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted','received','cancelled')),
    ordered_on   date,
    expected_on  date,
    received_on  date,
    created_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, po_number),
    UNIQUE (tenant_id, po_id),
    CHECK (expected_on IS NULL OR ordered_on IS NULL OR expected_on >= ordered_on),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES supplier (tenant_id, supplier_id),
    FOREIGN KEY (tenant_id, store_id)    REFERENCES store (tenant_id, store_id)
);

CREATE TABLE purchase_order_line (
    po_line_id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id     uuid NOT NULL,
    po_id         uuid NOT NULL,
    line_number   integer NOT NULL CHECK (line_number > 0),
    product_id    uuid NOT NULL,
    ordered_qty   numeric(12,3) NOT NULL CHECK (ordered_qty > 0),
    received_qty  numeric(12,3) NOT NULL DEFAULT 0 CHECK (received_qty >= 0),
    unit_cost     numeric(12,4) NOT NULL CHECK (unit_cost >= 0),
    created_at    timestamptz NOT NULL DEFAULT now(),
    UNIQUE (po_id, line_number),
    FOREIGN KEY (tenant_id, po_id)      REFERENCES purchase_order (tenant_id, po_id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, product_id) REFERENCES product (tenant_id, product_id)
);

-- ---------------------------------------------------------------
-- Indexes for the Phase 4 analytics queries
-- ---------------------------------------------------------------
CREATE INDEX ix_sale_tenant_sold_at      ON sale (tenant_id, sold_at);
CREATE INDEX ix_sale_line_product        ON sale_line (tenant_id, product_id);
CREATE INDEX ix_inventory_product_date   ON inventory_snapshot (tenant_id, product_id, snapshot_date);
CREATE INDEX ix_product_attributes       ON product USING gin (attributes);
CREATE INDEX ix_import_error_batch       ON import_error (import_batch_id);
