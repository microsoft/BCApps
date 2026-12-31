BeforeAll {
    Import-Module "$PSScriptRoot\..\EnlistmentHelperFunctions.psm1" -Force
    Import-Module "$PSScriptRoot\..\PlatformHelper.psm1" -Force
    $script:containerScript = "$PSScriptRoot\..\NewBcContainer.ps1"
    $script:collationScript = "$PSScriptRoot\..\ReadArtifactDatabaseCollation.ps1"
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        "$PSScriptRoot\..\ImportTestDataInBcContainer.ps1", [ref]$null, [ref]$null)
    foreach ($definition in $ast.FindAll({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
    }, $false)) {
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    function New-BcContainer { param($containerName, $myScripts, $additionalParameters, $platformArtifactUrl, $memoryLimit, $multitenant, $RunSandboxAsOnPrem, $isolation) throw 'Unexpected container access' }
    function Set-BcContainerServerConfiguration { param($containerName, $keyName, $keyValue) throw 'Unexpected container access' }
    function Get-BcContainerServerConfiguration { param($containerName) throw 'Unexpected container access' }
    function Get-NAVServerConfiguration { [CmdletBinding()] param($ServerInstance, $KeyName) throw 'Unexpected server configuration access' }
    function Restart-BcContainer { param($containerName) throw 'Unexpected container access' }
    function Get-BcContainerAppInfo { param($containerName, [switch]$tenantSpecificProperties, $sort) throw 'Unexpected container access' }
    function UnInstall-BcContainerApp { param($containerName, $name, [switch]$doNotSaveData, [switch]$doNotSaveSchema, [switch]$force) throw 'Unexpected container access' }
    function Unpublish-BcContainerApp { param($containerName, $name, [switch]$unInstall, [switch]$doNotSaveData, [switch]$doNotSaveSchema, [switch]$force) throw 'Unexpected container access' }
    function Install-BcContainerApp { param($containerName, $appName, $appVersion) throw 'Unexpected container access' }
    function Get-ApplicationGroup { param($GroupName, $CountryCode, [switch]$SkipLanguagePacks) throw 'Unexpected app discovery' }
    function Invoke-ScriptInBcContainer { param($containerName, $scriptblock) throw 'Unexpected container access' }
    function Download-File { param($sourceUrl, $destinationFile) throw 'Unexpected network access' }
    function Invoke-Sqlcmd { [CmdletBinding()] param($ServerInstance, $Query, $QueryTimeout) throw 'Unexpected SQL access' }
}

