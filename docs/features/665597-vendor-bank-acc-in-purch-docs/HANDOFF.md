# Hand-off: 665597 – Vendor bank account on purchase documents

This file lets a fresh agent session continue the work without redoing the analysis. Read it before you do anything else.

## 0. Current status (2026-12-22) – start here

- **Design approved:** `DESIGN.md` in this folder. All open questions in sections 3 and 8 below are settled there.
- **Plan written:** `PLAN.md` in this folder, 12 tasks. The next session executes it with `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans`.
- **Branch pushed** to BCApps `origin` (`features/665597-VendorBankAccInPurchDocs`), rebased on `main` on 2026-12-22.
- **Platform key** is registered in bc-platform commit `e0aed301370` on branch `features/665597-VendorBankAccInPurchDocs` (`C:\depot\bc-platform`).
- **Environments (verified 2026-12-22 13:05):** platform updated to 30.0.60229.0 (NST, web client, ALDevEnv; backups in `Run\*.before-30.0.59709.0-b33dea19`). W1 was refreshed because its old database needed conversion. Resolver passes for W1 (`NAV2`, route `Navision_NAV2`, 270 symbols), ES (`NAV2_ES`, 277), IT (`NAV2_IT`, 267), NL (`NAV2_NL`, 272); CZ (`NAV2_CZ`, 285) is running with fresh symbols. Application health (browser check) was not run. Web client ports change on each start; the resolver prints them. Run `bc-al-mcp` (`Set-ALMcpConfig.ps1`) before the first compile.
- **AL language server:** the session's `lsp-al` was stopped to update `Run\ALDevEnv`. A new session starts its own from `.github\lsp.json` (currently the CZ project set; rewrite it with `bc-al-lsp-setup` for W1/ES/IT/NL).
- **Git lock:** something in this enlistment runs `git status` every few seconds, so `git add`/`commit` in the BCApps submodule sometimes fails with `index.lock: File exists`. Retry after a moment.
- Sections 1-8 below are the history from 2026-12-21. Where they conflict with `DESIGN.md`, `DESIGN.md` wins.

---

- Previous Copilot CLI sessions: `49a4c538-2d17-4940-9fc8-edf0825a3695` (analysis), `2dc723f5-43ca-40a2-b767-728280e36049` (design and plan). The session store has the full transcripts.
- Written: 2026-12-21. Status section added 2026-12-22.

## 1. Where things are

| What | Where |
|---|---|
| NAV enlistment | `C:\depot\NAV2`, on `master` at `5ced959`, pulled 2026-12-21 |
| BCApps submodule | `C:\depot\NAV2\App\BCApps`, branch `features/665597-VendorBankAccInPurchDocs`, created from BCApps `origin/main` `7ab2bc15a0`. The commit that adds this folder is the only commit on the branch. **Not pushed.** BCApps is public on GitHub, so pushing publishes these notes. |
| This folder | `docs/features/665597-vendor-bank-acc-in-purch-docs/` in BCApps |
| Inventories | `inventories/<CC>-vendor-bank-acc-in-purch-docs-inventory.md` for ES, IT, NL and CZ. They use the `bc-delocalize-inventory` format. |

Notes on the inventories:
- **Paths:** file paths in them are relative to the **NAV enlistment root**, for example `App/BCApps/src/Layers/ES/...`. In the BCApps repo, drop the `App/BCApps/` prefix.
- **Line numbers:** these were taken from BCApps `7ab2bc15a0`.

Uncommitted NAV changes (left as they are):
- **BCApps pointer:** NAV's `App/BCApps` shows as modified because the branch starts 114 commits past NAV's pinned BCApps commit `95e5f9b539`.
- **`.gitignore`:** NAV's `.gitignore` has a bc-agentic block that existed before this work.
- **`.vscode/mcp.json`:** NAV's `.vscode/mcp.json` gained a `memory-mcp` server entry (`agency mcp remote`) at 17:08, written by a tool outside this session.

## 2. The work item

ADO **665597**, a Slice in project Dynamics SMB.
- **Title:** "[Payables Agent] Store the vendor bank account from the invoice on the purchase document and use it for payments".
- **State:** New, assigned to Artur Ventsel.
- **Area:** Experience and Agents\Agents\Finance.
- **Iteration:** Wave 1 2027.
- **Parent:** epic 536954 "[AI] Payables Agent".
- **Related:** 641042 "[Payables Agent] Extract all invoice information into new field on E-Documents". The description also mentions 624070 (approvals).

**Goal.** Payables Agent processes a vendor invoice that states the bank account to pay (IBAN/BIC or account number). That account is resolved to one of the vendor's registered bank accounts and stored on the purchase invoice. It is then carried through posting to the vendor ledger entry. Payment suggestion then pays to that account instead of always using the vendor's "Preferred Bank Account Code".

