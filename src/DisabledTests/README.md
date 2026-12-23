# Disabled tests

Each folder corresponds to a test app. The folder name replaces spaces in the app name with underscores and contains one or more `*.DisabledTest.json` arrays.

Omit `scope` for a test that must be disabled in both BCApps and NAV. An empty scope has the same behavior, but omission is preferred.

```json
[
  {
    "codeunitId": 50000,
    "codeunitName": "Example Tests",
    "method": "ExampleTest"
  }
]
```

Use `"scope": "BCApps"` when the test must be disabled only in BCApps:

```json
[
  {
    "codeunitId": 50000,
    "codeunitName": "Example Tests",
    "method": "ExampleTest",
    "scope": "BCApps"
  }
]
```

Use `"scope": "NAV"` when the test must be disabled only in NAV:

```json
[
  {
    "codeunitId": 50000,
    "codeunitName": "Example Tests",
    "method": "ExampleTest",
    "scope": "NAV"
  }
]
```

The accepted scope values are the exact strings `""`, `"BCApps"`, and `"NAV"`. Other values and casing fail validation. BCApps loads missing, empty, and `BCApps` scopes; NAV loads missing, empty, and `NAV` scopes. Both runners project entries to `codeunitId`, `codeunitName`, and `method` and remove duplicates only when all three values match.

Existing entries that were not disabled in NAV when this contract was introduced are marked with `"scope": "BCApps"` to preserve the previous behavior. Future disables shared by both repositories should normally omit `scope`.

In the branch-scoped empty-database PR experiment, BCApps bypasses these exclusions except `SAF-T Tests` codeunit 139511, method `ExportWithAllExportOptionsSourceDocuments`. The stored rules remain unchanged for normal BCApps runs and NAV. Measure the experiment's failures from test-result XML: existing PR tolerance and app retries can still affect job conclusions.
