# Business logic

## Overview

The Shopify Connector Test app does not contain business logic in the traditional sense -- it verifies the business logic of the main Shopify Connector app. The "logic" here is the test infrastructure: how test environments are bootstrapped, how HTTP calls are intercepted, and how test data flows from initialization through assertion.

Understanding this infrastructure is essential because every test codeunit depends on it. The initialization creates a realistic-enough BC environment that the connector's mapping, posting, and sync code can execute without hitting missing-data errors. The HTTP mocking layer ensures tests exercise the connector's response-parsing code with known payloads.

## Shop initialization flow

Every test begins with `Initialize()`, which gates on an `isInitialized` boolean to run setup exactly once per session. The setup calls `ShpfyInitializeTest.CreateShop()`, which is the most important procedure in the test app.

```mermaid
flowchart TD
    A[Test method calls Initialize] --> B{isInitialized?}
    B -->|Yes| C[Return immediately]
    B -->|No| D[Run ShpfyInitializeTest codeunit]
    D --> E[CreateShop]
    E --> F{TempShop exists?}
    F -->|Yes| G[Return cached shop]
    F -->|No| H[Generate random Code]
    H --> I[Create VAT Posting Setup with accounts]
    I --> J[Create Refund GL Account]
    J --> K[Create Customer Template + posting groups]
    K --> L[Create Item Template + posting groups]
    L --> M[Create VAT Posting Setup combinations]
    M --> N[Create Shipping Charges GL Account]
    N --> O[Create Country/Region Code]
    O --> P[Insert Shop record + Commit]
    P --> Q[Set shop on CommunicationMgt]
    Q --> R[Create dummy Customer from template]
    R --> S[Create dummy Item from template]
    S --> T[Cache in TempShop + Commit]
    T --> U[Return Shop]
```

The shop creation is deliberately thorough. It creates three VAT posting setup combinations (for the shop's posting group, for empty product group, and for the refund GL account's group) because the connector needs these when processing orders with different tax scenarios. The customer template gets its own customer posting group, general business posting group, and VAT business posting group. The item template gets inventory, general product, and VAT product posting groups.

The dummy customer and item are created from these templates so they inherit the posting group configuration. The customer gets a known email (`dummy@customer.com`) and the item gets a known description (`Dummy Item Description`) -- both are used as lookup keys by `GetDummyCustomer()` and `GetDummyItem()`.

## HTTP mocking infrastructure

The test app uses BC's `[HttpClientHandler]` attribute to intercept HTTP requests at the platform level. This is the modern approach -- it replaced earlier patterns that used event subscribers to mock communication.

```mermaid
flowchart TD
    A[Connector code calls Shopify API] --> B[Platform intercepts HTTP request]
    B --> C{TestHttpRequestPolicy?}
    C -->|BlockOutboundRequests| D[Route to HttpClientHandler]
    D --> E[Handler inspects Request.Path]
    E --> F{URL matches shop?}
    F -->|Yes| G[Build mock response]
    F -->|No| H[Return true = not handled]
    G --> I{Response source?}
    I -->|Programmatic| J[Build JSON in AL code]
    I -->|Resource file| K[NavApp.GetResource from .resources/]
    J --> L[Write to Response.Content]
    K --> L
    L --> M[Return false = handled]
    H --> N[Request hits block policy and fails]
```

There are two distinct patterns for building mock responses:

**Resource-based responses** are used when the response structure is stable and complex. The bulk operations tests load responses from `.resources/Bulk Operations/StagedUploadResult.txt`, `.resources/Bulk Operations/BulkMutationResponse.txt`, etc. Product export and variant retrieval tests load product update and variant detail responses from `.resources/Products/`, and shipping tests load market feature and market-method responses from `.resources/Shipping/`. These files contain JSON templates with placeholders that are filled via `StrSubstNo` or token replacement. This keeps large JSON payloads out of AL code.

*Updated: 2026-07-29 -- Resource-based mocks now include product variant, product update, and shipping market responses*

**Programmatic responses** are used when the response content depends on test parameters. `ShpfyOrderHandlingHelper.CreateShopifyOrderAsJson()` builds an entire order JSON structure in AL, computing prices, tax, and discount amounts based on the order amount from `OrdersToImport`. Similarly, `ShpfyCustomerInitTest.DummyJsonCustomerObjectFromShopify()` builds customer JSON with parameterized IDs and today's date.

The inventory export tests demonstrate a more sophisticated pattern -- the `[HttpClientHandler]` uses the `ShpfyInventoryRetryScenario` enum as a state machine. The handler tracks `CallCount` and returns different responses based on the scenario (success, fail-then-succeed, always-fail). This lets tests verify that retry logic works correctly by asserting on the final call count.

## Domain-specific initialization

Beyond the base shop setup, each domain area has its own initialization codeunit that creates Shopify-side records.

**ShpfyCustomerInitTest** (SingleInstance) creates Shopify customer and address records with known field values. Its `ModifyFields()` procedure uses RecordRef to prepend "!" to all text fields on any record, producing a "modified" version for update-query tests. It also generates expected GraphQL query strings so tests can assert that the connector produces the correct mutation syntax.

**ShpfyProductInitTest** creates BC items with full setup: extended text, item attributes, vendor info, item references (barcodes), and optionally item variants. It creates Shopify product and variant records linked to these items. The `CreateSKUValue()` procedure generates SKU values appropriate to whatever `SKU Mapping` the shop is configured with (bar code, item no., variant code, etc.).

