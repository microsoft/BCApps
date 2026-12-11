Describe "RunTestsInBcContainer disabled tests" {
    BeforeAll {
        $scriptPath = Join-Path $PSScriptRoot "..\RunTestsInBcContainer.ps1"
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
        $parseErrors | Should -BeNullOrEmpty

        $functionAst = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq "Get-DisabledTests"
        }, $true)
        Invoke-Expression $functionAst.Extent.Text
        function Get-BaseFolder { throw "Get-BaseFolder must be mocked." }
    }

    BeforeEach {
        $script:disabledTestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString("N"))
        $null = New-Item -Path $script:disabledTestRoot -ItemType Directory
        Mock Get-BaseFolder { $script:disabledTestRoot }
    }

    AfterEach {
        Remove-Item $script:disabledTestRoot -Recurse -Force
    }

    It "loads shared and BCApps entries, ignores NAV entries, and returns the runtime shape" {
        $appFolder = Join-Path $script:disabledTestRoot "DisabledTests\Example_Tests"
        $null = New-Item -Path $appFolder -ItemType Directory -Force
        '[{"codeunitId":500,"codeunitName":"Shared","method":"First"},{"codeunitId":501,"codeunitName":"Shared empty","method":"Second","scope":""}]' |
            Set-Content (Join-Path $appFolder "first.json")
        '[{"codeunitId":502,"codeunitName":"BCApps only","method":"Third","scope":"BCApps"},{"codeunitId":503,"codeunitName":"NAV only","method":"Fourth","scope":"NAV"}]' |
            Set-Content (Join-Path $appFolder "second.json")

        $result = @(Get-DisabledTests -AppName "Example Tests")

        $result.Count | Should -Be 3
        $result.codeunitId | Should -Be @(500, 501, 502)
        @($result[0].PSObject.Properties.Name | Sort-Object) | Should -Be @("codeunitId", "codeunitName", "method")
    }

    It "deduplicates case-insensitive identities and preserves different codeunit names" {
        $appFolder = Join-Path $script:disabledTestRoot "DisabledTests\Example_Tests"
        $null = New-Item -Path $appFolder -ItemType Directory -Force
        @'
[
  {
    "codeunitId": 500,
    "codeunitName": "Example Tests",
    "method": "*"
  },
  {
    "codeunitId": 500,
    "codeunitName": "example tests",
    "method": "*"
  },
  {
    "codeunitId": 500,
    "codeunitName": "Different Tests",
    "method": "*"
  }
]
'@ | Set-Content (Join-Path $appFolder "Example_Tests.DisabledTest.json")

        $result = @(Get-DisabledTests -AppName "Example Tests")

        $result.Count | Should -Be 2
        $result.codeunitName | Should -Contain "Example Tests"
        $result.codeunitName | Should -Contain "Different Tests"
    }

    It "fails clearly for <Case>" -ForEach @(
        @{
            Case = "invalid JSON"
            Content = '[{"codeunitId":'
            ExpectedError = "*Invalid disabled-test file*"
        },
        @{
            Case = "unsupported value"
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":"All"}]'
            ExpectedError = "*scope must be empty, BCApps, or NAV*"
        },
        @{
            Case = "incorrect casing"
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":"bcapps"}]'
            ExpectedError = "*scope must be empty, BCApps, or NAV*"
        },
        @{
            Case = "non-string value"
            Content = '[{"codeunitId":500,"codeunitName":"Tests","method":"First","scope":null}]'
            ExpectedError = "*scope must be empty, BCApps, or NAV*"
        }
    ) {
        $appFolder = Join-Path $script:disabledTestRoot "DisabledTests\Example_Tests"
        $null = New-Item -Path $appFolder -ItemType Directory -Force
        $Content | Set-Content (Join-Path $appFolder "Example_Tests.DisabledTest.json")

        { Get-DisabledTests -AppName "Example Tests" } | Should -Throw $ExpectedError
    }
}
