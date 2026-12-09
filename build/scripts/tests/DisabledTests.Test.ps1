$errorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"; Set-StrictMode -Version 2.0

Import-Module (Join-Path $PSScriptRoot '../DisabledTests.psm1') -Force

Describe "DisabledTests" {
    BeforeEach {
        $script:disabledTestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
        New-Item -Path $script:disabledTestRoot -ItemType Directory -Force | Out-Null
        Mock -ModuleName DisabledTests -CommandName Get-BaseFolder -MockWith { $script:disabledTestRoot }
    }

    AfterEach {
        Remove-Item $script:disabledTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "loads shared and BCApps entries, ignores NAV entries, and deduplicates by the full identity" {
        $appFolder = Join-Path $script:disabledTestRoot 'DisabledTests\Example_Tests'
        New-Item -Path $appFolder -ItemType Directory -Force | Out-Null
        @'
[
  {
    "codeunitId": 500,
    "codeunitName": "Shared",
    "method": "First"
  },
  {
    "codeunitId": 501,
    "codeunitName": "Shared empty",
    "method": "Second",
    "scope": ""
  }
]
'@ | Set-Content (Join-Path $appFolder 'first.json')
        @'
[
  {
    "codeunitId": 500,
    "codeunitName": "shared",
    "method": "FIRST",
    "scope": "BCApps"
  },
  {
    "codeunitId": 500,
    "codeunitName": "Different name",
    "method": "First",
    "scope": "BCApps"
  },
  {
    "codeunitId": 502,
    "codeunitName": "BCApps only",
    "method": "Third",
    "scope": "BCApps"
  },
  {
    "codeunitId": 503,
    "codeunitName": "NAV only",
    "method": "Fourth",
    "scope": "NAV"
  }
]
'@ | Set-Content (Join-Path $appFolder 'second.json')

        $result = @(Get-DisabledTestsForApp -AppName 'Example Tests')

        $result.Count | Should -Be 4
        $result.codeunitId | Should -Contain 500
        $result.codeunitId | Should -Contain 501
        $result.codeunitId | Should -Contain 502
        $result.codeunitId | Should -Not -Contain 503
        @($result | Where-Object { $_.codeunitId -eq 500 }).Count | Should -Be 2
        @($result[0].PSObject.Properties.Name | Sort-Object) | Should -Be @('codeunitId', 'codeunitName', 'method')
    }

    It "preserves wildcard exclusions with the same ID but different codeunit names" {
        $appFolder = Join-Path $script:disabledTestRoot 'DisabledTests\Tests-Local'
        New-Item -Path $appFolder -ItemType Directory -Force | Out-Null
        @'
[
  {
    "codeunitId": 144002,
    "codeunitName": "Unit GST Prepayment-Sales",
    "method": "*"
  },
  {
    "codeunitId": 144002,
    "codeunitName": "ERM Curr. Adjmt. Prepmt. Purch",
    "method": "*"
  }
]
'@ | Set-Content (Join-Path $appFolder 'Tests-Local.DisabledTest.json')

        $result = @(Get-DisabledTestsForApp -AppName 'Tests-Local')

        $result.Count | Should -Be 2
        $result.codeunitName | Should -Contain 'Unit GST Prepayment-Sales'
        $result.codeunitName | Should -Contain 'ERM Curr. Adjmt. Prepmt. Purch'
    }

    It "fails clearly for <Case>" -ForEach @(
        @{
            Case = 'invalid JSON'
            Content = '[{"codeunitId":'
            ExpectedError = '*Invalid disabled-test file*'
        },
        @{
            Case = 'unsupported scope'
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":"All"}]'
            ExpectedError = '*scope must be empty, BCApps, or NAV*'
        },
        @{
            Case = 'incorrect scope casing'
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":"bcapps"}]'
            ExpectedError = '*scope must be empty, BCApps, or NAV*'
        },
        @{
            Case = 'non-string scope'
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":null}]'
            ExpectedError = '*scope must be empty, BCApps, or NAV*'
        }
    ) {
        $appFolder = Join-Path $script:disabledTestRoot 'DisabledTests\Example_Tests'
        New-Item -Path $appFolder -ItemType Directory -Force | Out-Null
        $Content | Set-Content (Join-Path $appFolder 'Example_Tests.DisabledTest.json')

        { Get-DisabledTestsForApp -AppName 'Example Tests' } | Should -Throw $ExpectedError
    }
}
