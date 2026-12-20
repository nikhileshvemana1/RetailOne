# RetailOne

Universal retail intelligence for small and mid-sized retailers: CSV imports in, dashboards, low-stock alerts and explainable reorder suggestions out. One data model serves grocery, fashion and electronics retailers, and each retailer sees only its own data.

> Portfolio project. All data is synthetic.

## Status

| Phase | What | Status |
| --- | --- | --- |
| 1 | Universal data model, data dictionary, sample data | In progress |
| 2 | Synthetic dataset generator | Not started |
| 3 | Python ETL: CSV to PostgreSQL with error report | Not started |
| 4 | SQL metrics and reorder logic | Not started |
| 5 | Power BI dashboards | Not started |
| 6 | Web app (Next.js + FastAPI) | Not started |
| 7 | Tenant isolation tests | Not started |
| 8 | Microsoft Fabric medallion pipeline | Not started |
| 9 | Grounded AI insights | Not started |

## Tech stack

PostgreSQL, Python (pandas), SQL, Power BI Desktop; later FastAPI, Next.js and Microsoft Fabric.

## Setup (Windows 11)

1. Install PostgreSQL 16 or later (the installer includes pgAdmin and `psql`).
2. Create the database:
   ```
   psql -U postgres -c "CREATE DATABASE retailone;"
   ```
3. Create the tables and load the sample retailers:
   ```
   psql -U postgres -d retailone -f sql/schema.sql
   psql -U postgres -d retailone -f sql/seed_sample.sql
   ```
   The last command prints one row per tenant: FRESHCART, THREADLINE and VOLTBOX.

## Repository layout

```
RetailOne/
  README.md
  docs/        data dictionary, ERD, design notes
  sql/
    schema.sql        13 tables in the "retail" schema
    seed_sample.sql   three fictional retailers
```

## Design decisions

- Every tenant-owned row carries `tenant_id`; foreign keys use `(tenant_id, id)` so cross-tenant links are impossible at the database level.
- Industry-specific fields (size, expiry, serial tracking) live in `product.attributes` (jsonb), described by `attribute_definition`.
- Returns are sale lines with negative quantity; `line_total` is computed by the database.
- Every import is recorded in `import_batch`; a file hash stops the same file loading twice, and rejected rows go to `import_error`.
