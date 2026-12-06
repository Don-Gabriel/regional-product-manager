# Regional Product Manager

A Shopify embedded app that lets merchants manage regional product content (title, description, SEO title, SEO description) for **UK, EU and Australia** from one **US Master Store**.

Merchants edit a draft, validate it, publish it, and the app syncs the published content to the matching regional store.

---

## Tech stack

| Part | Tool |
|---|---|
| App framework | Shopify app template (React Router) |
| UI | Shopify Polaris web components (`s-page`, `s-section`, ...) |
| Database | PostgreSQL |
| Database toolkit | Prisma |
| Validation | zod |
| HTML cleaning | sanitize-html |
| Shopify API | Admin GraphQL API |

---

## How it works

### Where data lives

| Data | Stored in |
|---|---|
| Published US content | Normal Shopify product fields (US Master Store) |
| Published UK / EU / AU content | Metafield `regional.uk`, `regional.eu`, `regional.au` (JSON) on the US product |
| Drafts (unpublished edits) | PostgreSQL, table `product_drafts` |
| Sync tasks | PostgreSQL, table `sync_jobs` |
| Which US product = which regional product | PostgreSQL, table `product_mappings` |
| Regional store details | PostgreSQL, table `regions` |

Products are **never copied** into our database. They are always read from Shopify.

### Flows

**Save Draft**
Merchant edits fields, then Save Draft. The data goes only to `product_drafts`. Shopify is not changed. One draft per product and region (upsert).

**Discard Draft**
Asks for confirmation, then deletes the draft row.

**Publish (US)**
Frontend validation, then backend validation, then `productUpdate` on Shopify, then the draft is deleted only after Shopify confirms.

**Publish (UK / EU / AU)**
Frontend validation, then backend validation, then the `regional.<code>` metafield is written with a `version` number. The draft is kept until the regional sync succeeds.

Metafield value example:

```json
{
  "title": "Nike Running Shoes",
  "description": "<p>Lightweight running shoes</p>",
  "seoTitle": "Nike Running Shoes UK",
  "seoDescription": "Buy lightweight Nike running shoes",
  "version": 3,
  "updatedAt": "2026-08-21T10:30:00.000Z"
}
```

**Webhook to sync job**
Shopify sends `products/update`. The app reads the `regional.*` metafields from the US store and creates a `PENDING` row in `sync_jobs` for any version that has no job yet. The webhook never calls a regional store, and it answers fast.

---

## Validation rules

The same rules run in the browser (instant feedback) and on the server (the server never trusts the browser).

| Field | Rule |
|---|---|
| Product Title | Required for publish, trimmed, max 150 characters |
| Product Description | Required for publish, trimmed, max 50,000 characters, HTML is cleaned |
| SEO Title | Optional, max 70 characters |
| SEO Description | Optional, max 160 characters |

Drafts are looser: fields may be empty, but length and type rules still apply.

Allowed HTML tags in descriptions: `p, b, i, strong, em, ul, ol, li, br, a` (with `href` only). Everything else, such as `<script>`, is removed.

---

## Database tables

Defined in `prisma/schema.prisma`.

| Table | Purpose |
|---|---|
| `Session` | Shopify login sessions (from the template) |
| `regions` | UK / EU / AU store code, name, shop domain, status |
| `product_mappings` | US product ID to regional product ID. Unique per `(master_product_id, region_code)` |
| `product_drafts` | One draft per `(master_product_id, region_code)`, content stored as JSON |
| `sync_jobs` | Sync tasks with status, retry count, error. Unique per `(master_product_id, region_code, version)` so duplicate webhooks never create duplicate jobs |

Sync job statuses: `PENDING`, `PROCESSING`, `SUCCESS`, `FAILED`, `RETRYING`.

---

## Project structure (files we created or changed)

```
regional-product-manager/
├── app/
│   ├── routes/
│   │   ├── app.jsx                        # Layout and left menu
│   │   ├── app.products.jsx               # Products list: search, pagination, draft badges
│   │   ├── app.editor.jsx                 # Product Editor: region select, Save Draft, Discard, Publish
│   │   └── webhooks.products.update.jsx   # Webhook: creates sync_jobs rows
│   ├── utils/
│   │   ├── validateProduct.server.js      # Server validation and HTML cleaning
│   │   └── validateFields.js              # Browser validation (same limits)
│   ├── db.server.js                       # Prisma client (from template)
│   └── shopify.server.js                  # Shopify auth and API (from template)
├── prisma/
│   └── schema.prisma                      # Database tables
└── shopify.app.toml                       # App config, scopes, webhooks
```

Other files (`app._index.jsx`, `auth.*`, `webhooks.app.*`, ...) come from the Shopify template.

---

## Setup

### Requirements

- Node.js 18 or newer
- PostgreSQL
- Shopify CLI: `npm install -g @shopify/cli`
- A Shopify Partner account and a development store (the US Master Store)

### Steps

1. Install packages:

   ```bash
   npm install
   ```

2. Create the database in PostgreSQL:

   ```sql
   CREATE DATABASE regional_product_manager;
   ```

3. Create a `.env` file in the project root (never commit it):

   ```
   DATABASE_URL="postgresql://postgres:YOUR_PASSWORD@localhost:5432/regional_product_manager"
   ```

4. Create the tables:

   ```bash
   npx prisma migrate dev
   ```

5. Add your regions (replace the domains with your real regional stores):

   ```sql
   INSERT INTO regions (code, name, shop_domain, status, updated_at) VALUES
     ('uk', 'United Kingdom', 'your-uk-store.myshopify.com', 'active', now()),
     ('eu', 'European Union', 'your-eu-store.myshopify.com', 'active', now()),
     ('au', 'Australia', 'your-au-store.myshopify.com', 'active', now());
   ```

6. Start the app:

   ```bash
   npm run dev
   ```

   If the CLI asks to update the app configuration, answer yes. This registers the webhook.

> On Windows, stop `npm run dev` (Ctrl + C) before running `npx prisma migrate dev`.

### Permissions

`shopify.app.toml` uses the `write_products` scope. It covers reading and editing products and metafields.

---

## Security rules followed

- All Shopify calls run on the server. Access tokens never reach the browser.
- Every page and action calls `authenticate.admin`. Webhooks call `authenticate.webhook`, which verifies Shopify's signature.
- Every input is validated again on the server: product ID format, region code, field types and lengths.
- Descriptions are cleaned with an allow-list of HTML tags.
- Secrets live in `.env`, not in code.
- A draft is deleted only after Shopify confirms the update.

---

## Progress

- [x] Project setup, PostgreSQL, Prisma schema
- [x] Validation (browser and server)
- [x] Products list with search and pagination
- [x] Product Editor: Save Draft, Discard Draft
- [x] Publish for US
- [x] Publish for UK / EU / AU (regional metafield with version)
- [x] Webhook creates `PENDING` sync jobs (no duplicates)
- [ ] Cron workers (UK / EU / AU): claim jobs safely, update regional store, retry up to 3 times
- [ ] Delete draft after successful regional sync
- [ ] Sync Activity and Sync History screens
- [ ] Regions screen
- [ ] Dashboard
- [ ] Security review and tests

---

## Known limitations (current stage)

- The regional stores in `regions` are placeholders until real stores are installed with the app.
- Jobs stay `PENDING` until the cron worker is built.
- Webhook delivery for metafield-only changes was confirmed in testing on the `products/update` topic. Re-test if you change the API version.
