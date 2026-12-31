# Change the tracking code on an item with posted entries

> **Early access preview** in Business Central 30.0. This page and video are temporary until Microsoft Learn covers the feature.

You can add a tracking code, switch to a different code, or clear the existing code without creating a new item. The change applies to future transactions. Posted entries keep their original tracking information.

[Watch the video: Start tracking future receipts by lot](../Video/change-item-tracking-code.mp4) (1 minute, 22 seconds). In Business Central, choose **Watch video** on the early access preview entry.

## When you can change the code

Before you change the code on an inventory item with posted entries, check that:

- You can edit the item and have **ITEM TRACKING CHANGE** permissions.
- Inventory is zero and all **Item Ledger Entries** are closed.
- Costs are adjusted and posted to the general ledger. The costing method isn't **Specific**.
- No tracking is assigned, no tracking specifications exist, and no journal or physical inventory counting lines block the change.
- There's no warehouse stock or outstanding warehouse work for the item.
- No remaining production, assembly, service, project, or transfer work conflicts with the change. No **Service Items** exist for the item.
- The current code doesn't use expiration dates and **Expiration Calculation** is blank on the item.

**Expiration dates:** The current `main` branch also blocks a new code that uses expiration dates. [The proposed change](https://github.com/microsoft/BCApps/pull/15545) would allow them on the new code only.

**Sales and purchase orders can stay open** if the item's lines have no assigned tracking, no outstanding quantities on partially processed lines, no quantities awaiting invoicing, and no blocking warehouse work. Reservations without tracking don't block the change on their own.

## Change the code and verify the result

1. Review earlier changes in the **Item Tracking Code Change Log**. In **Items**, select the item. In **Item Ledger Entries**, note the entry numbers and quantities.
1. On the **Item Card**, under **Item Tracking**, choose or clear **Item Tracking Code**. In the video, a supplier starts shipping goods with lot numbers, so we choose a lot-specific code for future receipts.
1. Read the warning. If you're ready to make the change, choose **Yes**. Reopen the card to verify the saved change.
1. Return to **Item Ledger Entries** and compare the entry numbers and quantities. Earlier entries keep their original tracking information.
1. Open the **Item Tracking Code Change Log** and filter by **Item No.** Compare **Previous Item Tracking Code** and **New Item Tracking Code**. Check **Change DateTime** and **Changed By** to see when the change happened and who made it.

## Known limitations

- **Correct** and **Cancel** can't automatically reverse a posted sales or purchase invoice if the item's tracking code differs from the one in effect at posting. Use a corrective credit memo and manually review tracking and item application before posting.
- **Undo Assembly** can be blocked if you switch to another code. Clearing the code doesn't by itself prevent you from undoing the assembly.
- **Returns and reversals** can require you to enter or clear details manually in **Item Tracking Lines**. Check the cost before posting. If **Exact Cost Reversing Mandatory** applies, review the warning with your administrator.

## What to try

In a sandbox, try removing a code, adding one to an untracked item, and switching from one code to another. After each change, try reversing production output and consumption, undoing assembly, processing sales and purchase returns, and completing warehouse work. Check quantities, tracking history, item applications, and costs against the original transactions.

In Business Central, select this early access preview feature and choose **Provide Feature Feedback**. Include your build number, previous and new tracking setup, steps, results, and any actions that were blocked or required manual work.

## Learn more

[Set up item tracking](https://learn.microsoft.com/dynamics365/business-central/inventory-how-setup-item-tracking)