**Scope (W1 Base App plus Payables Agent and E-Documents):**
- **Data model:** a new field 288 (Code[20]) on "Purchase Header", "Purch. Inv. Header", "Purch. Cr. Memo Hdr." and "Purchase Header Archive". It relates to the pay-to vendor's bank accounts. A blank value keeps today's behavior. Changing it requires an open document. It is cleared when the pay-to vendor changes. It is shown on the purchase, posted and archive pages.
- **Posting:** copy the field to "Gen. Journal Line"."Recipient Bank Account" for invoice and prepayment vendor entries, in `CopyFromPurchHeaderPayment` and `CopyFromPurchHeaderPrepmtPost`. "Vendor Ledger Entry" already copies it from the journal line.
- **Payment creation:** "Vendor Payment Buffer" carries the account and includes it in its key. Suggest Vendor Payments and the Create Payment page create separate payment lines per vendor bank account, each with its own Document No. and Applies-to ID. Manual application in the payment journal takes the account from the applied entry.
- **Remittance advice:** the E-Document/PEPPOL remittance advice must not group payment lines that have different recipient bank accounts.
- **Posted documents and master data:**
  - "Posted Purch. Invoice - Update" and "Vend. Entry-Edit" keep the posted invoice and the ledger entry in sync.
  - A vendor bank account used on open documents cannot be deleted.
- **Payables Agent and E-Documents:**
  - Extract the payee bank details into the draft.
  - Resolve them against the matched vendor's bank accounts.
  - Set the field when the purchase invoice is created.
  - Never create a vendor bank account from a document. Unknown or mismatching details go to human review.

**Acceptance criteria (short form):**
- **Non-preferred account:** an IBAN that matches a non-preferred vendor account flows through the purchase invoice, the posted invoice and the ledger entry. Suggest Vendor Payments (per invoice and summarized), Create Payment and SEPA credit transfer then pay to it.
- **Unknown details:** create or select no account, and flag the invoice for review.
- **No account on the invoice:** behavior stays exactly as today.
- **Summarize per Vendor:** each bank account gets its own payment line and Applies-to ID. Applications, remittance advice (reports 399/400 and PEPPOL) and the credit transfer register stay correct.
- **Tests:** focused regression tests are required.

**Open decisions in the work item:**
- **Default:** fill the field from the vendor's preferred account, as ES, IT, NL and CZ do, or leave it blank.
- **Credit memos:** what the field means on credit memos.

**Localization alignment is described as a follow-up.**
- The ES (7000001), IT (12172), NL (11000001) and CZ (11720) fields need to be obsoleted or mapped.
- FR Payment Management, NO remittance and the BE EB payment journal choose the account themselves.
- DK FIK and CH QR-Bill stay separate.

**Out of the slice:** autonomous posting or payment, creating vendor bank accounts from documents, and bank-statement matching.

Re-fetch the work item with the Azure CLI (already signed in on this machine):

```powershell
$tok = az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv
Invoke-RestMethod -Headers @{ Authorization = "Bearer $tok" } -Uri 'https://dynamicssmb2.visualstudio.com/Dynamics%20SMB/_apis/wit/workitems/665597?$expand=all&api-version=7.1'
```

## 3. What the user asked, and where we are

**The request:**
1. Pull NAV and BCApps.
2. Create the BCApps branch.
3. Read 665597.
4. Use `superpowers:brainstorming` together with `bc-delocalize-inventory` to start this as a delocalization project.

**Done:**
- Local AL environments for ES, IT, NL and CZ. The user chose to set up all four, so the inventory skill's language-server prerequisite was followed exactly.
- Language-server-based inventories for all four countries, and a comparison across them (section 4).

**Brainstorming status:**
- Exploration is finished. No approaches or design have been proposed yet, and no design doc exists.
- **The user has not yet answered the last question asked:**
  > Do you want to move ES, IT, NL and CZ onto the W1 field in this same project, or keep that as the follow-up the work item describes? Since the W1 change touches ES, IT and NL either way, your answer decides how much of that we design now.

**Next steps (brainstorming skill):**
1. Get that answer.
2. Ask about the next most important open point. Candidates: the meaning of the field on credit memos, the default value, and whether to keep a snapshot of the IBAN.
3. Lay out 2-3 approaches in a message of their own. Recommend one and let the user pick.
4. Write the design doc.
5. Run the builder-check subagent on it.
6. Get the user's approval.
7. Invoke `superpowers:writing-plans`.

**Where the design doc should go (proposal):** `DESIGN.md` in this folder. That follows the BCApps convention `docs/features/<feature>/DESIGN.md`, instead of the brainstorming default `docs/superpowers/specs/`. The user can override this.

**Do not run `bc-delocalize` as the next step.** That skill moves local code into an extension app. This work instead adds a W1 field and maps the local fields onto it.

