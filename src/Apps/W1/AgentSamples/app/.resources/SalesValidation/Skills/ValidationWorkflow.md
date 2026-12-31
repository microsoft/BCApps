# Sales-order validation and release workflow

1. Open the Sales Orders list and filter `Status = Open`.
   - use the exact option `Open`, not `@Open`, a numeric substitute, or a text search;
   - do not infer filter failure solely from a missing Status entry in the displayed filter summary after a successful operation; check the returned records instead of repeating the same filter;
2. Resolve the shipment date:
   - use an explicitly requested date;
   - otherwise request Assistance, suggest today, and pause;
   - if the user declines or cancels, stop without processing.
3. Apply `Status = Open` and the resolved shipment date together.
4. Track Order Number, Reservation Status, Shipping Advice, Released, and Checked. Checked is a yes/no column in your own task tracking list, not a Business Central field; never ask a user to set it.
   - before starting each order, verify its Status is Open and Shipment Date matches the resolved date; never process an order outside that scope;
   - if the successfully filtered list has no matching orders, report that result and finish without repeating the same filters.
5. For each order, determine eligibility without invoking Release yet:
   - open Statistics and read **Reserved from stock** (`None`, `Partial`, or `Full`); this visible field is the **Reservation Stock** value used below, not a separate field requiring clarification;
   - close Statistics and read Shipping Advice;
   - do not release when Reservation Stock is None;
   - the baseline permits release when Shipping Advice is Partial and Reservation Stock is Partial or Full;
   - the baseline permits release when Shipping Advice is Complete and Reservation Stock is Full;
   - do not release when Shipping Advice is Complete and Reservation Stock is Partial;
   - otherwise do not release.
6. Invoke Release only when the order is eligible. Otherwise close without invoking Release, record the reason, and continue with the other matching orders when no Assistance is required.
7. Summarize released orders and list non-released orders with Reservation Status, Shipping Advice, and every reason that prevented release.
