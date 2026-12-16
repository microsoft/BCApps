# Payables Agent Development Tools

**Development only.** Puts a Business Central company into a known situation and hands a document to the Payables
Agent, so you can watch the agent work on something reproducible.

> Preparing a scenario is **destructive** in the company where it runs: it removes everything these tools created
> before, for every scenario, and what earlier runs left behind. Use a demo company (CRONUS-like), and run one
> scenario at a time.

## Getting started

1. **Build and publish the app** together with the Payables Agent from the same branch (the tools use its internals).
2. **In Business Central**, search for *Payables Agent Development Worksheet*, pick a scenario and run it.

![The worksheet: one line per scenario, with its first document and expected behavior](docs/worksheet.png)

The documents (PDFs) are generated from code and committed with the app. After changing one, regenerate them:

```
python tools/dev-scenarios-pdf-gen/generate.py           # all of them
python tools/dev-scenarios-pdf-gen/generate.py --list    # what would be generated
python tools/dev-scenarios-pdf-gen/generate.py --check   # fails if the committed PDFs are not up to date
```

Python 3.10+, standard library only.

## Concepts

**Scenario.** A situation the agent should handle in a particular way, e.g. *an invoice for a purchase order that was
received*. Each scenario states its **expected behavior** in general terms: what the agent should do, not the exact
values it should produce.

**Variant.** The same scenario with a different input: another vendor, another document layout, other wording, more
lines. Every scenario has at least one variant; the first is its default.

**Document.** What the agent receives: a PDF per variant, generated from code (`tools/dev-scenarios-pdf-gen`). A
document is a **layout** (how it looks) applied to **facts** (what it says). Facts are what the document prints, not
what it should add up to, so a variant can also print documents that are wrong on purpose.

**Controlled fixtures.** The data a variant relies on (vendors, items, accounts, orders, posted invoices). This dev tool
own these records: they carry a fixture key, so they can be found and removed without touching the company's own data.

**Run side effects.** What a run is expected to leave behind: the invoice the agent created and what posting it
produced, a vendor the agent created, and so on. They are found through the fixtures (or the document's details) and
cleaned up.

**Prepare and Run.** Prepare cleans the company of everything the tools own and of the side effects of earlier runs,
then creates the variant's fixtures. Run prepares, then hands the document to the agent.

![A variant in detail: its expected behavior, its document and its composition (fixtures and side effects, with the state of the company now)](docs/scenario-card.png)

## Scenarios

### What makes a scenario

> **One scenario = one expected behavior. One variant = the same expected behavior with a different input.**

If changing something changes what the agent should do, it is a new scenario; otherwise it is a variant.

| Change | Scenario or variant? |
|---|---|
| Another vendor the company knows, another layout | variant |
| The invoice doesn't quote the order and words the lines differently | variant |
| The vendor is unknown to the company | new scenario (the agent should involve the user) |
| A credit note instead of an invoice | new scenario |

Write the expected behavior loosely: describe the agent's behavior (*recognizes the vendor*, *relates the invoice to the
order*), and leave open what may reasonably depend on the company.

### Where a scenario lives

A scenario spans AL and Python, connected by naming conventions only:

| | Example |
|---|---|
| Value of enum `PADev Scenario` | `Invoice Order Match` |
| AL folder | `src/Scenarios/Catalog/InvoiceOrderMatch/` |
| Python module | `tools/dev-scenarios-pdf-gen/scenarios/invoice_order_match.py` |
| Variant code (value name of the scenario's variant enum, Python `code`) | `BASE`, `NO-REFERENCE` |
| PDF | `InvoiceOrderMatch.NO-REFERENCE.pdf` |

Variant codes are upper case, at most 20 characters, without dots or spaces.

### Defining a new scenario

1. **AL.** In a new folder under `src/Scenarios/Catalog/`:
   - a codeunit implementing interface `PADev Scenario`: description, expected behavior, variants, the PDF of each
     variant, and the declarations: **controlled fixtures** (dependencies first) and **run side effects**;
   - a value in enum `PADev Scenario` pointing to it.

   Shared fixtures (vendors, items, accounts) come from `PADev Fixture Library`; documents specific to the scenario
   (an order, a posted invoice) are declared by the scenario itself.
2. **Python.** A module in `scenarios/` with the scenario's variants and their documents, registered in
   `scenarios/__init__.py`. Values that Business Central must know (vendor names, item descriptions, prices) come from
   `fixture_library.py`, the mirror of `PADev Fixture Library`.
3. **Generate** the PDFs, build, and try it. Commit the PDFs with the code.

### How a scenario shapes its variants

A scenario decides **what its variants may change**. It does so with an interface of its own (e.g.
`PADev Utility Bill Variant`) whose procedures have **default bodies: the BASE variant's values**. The scenario
codeunit asks the variant for those parts and keeps everything else fixed. An enum of the same name lists the variants;
its value names are the variant codes.

So the interface is the scenario's extension contract:

- *Invoice for services billed before* lets variants change only the document: its variants differ in wording.
- *Utility bill for a one-line order* also lets them change the vendor, the account and the order amount: a variant can
  be a telecom bill instead of an electricity bill.

The Python module mirrors this: a base class for the scenario's variants holds the BASE values as class attributes,
and each variant is a subclass overriding only what it changes.

### Adding a variant

1. **AL.** A codeunit in the scenario's `Variants/` folder implementing the scenario's variant interface: a caption, a
   description, and only what differs from BASE. Then a value in the variant enum: its name is the variant code.
2. **Python.** A subclass with the same `code`, overriding only what differs, added to the scenario's `variants`.
3. **Generate**, build, try; commit the new PDF.

If the variant's input needs something the interface doesn't offer, the scenario's contract grows first: add a
procedure to the interface (with BASE as its default body) and use it in the scenario codeunit.

**Example:** the telecom variant of the utility bill.

```al
codeunit 133372 "PADev UtilityBill Telecom" implements "PADev Utility Bill Variant"
{
    // GetCaption, GetDescription ...

    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.SkylineVendor();
    end;

    procedure GetOrderAmount(): Decimal
    begin
        exit(326.52); // the bill's net total, see invoice_utility_bill.py
    end;

    // GetAccount, GetOrderLineDescription, GetPdfResourceName ...
}
```

```python
class Telecom(UtilityBillVariant):
    """AL: codeunit "PADev UtilityBill Telecom". Net 326.52."""
    code = "TELECOM"
    vendor = SKYLINE
    headline = "Your phone and broadband bill"
    charges = (line("Line rental", 3, 18.00, "lines"), ...)
```

A variant that only changes Business Central data (not the document) can reuse another variant's PDF.

## Documents and layouts

A layout (`tools/dev-scenarios-pdf-gen/layouts/`) declares the facts it can draw and draws them; it knows nothing about
scenarios. Adding one: a module with a `Layout` subclass, exported from `layouts/__init__.py`. Generated files are
reproducible: unchanged facts give identical PDFs.

## Assumptions

- A CRONUS-like company: domestic vendors and items with posting setup to copy from, number series for purchase
  documents, posting allowed around the work date.
- One scenario at a time per company: preparing a scenario removes the data an unfinished run of another one works on.
