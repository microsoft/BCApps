# Business logic

This document covers the major processing flows in the Shopify Connector, focusing on decision points, non-obvious behavior, and what can go wrong.

## Authentication and token lifecycle

The connector uses **application-only access tokens** as its only runtime authentication path. `Shpfy App-Only Auth` creates an RS256 assertion in AL using the RSA XML private key in Key Vault secret `ShopifySigningKey` and the registered public-key ID in `ShopifySigningKeyId`. Every attempt has a fresh nonce and posts a secret-safe form to the store's OAuth token endpoint. The client ID remains the value of `ShopifyApiKey`; `ShopifyApiSecret` is still needed for merchant approval, not application-only acquisition.

`ShpfyCommunicationMgt.GetAccessToken` calls `ShpfyAuthenticationMgt.EnsureValidAccessToken` before every API request, so the following happens transparently in any session, interactive or background:

- **Approval gate** -- require app-private approval matching the permanent store, runtime tenant database/environment and current company ID before using a cached token or acquiring another. The editable registered-store row is not approval. Approval is written only after a successful, correlated authorization-code exchange or validated legacy migration.
- **Fast path** -- reuse an approved token with a non-null generation, valid expiry, required scopes and a renewal threshold still in the future.
- **Acquisition/renewal** -- acquire another independent token when the cache is absent or renewal is due. Renewal is five minutes before expiry, or halfway through a returned lifetime shorter than ten minutes. Transport failures, HTTP 429 and 5xx receive at most three attempts with one- and two-second backoff. Each token request has a ten-second timeout. Permanent errors and invalid responses stop immediately.
- **Transient failure** -- only proactive renewal can retain a still-valid application-only token. An old offline cache, expired token or rejected generation is never a fallback.

Acquisition uses the existing table-lock/double-check pattern within the current company. Companies and environments keep independent caches; there is no cross-company refresh mutex or shared refresh-token chain.

An API 401 carries the used generation into `ReacquireAccessToken`. A stale response can use a newer accepted generation without invalidating it. Otherwise the rejected generation is invalidated and committed before acquisition, so an acquisition error cannot restore it. Reactive acquisition has a one-minute cooldown. Retry the API once; a second 401 invalidates that replacement and stops. A 401 after a normal server-error retry receives the same bounded recovery.

Enable / Request Access still uses merchant OAuth approval and authorization-code exchange. The GUID state, expected store and runtime context are correlated in the authentication instance before completing approval. The returned offline pair is validated but not cached; runtime access comes from application-only acquisition. Required scopes must be covered, but extra grants and corresponding write-to-read permissions are accepted. Missing approval or scopes has a reconnect action; ordinary token expiry does not.

The first genuine offline-to-application-only upgrade stages an existing protected access token as a company/environment-bound pending migration record before clearing the old access/refresh cache. Staging requires upgrade execution context, an earlier nonzero platform data version, and an app-private first-transition epoch matching the target package version and tenant database. The transition decision is recorded at database install/upgrade even when no registrations or companies exist; an editable upgrade tag alone cannot reopen migration. Fresh installs initialize migration closed. The upgrade makes no network calls.

Pending migration is not approval. Matching existing candidates are preserved; foreign or inconsistent pending artifacts are rejected and never rebound. On first use, a read-only Shopify call checks that the old token belongs to the expected permanent store and app. Success establishes current-context approval, after which independent token acquisition can proceed. Rejected/expired legacy access requires Request Access; migration never refreshes an offline token chain. Temporary verification failures retain pending state without granting approval. This grandfathers validated existing capability, not an immutable historical company/environment consent record.

A null generation still prevents an offline cache from being used by normal synchronization. `Refresh Token Expires At` and `Last Migration Attempt` remain Pending obsolete from 30.0. The access-token key/layout and copy-disable subscribers are unchanged; copied approval/pending records fail their context check rather than being automatically rebound.

**Release gate:** App-private store approval is implemented, but production key-provider/signing isolation, real upgrade/copy behavior and controlled Shopify validation still require approval and integration evidence.

*Updated: 2026-12-06 -- Protected store approval and validated read-only legacy migration*

## Product synchronization

Product sync is bi-directional, controlled by the Shop's `"Sync Item"` setting (To Shopify, From Shopify, or disabled). The two directions have fundamentally different architectures.

### BC to Shopify export

The export flow is driven by `ShpfyProductExport.Codeunit.al`. It iterates all Shopify Product records that have a linked BC Item (non-empty `"Item SystemId"`) and belong to the current shop. For each product, it checks whether the Shop allows updates (`"Can Update Shopify Products"` flag), then calls `UpdateProductData()`.

