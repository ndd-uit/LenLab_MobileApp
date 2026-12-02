# Flutter data and database mapping

Apply `001_checkout.sql` before `002_frontend_fields.sql`. These files target the existing schema created by `schema.sql`; do not rerun the original schema against an existing database.

| Flutter data | Database | Current status |
| --- | --- | --- |
| Product name, price, category, image, stock and SKU | `products`, `categories`, `product_images`, `product_variants` | Catalog API reads these. Imported image names refer to bundled Flutter assets. |
| Product old price and detail | `products.old_price`, `products.detail` | Added by migration 002. Run `node scripts/backfill-frontend-product-fields.mjs` once afterwards to fill missing imported fixture fields. |
| Profile and address | `users`, `addresses` | Tables and API exist; customer screens still require API integration. Avatar bytes require a storage upload; SQL stores a reference. |
| Cart and order | `cart_items`, `orders`, `order_items` | Checkout RPC exists in migration 001; customer screens still require API integration. Order snapshot columns added by migration 002 are not yet written by checkout. |
| Voucher rules and presentation | `vouchers`, `voucher_redemptions` | Migration 002 adds display fields and a redemption table. Checkout does not yet write redemption rows or enforce per-customer limits; these columns do not enable new voucher types. |
| Reviews and photos | `reviews` | Reviews API exists; photos need storage upload. `helpful_count` is only a stored count, not a voting implementation. |
| Custom requests and chat | `custom_product_requests`, `chat_messages` | Tables and APIs exist; app integration remains. |

Temporary UI state (loading, selection, validation, in-progress editing and raw local image bytes) is not database data. Existing status columns and business rules remain unchanged; adding fields does not implement a feature or migrate a mock purchase into a real one.