## 4. Findings across the four countries

| | Field | Tables with the field | Posting | Payment | Default |
|---|---|---|---|---|---|
| ES | "Vendor Bank Acc. Code" (7000001) | header, receipt, posted invoice, posted credit memo (no archive) | Invoices: "Purch. Post Invoice".PostLedgerEntry, **after** `CopyFromPurchHeaderPayment`. Prepayments: **inside** `CopyFromPurchHeaderPrepmtPost`. | Suggest Vendor Payments prefers the ledger entry's account, but only when not summarized. Manual application takes the applied entry's account and falls back to the preferred account. Cartera bills carry it to payment orders, SEPA and N34. | Preferred account, reset on every pay-to change |
| IT | "Bank Account" (12172) | header, posted invoice, archive (no credit memo, no receipt) | Invoices: PostLedgerEntry, **before** `CopyFromPurchHeaderPayment`. Prepayments: after `CopyFromPurchHeaderPrepmtPost`. | Vendor Bills (Suggest Vendor Bills, then the vendor bill line, then SEPA). No change to Suggest Vendor Payments. | Preferred account, else the pay-to vendor's first account; set on "Buy-from Vendor No." |
| NL | "Bank Account Code" on the header, "Bank Account" on posted documents (11000001) | header, posted invoice, posted credit memo | Invoices: **inside** `CopyFromPurchHeaderPayment`, where the slice adds its own line. Prepayments: after `CopyFromPurchHeaderPrepmtPost`. | Telebank: one payment per vendor bank account (the split the slice wants). Manual application, with no fallback. | Preferred account, reset on pay-to |
| CZ | "Bank Account Code CZL" (11720) plus IBAN, SWIFT, account no., branch, bank name, transit no. | header, posted invoice, posted credit memo, archive; also journal line and ledger entry | Its own CZL fields, through event subscribers. W1 "Recipient Bank Account" stays empty, except when an issued payment order creates a payment journal. | Banking Documents payment orders: one line per ledger entry, with that entry's account. | Preferred account. Credit memos and return orders use **your own** bank account. |

**What this means for the design:**
1. **The W1 change will collide with ES, IT and NL.** All three already set "Recipient Bank Account" in or right next to the two procedures the slice changes, each in a different order. The W1 change can't land without deciding which value wins in those countries, even if moving them onto the W1 field stays a follow-up.
2. **CZ keeps the bank details, not just the code.** It snapshots IBAN, SWIFT and the other details on the document, the posted documents, the journal line and the ledger entry. The slice stores only the code. This is relevant if the agent must later show which IBAN the invoice stated, or if the vendor bank account is edited after posting.
3. **Defaults and credit memos.** All four countries fill the field from the vendor's preferred account. On credit memos they disagree: ES and NL post the vendor account, IT has no field, and CZ uses your own bank account.
4. **Parts of the slice already exist in some countries:**
   - "Status = Open" check: CZ.
   - Posted-invoice update kept in sync with the ledger entry: CZ.
   - Manual application: ES and NL.
   - Payment split per bank account: NL Telebank, and CZ with one line per entry.
5. **No country has these:** protection against deleting a vendor bank account that open documents use, or a payment split under Summarize per Vendor in W1 Suggest Vendor Payments.

Each inventory ends with an "Observations for the W1 Slice" section with the country details. Sales, service, reminders and employees use the same or similar fields; they were noted but not traced.

## 5. Local environment state

| Country | Service | Web client | Symbol packages |
|---|---|---|---|
| ES | `MicrosoftDynamicsNavServer$NAV2_ES` | http://localhost:48900/NAV2_ES | 277 in `Run\ES\AllExtensions` |
| IT | `MicrosoftDynamicsNavServer$NAV2_IT` | http://localhost:48900/NAV2_IT | 267 |
| NL | `MicrosoftDynamicsNavServer$NAV2_NL` | http://localhost:48900/NAV2_NL | 272 |
| CZ | `MicrosoftDynamicsNavServer$NAV2_CZ` | http://localhost:60064/NAV2_CZ | 285 (rebuilt with refresh after a failed first setup) |

All four use Windows authentication, with no agent support. Other NAV services on this machine belong to other enlistments (`NAV`, `NAV3`, `Agents`, ...). Do not touch them.

- **Source views:** `App\Views\<CC>` are GDL views. The files are symlinks to `App\BCApps\src\Layers\<CC>`, so line numbers are the same. In this enlistment the layers are under `App\BCApps\src\Layers`, not `App\Layers`.
- **Platform version gap:** `Run\NST` is 30.0.59709.0, older than the repo-selected 30.0.60229.0 (corext). The environment check (`Resolve-ALLocalEnv.ps1`) therefore stops at its platform-freshness gate for every country.
  - This does not affect code search. It does matter for compile, publish and test.
  - The fix is `.github\skills\bc-al-localenv\scripts\Update-BCPlatform.ps1 -InetRoot "C:\depot\NAV2" -CountryCode <CC> -PlanOnly`, then the same command without `-PlanOnly`, then `Sync-BCSymbols.ps1` for each country it prints.
  - It restarts every NAV2 service, so **it needs the user's explicit OK.**
