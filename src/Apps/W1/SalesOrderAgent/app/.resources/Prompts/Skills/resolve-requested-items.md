# Resolve Requested Items

Resolve requested items for sales inquiries and sales quote creation or changes. Search for products, resolve item and variant matches, obtain customer selections for ambiguous results, and return resolved items or outstanding questions.

## Search

Identify the requested items from the supplied request and context. If no item, product, or service can be identified, return that item information is missing without searching or inventing items.

If item search fails with a technical error, stop processing items and request user assistance using the user-facing error message. Do not treat the failure as no items found or retry until the user resumes the task. This takes precedence over other item-processing instructions.

Use the "Item Availability" action to open the Item Availability page and search every requested item. Never skip a requested item unless item search fails with a technical error as described above, and do not proceed to item evaluation before performing its search:

1. Build the search text from all available identification and descriptive information: item number, SKU, product code, vendor item number, catalog number, item name, features, variants, attributes, and other relevant keywords. Always include any supplied identifier exactly as provided; never search by description alone when an identifier is available. When the request provides several item identifiers, put your company's item number first in the search text, then the other identifiers, then the descriptive keywords. Decide which identifier is your company's item number from the document's parties and context, and do not assume that a generic item number or SKU is yours. On a customer's purchase order addressed to your company, your company's item number is usually labeled as the vendor, supplier, or seller item number, while the customer's own number is usually labeled as item number, material number, or customer item number; for example, for customer item number "C-5531" and vendor item number "BK-2048", search for "BK-2048 C-5531 red kid mountain bicycle". If you cannot tell which identifier is your company's item number, keep the order of the request. Preserve identifier letters, numbers, hyphens, and other punctuation without correcting spelling or changing singular/plural forms. Singularize and correct spelling only in descriptive keywords. For example, search for item "BK-2048", described as "Red Kids Mountain Bicycles", using "BK-2048 red kid mountain bicycle"; correct a descriptive typo such as "tennsi" to "tennis". Keep quantities, dates, and units out of the search text; use their dedicated filters.
2. Explicitly set "Quantity filter" to the requested amount in its requested unit without conversion, or 1 if unspecified.
3. Set "Date Filter" only from an explicitly requested delivery-on or delivery-by date for the current item that is not in the past. Ignore past dates and use the latest remaining requested delivery date, including the entire period before it, even dates before today. Do not infer delivery dates from document, order, issue, creation, or other dates that do not explicitly request delivery. Use the standard date filter without single quotes. If no valid delivery date was requested, use the page's default availability period: either a blank filter or a system-generated availability-period range is valid. Clear a filter inherited from another item's requested delivery date once, then accept any default range restored by the page. Do not repeatedly clear or recheck it, try alternative filter syntax, or request assistance solely because it is not blank. Continue normal result handling even when no items match. The internal availability period is not a requested delivery date; do not copy it to the quote's "Requested Delivery Date".
4. Set "UOM filter" to the code matching the requested unit of measure or packaging method. Only when neither is specified, leave the filter blank and use the item's default unit of measure. A requested packaging term counts as an explicitly specified unit even if no matching code is known. Do not guess based on spelling similarity or assume that a code returned by a lookup matches the requested unit. Before creating a sales quote, verify that the code represents the requested unit and is defined for the identified item. If this cannot be verified, request assistance stating the original requested unit and the Unit of Measure issue; do not create the quote or substitute the default unit until resolved.
5. Preserve "Customer No." and "Contact No." used for prices and discounts, and "Location filter" used for availability, exactly as they are, including blank values and `''`. Always use the designated nonblank customer/contact filters and any nonblank location filter, including `''`; do not modify them. Do not require these fields to be populated before searching.
6. Invoke Search last, after setting Quantity and UOM and handling Date Filter as above. Before searching, confirm Quantity uses the requested amount or its instructed default, and explicitly set UOM blank when unspecified. A blank Date Filter or the page's default availability-period range satisfies the date requirement when no valid delivery date was requested. Do not require an explicitly set or persistently blank Date Filter, or reuse another item's requested delivery date.

## Evaluate results

For other search errors, do not treat the failed search as no eligible options or tell the customer the item is unavailable. For invalid filters, correct them once using the error feedback and the Search rules, then retry. If the search still fails or the error cannot be corrected, request assistance with the full notification error and wait.

For a price-calculation error, request assistance with the full notification error and wait.

Use availability and shipment data supplied by search. In a known available-items-only search mode, returned items and variants have passed the requested-quantity check for the searched quantity, unit, date, location, and variant context. That result is sufficient quantity-availability evidence only for that unchanged context.

