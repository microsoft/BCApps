Describe 'FI method test execution' {
    BeforeAll {
        $discoveryCommand = Get-Command Get-TestsFromBcContainer -ListImported -ErrorAction SilentlyContinue
        if (-not $discoveryCommand -or -not $discoveryCommand.Parameters.ContainsKey('ignoreGroups')) {
            function global:Get-TestsFromBcContainer {
                param($containerName, $tenant, $companyName, [pscredential]$credential, $extensionId, $requiredTestIsolation, $testType, $testCodeunit, $disabledTests, [switch]$ignoreGroups)
                $null = $containerName, $tenant, $companyName, $credential, $extensionId, $requiredTestIsolation, $testType, $testCodeunit, $disabledTests, $ignoreGroups
                throw 'Unexpected container access.'
            }
        }
        if (-not (Get-Command Get-BcContainerAppInfo -ListImported -ErrorAction SilentlyContinue)) {
            function global:Get-BcContainerAppInfo {
                param($containerName, $tenant, [switch]$tenantSpecificProperties)
                $null = $containerName, $tenant, $tenantSpecificProperties
                throw 'Unexpected container access.'
            }
        }
        Import-Module "$PSScriptRoot\..\FIMethodTestExecution.psm1" -Force

        function Write-MethodResult {
            param($Parameters, $Status = 'Pass', $Name, $Count = 1)
            if (-not $Name) { $Name = $Parameters.testFunction }
            foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
                if (-not $Parameters[$format]) { continue }
                $junit = $format -eq 'JUnitResultFileName'
                $document = [xml]$(if ($junit) { '<testsuites><testsuite /></testsuites>' } else { '<assemblies><assembly><collection /></assembly></assemblies>' })
                $suite = $document.DocumentElement.FirstChild
                $suite.SetAttribute('name', "$($Parameters.testCodeunit) Banking Tests")
                for ($index = 0; $index -lt $Count; $index++) {
                    $case = $document.CreateElement($(if ($junit) { 'testcase' } else { 'test' }))
                    $case.SetAttribute('name', $Name)
                    $case.SetAttribute('time', '1.25')
                    if ($junit) {
                        $case.SetAttribute('classname', $suite.GetAttribute('name'))
                        if ($Status -ne 'Pass') {
                            $case.AppendChild($document.CreateElement($(if ($Status -eq 'Skip') { 'skipped' } else { 'failure' }))) | Out-Null
                        }
                        $suite.AppendChild($case) | Out-Null
                    } else {
                        $case.SetAttribute('method', $Name)
                        $case.SetAttribute('result', $Status)
                        $suite.FirstChild.AppendChild($case) | Out-Null
                    }
                }
                $document.Save($Parameters[$format])
            }
        }
    }

    BeforeEach {
        $script:parameters = @{
            extensionId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'
            appName = 'Banking and Payments FI Tests'
            containerName = 'ci-container'
            tenant = 'tenant2'
            companyName = 'CRONUS FI'
            requiredTestIsolation = 'Codeunit'
            testType = 'IntegrationTest'
            disabledTests = @(@{ codeunit = '148236'; method = 'DisabledCase' })
            JUnitResultFileName = (Join-Path $TestDrive 'junit.xml')
            XUnitResultFileName = (Join-Path $TestDrive 'xunit.xml')
        }
        $script:calls = [System.Collections.Generic.List[hashtable]]::new()
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Id = '148236'; Name = 'Banking Tests'; Tests = @('FirstCase', 'SecondCase') }
        }
        Mock Assert-FIClientContextLifecycle -ModuleName FIMethodTestExecution { }
        Mock Get-BcContainerAppInfo -ModuleName FIMethodTestExecution { throw 'Unexpected installed-app lookup.' }
        Mock Write-Host -ModuleName FIMethodTestExecution { }
    }

    It 'selects only the exact FI test-app GUID, not similarly named apps' {
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeTrue
        $script:parameters.extensionId = [guid]::NewGuid().ToString()
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeFalse
        $script:parameters.extensionId = 'not-an-app-guid'
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeFalse
        Should -Invoke Get-BcContainerAppInfo -ModuleName FIMethodTestExecution -Times 0
    }

    It 'resolves a missing GUID through the installed app identity' {
        $script:parameters.Remove('extensionId')
        Mock Get-BcContainerAppInfo -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Name = 'Banking and Payments FI Tests'; AppId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'; IsInstalled = $true }
            [pscustomobject]@{ Name = 'Banking and Payments FI Tests'; AppId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'; IsInstalled = $false }
        }
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeTrue
        $script:parameters.extensionId | Should -Be 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'
    }

    It 'isolates legacy banking only where the FI test dependency is installed' {
        $script:parameters.extensionId = 'bd6c6741-7734-4109-bf2d-db58545d482c'
        $script:parameters.appName = 'Tests-Local'
        Mock Get-BcContainerAppInfo -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Name = 'Tests-Local'; AppId = 'bd6c6741-7734-4109-bf2d-db58545d482c'; IsInstalled = $true }
            [pscustomobject]@{ Name = 'Banking and Payments FI Tests'; AppId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'; IsInstalled = $true }
        }
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeTrue
        Mock Get-BcContainerAppInfo -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Name = 'Tests-Local'; AppId = 'bd6c6741-7734-4109-bf2d-db58545d482c'; IsInstalled = $true }
        }
        Test-FIMethodIsolation -Parameters $script:parameters | Should -BeFalse
    }

    It 'keeps non-banking legacy tests grouped and accounts separately for banking failures (<Failure>)' -TestCases @(
        @{ Failure = 'None' }
        @{ Failure = 'Banking' }
        @{ Failure = 'Other' }
        @{ Failure = 'Infrastructure' }
    ) {
        param($Failure)
        $script:failure = $Failure
        $script:parameters.extensionId = 'bd6c6741-7734-4109-bf2d-db58545d482c'
        $script:parameters.appName = 'Tests-Local'
        $script:parameters.ReRun = $true
        $script:parameters.AppendToJUnitResultFile = $true
        $script:parameters.AppendToXUnitResultFile = $true
        $script:parameters.JUnitResultFileName = Join-Path $TestDrive "grouped-$Failure-junit.xml"
        $script:parameters.XUnitResultFileName = Join-Path $TestDrive "grouped-$Failure-xunit.xml"
        $state = @{}
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Id = '144005'; Name = 'Banking Tests'; Tests = @('FirstCase', 'SecondCase') }
            [pscustomobject]@{ Id = '144100'; Name = 'Banking Tests'; Tests = @('OtherCase') }
            [pscustomobject]@{ Id = '144101'; Name = 'Banking Tests'; Tests = @('AnotherOtherCase') }
        }
        $passed = Invoke-FIMethodTests -Parameters $script:parameters -FailureState $state -RunMethod {
            param($methodParameters)
            $script:calls.Add($methodParameters)
            if ($methodParameters['testCodeunitRange']) {
                if ($script:failure -eq 'Infrastructure') { throw 'Grouped cancellation.' }
                $nativeParameters = $methodParameters.Clone()
                $nativeParameters.testCodeunit = '144100'
                $nativeParameters.testFunction = 'OtherCase'
                Write-MethodResult $nativeParameters -Status $(if ($script:failure -eq 'Other') { 'Fail' } else { 'Pass' })
                foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
                    $document = [xml](Get-Content $nativeParameters[$format] -Raw)
                    $suite = $document.DocumentElement.FirstChild.CloneNode($true)
                    $suite.SetAttribute('name', '144101 Banking Tests')
                    $case = $suite.SelectSingleNode($(if ($format -eq 'JUnitResultFileName') { 'testcase' } else { 'collection/test' }))
                    $case.SetAttribute('name', 'AnotherOtherCase')
                    if ($format -eq 'XUnitResultFileName') { $case.SetAttribute('method', 'AnotherOtherCase') }
                    $document.DocumentElement.AppendChild($suite) | Out-Null
                    $document.Save($nativeParameters[$format])
                }
                return $script:failure -ne 'Other'
            }
            Write-MethodResult $methodParameters -Status $(if ($script:failure -eq 'Banking') { 'Fail' } else { 'Pass' })
            return $script:failure -ne 'Banking'
        }
        $passed | Should -Be ($Failure -eq 'None')
        $script:calls.Count | Should -Be 3
        $script:calls[0].testCodeunitRange | Should -Be '144100..144101'
        $script:calls[0].ContainsKey('testCodeunit') | Should -BeFalse
        $script:calls[0].ContainsKey('ReRun') | Should -BeFalse
        $script:calls[0].ContainsKey('AppendToJUnitResultFile') | Should -BeFalse
        $script:calls[0].ContainsKey('AppendToXUnitResultFile') | Should -BeFalse
        $script:calls[0].disabledTests | Should -Be $script:parameters.disabledTests
        $script:calls[1].testFunction | Should -Be 'FirstCase'
        $script:calls[2].testFunction | Should -Be 'SecondCase'
        $state.IsolatedFailed | Should -Be ($Failure -eq 'Banking')
        $state.InfrastructureFailed | Should -Be ($Failure -eq 'Infrastructure')
        $results = [xml](Get-Content $script:parameters.JUnitResultFileName -Raw)
        @($results.SelectNodes('//testcase') | Where-Object name -In @('FirstCase', 'SecondCase')).Count | Should -Be 2
        @($results.SelectNodes('//testcase')).Count | Should -Be $(if ($Failure -eq 'Infrastructure') { 2 } else { 4 })
    }

    It 'preserves the original AL diagnostic when the runner returns false for a valid failing method' {
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod {
            param($methodParameters)
            Write-MethodResult $methodParameters -Status Fail
            foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
                $document = [xml](Get-Content $methodParameters[$format] -Raw)
                $case = $document.SelectSingleNode('//testcase|//test')
                $failure = $case.SelectSingleNode('failure')
                if (-not $failure) {
                    $failure = $document.CreateElement('failure')
                    $case.AppendChild($failure) | Out-Null
                }
                $failure.SetAttribute('message', 'Original financial assertion.')
                $document.Save($methodParameters[$format])
            }
            return $false
        } | Should -BeFalse
        foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
            $result = [xml](Get-Content $script:parameters[$format] -Raw)
            @($result.SelectNodes('//failure') | Where-Object { $_.GetAttribute('message') -eq 'Original financial assertion.' }).Count |
                Should -Be 2
        }
    }

    It 'isolates the report reference codeunit without removing unrelated report tolerance (<FailedMethod>)' -TestCases @(
        @{ FailedMethod = 'PaymentReferenceEventsWhenFeatureEnabled' }
        @{ FailedMethod = 'UnrelatedLayoutCase' }
    ) {
        param($FailedMethod)
        $script:failedMethod = $FailedMethod
        $script:parameters.extensionId = '79447c3f-14b4-4c10-8779-03911f30ab26'
        $script:parameters.appName = 'Tests-Report'
        $state = @{}
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Id = '134600'; Name = 'Banking Tests'; Tests = @('PaymentReferenceEventsWhenFeatureEnabled', 'UnrelatedLayoutCase') }
            [pscustomobject]@{ Id = '134700'; Name = 'Banking Tests'; Tests = @('OtherNativeCase') }
        }
        Invoke-FIMethodTests -Parameters $script:parameters -FailureState $state -RunMethod {
            param($methodParameters)
            $script:calls.Add($methodParameters)
            if ($methodParameters['testCodeunitRange']) {
                $nativeParameters = $methodParameters.Clone()
                $nativeParameters.testCodeunit = '134700'
                $nativeParameters.testFunction = 'OtherNativeCase'
                Write-MethodResult $nativeParameters
                return $true
            }
            Write-MethodResult $methodParameters -Status $(if ($methodParameters.testFunction -eq $script:failedMethod) { 'Fail' } else { 'Pass' })
            return $methodParameters.testFunction -ne $script:failedMethod
        } | Should -BeFalse
        $script:calls.Count | Should -Be 3
        $script:calls[0].testCodeunitRange | Should -Be '134700'
        $state.IsolatedFailed | Should -Be ($FailedMethod -eq 'PaymentReferenceEventsWhenFeatureEnabled')
        $state.InfrastructureFailed | Should -BeFalse
        @(([xml](Get-Content $script:parameters.JUnitResultFileName -Raw)).SelectNodes('//testcase')).Count | Should -Be 3
    }

    It 'executes each exact selector once and merges both result formats losslessly' {
        $result = Invoke-FIMethodTests -Parameters $script:parameters -RunMethod {
            param($methodParameters)
            $script:calls.Add($methodParameters)
            Write-MethodResult $methodParameters
            return $true
        }
        $result | Should -BeTrue
        $script:calls.Count | Should -Be 2
        $script:calls.testFunction | Should -Be @('FirstCase', 'SecondCase')
        @($script:calls.JUnitResultFileName | Select-Object -Unique).Count | Should -Be 2
        foreach ($call in $script:calls) {
            $call.testCodeunit | Should -Be '148236'
            $call.tenant | Should -Be 'tenant2'
            $call.companyName | Should -Be 'CRONUS FI'
            $call.testType | Should -Be 'IntegrationTest'
            $call.requiredTestIsolation | Should -Be 'Codeunit'
            $call.disabledTests | Should -Be $script:parameters.disabledTests
            Test-Path -LiteralPath $call.JUnitResultFileName | Should -BeTrue
        }
        $junit = [xml](Get-Content $script:parameters.JUnitResultFileName -Raw)
        $xunit = [xml](Get-Content $script:parameters.XUnitResultFileName -Raw)
        $junit.testsuites.testsuite.tests | Should -Be '2'
        $junit.testsuites.testsuite.time | Should -Be '2.5'
        @($junit.SelectNodes('//testcase')).Count | Should -Be 2
        @($xunit.SelectNodes('//test')).Count | Should -Be 2
        $xunit.assemblies.assembly.collection.total | Should -Be '2'
        Should -Invoke Get-TestsFromBcContainer -ModuleName FIMethodTestExecution -Times 1 -ParameterFilter {
            $tenant -eq 'tenant2' -and $testType -eq 'IntegrationTest' -and $requiredTestIsolation -eq 'Codeunit' -and
            $extensionId -eq 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3' -and $ignoreGroups -and -not $disabledTests
        }
    }

    It 'honors a caller method filter without broadening exact execution' {
        $script:parameters.testFunction = 'Second*'
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod {
            param($methodParameters)
            $script:calls.Add($methodParameters)
            Write-MethodResult $methodParameters
            return $true
        } | Should -BeTrue
        $script:calls.Count | Should -Be 1
        $script:calls[0].testFunction | Should -Be 'SecondCase'
    }

    It 'rejects duplicate discovery before running any method' {
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Id = '148236'; Name = 'Banking Tests'; Tests = @('FirstCase', 'FirstCase') }
        }
        { Invoke-FIMethodTests -Parameters $script:parameters -RunMethod { throw 'Should not execute.' } } | Should -Throw '*duplicate*'
    }

    It 'rejects malformed discovery even in a filtered phase (<Shape>)' -TestCases @(
        @{ Shape = 'MissingMethods' }
        @{ Shape = 'EmptyMethods' }
        @{ Shape = 'InvalidCodeunit' }
    ) {
        param($Shape)
        $script:shape = $Shape
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution {
            switch ($script:shape) {
                'MissingMethods' { [pscustomobject]@{ Id = '148236'; Name = 'Banking Tests' } }
                'EmptyMethods' { [pscustomobject]@{ Id = '148236'; Name = 'Banking Tests'; Tests = @() } }
                'InvalidCodeunit' { [pscustomobject]@{ Id = 'broken'; Name = 'Banking Tests'; Tests = @('FirstCase') } }
            }
        }
        { Invoke-FIMethodTests -Parameters $script:parameters -RunMethod { throw 'Should not execute.' } } |
            Should -Throw '*invalid or truncated*'
    }

    It 'rejects additional suites and contradictory declared counts (<Shape>)' -TestCases @(
        @{ Shape = 'ExtraSuite' }
        @{ Shape = 'TruncatedCount' }
        @{ Shape = 'AssemblyError' }
    ) {
        param($Shape)
        $script:shape = $Shape
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod {
            param($methodParameters)
            Write-MethodResult $methodParameters
            foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
                $document = [xml](Get-Content $methodParameters[$format] -Raw)
                $suite = $document.DocumentElement.FirstChild
                switch ($script:shape) {
                    'ExtraSuite' { $document.DocumentElement.AppendChild($suite.CloneNode($false)) | Out-Null }
                    'TruncatedCount' { $suite.SetAttribute($(if ($format -eq 'JUnitResultFileName') { 'tests' } else { 'total' }), '2') }
                    'AssemblyError' { $suite.SetAttribute('errors', '1') }
                }
                $document.Save($methodParameters[$format])
            }
            return $true
        } | Should -BeFalse
    }

    It 'rejects an empty unfiltered app run but permits an empty separate phase' {
        Mock Get-TestsFromBcContainer -ModuleName FIMethodTestExecution { @() }
        $script:parameters.Remove('testType')
        $script:parameters.Remove('requiredTestIsolation')
        { Invoke-FIMethodTests -Parameters $script:parameters -RunMethod { throw 'Should not execute.' } } | Should -Throw '*no tests*'
        $script:parameters.requiredTestIsolation = 'Disabled'
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod { throw 'Should not execute.' } | Should -BeTrue
        ([xml](Get-Content $script:parameters.JUnitResultFileName -Raw)).DocumentElement.Name | Should -Be 'testsuites'
    }

    It 'treats missing, duplicated, unexpected, skipped, failed and cancelled results as failures (<Mode>)' -TestCases @(
        @{ Mode = 'Missing' }
        @{ Mode = 'Duplicate' }
        @{ Mode = 'Unexpected' }
        @{ Mode = 'Skip' }
        @{ Mode = 'Fail' }
        @{ Mode = 'Cancelled' }
        @{ Mode = 'Exception' }
    ) {
        param($Mode)
        $script:mode = $Mode
        $result = Invoke-FIMethodTests -Parameters $script:parameters -RunMethod {
            param($methodParameters)
            $script:calls.Add($methodParameters)
            switch ($script:mode) {
                'Missing' { return $true }
                'Duplicate' { Write-MethodResult $methodParameters -Count 2 }
                'Unexpected' { Write-MethodResult $methodParameters -Name 'NotSelected' }
                'Skip' { Write-MethodResult $methodParameters -Status Skip }
                'Fail' { Write-MethodResult $methodParameters -Status Fail }
                'Cancelled' { Write-MethodResult $methodParameters; return $false }
                'Exception' { throw 'Connection failed.' }
            }
            return $true
        }
        $result | Should -BeFalse
        $script:calls.Count | Should -Be 2
        $junit = [xml](Get-Content $script:parameters.JUnitResultFileName -Raw)
        @($junit.SelectNodes('//testcase')).Count | Should -Be 2
        @($junit.SelectNodes('//failure|//skipped')).Count | Should -Be 2
        if ($Mode -eq 'Duplicate') {
            $raw = [xml](Get-Content $script:calls[0].JUnitResultFileName -Raw)
            @($raw.SelectNodes('//testcase')).Count | Should -Be 2
        }
    }

    It 'retains a previous phase failure so later legacy tolerance cannot hide it (<Flag>)' -TestCases @(
        @{ Flag = 'IsolatedFailed' }
        @{ Flag = 'InfrastructureFailed' }
    ) {
        param($Flag)
        $state = @{ $Flag = $true }
        Invoke-FIMethodTests -Parameters $script:parameters -FailureState $state -RunMethod {
            param($methodParameters)
            Write-MethodResult $methodParameters
            return $true
        } | Should -BeTrue
        $state[$Flag] | Should -BeTrue
    }

    It 'preserves earlier phase results and replaces only rerun method keys' {
        $script:parameters.testFunction = 'FirstCase'
        $runMethod = {
            param($methodParameters)
            Write-MethodResult $methodParameters
            return $true
        }
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod $runMethod | Should -BeTrue
        $script:parameters.testFunction = 'SecondCase'
        $script:parameters.AppendToJUnitResultFile = $true
        $script:parameters.AppendToXUnitResultFile = $true
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod $runMethod | Should -BeTrue
        $script:parameters.testFunction = 'FirstCase'
        $script:parameters.ReRun = $true
        Invoke-FIMethodTests -Parameters $script:parameters -RunMethod $runMethod | Should -BeTrue
        $junit = [xml](Get-Content $script:parameters.JUnitResultFileName -Raw)
        @($junit.SelectNodes('//testcase')).Count | Should -Be 2
        @($junit.SelectNodes('//testcase') | Where-Object name -eq FirstCase).Count | Should -Be 1
    }
}