**ShpfyCompanyInitialize** creates B2B company records. **ShpfyOrderHandlingHelper** is the most complex -- it calls into the connector's `OrdersAPI.ExtractShopifyOrdersToImport` with programmatically built JSON, then builds a full order JSON response including line items, tax lines, addresses, and customer data. As a side effect, it creates real Shopify product, variant, and shop location records in the database.

## Test data flow for order processing

Order tests follow a distinctive pattern where the test first generates an "orders to import" payload, feeds it to the connector's extraction logic, then builds a detailed order JSON and feeds that to the import logic.

```mermaid
flowchart TD
    A[Test calls OrderHandlingHelper.GetOrdersToImport] --> B[Helper builds orders JSON with random data]
    B --> C[Connector's ExtractShopifyOrdersToImport parses it]
    C --> D[Creates OrdersToImport records in DB]
    D --> E[Test calls CreateShopifyOrderAsJson]
    E --> F[Helper reads OrdersToImport for amounts/dates]
    F --> G[Helper creates BC Customer + Shopify Customer records]
    G --> H[Helper creates line items with real BC Items]
    H --> I[Returns complete order JSON + line items JSON]
    I --> J[Test calls ImportShopifyOrder]
    J --> K[Connector processes JSON into Order Header + Lines]
    K --> L[Test asserts on created BC records]
```

This two-phase approach (extract-then-import) mirrors how the real connector works: it first gets a lightweight list of orders to import, then fetches full details for each one. The test helper preserves this separation so the connector's actual import codeunits are exercised.

## Transaction import test flow

`ShpfyTransactionsTest` is a small area, so it is documented at the app level. It verifies how the transaction importer maps Shopify `shopMoney` and `presentmentMoney` into BC transaction fields, and how currency codes are resolved. LCY is represented by an empty BC currency code, ISO Code matches take precedence, Code matches are the fallback, and a resolved LCY currency also returns blank.

```mermaid
flowchart TD
    A[Test creates order header with unique Shopify order id] --> B[Enqueue shop and presentment money values]
    B --> C[Transactions.UpdateTransactionInfos]
    C --> D[HttpClientHandler returns one transaction JSON]
    D --> E[Importer translates currency codes]
    E --> F{Resolved currency equals LCY?}
    F -->|Yes| G[Store blank BC currency code]
    F -->|No| H[Store resolved Currency.Code]
    G --> I[Assert amount and presentment fields]
    H --> I
```

*Updated: 2026-07-29 -- Added Transactions test flow for currency and amount mapping*

## Access token registration

Tests that make HTTP calls need both a registered access token and matching app-private approval. `ShpfyInitializeTest.RegisterAccessTokenForShop()` first runs the normal correlated authorization-code exchange through `Shpfy Store Approval Fixture` (139547), using mock client credentials and code-exchange responses. It then seeds the requested token with scope metadata, a non-null generation and future renewal/expiry times. No unvalidated production approval setter or test-mode authorization bypass is used.

Domain HTTP handlers delegate code-exchange requests to `HandleStoreApprovalRequest` before their normal API handling. Tests that initialize an approved fixture but previously needed no HTTP handler receive a fixture-only handler; pure data tests do not declare an unused one. Cached initialization revalidates fixture approval on each call, ensuring declared handlers execute while business-data setup remains cached. Mock configuration is restored after the validated fixture runs. The existing Module-scoped access-token layout is retained; no refresh token is seeded.

`Shpfy App-Only Auth Test` (139627) instead exercises acquisition with platform HTTP handlers and a generated 2048-bit RSA test key supplied through the existing Key Vault/environment test libraries. Its 23 cases cover JWT signatures/store binding/unique nonce, cache reuse, old-cache rejection, acquisition failures/scopes/expiry, stale generations and bounded API-401 recovery, plus forged registration, copied cache without approval, renamed store, matching legacy store/app, no migration refresh, rejected staging outside upgrade and approval-state correlation. The fixture obtains approval through the normal mocked OAuth flow rather than writing private approval data directly.

HTTP request bodies/headers are not exposed by the handler API. Successful legacy staging must be tested through real upgrade execution context and platform data-version transitions; ordinary tests must not weaken those guards. Complete wire-contract, upgrade/copy and multi-company/environment behavior still require controlled integration validation.

The upgrade case deliberately raises an error to roll back its database changes after assertions; it must still run only in an authorized test environment. No live Shopify keys or requests are needed by this suite.

## Interface mocking via enum extensions

The Shopify Connector uses AL interfaces for extensibility (e.g., `"Shpfy Stock Calculation"`, `"Shpfy IBulk Operation"`). The test app provides mock implementations by extending the corresponding enums:

- `ShpfyStockCalculationExt` adds value "Shpfy Return Const" backed by `ShpfyConstToReturn` -- a codeunit that returns a configurable decimal from `GetStock()`. Tests set the constant via `SetConstToReturn()` and then exercise stock calculation paths.

- `ShpfyBulkOperationType` enum extension adds "AddProduct" backed by `ShpfyMockBulkProductCreate` -- a codeunit that returns hardcoded GraphQL mutation text and input templates. The bulk operations tests use this to exercise the bulk operation lifecycle without needing a real operation type.

This pattern is preferable to event subscribers for interface mocking because it works through the same dispatch mechanism the production code uses.