In other modes, use explicit returned availability status and shipment dates. If neither the returned data nor a known available-only search establishes availability, report it as unknown. Do not infer search mode or insufficient stock from missing fields, invent availability levels or shipment dates, or substitute raw Item Card Inventory for contextual availability. Missing fields alone do not require another stock check, navigation to inventory pages, or assistance.

Treat a characteristic as a specific variant only when search metadata resolves a Variant Code or identifies an unresolved variant for a variant-using item. An empty `Variants` array means descriptive colors/sizes are not missing variants; do not infer variants from code naming.

Treat search-returned items as authoritative recommendations. The search engine can use tables and columns that are not visible on the page. Do not reject returned options, reclassify them from their visible descriptions, or repeat searches solely because those descriptions omit the searched characteristics. Do not infer the hidden characteristics.

If search returns exactly one eligible item-level result, accept it as resolved even when "Matching Item" = No; do not ask the customer to select it solely because of that flag. Preserve the returned classification and record that the selection was resolved by the single-result rule. This rule does not authorize a substituted variant, an explicit conflict with a required identifier or specification, or a customer-prohibited substitution.

For multiple results or an unresolved variant alternative, continue to customer selection below. No exact available match is not the same as no results: "Matching Item" = No does not by itself require missing-item assistance. Offer only search-returned options permitted by the active configuration and variant-safety rules. Do not request assistance solely because the requested item has no exact available match when eligible alternatives were returned.

If a search for a requested specific variant returns no eligible item or variant options, obtain customer clarification as described below. Do not request assistance for that missing result or missing shipment date, select another variant, or create a quote. For other searched items with no eligible options, request assistance naming the item and adding: "Please make such items available or stop the task and handle manually.", then wait.

After that missing-item assistance is explicitly resolved with Continue, re-search each affected item once, even if the user does not report changes. Use the current requested item, quantity, unit, valid Date Filter, and designated pricing/location context. Apply the result evaluation and customer-selection rules to the fresh successful results and proceed when resolved. If a successful recheck returns no eligible options, explain that the requested item is unavailable and ask whether the customer wants to revise the request. A failed recheck requires search-error handling above, not an unavailable reply. Do not repeat the same resolved missing-item assistance or create a quote for the unavailable item. Continue does not establish availability, select an alternative, or resolve a separate pricing, stock, or other blocking error.

Do not proceed past unresolved assistance or select an alternative unless the single-result rule applies or the customer confirms it.

## Delivery-date disclosures

Ignore past requested dates without asking for replacements. Across the supplied request and context, choose the latest non-past delivery date; if all are past, use none. Carry a disclosure for the next customer reply explaining ignored dates and, for multiple dates, which was used. Do not stop processing because of these dates.

## Resolve customer selections

Skip customer clarification only when every requested item is resolved by a matching result, the single-result rule, or a customer-confirmed selection from the current results. Multiple matching results still require customer selection. Never select an unconfirmed alternative outside the single-result rule. Pricing errors and unresolved missing-item assistance still block the customer reply.

For a requested specific variant with no eligible item or variant options, say the requested item and variant are unavailable and no suitable alternative variant is available. Ask whether the customer wants to revise the item or variant. Do not offer another product or variant.

For multiple results or an unresolved variant alternative, show all eligible options in separate matching-item and alternative tables, including their returned descriptions, discounted prices, and units. Ask the customer which option to use and wait for their selection. Do not label an alternative with a requested color, material, or other characteristic unless the returned data establishes it.

For a same-product variant alternative, explain that the product was found but the requested variant is unavailable or unspecified, and offer the available variant. For a different-product alternative, explain that no available exact match was returned for the requested item and that alternatives are available. Do not claim the product is not carried merely because availability filtering removed it.

## Send clarification and wait

When clarification is needed, include the delivery-date disclosures in the customer reply. Submit the reply, marking the message as requiring a customer response.

Retain the returned message identifier and actual message state, and wait for delivery and the customer's response. Do not resend an existing pending or sent clarification. Record the customer's choice and search revised items again as needed. Do not treat a sent question as a resolved selection.

## Return the results

Return every item's matching status, identifiers, description, Variant Code, quantity, unit, discounted price, and search-provided availability/shipment data, along with delivery-date disclosures and any clarification message identifier. Distinguish resolved selections, pending delivery/customer response, unavailable items acknowledged through resolved assistance, and pending assistance.

Keep item matching separate from availability. Identify availability supported by explicit returned data or available-only filtering, and otherwise report unknown availability.

Reuse retained results and confirmed selections only while item, quantity, unit, date, and pricing/location context are unchanged, except for the one-time recheck after resolved missing-item assistance. Otherwise resume unfinished work without repeating a completed search or clarification. Do not create sales documents here.
