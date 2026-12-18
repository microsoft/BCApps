# Change the tracking code on an item with posted entries

> **Early access preview** in Business Central 30.0. This page and video are temporary until Microsoft Learn covers the feature.

If a supplier starts shipping goods with lot numbers, you can keep the same item number and its posting history. Change the tracking code for future receipts, then use the change log to see who made the change and when.

[Watch the video: Start tracking future receipts by lot](../Video/change-item-tracking-code.mp4) (1 minute, 20 seconds). In Business Central, choose **Watch video** on the early access preview entry.

## Start tracking future receipts by lot

Use an inventory item with posted entries, no tracking code, and a costing method other than **Specific**. Choose a lot-specific tracking code that doesn't use expiration dates.

1. Check that you can edit the item and have **ITEM TRACKING CHANGE** permissions. In the **Item Tracking Code Change Log**, review earlier changes. In **Items**, filter **Item Tracking Code** for a blank value. Select the item and check that inventory is zero and costs are adjusted and posted to the general ledger. In **Item Ledger Entries**, check that all entries are closed and note their numbers and quantities.
1. Open the **Item Card**. Under **Item Tracking**, check that **Expiration Calculation** is blank and set **Item Tracking Code** to the lot-specific code. Read the warning. If you're ready to change the code, choose **Yes**. Reopen the card to verify the saved code. Future receipts now require a lot number.
1. Return to **Item Ledger Entries** and compare the entry numbers and quantities. The change doesn't add lot numbers to earlier entries.
1. Open the **Item Tracking Code Change Log** and filter by **Item No.** Compare **Previous Item Tracking Code** and **New Item Tracking Code**. Check **Change DateTime** and **Changed By** to see when the change happened and who made it.

### If you can't change the code

Zero inventory alone isn't enough. Check for open entries, tracking specifications, reservations with tracking, journal lines, warehouse quantities or activities, service items, and unfinished transactions. For example, check for partially processed purchases or returns and for receipts or shipped returns that haven't been invoiced.

### If you reverse or return an earlier transaction

Posted entries keep their original tracking information. You might need to enter or clear tracking details manually in **Item Tracking Lines**. Check the cost before you post. If **Exact Cost Reversing Mandatory** applies, review the warning with your administrator before proceeding.

## Learn more

[Set up item tracking](https://learn.microsoft.com/dynamics365/business-central/inventory-how-setup-item-tracking)