Describe 'Empty database experiment startup' {
    BeforeEach {
        $script:savedEnvironment = @{}
        foreach ($name in @('settings', 'GITHUB_EVENT_NAME', 'GITHUB_HEAD_REF', 'GITHUB_RUN_ID')) {
            $script:savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        }
        $env:settings = '{"initializeEmptyDatabaseBranch":"experiment","testType":"UnitTest"}'
        $env:GITHUB_EVENT_NAME = 'pull_request'
        $env:GITHUB_HEAD_REF = 'experiment'
        $env:GITHUB_RUN_ID = '123'
        $script:platform = '30.0.59710.0'
        $script:installed = @([pscustomobject]@{ Name = 'Stock App'; Version = '30.0'; Scope = 'Global'; IsInstalled = $true; IsPublished = $true })
        Mock Import-Module {}
        Mock Get-ConfigValue { @{ Version = $script:platform } }
        Mock Resolve-PlatformVersion { $Version }
        Mock Get-PlatformVersionUrl { "https://platform.invalid/$Version" }
        Mock Get-ArtifactsCacheFolder { $TestDrive }
        Mock Download-File { Set-Content -LiteralPath $destinationFile -Value 'Write-Host "Pinned initializer"' }
        Mock New-BcContainer {}
        Mock Set-BcContainerServerConfiguration {}
        Mock Restart-BcContainer {}
        Mock Get-BcContainerAppInfo { $script:installed }
        Mock UnInstall-BcContainerApp {}
        Mock Unpublish-BcContainerApp {}
        Mock Invoke-ScriptInBcContainer {}
        $script:parameters = @{ ContainerName = 'test'; myScripts = @(@{ 'AdditionalSetup.ps1' = 'Existing hook' }); additionalParameters = @('--env existing=Y') }
    }

    AfterEach {
        foreach ($name in $script:savedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:savedEnvironment[$name])
        }
    }

    It 'keeps normal cleanup and permissions unchanged without opt-in' {
        $env:settings = '{}'
        . $script:containerScript -parameters $script:parameters
        $script:parameters.myScripts.Count | Should -Be 1
        $script:parameters.additionalParameters | Should -Be @('--env existing=Y')
        Should -Invoke Download-File -Times 0
        Should -Invoke UnInstall-BcContainerApp -Times 1 -Exactly
        Should -Invoke Unpublish-BcContainerApp -Times 1 -Exactly
        Should -Invoke Set-BcContainerServerConfiguration -Times 1 -Exactly -ParameterFilter {
            $keyName -eq 'UsePermissionSetsFromExtensions' -and $keyValue -eq 'true'
        }
    }

    It 'appends the immutable overrides and flag without replacing other parameters' {
        Set-StrictMode -Version 2.0
        . $script:containerScript -parameters $script:parameters
        $script:parameters.myScripts.Count | Should -Be 4
        $script:parameters.myScripts[0]['AdditionalSetup.ps1'] | Should -Be 'Existing hook'
        $script:parameters.myScripts[1] | Should -Be 'https://raw.githubusercontent.com/microsoft/nav-docker/cdb624f1cba2cf17796fbde4dafbdef5fd503aa5/generic/Run/start.ps1'
        $script:parameters.myScripts[2] | Should -BeLike '*/cdb624f1cba2cf17796fbde4dafbdef5fd503aa5/generic/Run/290/navinstall.ps1'
        $setup = Get-Content -LiteralPath $script:parameters.myScripts[3] -Raw -Encoding UTF8
        $setup.IndexOf('RESTORE HEADERONLY') | Should -BeLessThan $setup.IndexOf('Write-Host "Pinned initializer"')
        $script:parameters.additionalParameters | Should -Be @('--env existing=Y', '--env initializeEmptyDatabase=Y')
        $script:parameters.platformArtifactUrl | Should -Be 'https://platform.invalid/30.0.59710.0/platform'
        $script:parameters.memoryLimit | Should -Be '16G'
        Should -Invoke UnInstall-BcContainerApp -Times 0
        Should -Invoke Unpublish-BcContainerApp -Times 0
        Should -Invoke Set-BcContainerServerConfiguration -Times 0 -ParameterFilter { $keyName -eq 'UsePermissionSetsFromExtensions' }
    }

    It 'accepts omitted optional keys under strict mode: <MissingKeys>' -ForEach @(
        @{ MissingKeys = @('myScripts') }
        @{ MissingKeys = @('additionalParameters') }
        @{ MissingKeys = @('myScripts', 'additionalParameters') }
    ) {
        Set-StrictMode -Version 2.0
        foreach ($key in $MissingKeys) { $script:parameters.Remove($key) }

        . $script:containerScript -parameters $script:parameters

        $script:parameters.myScripts.Count | Should -Be $(if ($MissingKeys -contains 'myScripts') { 3 } else { 4 })
        if ($MissingKeys -notcontains 'myScripts') {
            $script:parameters.myScripts[0]['AdditionalSetup.ps1'] | Should -Be 'Existing hook'
        }
        $script:parameters.additionalParameters | Should -Contain '--env initializeEmptyDatabase=Y'
        $script:parameters.additionalParameters.Count | Should -Be $(if ($MissingKeys -contains 'additionalParameters') { 1 } else { 2 })
        if ($MissingKeys -notcontains 'additionalParameters') {
            $script:parameters.additionalParameters[0] | Should -Be '--env existing=Y'
        }
        Should -Invoke New-BcContainer -Times 1 -Exactly
        Should -Invoke UnInstall-BcContainerApp -Times 0
        Should -Invoke Unpublish-BcContainerApp -Times 0
    }

    It 'does not enable the experiment for <Case>' -ForEach @(
        @{ Case = 'main'; Head = 'main'; Event = 'pull_request'; Settings = '{"initializeEmptyDatabaseBranch":"experiment","testType":"UnitTest"}' }
        @{ Case = 'release branches'; Head = 'releases/30.0'; Event = 'pull_request'; Settings = '{"initializeEmptyDatabaseBranch":"experiment","testType":"UnitTest"}' }
        @{ Case = 'shipping builds'; Head = 'experiment'; Event = 'push'; Settings = '{"initializeEmptyDatabaseBranch":"experiment","testType":"UnitTest"}' }
        @{ Case = 'non-test projects'; Head = 'experiment'; Event = 'pull_request'; Settings = '{"initializeEmptyDatabaseBranch":"experiment"}' }
    ) {
        $env:GITHUB_HEAD_REF = $Head
        $env:GITHUB_EVENT_NAME = $Event
        $env:settings = $Settings
        . $script:containerScript -parameters $script:parameters
        Should -Invoke Download-File -Times 0
        Should -Invoke UnInstall-BcContainerApp -Times 1 -Exactly
    }

    It 'fails before creation for an unsupported platform' {
        $script:platform = '29.0.1.0'
        { . $script:containerScript -parameters $script:parameters } | Should -Throw '*BC30+*'
        Should -Invoke New-BcContainer -Times 0
    }

    It 'matches the AL-Go project filter for <Project> (<Event>, <Head>)' -ForEach @(
        @{ Project = 'build\projects\Test Apps FR'; Event = 'pull_request'; Head = 'aholstrup1-clean-database-gate-experiment'; Expected = $true }
        @{ Project = 'build/projects/Test Apps FR'; Event = 'pull_request'; Head = 'aholstrup1-clean-database-gate-experiment'; Expected = $true }
        @{ Project = 'build\projects\Apps FR'; Event = 'pull_request'; Head = 'aholstrup1-clean-database-gate-experiment'; Expected = $false }
        @{ Project = 'build\projects\Test Apps FR'; Event = 'push'; Head = 'aholstrup1-clean-database-gate-experiment'; Expected = $false }
        @{ Project = 'build\projects\Test Apps FR'; Event = 'pull_request'; Head = 'main'; Expected = $false }
    ) {
        $rules = (Get-Content "$PSScriptRoot\..\..\..\.github\Pull Request Build.settings.json" -Raw | ConvertFrom-Json).conditionalSettings
        $rule = $rules | Where-Object { $_.settings.PSObject.Properties.Name -contains 'initializeEmptyDatabaseBranch' }
        # ReadSettings.psm1 at AL-Go da51dc4 matches literal project strings with -like, without separator normalization.
        $matched = ($rule.projects | Where-Object { $Project -like $_ }) -and ($rule.triggers -contains $Event)
        $resolved = @{ testType = 'UnitTest' }
        if ($matched) { $resolved.initializeEmptyDatabaseBranch = $rule.settings.initializeEmptyDatabaseBranch }
        $env:settings = $resolved | ConvertTo-Json
        $env:GITHUB_EVENT_NAME = $Event
        $env:GITHUB_HEAD_REF = $Head
        Test-EmptyDatabaseExperiment | Should -Be $Expected
    }

    It 'composes a BOM-bearing initializer into a UTF-8 file without an embedded signature' {
        $script:unicodeText = "caf$([char]0xE9)"
        Mock Download-File {
            [System.IO.File]::WriteAllText($destinationFile, "# INPUT`nWrite-Output '$script:unicodeText'", [System.Text.UTF8Encoding]::new($true))
        }
        . $script:containerScript -parameters $script:parameters
        $path = $script:parameters.myScripts[3]
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $content.Contains([char]0xFEFF) | Should -BeFalse
        $content | Should -Match ([regex]::Escape($script:unicodeText))
        $content.IndexOf('RESTORE HEADERONLY') | Should -BeLessThan $content.IndexOf('# INPUT')
        # Windows PowerShell detects the leading BOM; execute only the harmless initializer tail.
        & ([scriptblock]::Create($content.Substring($content.IndexOf('# INPUT')))) | Should -Be $script:unicodeText
    }

    It 'fails instead of overwriting an existing startup hook' {
        $script:parameters.myScripts += @{ 'SetupDatabase.ps1' = 'Existing database hook' }
        { . $script:containerScript -parameters $script:parameters } | Should -Throw '*existing startup overrides*'
        Should -Invoke New-BcContainer -Times 0
    }

    It 'does not fall back when downloading the pin fails' {
        Mock Download-File { throw 'Download failed' }
        { . $script:containerScript -parameters $script:parameters } | Should -Throw 'Download failed'
        Should -Invoke New-BcContainer -Times 0
    }
}