The update flow relies heavily on hash-based change detection. Before making any API call, the codeunit computes the current hash of the product's tags, HTML description, and images, then compares them against the stored hashes on the Product record. Only fields that have actually changed result in API calls. This is critical because Shopify's GraphQL API has per-store rate limits, and a full product catalog update without change detection would quickly exhaust the budget.

Price sync can run independently of the full product sync via the `OnlyUpdatePrice` flag. When enabled, changed variant price, compare-at price, and unit cost updates are collected for a bulk mutation (`ShpfyBulkUpdateProductPrice.Codeunit.al`). The bulk threshold is based on that changed-update count, not on the total product or variant count scanned. If the bulk operation cannot be started, the connector falls back to individual variant price updates. If Shopify rejects specific bulk lines, the connector reverts those variant changes and logs skipped records with the Shopify error where available. Item price sync is skipped when the item's unit of measure is invalid, preventing errors from propagating into Shopify pricing data.

*Updated: 2026-04-08 -- Price sync skipped for invalid unit of measure*

*Updated: 2026-07-29 -- Bulk price sync now counts changed updates and records skipped failures*

The product body HTML is assembled from BC data by `CreateProductBody()` in the export codeunit -- it concatenates extended text, marketing text, and item attributes into an HTML structure. Events fire before and after this assembly (`OnBeforeCreateProductBodyHtml`, `OnAfterCreateProductBodyHtml`), allowing extensions to customize the output.

When a BC item is added to Shopify, `ShpfyCreateProduct` sets the product status through `ICreateProductStatusValue`. The built-in choices are Active, Draft, and Unlisted; all three feed the same product creation flow and convert to Shopify's uppercase GraphQL status value.

*Updated: 2026-07-29 -- Unlisted added to the product creation status flow*

### Shopify to BC import

The import direction is handled by `ShpfyProductImport.Codeunit.al`. It fetches products from Shopify using timestamp-based incremental sync, creates or updates local Product and Variant records, and optionally creates BC Items.

Item creation uses the template system -- the Shop's `"Item Templ. Code"` provides defaults, and the `OnAfterFindItemTemplate` event allows per-product template selection. `ShpfyCreateItem.Codeunit.al` handles the actual item creation. Variant mapping is complex because Shopify variants carry option values (size/color) that may map to BC Item Variants, and the `"UoM as Variant"` setting can make unit-of-measure values appear as variant options.

When `"Sync HS Code and Country"` is enabled, imported Shopify variant inventory-item data can set the BC item's Tariff No. and Country/Region of Origin Code. Existing-item updates resolve the Shopify values through BC Tariff Number and Country/Region records before applying them, so missing or unmapped values are ignored instead of clearing valid BC data.

*Updated: 2026-07-29 -- HS code and country of origin now flow from Shopify to BC items*

```mermaid
flowchart TD
    A[Start product sync] --> B{Sync direction?}
    B -->|To Shopify| C[Load products with linked items]
    B -->|From Shopify| D[Fetch updated products from API]
    C --> E{Product changed?}
    E -->|Hash matches| F[Skip]
    E -->|Hash differs| G[Update product via API]
    G --> H{Price only?}
    H -->|Yes| I[Batch into bulk mutation]
    H -->|No| J[Full product update]
    D --> K{Product exists locally?}
    K -->|Yes| L[Update local record]
    K -->|No| M{Auto create items?}
    M -->|Yes| N[Create BC Item from template]
    M -->|No| O[Store product without item link]
```

A product that is blocked or sales-blocked in BC gets its Shopify status changed according to the `"Action for Removed Products"` setting. The `IRemoveProductAction` interface drives this -- implementations include moving to Draft, Archived, or doing nothing. This also fires when a product is deleted from the local table (via the OnDelete trigger on `ShpfyProduct.Table.al`).

## Order import and processing

Order processing is the most complex flow in the connector. It spans multiple codeunits and involves several mapping steps before a BC sales document can be created.

### Discovery and staging

`ShpfyOrdersAPI.Codeunit.al` queries Shopify for orders updated since the last sync time. New orders are inserted into the Orders to Import staging table. The `"Order Created Webhooks"` setting can supplement polling -- when enabled, Shopify pushes real-time notifications that trigger immediate order import.

### Import

`ShpfyImportOrder.Codeunit.al` takes an order from the staging table and creates the full Order Header and Order Lines. It parses the GraphQL response to populate all address blocks, financial fields (in both currencies), customer IDs, discount codes, attributes, tax lines, and risk assessments. Order line GraphQL paging now requests 10 line items per page. Staff member handling during order import is gated by the Shop's `"Advanced Shopify Plan"` flag (true for Plus, Plus Trial, Development, and Advanced plans). The `OnAfterImportShopifyOrderHeader` and `OnAfterCreateShopifyOrderAndLines` events fire after import.

*Updated: 2026-04-08 -- Staff member gating moved from B2B Enabled to Advanced Shopify Plan*