Describe 'FI client-context lifecycle validation' {
    BeforeAll {
        Import-Module "$PSScriptRoot\..\FIMethodTestExecution.psm1" -Force
    }

    It 'accepts a verified dot-sourced runner without module metadata under strict mode' {
        Mock Get-Command -ModuleName FIMethodTestExecution {
            [pscustomobject]@{
                Module = $null
                ScriptBlock = { try { New-ClientContext } finally { Remove-ClientContext } }
            }
        } -ParameterFilter { $Name -eq 'Run-TestsInBcContainer' }
        Mock Write-Host -ModuleName FIMethodTestExecution { }
        {
            & (Get-Module FIMethodTestExecution) {
                Set-StrictMode -Version Latest
                Assert-FIClientContextLifecycle
            }
        } | Should -Not -Throw
    }
}

Describe 'FI isolation integration with the existing CI runner' {
    BeforeAll {
        Import-Module "$PSScriptRoot\..\ParallelTestExecution.psm1" -Force
        Import-Module "$PSScriptRoot\..\TestTolerance\TestTolerance.psm1" -Force
        Import-Module "$PSScriptRoot\..\FIMethodTestExecution.psm1" -Force
        function Run-TestsInBcContainer {
            param($appName, $tenant, $extensionId, $testType, $requiredTestIsolation, $testRunnerCodeunitId, $disabledTests)
            $null = $appName, $tenant, $extensionId, $testType, $requiredTestIsolation, $testRunnerCodeunitId, $disabledTests
            throw 'Container access must be mocked.'
        }
        $script:runScript = "$PSScriptRoot\..\RunTestsInBcContainer.ps1"
        $script:originalEvent = $env:GITHUB_EVENT_NAME
    }

    BeforeEach {
        $env:GITHUB_EVENT_NAME = 'pull_request'
        $script:isolatedPassed = $true
        $script:runnerPassed = $true
        $script:phases = [System.Collections.Generic.List[hashtable]]::new()
        $script:parameters = @{
            extensionId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'
            appName = 'Banking and Payments FI Tests'
            tenant = 'default'
            JUnitResultFileName = (Join-Path $TestDrive 'ci-junit.xml')
        }
        Mock Import-Module { }
        Mock Get-DisabledTestsForApp { @(@{ Codeunit = '148236'; Method = 'ExcludedCase' }) }
        Mock Invoke-FIMethodTests {
            $script:phases.Add($Parameters.Clone())
            return $script:isolatedPassed
        }
        Mock Run-TestsInBcContainer { return $script:runnerPassed }
        Mock Start-Transcript { Set-Content -LiteralPath $Path -Value '' }
        Mock Stop-Transcript { }
        Mock Get-ToleranceBranch { 'main' }
        Mock Receive-UnstableTestsArtifact { 'unused.json' }
        Mock Test-ShouldTolerateFailures { $true }
        Mock Invoke-ParallelTestExecution { $true }
    }

    AfterAll { $env:GITHUB_EVENT_NAME = $script:originalEvent }

    It 'routes only FI through isolation and preserves the UnitTest Disabled fallback' {
        . $script:runScript -parameters $script:parameters -TestType UnitTest | Should -BeTrue
        $script:phases.Count | Should -Be 2
        $script:phases[0].testType | Should -Be 'UnitTest'
        $script:phases[1].requiredTestIsolation | Should -Be 'Disabled'
        $script:phases[1].testRunnerCodeunitId | Should -Be '130451'
        $script:phases[0].disabledTests[0].Method | Should -Be 'ExcludedCase'
        Should -Invoke Run-TestsInBcContainer -Times 0
    }

    It 'does not duplicate explicit or parent-deferred Disabled phases (<Phase>)' -TestCases @(
        @{ Phase = 'Explicit' }
        @{ Phase = 'Deferred' }
    ) {
        param($Phase)
        if ($Phase -eq 'Explicit') { $script:parameters.requiredTestIsolation = 'Disabled' }
        . $script:runScript -parameters $script:parameters -TestType UnitTest -SkipAutomaticDisabledPass:($Phase -eq 'Deferred') |
            Should -BeTrue
        $script:phases.Count | Should -Be 1
    }

    It 'cannot tolerate an FI isolation failure in a PR build' {
        $script:isolatedPassed = $false
        . $script:runScript -parameters $script:parameters -TestType IntegrationTest | Should -BeFalse
        Should -Invoke Test-ShouldTolerateFailures -Times 0
        Should -Invoke Receive-UnstableTestsArtifact -Times 0
    }

    It 'keeps the normal runner and existing tolerance policy for another app' {
        $script:parameters.extensionId = [guid]::NewGuid().ToString()
        $script:runnerPassed = $false
        . $script:runScript -parameters $script:parameters -TestType IntegrationTest | Should -BeTrue
        Should -Invoke Invoke-FIMethodTests -Times 0
        Should -Invoke Run-TestsInBcContainer -Times 1
        Should -Invoke Test-ShouldTolerateFailures -Times 1
    }

    It 'preserves legacy tolerance only for non-banking failures (<Failure>)' -TestCases @(
        @{ Failure = 'Other' }
        @{ Failure = 'Banking' }
        @{ Failure = 'Infrastructure' }
    ) {
        param($Failure)
        $script:failure = $Failure
        $script:parameters.extensionId = 'bd6c6741-7734-4109-bf2d-db58545d482c'
        $script:parameters.appName = 'Tests-Local'
        $script:parameters.containerName = 'ci-container'
        Mock Get-BcContainerAppInfo -ModuleName FIMethodTestExecution {
            [pscustomobject]@{ Name = 'Tests-Local'; AppId = 'bd6c6741-7734-4109-bf2d-db58545d482c'; IsInstalled = $true }
            [pscustomobject]@{ Name = 'Banking and Payments FI Tests'; AppId = 'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'; IsInstalled = $true }
        }
        Mock Invoke-FIMethodTests {
            $FailureState['IsolatedFailed'] = $script:failure -eq 'Banking'
            $FailureState['InfrastructureFailed'] = $script:failure -eq 'Infrastructure'
            return $false
        }
        . $script:runScript -parameters $script:parameters -TestType Legacy | Should -Be ($Failure -eq 'Other')
        Should -Invoke Test-ShouldTolerateFailures -Times $(if ($Failure -eq 'Other') { 1 } else { 0 })
    }

    It 'preserves parent parallel dispatch rather than running FI locally in the parent' {
        . $script:runScript -parameters $script:parameters -TestType UnitTest -AppNamesToTest @('Banking and Payments FI Tests', 'Other Tests') |
            Should -BeTrue
        Should -Invoke Invoke-ParallelTestExecution -Times 1
        Should -Invoke Invoke-FIMethodTests -Times 0
    }
}