Describe 'Artifact database collation' {
    BeforeEach {
        $script:originalFlag = $env:initializeEmptyDatabase
        $script:originalCollation = $env:databaseCollation
        $env:initializeEmptyDatabase = 'Y'
        $env:databaseCollation = $null
        $restartingInstance = $false
        $databasePath = Join-Path $TestDrive "country's database.bak"
        Set-Content -LiteralPath $databasePath -Value 'Not a real backup; SQL is mocked'
        $databaseServer = 'localhost'
        $databaseInstance = 'SQLEXPRESS'
        $script:headers = @([pscustomobject]@{ Position = 1; BackupType = 1; Collation = 'French_100_CI_AS' })
        Mock Invoke-Sqlcmd { $script:headers }
    }

    AfterEach {
        $env:initializeEmptyDatabase = $script:originalFlag
        $env:databaseCollation = $script:originalCollation
    }

    It 'uses the exact backup collation and escapes its path without restoring it' {
        . $script:collationScript
        $env:databaseCollation | Should -Be 'French_100_CI_AS'
        Should -Invoke Invoke-Sqlcmd -Times 1 -Exactly -ParameterFilter {
            $Query -eq "RESTORE HEADERONLY FROM DISK = N'$($databasePath.Replace("'", "''"))'" -and
            $ServerInstance -eq 'localhost\SQLEXPRESS' -and $QueryTimeout -eq 30 -and $ErrorAction -eq 'Stop'
        }
    }

    It 'rejects ambiguous or invalid metadata for <Case>' -ForEach @(
        @{ Case = 'no backup'; Headers = @() }
        @{ Case = 'multiple backups'; Headers = @(@{ Position = 1; BackupType = 1; Collation = 'X' }, @{ Position = 2; BackupType = 1; Collation = 'X' }) }
        @{ Case = 'differential backup'; Headers = @(@{ Position = 1; BackupType = 5; Collation = 'X' }) }
        @{ Case = 'missing collation'; Headers = @(@{ Position = 1; BackupType = 1; Collation = '' }) }
    ) {
        $script:headers = $Headers
        { . $script:collationScript } | Should -Throw '*expected one full database backup*'
        $env:databaseCollation | Should -BeNullOrEmpty
    }

    It 'rejects a conflicting explicit collation' {
        $env:databaseCollation = 'Latin1_General_100_CS_AS'
        { . $script:collationScript } | Should -Throw '*differs from the artifact*'
    }

    It 'fails when the backup is unavailable or SQL metadata cannot be read' {
        $databasePath = Join-Path $TestDrive 'missing.bak'
        { . $script:collationScript } | Should -Throw '*backup was not found*'
        Should -Invoke Invoke-Sqlcmd -Times 0
        Set-Content -LiteralPath $databasePath -Value 'Mock backup'
        Mock Invoke-Sqlcmd { throw 'SQL unavailable' }
        { . $script:collationScript } | Should -Throw 'SQL unavailable'
    }

    It 'does not reread metadata during a container restart' {
        $restartingInstance = $true
        . $script:collationScript
        Should -Invoke Invoke-Sqlcmd -Times 0
    }
}