*Updated: 2026-07-29 -- Order line import page size raised to 10*

### Mapping

Before a sales document can be created, the order must be mapped to BC entities. `ShpfyOrderMapping.Codeunit.al` orchestrates this. The mapping proceeds in sequence: customer mapping, then shipment method, shipping agent, and payment method. Each step has Before/After events that allow extensions to override or supplement the logic.

Customer mapping is the most involved step. For B2B orders (where `"Company Id"` is set), the company mapping strategy runs instead. For D2C orders, the `ICustomerMapping` interface dispatches based on the Shop's `"Customer Mapping Type"` enum -- options include By Email/Phone, By Bill-to Info, and Default Customer. If the customer cannot be found and `"Auto Create Unknown Customers"` is enabled, a new BC customer is created from the template.

Shipment method discovery adapts to Shopify's market-driven shipping model. If the shop feature flag `marketDrivenShipping` is true, `ShpfyShippingMethods` reads active option definitions from Markets instead of delivery profiles. Inherited market shipping configurations and carrier-calculated options without static names are skipped because they do not create stable mapping names.

*Updated: 2026-07-29 -- Shipping method discovery now supports market-driven shipping*

### Sales document creation

`ShpfyProcessOrder.Codeunit.al` creates the BC sales document. It first confirms mapping succeeded, then creates the Sales Header, Sales Lines, and applies global discounts.

```mermaid
flowchart TD
    A[Order imported] --> B[Run mapping]
    B --> C{Customer mapped?}
    C -->|No| D{Auto create?}
    D -->|No| E[Error: not mapped]
    D -->|Yes| F[Create customer from template]
    C -->|Yes| G[Map shipment method]
    F --> G
    G --> H[Map payment method]
    H --> I{Fully fulfilled?}
    I -->|Yes, and setting on| J[Create Sales Invoice]
    I -->|No| K[Create Sales Order]
    J --> L[Create lines]
    K --> L
    L --> M[Apply global discounts]
    M --> N{Auto release?}
    N -->|Yes| O[Release document]
    N -->|No| P[Done]
```

The header creation in `CreateHeaderFromShopifyOrder()` is notably manual -- it directly assigns address fields with `CopyStr()` truncation rather than using standard BC validation, because the Shopify data may not conform to BC's address validation rules. Currency handling branches on the Shop's `"Currency Handling"` setting: either the shop's configured currency code or the order's presentment currency.

The `"Create Invoices From Orders"` setting causes fully-fulfilled orders to be created as Sales Invoices instead of Sales Orders. The `"Use Shopify Order No."` setting uses the Shopify order number (e.g., "#1001") as the BC document number, which requires the number series to have Manual Nos. enabled.

Special line types require attention: gift card purchases map to the `"Sold Gift Card Account"` G/L account, tips map to `"Tip Account"`, and shipping charges map to `"Shipping Charges Account"`. These are all configured on the Shop record. Shipping charges are staged as their own records before sales line creation, and their Shopify tax lines are imported as `Shpfy Order Tax Line` rows parented by the shipping line ID.

*Updated: 2026-07-29 -- Shipping charge tax lines are now retained during order import*

The Shopify Order page includes contact lookup and validation, allowing users to verify and resolve customer contact information directly from the order.

*Updated: 2026-04-08 -- Contact lookup/validation added to Shopify Order page*

## Fulfillment

Fulfillment sync runs when BC sales shipments are posted. `ShpfyOrderFulfillments.Codeunit.al` creates fulfillment records in Shopify from the posted shipment data, including tracking numbers and carrier information.

The connector registers itself as a Shopify Fulfillment Service (controlled by `"Fulfillment Service Activated"` on the Shop), which causes Shopify to create Fulfillment Order Headers assigned to BC's virtual location. When a shipment posts, the connector accepts the fulfillment request and creates the actual fulfillment with `ShpfyFulfillmentOrdersAPI.Codeunit.al`.

The `"Send Shipping Confirmation"` setting controls whether Shopify sends a shipping notification email to the customer when the fulfillment is created. This is a Shop-level setting, not per-fulfillment.

## Returns and refunds

Returns and refunds are fetched from Shopify and processed according to the Shop's `"Return and Refund Process"` setting. This is one of the more nuanced flows because returns and refunds are independent in Shopify's model.

`ShpfyReturnsAPI.Codeunit.al` fetches return data and populates Return Header and Return Line records. `ShpfyRefundsAPI.Codeunit.al` does the same for refunds. Both are incremental, driven by the order's `"Updated At"` timestamp.

The processing strategy is selected by the `"Return and Refund Process"` enum on the Shop, which dispatches through the `IReturnRefundProcess` interface. Three implementations exist:

