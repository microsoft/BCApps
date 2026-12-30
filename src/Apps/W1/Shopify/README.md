Connect your Shopify store (or stores) with Business Central and maximize your business productivity. Manage and view insights from your business and your Shopify store as one unit.

## Product Help
The functionality in the default version of Business Central is described on the docs.microsoft.com site. The [Shopify](https://learn.microsoft.com/dynamics365/business-central/shopify/get-started) section offers descriptions of processes, such as synchronizing products and orders, and conceptual information about mapping various entities.
You can also explore the [FAQ](https://aka.ms/bcshopifyfaq) and a collection of [walkthroughs](https://learn.microsoft.com/dynamics365/business-central/shopify/walkthrough-setting-up-and-using-shopify) (how-to).

## Return fees

Restocking and return-shipping fees are imported in shop and presentment currencies. Credit memos and sales return orders deduct these fees as separate G/L Account lines using the shop's existing Refund Account. The fee amounts use the original order's processed currency and tax-inclusive or tax-exclusive price basis, with VAT calculated from the account's posting setup.

For a return with multiple refunds, the full restocking fee is deducted on the first refund processed in Business Central for the corresponding returned item. The full return-shipping fee is deducted on the first refund processed for the return. Fees are not prorated across refunds, so this allocation might differ from Shopify's allocation for partial or multiple refunds. Synchronizing the return again does not update an existing linked financial document.

## Extensibility

The Shopify Connector offers a few points of extensibility. We are keeping the number of points to a minimum so that we can follow the rapid development on the Shopify side without introducing breaking changes. However most important scenarios are covered. For more details and examples, see [Extend the Shopify Connector](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/devenv-extending-shopify).
Instead of building modifications as extensions, we suggest exploring if you can contribute code to the Shopify Connector through a co-development process.