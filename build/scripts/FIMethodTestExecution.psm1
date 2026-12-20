<#
.SYNOPSIS
Selects FI banking tests and FI's legacy test app by installed app identity.
.DESCRIPTION
Other country test apps retain their dispatch unless the FI test dependency is installed.
.PARAMETER Parameters
The existing runner parameters, including installed app identity and tenant.
#>
function Test-FIMethodIsolation {
    param([hashtable] $Parameters)

    $fiTestAppId = [guid]'b5130978-4fda-4928-9cb8-a94d1f7d0ab3'
    $legacyTestAppIds = @([guid]'bd6c6741-7734-4109-bf2d-db58545d482c', [guid]'79447c3f-14b4-4c10-8779-03911f30ab26')
    $appId = [guid]::Empty
    if ($Parameters['extensionId']) {
        if (-not [guid]::TryParse([string]$Parameters['extensionId'], [ref]$appId)) {
            return $false
        }
        if ($appId -eq $fiTestAppId) {
            return $true
        }
        if ($appId -notin $legacyTestAppIds) {
            return $false
        }
    }
    if (-not $Parameters['containerName'] -or
        ($appId -eq [guid]::Empty -and $Parameters['appName'] -notin @('Banking and Payments FI Tests', 'Tests-Local', 'Tests-Report'))) {
        return $false
    }
    $installed = @(Get-BcContainerAppInfo -containerName $Parameters['containerName'] -tenant $Parameters['tenant'] -tenantSpecificProperties |
        Where-Object IsInstalled)
    $bankingApp = @($installed | Where-Object { [string]$_.AppId -eq $fiTestAppId.ToString() })
    if ($bankingApp.Count -ne 1) {
        return $false
    }
    if ($appId -eq [guid]::Empty -and $Parameters['appName'] -eq 'Banking and Payments FI Tests') {
        $Parameters['extensionId'] = $fiTestAppId.ToString()
        return $true
    }
    $legacyApp = @($installed | Where-Object {
        [guid]$_.AppId -in $legacyTestAppIds -and
        (($appId -ne [guid]::Empty -and [guid]$_.AppId -eq $appId) -or ($appId -eq [guid]::Empty -and $_.Name -eq $Parameters['appName']))
    })
    if ($legacyApp.Count -ne 1) {
        return $false
    }
    $Parameters['extensionId'] = [string]$legacyApp[0].AppId
    return $true
}

function Get-FICodeunitRange {
    param([int[]] $Codeunits)

    $ranges = @()
    $start = $null
    $end = $null
    foreach ($id in @($Codeunits | Sort-Object -Unique)) {
        if ($null -ne $end -and $id -ne $end + 1) {
            $ranges += $(if ($start -eq $end) { [string]$start } else { "$start..$end" })
            $start = $null
        }
        if ($null -eq $start) { $start = $id }
        $end = $id
    }
    if ($null -ne $start) {
        $ranges += $(if ($start -eq $end) { [string]$start } else { "$start..$end" })
    }
    return $ranges -join '|'
}

<#
.SYNOPSIS
Discovers exact method identities without excluding banking failures.
.DESCRIPTION
Preserves the original app, test-type, isolation and caller method selectors.
.PARAMETER Parameters
The existing runner parameters used for supported discovery arguments.
#>
function Get-FIMethodSelection {
    param([hashtable] $Parameters)

    $discovery = @{}
    $supported = (Get-Command Get-TestsFromBcContainer -ErrorAction Stop).Parameters
    foreach ($key in $Parameters.Keys) {
        if ($supported.ContainsKey($key) -and $key -ne 'disabledTests') {
            $discovery[$key] = $Parameters[$key]
        }
    }
    $discovery['ignoreGroups'] = $true
    $codeunits = @(Get-TestsFromBcContainer @discovery)
    $seen = @{}
    foreach ($codeunit in $codeunits) {
        $id = 0
        if (-not $codeunit -or -not [int]::TryParse([string]$codeunit.Id, [ref]$id) -or $id -lt 1 -or
            [string]::IsNullOrWhiteSpace($codeunit.Name) -or -not $codeunit.PSObject.Properties['Tests'] -or
            @($codeunit.Tests).Count -eq 0) {
            throw 'FI discovery returned an invalid or truncated codeunit.'
        }
        foreach ($method in $codeunit.Tests) {
            if ([string]::IsNullOrWhiteSpace($method) -or $method -match '[*?]') {
                throw 'FI discovery returned an invalid exact method selector.'
            }
            if ($Parameters['testFunction'] -and $method -notlike $Parameters['testFunction']) {
                continue
            }
            $key = "$id|$method"
            if ($seen.ContainsKey($key)) {
                throw "FI discovery returned duplicate method '$key'."
            }
            $seen[$key] = $true
            [pscustomobject]@{ Id = $id; CodeunitName = $codeunit.Name; Method = [string]$method }
        }
    }
}

