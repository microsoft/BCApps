# Change the tracking code on an item with posted entries

> **Early access preview** in Business Central 30.0. This page and video are temporary until Microsoft Learn covers the feature.

You can add a tracking code, switch to a different code, or clear the existing code without creating a new item. The change applies to future transactions. Posted entries keep their original tracking information.

[Watch the video: Start tracking future receipts by lot](../Video/change-item-tracking-code.mp4) (1 minute, 22 seconds). In Business Central, choose **Watch video** on the early access preview entry.

## Start tracking future receipts by lot

In the video, a supplier starts shipping goods with lot numbers. The item doesn't have a tracking code yet, so the video shows how to add one. You can follow the same steps to replace or remove a code.

Before you start, check that you can edit the item and have **ITEM TRACKING CHANGE** permissions. Use an inventory item with posted entries and a costing method other than **Specific**.

1. Review earlier changes in the **Item Tracking Code Change Log**. In **Items**, select the item and check that inventory is zero and costs are adjusted and posted to the general ledger.
1. In **Item Ledger Entries**, check that all entries are closed. Note their entry numbers and quantities.
1. Open the **Item Card**. Under **Item Tracking**, set **Item Tracking Code** to a lot-specific code to require lot numbers on future receipts. To stop tracking the item instead, clear the field.
1. Read the warning. If you're ready to make the change, choose **Yes**. Reopen the card to verify the saved change.
1. Return to **Item Ledger Entries** and compare the entry numbers and quantities. The change doesn't add lot numbers to earlier entries.
1. Open the **Item Tracking Code Change Log** and filter by **Item No.** Compare **Previous Item Tracking Code** and **New Item Tracking Code**. Check **Change DateTime** and **Changed By** to see when the change happened and who made it.

### If you can't change the code

Zero inventory alone isn't enough. Check for open entries, tracking specifications, reservations with tracking, journal lines, warehouse quantities or activities, service items, and unfinished transactions. For example, check for partially processed purchases or returns and for receipts or shipped returns that haven't been invoiced.

Rules for [tracking codes that use expiration dates](https://github.com/microsoft/BCApps/pull/15545) are still evolving in this preview.

### If you reverse or return an earlier transaction

Posted entries keep their original tracking information. You might need to enter or clear tracking details manually in **Item Tracking Lines**. Check the cost before you post. If **Exact Cost Reversing Mandatory** applies, review the warning with your administrator before proceeding.

## Learn more

[Set up item tracking](https://learn.microsoft.com/dynamics365/business-central/inventory-how-setup-item-tracking)
