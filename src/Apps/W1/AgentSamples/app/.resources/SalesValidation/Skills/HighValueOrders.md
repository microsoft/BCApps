# High-value and foreign-currency orders

Leave an otherwise eligible sales order open when its amount exceeds 10,000 in local currency.

- Read **Uses Local Currency** on the current Sales Order. This read-only field is calculated from the order's actual Currency Code: Yes means the code is blank (LCY); No means the code is nonblank (foreign currency).
- When Uses Local Currency is Yes, apply the local-currency amount threshold. A currency name in task context or a formatted amount does not make this a foreign-currency order.
- When Uses Local Currency is No, leave the order Open regardless of its amount and read **Currency Code** on that order for the reported reason.
- In each order-processing scope, memorize the observed currency evidence before leaving the order. Record a blank Currency Code explicitly as `blank (LCY)`, never as a guessed currency name or another order's currency.
- If Uses Local Currency is unavailable, use the actual Currency Code field: an observed blank value means LCY and a nonblank value means foreign currency. A missing field is not evidence of a blank value. If the currency cannot be established or the fields contradict each other, request Assistance instead of guessing. Do not change the order's currency.
- An amount equal to 10,000 in local currency is allowed when all other validation rules pass.
- Leave every foreign-currency sales order open regardless of its amount.
- Do not request approval and do not invoke Release for an order blocked by this skill.
- Report the amount or foreign currency as the reason the order was not released.