function Test-FIMethodResult {
    param([string] $Path, [string] $Format, [object] $Method)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Missing FI method result '$Path'."
    }
    $document = [xml](Get-Content -LiteralPath $Path -Raw -ErrorAction Stop)
    if ($Format -eq 'JUnitResultFileName') {
        $cases = @($document.SelectNodes('/testsuites/testsuite/testcase'))
        $suites = @($document.SelectNodes('/testsuites/testsuite'))
        $suite = if ($suites.Count -eq 1) { $suites[0] } else { $null }
        $name = if ($cases.Count -eq 1) { $cases[0].GetAttribute('name') } else { '' }
        $failed = $document.SelectNodes('//failure|//error|//skipped').Count -gt 0
        $countAttribute = 'tests'
    } else {
        $cases = @($document.SelectNodes('/assemblies/assembly/collection/test'))
        $suites = @($document.SelectNodes('/assemblies/assembly'))
        $suite = if ($suites.Count -eq 1) { $suites[0] } else { $null }
        $name = if ($cases.Count -eq 1) { $cases[0].GetAttribute('method') } else { '' }
        $failed = $cases.Count -ne 1 -or $cases[0].GetAttribute('result') -ne 'Pass' -or
            $document.SelectNodes('//failure|//error').Count -gt 0
        $countAttribute = 'total'
    }
    if ($cases.Count -ne 1 -or $name -cne $Method.Method -or -not $suite -or
        $suite.GetAttribute('name') -cne "$($Method.Id) $($Method.CodeunitName)") {
        throw "Unexpected, duplicate or truncated FI result for '$($Method.Id)|$($Method.Method)'."
    }
    if ($suite.HasAttribute($countAttribute) -and $suite.GetAttribute($countAttribute) -ne '1') {
        throw "Truncated FI result count for '$($Method.Id)|$($Method.Method)'."
    }
    foreach ($attribute in @('failures', 'failed', 'errors', 'skipped')) {
        if ($suite.HasAttribute($attribute) -and $suite.GetAttribute($attribute) -ne '0') {
            $failed = $true
        }
    }
    return -not $failed
}

