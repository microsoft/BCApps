$errorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
Set-StrictMode -Version 2.0

Import-Module (Join-Path $PSScriptRoot '../DisabledTests.psm1') -Force

Describe "DisabledTests" {
    BeforeEach {
        $script:disabledTestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
        $script:appFolder = Join-Path $script:disabledTestRoot 'DisabledTests\Example_Tests'
        $null = New-Item -Path $script:appFolder -ItemType Directory -Force
        Mock -ModuleName DisabledTests Get-BaseFolder { $script:disabledTestRoot }
    }

    AfterEach {
        Remove-Item $script:disabledTestRoot -Recurse -Force
    }

    It "loads shared and BCApps entries, ignores NAV entries, and projects runtime fields" {
        @'
[
  {"codeunitId":500,"codeunitName":"Shared","method":"First"},
  {"codeunitId":501,"codeunitName":"Shared empty","method":"Second","scope":""},
  {"codeunitId":502,"codeunitName":"BCApps only","method":"Third","scope":"BCApps","bug":"123"},
  {"codeunitId":503,"codeunitName":"NAV only","method":"Fourth","scope":"NAV"}
]
'@ | Set-Content (Join-Path $script:appFolder 'Example.DisabledTest.json')

        $result = @(Get-DisabledTests -AppName 'Example Tests')

        $result.Count | Should -Be 3
        $result.codeunitId | Should -Be @(500, 501, 502)
        @($result[2].PSObject.Properties.Name | Sort-Object) | Should -Be @('codeunitId', 'codeunitName', 'method')
    }

    It "deduplicates identities case-insensitively while preserving distinct codeunit names" {
        @'
[
  {"codeunitId":500,"codeunitName":"Example Tests","method":"First"},
  {"codeunitId":"500","codeunitName":"example tests","method":"first","scope":"BCApps"},
  {"codeunitId":500,"codeunitName":"Different Name","method":"First","scope":"BCApps"}
]
'@ | Set-Content (Join-Path $script:appFolder 'Example.DisabledTest.json')

        $result = @(Get-DisabledTests -AppName 'Example Tests')

        $result.Count | Should -Be 2
        $result.codeunitName | Should -Be @('Example Tests', 'Different Name')
    }

    It "fails clearly for malformed JSON" {
        '[{"codeunitId":' | Set-Content (Join-Path $script:appFolder 'Example.DisabledTest.json')

        { Get-DisabledTests -AppName 'Example Tests' } | Should -Throw '*Invalid disabled-test file*'
    }

    It "rejects invalid scope <Case>" -ForEach @(
        @{ Case = 'value'; Scope = '"All"' },
        @{ Case = 'casing'; Scope = '"bcapps"' },
        @{ Case = 'type'; Scope = 'null' }
    ) {
        "[{`"codeunitId`":500,`"codeunitName`":`"Tests`",`"method`":`"First`",`"scope`":$Scope}]" |
            Set-Content (Join-Path $script:appFolder 'Example.DisabledTest.json')

        { Get-DisabledTests -AppName 'Example Tests' } |
            Should -Throw '*scope must be empty, BCApps, or NAV*'
    }
}
