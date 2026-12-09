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

Use `"scope": "BCApps"` when the test must be disabled only in BCApps. Use `"scope": "NAV"` when it must be disabled only in NAV.

The accepted scope values are the exact strings `""`, `"BCApps"`, and `"NAV"`. Other values and casing fail validation. BCApps loads missing, empty, and `BCApps` scopes and ignores `NAV` entries. The runtime projection contains only `codeunitId`, `codeunitName`, and `method`.

Duplicate identities are compared case-insensitively using all three projected values. A NAV entry with `"method": "*"` covers every method with the same codeunit ID and name.

Existing entries that were not disabled in NAV when this contract was introduced are marked with `"scope": "BCApps"` to preserve the previous behavior. Future disables shared by both repositories should normally omit `scope`.