function Merge-FIMethodResults {
    param([string] $TargetPath, [string[]] $SourcePaths, [string] $Format)

    $junit = $Format -eq 'JUnitResultFileName'
    $rootName = if ($junit) { 'testsuites' } else { 'assemblies' }
    $childName = if ($junit) { 'testsuite' } else { 'assembly' }
    $document = [xml]"<$rootName />"
    $byName = @{}
    foreach ($path in $SourcePaths) {
        $source = [xml](Get-Content -LiteralPath $path -Raw -ErrorAction Stop)
        foreach ($node in $source.SelectNodes("/$rootName/$childName")) {
            $name = $node.GetAttribute('name')
            if (-not $byName.ContainsKey($name)) {
                $target = $document.ImportNode($node, $true)
                $document.DocumentElement.AppendChild($target) | Out-Null
                $byName[$name] = $target
            } else {
                $target = $byName[$name]
                $casePath = if ($junit) { 'testcase' } else { 'collection/test' }
                foreach ($case in $node.SelectNodes($casePath)) {
                    $parent = if ($junit) { $target } else { $target.SelectSingleNode('collection') }
                    $key = if ($junit) { 'name' } else { 'method' }
                    @($parent.ChildNodes | Where-Object { $_.LocalName -in @('testcase', 'test') -and $_.GetAttribute($key) -ceq $case.GetAttribute($key) }) |
                        ForEach-Object { $parent.RemoveChild($_) | Out-Null }
                    $parent.AppendChild($document.ImportNode($case, $true)) | Out-Null
                }
            }
        }
    }
    foreach ($suite in $byName.Values) {
        $cases = @($suite.SelectNodes($(if ($junit) { 'testcase' } else { 'collection/test' })))
        $failed = @($cases | Where-Object { $_.SelectSingleNode('failure|error') -or (-not $junit -and $_.GetAttribute('result') -eq 'Fail') }).Count
        $skipped = @($cases | Where-Object { $_.SelectSingleNode('skipped') -or (-not $junit -and $_.GetAttribute('result') -eq 'Skip') }).Count
        $time = 0.0
        foreach ($case in $cases) {
            $seconds = 0.0
            if ([double]::TryParse($case.GetAttribute('time'), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$seconds)) {
                $time += $seconds
            }
        }
        $nodes = if ($junit) { @($suite) } else { @($suite, $suite.SelectSingleNode('collection')) }
        foreach ($node in $nodes) {
            $node.SetAttribute($(if ($junit) { 'tests' } else { 'total' }), [string]$cases.Count)
            $node.SetAttribute($(if ($junit) { 'failures' } else { 'failed' }), [string]$failed)
            $node.SetAttribute('skipped', [string]$skipped)
            $node.SetAttribute('time', $time.ToString([System.Globalization.CultureInfo]::InvariantCulture))
            if ($junit) {
                $node.SetAttribute('errors', '0')
            } else {
                $node.SetAttribute('passed', [string]($cases.Count - $failed - $skipped))
            }
        }
    }
    $document.Save($TargetPath)
}

function Write-FIMethodFailure {
    param([string] $Path, [string] $Format, [object] $Method, [string] $Message)

    $junit = $Format -eq 'JUnitResultFileName'
    $document = [xml]$(if ($junit) { '<testsuites><testsuite><testcase /></testsuite></testsuites>' } else { '<assemblies><assembly><collection><test /></collection></assembly></assemblies>' })
    $suite = $document.DocumentElement.FirstChild
    $suite.SetAttribute('name', "$($Method.Id) $($Method.CodeunitName)")
    $case = $document.SelectSingleNode($(if ($junit) { '//testcase' } else { '//test' }))
    $case.SetAttribute('name', $Method.Method)
    $case.SetAttribute('time', '0')
    if ($junit) {
        $case.SetAttribute('classname', $suite.GetAttribute('name'))
    } else {
        $case.SetAttribute('method', $Method.Method)
        $case.SetAttribute('result', 'Fail')
        $suite.FirstChild.SetAttribute('name', $Method.CodeunitName)
    }
    $failure = $document.CreateElement('failure')
    $failure.SetAttribute('message', $Message)
    $failure.InnerText = $Message
    $case.AppendChild($failure) | Out-Null
    $document.Save($Path)
}

function Assert-FIClientContextLifecycle {
    $command = Get-Command Run-TestsInBcContainer -ErrorAction Stop
    $source = $command.ScriptBlock.ToString()
    if ($source -notmatch 'New-ClientContext' -or $source -notmatch '(?s)finally\s*\{.*?Remove-ClientContext') {
        throw 'The loaded BCH runner does not expose the verified per-invocation ClientContext lifecycle.'
    }
    $version = if ($command.Module) { [string]$command.Module.Version } else { 'unversioned runner' }
    Write-Host "FI method isolation uses BCH $version; each invocation owns a new ClientContext."
}