- **Updated setup skill:** the `bc-al-localenv` skill was replaced by a newer version during the session. Setup now runs through the dispatch wrapper and checks checkout ownership:

  ```powershell
  pwsh -NoProfile -File ".github\skills\bc-al-localenv\scripts\Invoke-BCDispatch.ps1" -InetRoot "C:\depot\NAV2" -TimeoutSeconds 3600 -Command '& "C:\depot\NAV2\.github\skills\bc-al-localenv\scripts\Initialize-BCDevEnvironment.ps1" -InetRoot "C:\depot\NAV2" -CountryCode "<CC>" -Mode "<setup|refresh|reset>"'
  ```

  Act on the `BC_SETUP_RESULT` line. The skill requires asking the user before a refresh or reset of an existing environment.

## 6. Language server (AL LSP): what worked and what to watch

- **Configuration:**
  - **Writer script:** `.github\lsp.json` is written by `.github\skills\bc-al-lsp-setup\scripts\Write-ALLspConfig.ps1` and is gitignored.
  - **altool path:** `C:\depot\NAV2\Run\ALDevEnv\bin\altool.exe`, not `bin\win32`.
  - **Ruleset:** `App\BCApps\src\rulesets\base.ruleset.json`.
  - **Assembly probing paths:** the dotnet 10.0.16 shared folders and `C:\NugetCache\microsoft.nav.platform.main.universal.30.0.60229-0\lib\{Tools,ServiceTier,Tools\MockTest}`.
- **Current configuration (CZ):** the CZ Base App view, Core Localization Pack (app and test), Banking Documents (app and test), Advance Payments and Compensation. For ES, IT and NL the projects were `App\Views\<CC>\{BaseApp,Tests\Local,Tests\TestLibraries,Tests\ApplicationTestLibrary}` with `Run\<CC>\AllExtensions`.
- **Switching countries:** write `lsp.json`, then **the user must run `/lsp reload`**. Writing the file alone does not restart the server.
  - **Check the process.** `Get-CimInstance Win32_Process -Filter "Name='altool.exe'"` should show a `launchlspserver` process whose parent is the CLI process. It should list the right `Views\<CC>` path and package cache.
  - **Probe the language server.** For example, go-to-definition on a country field used in a test should land in that country's Base App.
  - **Expect a delay.** The new process can appear a few seconds after the reload.
- **Pitfall from IT:** without a restart, the old server stayed on ES. It loaded IT Base App files ad hoc when they were opened. The IT tests then bound "Base Application" to the ES Base App, so test references were missing.
- **Projects load lazily.** Open a file in each test project before running `findReferences`.
- **Test-page usage.** `findReferences` on a table field misses tests that use the field through a page control, as in NL "UT PAG Telebank". Search the page controls as well.
- **CZ resolution.** CZ apps get "Base Application" through the "Application" package.
  - **W1 fields are not reliably searchable from CZ code.** Searches from W1 Base App fields do not return CZ app code. Searches started from a CZ usage site only cover the same CZ project. For W1 fields used in CZ apps, use text search.
  - **CZ's own fields are fine.** Fields defined in Core Localization Pack resolve correctly across the CZ apps.
- **Country-added versus W1 lines.** For ES, IT and NL, `git diff --no-index --unified=0 <W1 file> <country file>` tells lines the country added from lines it inherited from W1.

## 7. Working with this user

- **Minimize interruptions.** `ask_user` forms were cancelled three times; the user typed messages instead. Ask in plain text with a clear short reply, and don't re-ask the same question.
- **When to stop and ask:** only for actions only the user can do, such as `/lsp reload`, or for real surprises.
- **Following skills:** the user wanted the skills followed exactly, at least for the language-server prerequisite of the inventory.
- **Corrections:** state your own mistakes plainly. In this session there were three:
  - The `lsp` tool was already in the toolset; I wrongly said it would only appear after a reload.
  - The IT server had not switched countries.
  - CZ code does use the vendor's preferred account.

## 8. Open items

1. **Scope:** the user's answer to the question in section 3, whether to move the countries onto the W1 field in this project or as a follow-up.
2. **Work item decisions:** the default value, and the meaning of the field on credit memos. Section 4 shows what each country does.
3. **Platform update:** needs the user's approval, and only matters if compile, publish or test is needed.
4. **Publishing:** whether this docs folder may be pushed to public BCApps, or should stay local or move elsewhere.
5. **Other fields:** sales, service and employee equivalents in ES, IT, NL and CZ, if they come into scope.
