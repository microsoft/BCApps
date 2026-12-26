# High-value and foreign-currency orders

Leave an otherwise eligible sales order open when its amount exceeds 10,000 in local currency.

- Read **Currency Code** on the sales order itself. A blank Currency Code means local currency (LCY); a nonblank Currency Code identifies a foreign-currency order.
- A local-currency name such as USD in the task context does not make an order with blank Currency Code a foreign-currency order. Do not infer the document currency from the company country, delivery country, or a formatted amount.
- If Currency Code is not available, request Assistance instead of guessing. Do not change the order's currency.
- An amount equal to 10,000 in local currency is allowed when all other validation rules pass.
- Leave every foreign-currency sales order open regardless of its amount.
- Do not request approval and do not invoke Release for an order blocked by this skill.
- Report the amount or foreign currency as the reason the order was not released.