- **Import Only** (`ShpfyRetRefProcImportOnly.Codeunit.al`) -- fetches and stores the data but creates no BC documents. The user manually creates credit memos.
- **Auto Create Credit Memo** (`ShpfyRetRefProcCrMemo.Codeunit.al`) -- automatically creates BC Sales Credit Memos (or Return Orders, based on `"Process Returns As"` setting) from the refund data. This requires `"Auto Create Orders"` to be enabled.
- **Default** (`ShpfyRetRefProcDefault.Codeunit.al`) -- no-op processing.

The `IDocumentSource` interface determines which Shopify document (return or refund) provides the line data for the BC credit memo. The default implementation sources from refund lines, but this can be overridden.

Refund lines carry a `"Restock Type"` that affects inventory: Return means items go back to stock, Cancel means they were never shipped, NoRestock is purely financial. Lines with non-restock types are mapped to G/L accounts (`"Refund Acc. non-restock Items"`) instead of item lines on the credit memo.

For return-with-exchange cases, order import fetches exchange line items from the order's returns and flags the matching Shopify order lines as exchange items. Because Shopify adds the exchange line to an order that BC may already have processed, those exchange lines are also excluded from the processed-order conflict check, so a legitimate exchange no longer raises a spurious "already processed / edition received" error on the order. Sales document creation excludes the flagged order lines from the original invoice. Refund import then fetches the refund's return exchange lines and creates synthetic negative-quantity refund lines, so the credit memo offsets the exchange item without adding a balancing refund-account line. When the kept exchange item is more expensive than the returned item, Shopify floors the refund at 0 (the customer pays the difference), so the returned (+qty) and exchange (-qty) item lines net to a negative credit-memo total; that net is left to stand -- no balancing refund-account line is added to force the total back up to the floored refund amount. Gift cards issued by unverified POS returns are not treated as exchange items: no refund offsets them, so they are invoiced with the order and refund import creates no synthetic line for them.

*Updated: 2026-08-14 -- Exchange lines excluded from processed-order conflict detection; no balancing line for more-expensive exchange items*

*Updated: 2026-11-13 -- Gift cards from unverified POS returns are invoiced instead of treated as exchange items*

## Inventory synchronization

Inventory sync pushes stock levels from BC to Shopify. It is always one-directional (BC to Shopify). `ShpfySyncInventory.Codeunit.al` orchestrates the flow.

For each product variant with inventory tracking enabled, the connector calculates the available stock using the `IStockCalculation` interface. The Shop Location mapping determines which BC locations contribute stock to each Shopify location, and the stock calculation strategy (configured per Shop Location via the `"Stock Calculation"` enum) determines the calculation method.

Built-in strategies include `ShpfyBalanceToday.Codeunit.al` (projected available balance) and `ShpfyFreeInventory.Codeunit.al` (current physical inventory minus reserved). The `IStockAvailable` interface controls whether a given inventory management setting allows stock tracking at all.

Stock levels are set via the `ShpfyInventoryAPI.Codeunit.al` which calls Shopify's `inventorySetQuantities` mutation. The connector uses Shopify's "available" quantity name and sets it absolutely (not as a delta).

## Customer and company synchronization

Customer sync can run in both directions, controlled by `"Shopify Can Update Customer"` and `"Can Update Shopify Customer"` flags (which are mutually exclusive -- enabling one disables the other).

Import from Shopify is handled by `ShpfyCustomerImport.Codeunit.al`. The `"Customer Import From Shopify"` setting controls when customers are imported: with order import only, or as a separate sync operation. When auto-creating BC customers, the connector uses the Customer Template system -- the `ShpfyCustomerTemplate.Table.al` allows different templates per country, falling back to the Shop's `"Customer Templ. Code"`.

Export to Shopify is handled by `ShpfyCustomerExport.Codeunit.al`. It creates or updates Shopify customers from BC customer records.

Company sync follows the same pattern but with `ShpfyCompanyImport.Codeunit.al` and `ShpfyCompanyExport.Codeunit.al`. Company mapping uses `ICompanyMapping` with strategies including By Email/Phone, By Tax ID, and Default Company. The B2B chain is: Company -> Company Location -> Customer (the location's main contact becomes the BC customer).

When a B2B order arrives, the customer resolution differs from D2C: the connector looks up the company's main contact customer ID and the company location to determine the sell-to and ship-to customer numbers. This can result in different BC customers for different company locations of the same Shopify company.

## Test infrastructure

Test mocking uses the HttpClientHandler pattern rather than `IsTestInProgress` checks. Test codeunits inject a mock HTTP handler that intercepts Shopify API calls and returns canned responses, avoiding conditional test logic scattered through production code.

*Updated: 2026-04-08 -- Test mocking migrated from IsTestInProgress to HttpClientHandler*