<#
.SYNOPSIS
Runs banking methods in separate client contexts and merges their original results.
.DESCRIPTION
Keeps unaffected codeunits grouped without masking financial diagnostics.
.PARAMETER Parameters
The original runner parameters and result file destinations.
.PARAMETER RunMethod
The existing cancellation-detecting runner invoked for each selected scope.
.PARAMETER FailureState
Separates isolated failures from failures eligible for existing legacy tolerance.
#>
function Invoke-FIMethodTests {
    param([hashtable] $Parameters, [scriptblock] $RunMethod, [hashtable] $FailureState = @{})

    if (-not $FailureState.ContainsKey('IsolatedFailed')) {
        $FailureState['IsolatedFailed'] = $false
    }
    if (-not $FailureState.ContainsKey('InfrastructureFailed')) {
        $FailureState['InfrastructureFailed'] = $false
    }
    $methods = @(Get-FIMethodSelection -Parameters $Parameters)
    $remainingCodeunits = @()
    $legacyScopes = @{
        'bd6c6741-7734-4109-bf2d-db58545d482c' = @(144004, 144005, 144006, 144007)
        '79447c3f-14b4-4c10-8779-03911f30ab26' = @(134600)
    }
    if ($legacyScopes.ContainsKey([string]$Parameters['extensionId'])) {
        $bankingCodeunits = $legacyScopes[[string]$Parameters['extensionId']]
        $remainingCodeunits = @($methods | Where-Object Id -NotIn $bankingCodeunits | Select-Object -ExpandProperty Id -Unique)
        $methods = @($methods | Where-Object Id -In $bankingCodeunits)
    }
    if ($methods.Count -eq 0 -and $remainingCodeunits.Count -eq 0) {
        # A separate test-type/isolation phase may intentionally contain no FI tests.
        if ($Parameters['testType'] -or $Parameters['requiredTestIsolation'] -or $Parameters['testFunction']) {
            foreach ($format in @('JUnitResultFileName', 'XUnitResultFileName')) {
                if ($Parameters[$format] -and -not (Test-Path -LiteralPath $Parameters[$format])) {
                    [xml]$(if ($format -eq 'JUnitResultFileName') { '<testsuites />' } else { '<assemblies />' }) |
                        ForEach-Object { $_.Save($Parameters[$format]) }
                }
            }
            return $true
        }
        throw 'FI discovery returned no tests for the required app run.'
    }
    $formats = @('JUnitResultFileName', 'XUnitResultFileName' | Where-Object { $Parameters[$_] })
    if ($formats.Count -eq 0) {
        throw 'FI method isolation requires a JUnit or XUnit result file.'
    }
    if ($Parameters['testGroup'] -and $Parameters['testGroup'] -ne '*') {
        throw 'FI method isolation cannot broaden a legacy test-group selector.'
    }
    Assert-FIClientContextLifecycle
    $paths = @{}
    foreach ($format in $formats) {
        $paths[$format] = @()
        $append = if ($format -eq 'JUnitResultFileName') { 'AppendToJUnitResultFile' } else { 'AppendToXUnitResultFile' }
        if (($Parameters[$append] -or $Parameters['ReRun']) -and (Test-Path -LiteralPath $Parameters[$format])) {
            $paths[$format] += $Parameters[$format]
        }
    }
    $passed = $true
    $runId = [guid]::NewGuid().ToString('N')
    if ($remainingCodeunits.Count -gt 0) {
        $remainingParameters = $Parameters.Clone()
        $remainingParameters.Remove('testCodeunit')
        foreach ($key in @('ReRun', 'AppendToJUnitResultFile', 'AppendToXUnitResultFile')) {
            $remainingParameters.Remove($key)
        }
        $remainingParameters['testCodeunitRange'] = Get-FICodeunitRange -Codeunits $remainingCodeunits
        foreach ($format in $formats) {
            $target = $Parameters[$format]
            $remainingParameters[$format] = Join-Path (Split-Path $target -Parent) "$([System.IO.Path]::GetFileNameWithoutExtension($target))-fi-$runId-grouped.xml"
        }
        try {
            $remainingPassed = & $RunMethod $remainingParameters
            if ($remainingPassed -isnot [bool] -or -not $remainingPassed) {
                $passed = $false
            }
        } catch {
            Write-Host "::error::Non-banking grouped execution failed: $($_.Exception.Message)"
            $FailureState['InfrastructureFailed'] = $true
            $passed = $false
        }
        foreach ($format in $formats) {
            $path = $remainingParameters[$format]
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                $paths[$format] += $path
                $result = [xml](Get-Content -LiteralPath $path -Raw -ErrorAction Stop)
                if (-not $passed -and $result.SelectNodes("//failure|//error|//test[@result='Fail']").Count -eq 0) {
                    $FailureState['InfrastructureFailed'] = $true
                }
            } else {
                $FailureState['InfrastructureFailed'] = $true
                $passed = $false
            }
        }
    }
    $index = 0
    foreach ($method in $methods) {
        $isBankingMethod = [string]$Parameters['extensionId'] -ne '79447c3f-14b4-4c10-8779-03911f30ab26' -or
            $method.Method -in @('PaymentReferenceEventsWhenFeatureEnabled', 'PaymentReferenceEmptyWithoutSubscriberWhenFeatureEnabled', 'PaymentReferenceKeepsLegacyValuesWhenFeatureDisabled')
        $methodParameters = $Parameters.Clone()
        $methodParameters['testCodeunit'] = [string]$method.Id
        $methodParameters['testFunction'] = $method.Method
        foreach ($key in @('ReRun', 'AppendToJUnitResultFile', 'AppendToXUnitResultFile')) {
            $methodParameters.Remove($key)
        }
        foreach ($format in $formats) {
            $target = $Parameters[$format]
            $file = Join-Path (Split-Path $target -Parent) "$([System.IO.Path]::GetFileNameWithoutExtension($target))-fi-$runId-$index.xml"
            $methodParameters[$format] = $file
        }
        $index++
        $failureMessage = $null
        try {
            # Each BCH invocation creates and disposes its own ClientContext.
            $methodPassed = & $RunMethod $methodParameters
            $hasReportedFailure = $false
            if ($methodPassed -isnot [bool] -or -not $methodPassed) {
                if ($isBankingMethod) { $FailureState['IsolatedFailed'] = $true }
                if ($methodPassed -isnot [bool]) { $FailureState['InfrastructureFailed'] = $true }
                $passed = $false
            }
            foreach ($format in $formats) {
                if (-not (Test-FIMethodResult -Path $methodParameters[$format] -Format $format -Method $method)) {
                    $hasReportedFailure = $true
                    if ($isBankingMethod) { $FailureState['IsolatedFailed'] = $true }
                    $passed = $false
                }
            }
            if (($methodPassed -isnot [bool] -or -not $methodPassed) -and -not $hasReportedFailure) {
                $failureMessage = 'BCH execution failed or detected cancellation.'
                $FailureState['InfrastructureFailed'] = $true
            }
        } catch {
            Write-Host "::error::FI isolated method '$($method.Id)|$($method.Method)' failed: $($_.Exception.Message)"
            if ($isBankingMethod) { $FailureState['IsolatedFailed'] = $true }
            $FailureState['InfrastructureFailed'] = $true
            $passed = $false
            $failureMessage = $_.Exception.Message
        }
        foreach ($format in $formats) {
            $path = $methodParameters[$format]
            if ($failureMessage) {
                # Never overwrite BCH's raw output, including truncated or failed attempts.
                $path += '.accounted.xml'
                Write-FIMethodFailure -Path $path -Format $format -Method $method -Message $failureMessage
            }
            $paths[$format] += $path
        }
    }
    foreach ($format in $formats) {
        if ($paths[$format].Count -gt 0) {
            Merge-FIMethodResults -TargetPath $Parameters[$format] -SourcePaths $paths[$format] -Format $format
        }
    }
    return $passed
}

Export-ModuleMember -Function Test-FIMethodIsolation, Get-FIMethodSelection, Invoke-FIMethodTests