Describe 'Permission bootstrap and fixture order' {
    BeforeEach {
        $script:originalInetRoot = $env:INETROOT
        $script:hadWriteLog = [bool](Get-Command Write-Log -ErrorAction SilentlyContinue)
        $script:events = [System.Collections.Generic.List[string]]::new()
        Mock Test-EmptyDatabaseExperiment { $true }
        Mock Get-BcContainerServerConfiguration { [pscustomobject]@{ ContainerName = 'test'; Multitenant = 'true' } }
        Mock Get-NAVServerConfiguration { 'false' }
        Mock Invoke-ScriptInBcContainer {
            $ServerInstance = 'BC'
            & $scriptblock
        }
        Mock Get-BcContainerAppInfo {
            @('System Application', 'Base Application') | ForEach-Object { [pscustomobject]@{ Name = $_; IsInstalled = $true } }
        }
        Mock Set-BcContainerServerConfiguration { $script:events.Add('permissions') }
        Mock Restart-BcContainer { $script:events.Add('restart') }
        Mock Wait-ForTenantReady { $script:events.Add('ready') }
    }

    AfterEach {
        $env:INETROOT = $script:originalInetRoot
        if (!$script:hadWriteLog -and (Test-Path function:global:Write-Log)) {
            Remove-Item function:global:Write-Log
        }
    }

    It 'enables extension permissions with a full restart after foundation installation' {
        Complete-EmptyDatabaseBootstrap -ContainerName 'test'
        $script:events | Should -Be @('permissions', 'restart', 'ready')
    }

    It 'does not transition again after permissions have already been enabled' {
        Set-StrictMode -Version 2.0
        Mock Get-NAVServerConfiguration { 'true' }
        Complete-EmptyDatabaseBootstrap -ContainerName 'test'
        Should -Invoke Restart-BcContainer -Times 0
        Should -Invoke Get-BcContainerServerConfiguration -Times 0
        Should -Invoke Get-NAVServerConfiguration -Times 1 -Exactly -ParameterFilter {
            $ServerInstance -eq 'BC' -and $KeyName -eq 'UsePermissionSetsFromExtensions' -and $ErrorAction -eq 'Stop'
        }
    }

    It 'rejects an absent or malformed explicit permission setting: <Value>' -ForEach @(
        @{ Value = $null }
        @{ Value = '' }
        @{ Value = [pscustomobject]@{ ContainerName = 'test'; Multitenant = 'true' } }
    ) {
        Set-StrictMode -Version 2.0
        $script:permissionResponse = $Value
        Mock Get-NAVServerConfiguration { $script:permissionResponse }
        { Complete-EmptyDatabaseBootstrap -ContainerName 'test' } | Should -Throw '*expected an explicit true or false*'
        Should -Invoke Set-BcContainerServerConfiguration -Times 0
        Should -Invoke Restart-BcContainer -Times 0
    }

    It 'fails before restart if the permission-bearing apps are missing' {
        Set-StrictMode -Version 2.0
        Mock Get-BcContainerAppInfo { @() }
        { Complete-EmptyDatabaseBootstrap -ContainerName 'test' } | Should -Throw '*before System Application and Base Application*'
        Should -Invoke Set-BcContainerServerConfiguration -Times 0
    }

    It 'leaves non-experimental containers untouched' {
        Mock Test-EmptyDatabaseExperiment { $false }
        Complete-EmptyDatabaseBootstrap -ContainerName 'test'
        Should -Invoke Get-BcContainerServerConfiguration -Times 0
    }

    It 'propagates restart failures before fixtures can run' {
        Mock Restart-BcContainer { throw 'Restart failed' }
        { Complete-EmptyDatabaseBootstrap -ContainerName 'test' } | Should -Throw 'Restart failed'
        Should -Invoke Wait-ForTenantReady -Times 0
    }

    It 'transitions after the <Function> install loop' -ForEach @(
        @{ Function = 'Install-AllApps' }
        @{ Function = 'Install-BaseAppsForDemoTool' }
    ) {
        Mock Import-Module {}
        Mock Get-BaseFolder { $TestDrive }
        Mock Get-ApplicationGroup { @{ ApplicationName = 'Base Application' } }
        Mock Get-BcContainerAppInfo {
            [pscustomobject]@{ Name = 'Base Application'; Version = '30.0'; IsPublished = $true; IsInstalled = $false }
        }
        Mock Install-BcContainerApp { $script:events.Add('install') }
        Mock Complete-EmptyDatabaseBootstrap { $script:events.Add('permissions') }
        & $Function -ContainerName 'test'
        $script:events | Should -Be @('install', 'permissions')
    }

    It 'uses the expected <Type> installation and company order (RU=<RU>, Experiment=<Experiment>)' -ForEach @(
        @{ Type = 'UnitTest'; RU = $false; Experiment = $true; Expected = 'base,permissions,company,CU2,all' }
        @{ Type = 'UnitTest'; RU = $false; Experiment = $false; Expected = 'all,permissions,company' }
        @{ Type = 'IntegrationTest'; RU = $false; Experiment = $true; Expected = 'all,permissions,company,setup' }
        @{ Type = 'Uncategorized'; RU = $false; Experiment = $true; Expected = 'all,permissions,company,demo' }
        @{ Type = 'Legacy'; RU = $false; Experiment = $true; Expected = 'base,permissions,additional,company,legacy,all' }
        @{ Type = 'UnitTest'; RU = $true; Experiment = $true; Expected = 'base,permissions,company,CU2,all' }
        @{ Type = 'UnitTest'; RU = $true; Experiment = $false; Expected = 'base,permissions,company,CU2,all' }
        @{ Type = 'IntegrationTest'; RU = $true; Experiment = $true; Expected = 'base,permissions,company,CU2,all,setup' }
        @{ Type = 'Uncategorized'; RU = $true; Experiment = $true; Expected = 'base,permissions,company,CU2,all,demo' }
        @{ Type = 'Legacy'; RU = $true; Experiment = $true; Expected = 'base,permissions,additional,company,legacy,all' }
    ) {
        $script:isRU = $RU
        $script:isExperiment = $Experiment
        Mock Test-IsRUProject { $script:isRU }
        Mock Test-EmptyDatabaseExperiment { $script:isExperiment }
        Mock Get-CountryCodeFromSettings { 'W1' }
        Mock Get-TestCompanyName { 'Test Company' }
        Mock Get-ALGoSetting { @('Standard', 'Evaluation') } -ParameterFilter { $Key -eq 'additionalDemoDataTypes' }
        Mock Install-AllApps { $script:events.Add('all'); if (!$script:events.Contains('permissions')) { $script:events.Add('permissions') } }
        Mock Install-BaseAppsForDemoTool { $script:events.Add('base'); $script:events.Add('permissions') }
        Mock New-TestCompany { $script:events.Add('company') }
        Mock Initialize-TestCompany { $script:events.Add('CU2') }
        Mock Invoke-AdditionalLegacyDemoData { $script:events.Add('additional') }
        Mock Invoke-LegacyDemoDataTool { $script:events.Add('legacy') }
        Mock Invoke-ContosoDemoToolWithRetry { $script:events.Add($(if ($SetupData) { 'setup' } else { 'demo' })) }
        Invoke-DemoDataGeneration -ContainerName 'test' -TestType $Type
        ($script:events -join ',') | Should -Be $Expected
    }
}
