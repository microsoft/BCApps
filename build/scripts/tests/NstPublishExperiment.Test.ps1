param([string]$ALGoSettingsModulePath, [string]$BcContainerHelperSourcePath, [string]$ALGoRunPipelinePath, [string]$SyncInventoryPath)

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\NstPublishExperiment.psm1') -Force
    $script:module = Get-Module NstPublishExperiment
    $script:hook = Join-Path $PSScriptRoot '..\PublishBcContainerApp.ps1'
    function global:Publish-BcContainerApp { param($appFile, $scope, $install, $upgrade, $sync) }
    function global:Copy-FileToBcContainer { param($containerName, $localPath, $containerPath) }
    function global:Invoke-ScriptInBcContainer { param($containerName, $usePwsh, $scriptblock, $argumentList) }
    function global:Remove-BcContainerSession { param($containerName) }
    function global:docker { param($command, $name, $format, $template) }
}

Describe 'AL-Go hook module scope in a fresh process' {
    It 'resolves its own settings dependency and BCH exports through both file-backed hooks' {
        $root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $code = @'
$ErrorActionPreference = 'Stop'
$PSModuleAutoLoadingPreference = 'None'
$root = '__ROOT__'
Import-Module Microsoft.PowerShell.Management, Microsoft.PowerShell.Utility
if (Get-Command Get-ALGoSetting -ErrorAction SilentlyContinue) { throw 'Settings helper leaked into fresh process.' }

# AL-Go calls BCH's exported pipeline, which invokes file-backed hook scriptblocks.
# Only external BCH/Docker operations are stubs; repository hooks/modules are real.
$caller = New-Module -Name BcContainerHelper -ScriptBlock {
    function Invoke-Hook {
        param($hook, $parameters)
        Invoke-Command -ScriptBlock $hook -ArgumentList $parameters
    }
    function Copy-FileToBcContainer { param($containerName, $localPath, $containerPath) throw 'Copy boundary reached' }
    function Remove-BcContainerSession { param($containerName) throw 'Session boundary reached' }
    function Invoke-ScriptInBcContainer { param($containerName, [bool]$usePwsh, $scriptblock, $argumentList) throw 'Remote boundary reached' }
    function Publish-BcContainerApp {
        param($appFile, $scope, $sync, $install, $upgrade)
        if (@($appFile).Count -or $scope -ne 'Global' -or -not $sync -or $install -or $upgrade) { throw 'Stock routing changed.' }
        'stock'
    }
    Export-ModuleMember -Function *
}
Import-Module $caller
$env:GITHUB_RUN_ID = ''
$hooks = @{}
foreach ($name in @('NewBcContainer', 'PublishBcContainerApp')) {
    $hooks[$name] = (Get-Command (Join-Path $root "build\projects\Test Apps W1\.AL-Go\$name.ps1")).ScriptBlock
}
foreach ($name in @('NewBcContainer', 'PublishBcContainerApp', 'NewBcContainer', 'PublishBcContainerApp')) {
    $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy"}'
    try {
        Invoke-Hook $hooks[$name] @{ ContainerName = 'offline'; appFile = @() }
        throw 'Missing runtime configuration was accepted.'
    } catch {
        if ($_.Exception.Message -notlike '*runner-staged absolute ZIP path*') { throw }
    }
    if (Get-Command Get-ALGoSetting -ErrorAction SilentlyContinue) { throw 'Module dependency leaked into global scope.' }
}
$experiment = Get-Module NstPublishExperiment -All | Select-Object -First 1
& $experiment {
    if ((Get-Command Get-ALGoSetting).ModuleName -ne 'EnlistmentHelperFunctions') { throw 'Wrong settings helper binding.' }
    foreach ($name in @('Copy-FileToBcContainer', 'Remove-BcContainerSession', 'Invoke-ScriptInBcContainer')) {
        if ((Get-Command $name).ModuleName -ne 'BcContainerHelper') { throw "Wrong BCH binding: $name" }
    }
}
$env:settings = '{"nstPublishExperiment":false}'
if ((Invoke-Hook $hooks.PublishBcContainerApp @{ appFile = @() }) -ne 'stock') { throw 'Disabled routing changed.' }
'Hook scope regression passed'
'@
        $code = $code.Replace('__ROOT__', $root.Replace("'", "''"))
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
        $output = & (Get-Process -Id $PID).Path -NoLogo -NoProfile -NonInteractive -EncodedCommand $encoded 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($output -join "`n")
        $output | Should -Contain 'Hook scope regression passed'
    }
}

Describe 'NST experiment routing and staging' {
    BeforeEach {
        $script:savedSettings = $env:settings
        $script:savedRun = $env:GITHUB_RUN_ID
        $script:savedEvent = $env:GITHUB_EVENT_NAME
        $script:savedRef = $env:GITHUB_REF
        $script:savedTemp = $env:RUNNER_TEMP
        $env:RUNNER_TEMP = $TestDrive
        & $script:module { $script:RuntimeDownloads = @{} }
        $env:GITHUB_RUN_ID = ''
        $env:settings = '{"nstPublishExperiment":false}'
        Mock Publish-BcContainerApp {}
    }
    AfterEach {
        $env:settings = $script:savedSettings
        $env:GITHUB_RUN_ID = $script:savedRun
        $env:GITHUB_EVENT_NAME = $script:savedEvent
        $env:GITHUB_REF = $script:savedRef
        $env:RUNNER_TEMP = $script:savedTemp
    }
    It 'preserves stock routing and all three exclusion sources' {
        $paths = @('Microsoft_Library - No Transactions_1.app', 'Microsoft_Prevent Metadata Updates Library_1.app',
            'Microsoft_Extra_1.app', 'Microsoft_Keep_1.app') | ForEach-Object {
            New-Item -Path (Join-Path $TestDrive $_) -ItemType File
        }
        & $script:hook -parameters @{ appFile = $paths.FullName } -AdditionalAppsNotToPublish Extra
        Should -Invoke Publish-BcContainerApp -Times 1 -Exactly -ParameterFilter {
            @($appFile).Count -eq 1 -and $appFile[0] -like '*Microsoft_Keep_1.app' -and
            $scope -eq 'Global' -and -not $install -and -not $upgrade -and $sync
        }
    }
    It 'routes a single file through the enabled hook without invoking stock publishing' {
        $path = (New-Item -Path (Join-Path $TestDrive 'one.app') -ItemType File).FullName
        Mock Get-NstPublishExperiment { @{ RuntimeZip = 'staged.zip' } }
        Mock Publish-NstExperimentApps {}
        & $script:hook -parameters @{ appFile = $path }
        Should -Invoke Publish-NstExperimentApps -Times 1 -ParameterFilter {
            $Parameters.appFile -eq $path -and $Parameters.sync -and -not $Parameters.install -and -not $Parameters.upgrade
        }
        Should -Invoke Publish-BcContainerApp -Times 0
    }
    It 'fails enabled configuration with no staged ZIP instead of falling back' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy"}'
        { Get-NstPublishExperiment } | Should -Throw '*runner-staged*'
    }
    It 'rejects compiler/non-test configurations' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":true,"doNotRunTests":false,"testType":"Legacy"}'
        { Get-NstPublishExperiment } | Should -Throw '*test-container*'
    }
    It 'rejects unpinned payload bytes before container creation' {
        $path = (New-Item -Path (Join-Path $TestDrive 'runtime.zip') -ItemType File).FullName
        $env:settings = @{ nstPublishExperiment = $true; useCompilerFolder = $false; doNotRunTests = $false; testType = 'Legacy'; nstPublishRuntimeZip = $path } | ConvertTo-Json
        { Get-NstPublishExperiment } | Should -Throw '*SHA256*'
    }
    It 'downloads once into job staging and verifies the hash again on reuse' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy","nstPublishRuntimeUrl":"https://example.test/runtime.zip"}'
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { Set-Content -LiteralPath $OutFile -Value 'test bytes' }
        Mock Get-FileHash -ModuleName NstPublishExperiment { @{ Hash = 'C534FDD9E0905B4B6A26D0B35DADFFB53243C3477C91C884B7A67431CD590E82' } }
        $first = Get-NstPublishExperiment
        $second = Get-NstPublishExperiment
        $first.RuntimeZip | Should -Be $second.RuntimeZip
        $first.RuntimeZip | Should -BeLike "$TestDrive*"
        Should -Invoke Invoke-WebRequest -ModuleName NstPublishExperiment -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://example.test/runtime.zip' -and $UseBasicParsing -and $ErrorAction -eq 'Stop'
        }
        Should -Invoke Get-FileHash -ModuleName NstPublishExperiment -Times 2 -Exactly
    }
    It 'propagates download failures without stock fallback' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy","nstPublishRuntimeUrl":"https://example.test/runtime.zip"}'
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { throw 'download failed' }
        { Get-NstPublishExperiment } | Should -Throw '*download failed*'
        Should -Invoke Publish-BcContainerApp -Times 0
    }
    It 'rejects downloaded bytes with the wrong SHA' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy","nstPublishRuntimeUrl":"https://example.test/runtime.zip"}'
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { Set-Content -LiteralPath $OutFile -Value 'wrong bytes' }
        { Get-NstPublishExperiment } | Should -Throw '*SHA256*'
    }
    It 'rejects PR execution even if settings explicitly enable it' {
        $env:settings = '{"nstPublishExperiment":true,"useCompilerFolder":false,"doNotRunTests":false,"testType":"Legacy"}'
        $env:GITHUB_RUN_ID = '123'
        $env:GITHUB_EVENT_NAME = 'pull_request'
        $env:GITHUB_REF = 'refs/heads/aholstrup1-parallel-publishing-ci-experiment'
        { Get-NstPublishExperiment } | Should -Throw '*manual CI*'
    }
    It 'fails closed when intended experiment jobs lose their activation setting' {
        $env:GITHUB_RUN_ID = '123'
        $env:GITHUB_EVENT_NAME = 'workflow_dispatch'
        $env:GITHUB_REF = 'refs/heads/aholstrup1-parallel-publishing-ci-experiment'
        foreach ($activation in @(@{}, @{ nstPublishExperiment = $false })) {
            $env:settings = (@{ testType = 'IntegrationTest'; doNotRunTests = $false; useCompilerFolder = $false } + $activation) | ConvertTo-Json
            { Get-NstPublishExperiment } | Should -Throw '*activation is missing*'
        }
    }
    It 'does not forward unsupported options or install' {
        { Publish-NstExperimentApps @{ scope = 'Global'; sync = $true; useDevEndpoint = $true } } | Should -Throw '*useDevEndpoint*'
        { Publish-NstExperimentApps @{ scope = 'Global'; sync = $true; install = $true } } | Should -Throw '*without installation*'
    }
    It 'stages every grouped input once and preserves boolean false/true through BCH CLIXML' {
        $paths = @('a.app', 'b.app') | ForEach-Object { (New-Item -Path (Join-Path $TestDrive $_) -ItemType File).FullName }
        & $script:module { $script:PreparedContainers['test'] = @{ Root = 'C:\run\my\test'; Identity = 'id|process' } }
        Mock docker -ModuleName NstPublishExperiment { $global:LASTEXITCODE = 0; 'id|process' }
        Mock Copy-FileToBcContainer -ModuleName NstPublishExperiment {}
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {
            # BCH's docker-exec argument serialization, with the actual hook argument list.
            $xml = [xml][Management.Automation.PSSerializer]::Serialize($argumentList)
            $roundtrip = [Management.Automation.PSSerializer]::Deserialize($xml.OuterXml)
            $roundtrip.Count | Should -Be 5
            $roundtrip[4].GetType().FullName | Should -Be 'System.Boolean'
            $roundtrip[4] | Should -Be $script:expectedSkip
            @($roundtrip[2] | ConvertFrom-Json).Count | Should -Be 2
            $usePwsh | Should -BeTrue
        }
        foreach ($skip in @($false, $true)) {
            $script:expectedSkip = $skip
            Publish-NstExperimentApps @{ containerName = 'test'; scope = 'Global'; sync = $true; appFile = $paths; skipVerification = $skip }
        }
        Should -Invoke Copy-FileToBcContainer -ModuleName NstPublishExperiment -Times 4 -Exactly
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 2 -Exactly
    }
    It 'does not publish an empty filtered batch' {
        & $script:module { $script:PreparedContainers['test'] = @{ Root = 'C:\run\my\test'; Identity = 'id|process' } }
        Mock docker -ModuleName NstPublishExperiment { $global:LASTEXITCODE = 0; 'id|process' }
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {}
        Publish-NstExperimentApps @{ containerName = 'test'; scope = 'Global'; sync = $true; appFile = @() }
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 0
    }
}

Describe 'NST overlay clean process boundary' {
    BeforeEach {
        $script:zip = (New-Item -Path (Join-Path $TestDrive 'runtime.zip') -ItemType File -Force).FullName
        $script:events = [Collections.Generic.List[string]]::new()
        Mock Get-FileHash -ModuleName NstPublishExperiment { @{ Hash = 'C534FDD9E0905B4B6A26D0B35DADFFB53243C3477C91C884B7A67431CD590E82' } }
        Mock Copy-FileToBcContainer -ModuleName NstPublishExperiment {
            $script:events.Add("copy:$([IO.Path]::GetFileName($containerPath))")
            if ($containerPath -like '*apply-overlay.ps1') {
                (Get-Content -LiteralPath $localPath -Raw) | Should -Match 'param\(\[string\]\$root, \[string\]\$expectedHash\)'
                $script:generatedScript = $localPath
            }
        }
        Mock Remove-BcContainerSession -ModuleName NstPublishExperiment { $script:events.Add('close-session') }
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment { throw 'BCH bootstrap must not run the overlay' }
        Mock docker -ModuleName NstPublishExperiment {
            $global:LASTEXITCODE = 0
            if ($command -eq 'inspect') { return 'id|process' }
            $command | Should -Be 'exec'
            $name | Should -Be 'test'
            $format | Should -Be 'pwsh'
            $args | Should -Contain '-NoLogo'
            $args | Should -Contain '-NoProfile'
            $args | Should -Contain '-NonInteractive'
            $args | Should -Contain '-File'
            $args | Should -Not -Contain '-ExecutionPolicy'
            $script:events.Add('clean-process')
        }
        & $script:module { $script:PreparedContainers.Remove('test') }
    }
    It 'stages before closing the cached session, then uses a policy-enforced clean process' {
        Initialize-NstPublishExperiment -ContainerName test -RuntimeZip $script:zip
        ($script:events -join ',') | Should -Be 'copy:runtime.zip,copy:apply-overlay.ps1,close-session,clean-process'
        Test-Path -LiteralPath $script:generatedScript | Should -BeFalse
        & $script:module { $script:PreparedContainers.ContainsKey('test') } | Should -BeTrue
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 0
    }
    It 'propagates the clean process exit code without recording a prepared container' {
        Mock docker -ModuleName NstPublishExperiment {
            if ($command -eq 'inspect') { $global:LASTEXITCODE = 0; return 'id|process' }
            $global:LASTEXITCODE = 1
        }
        { Initialize-NstPublishExperiment -ContainerName test -RuntimeZip $script:zip } | Should -Throw '*overlay process failed*'
        & $script:module { $script:PreparedContainers.ContainsKey('test') } | Should -BeFalse
    }
}

Describe 'Pinned pipeline publisher and copy-output contract' -Skip:(-not ($ALGoSettingsModulePath -and $BcContainerHelperSourcePath -and $ALGoRunPipelinePath)) {
    BeforeAll {
        Import-Module $ALGoSettingsModulePath -Force
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $script:publishHook = (Get-Command (Join-Path $script:repoRoot 'build\projects\Test Apps W1\.AL-Go\PublishBcContainerApp.ps1')).ScriptBlock
        (Get-Content (Join-Path $BcContainerHelperSourcePath 'Version.txt') -Raw).Trim() | Should -Be '6.1.21-preview3101776'
        $pipeline = [Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $BcContainerHelperSourcePath 'AppHandling\Run-AlPipeline.ps1'), [ref]$null, [ref]$null)
        $blocks = @($pipeline.FindAll({
            param($node)
            $node -is [Management.Automation.Language.IfStatementAst] -and
                $node.Clauses[0].Item1.Extent.Text -eq '$tmpAppFiles' -and
                $node.Extent.Text.Contains('Invoke-Command -ScriptBlock $PublishBcContainerApp')
        }, $true))
        $blocks.Count | Should -Be 3
        $script:phaseBlocks = @($blocks | ForEach-Object { [scriptblock]::Create($_.Extent.Text) })
        $action = [Management.Automation.Language.Parser]::ParseFile($ALGoRunPipelinePath, [ref]$null, [ref]$null)
        $call = $action.Find({
            param($node)
            $node -is [Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Run-AlPipeline'
        }, $true)
        $dependencySwitch = @($call.CommandElements | Where-Object {
            $_ -is [Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'generateDependencyArtifact'
        })
        $dependencySwitch.Count | Should -Be 1
        $dependencySwitch[0].Argument | Should -BeNullOrEmpty
        $script:generateDependencies = $true
        $publisher = [Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $BcContainerHelperSourcePath 'AppHandling\Publish-NavContainerApp.ps1'), [ref]$null, [ref]$null)
        $copy = $publisher.Find({
            param($node)
            $node -is [Management.Automation.Language.IfStatementAst] -and
                $node.Clauses[0].Item1.Extent.Text -eq '$copyInstalledAppsToFolder'
        }, $true)
        $script:stockCopy = [scriptblock]::Create($copy.Extent.Text)

        function Invoke-PinnedPublication {
            param([int]$Phase, [string[]]$Files, [string]$TemporaryFolder, [string]$DependenciesFolder)
            $tmpAppFiles = $Files
            $tmpAppFolder = $TemporaryFolder
            $tenant = 'default'
            $credential = [pscredential]::new('bc-user', (ConvertTo-SecureString 'unused-test-value' -AsPlainText -Force))
            $installOnlyReferencedApps = $script:resolved.installOnlyReferencedApps
            $generateDependencyArtifact = $script:generateDependencies
            $testCountry = ''
            $bcAuthContext = $null
            $doNotPublishApps = $script:resolved.doNotPublishApps
            $useCompilerFolder = $script:resolved.useCompilerFolder
            function GetBuildContainer { 'test' }
            $PublishBcContainerApp = {
                param([hashtable]$parameters)
                $script:captured.Add($parameters.Clone())
                Invoke-Command -ScriptBlock $script:publishHook -ArgumentList $parameters
            }
            & $script:phaseBlocks[$Phase]
        }
    }
    BeforeEach {
        $script:savedEnvironment = @{}
        foreach ($name in @('settings', 'GITHUB_RUN_ID', 'GITHUB_EVENT_NAME', 'GITHUB_REF', 'RUNNER_TEMP')) {
            $script:savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        }
        $env:GITHUB_RUN_ID = '123'
        $env:GITHUB_EVENT_NAME = 'workflow_dispatch'
        $env:GITHUB_REF = 'refs/heads/aholstrup1-parallel-publishing-ci-experiment'
        $env:RUNNER_TEMP = $TestDrive
        $script:resolved = ReadSettings -baseFolder $script:repoRoot -repoName 'microsoft/BCApps' -project 'build\projects\Test Apps W1' `
            -buildMode IntegrationTests -workflowName ' CI/CD' -branchName 'aholstrup1-parallel-publishing-ci-experiment' `
            -trigger workflow_dispatch -orgSettingsVariableValue '' -repoSettingsVariableValue '' -environmentSettingsVariableValue ''
        $env:settings = $script:resolved | ConvertTo-Json -Depth 99 -Compress
        $script:captured = [Collections.Generic.List[hashtable]]::new()
        & $script:module {
            $script:RuntimeDownloads = @{}
            $script:PreparedContainers['test'] = @{ Root = 'C:\run\my\test'; Identity = 'id|process' }
        }
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { Set-Content -LiteralPath $OutFile -Value 'payload stub' }
        Mock Get-FileHash -ModuleName NstPublishExperiment {
            @{ Hash = 'C534FDD9E0905B4B6A26D0B35DADFFB53243C3477C91C884B7A67431CD590E82' }
        } -ParameterFilter { $LiteralPath -like '*runtime.zip' }
        Mock docker -ModuleName NstPublishExperiment { $global:LASTEXITCODE = 0; 'id|process' }
        Mock Copy-FileToBcContainer -ModuleName NstPublishExperiment {}
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {}
        Mock Publish-BcContainerApp { throw 'Stock publication must not run' }
        $caseFolder = (New-Item -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))) -ItemType Directory).FullName
        $script:inputFolder = (New-Item -Path (Join-Path $caseFolder 'input') -ItemType Directory).FullName
        $script:dependencies = Join-Path $caseFolder 'Dependencies'
        $script:kept = @('Microsoft_Parent_1.app', 'Microsoft_Child_1.app') | ForEach-Object {
            $path = Join-Path $script:inputFolder $_
            Set-Content -LiteralPath $path -Value "package bytes for $_"
            $path
        }
        $script:excluded = Join-Path $script:inputFolder 'Microsoft_Library - No Transactions_1.app'
        Set-Content -LiteralPath $script:excluded -Value 'excluded package'
    }
    AfterEach {
        foreach ($name in $script:savedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:savedEnvironment[$name])
        }
    }
    It 'executes both complete upstream dictionaries and matches BCH host copy bytes/names/overwrite timing' {
        $reference = Join-Path $TestDrive 'reference'
        $copyInstalledAppsToFolder = $reference
        foreach ($appFile in $script:kept) { & $script:stockCopy }
        $null = New-Item -Path $script:dependencies -ItemType Directory
        Set-Content -LiteralPath (Join-Path $script:dependencies 'Microsoft_Parent_1.app') -Value 'old output'
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {
            foreach ($file in $script:kept) {
                (Get-FileHash -LiteralPath (Join-Path $script:dependencies ([IO.Path]::GetFileName($file)))).Hash |
                    Should -Be (Get-FileHash -LiteralPath $file).Hash
            }
            Test-Path -LiteralPath (Join-Path $script:dependencies 'Microsoft_Library - No Transactions_1.app') | Should -BeFalse
        }
        Invoke-PinnedPublication -Phase 0 -Files ($script:kept + $script:excluded) -TemporaryFolder $script:inputFolder -DependenciesFolder $script:dependencies
        Test-Path -LiteralPath $script:inputFolder | Should -BeFalse
        foreach ($file in Get-ChildItem -LiteralPath $reference) {
            (Get-FileHash -LiteralPath (Join-Path $script:dependencies $file.Name)).Hash | Should -Be (Get-FileHash -LiteralPath $file.FullName).Hash
        }
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {}
        $testFile = Join-Path $TestDrive 'Microsoft_Test_1.app'
        Set-Content -LiteralPath $testFile -Value 'test bytes'
        Invoke-PinnedPublication -Phase 1 -Files $testFile -TemporaryFolder $TestDrive -DependenciesFolder $script:dependencies
        Test-Path -LiteralPath (Join-Path $script:dependencies 'Microsoft_Test_1.app') | Should -BeFalse
        $common = @('containerName', 'tenant', 'credential', 'appFile', 'skipVerification', 'sync', 'install', 'upgrade', 'ignoreIfAppExists')
        ($script:captured[0].Keys | Sort-Object) -join ',' | Should -Be (($common + 'CopyInstalledAppsToFolder' | Sort-Object) -join ',')
        ($script:captured[1].Keys | Sort-Object) -join ',' | Should -Be (($common | Sort-Object) -join ',')
        Should -Invoke Publish-BcContainerApp -Times 0
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 2 -Exactly
    }
    It 'creates dependency output before publication and preserves it when publication fails' {
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment { throw 'remote publication failed' }
        { Invoke-PinnedPublication -Phase 0 -Files $script:kept -TemporaryFolder $script:inputFolder -DependenciesFolder $script:dependencies } |
            Should -Throw '*remote publication failed*'
        foreach ($file in $script:kept) {
            (Get-FileHash -LiteralPath (Join-Path $script:dependencies ([IO.Path]::GetFileName($file)))).Hash | Should -Be (Get-FileHash -LiteralPath $file).Hash
        }
    }
    It 'does not create dependency output for a batch entirely excluded by the hook' {
        Invoke-PinnedPublication -Phase 0 -Files $script:excluded -TemporaryFolder $script:inputFolder -DependenciesFolder $script:dependencies
        Test-Path -LiteralPath $script:dependencies | Should -BeFalse
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 0
    }
    It 'propagates dependency output copy errors before remote publication' {
        Mock Copy-Item -ModuleName NstPublishExperiment { throw 'dependency output denied' } -ParameterFilter {
            $Destination -eq $script:dependencies
        }
        { Invoke-PinnedPublication -Phase 0 -Files $script:kept -TemporaryFolder $script:inputFolder -DependenciesFolder $script:dependencies } |
            Should -Throw '*dependency output denied*'
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 0
    }
}

Describe 'Pinned AL-Go settings through repository hooks' -Skip:(-not $ALGoSettingsModulePath) {
    BeforeAll {
        Import-Module $ALGoSettingsModulePath -Force
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $script:newHook = (Get-Command (Join-Path $script:repoRoot 'build\projects\Test Apps W1\.AL-Go\NewBcContainer.ps1')).ScriptBlock
        $script:publishHook = (Get-Command (Join-Path $script:repoRoot 'build\projects\Test Apps W1\.AL-Go\PublishBcContainerApp.ps1')).ScriptBlock
    }
    BeforeEach {
        $script:savedEnvironment = @{}
        foreach ($name in @('settings', 'GITHUB_RUN_ID', 'GITHUB_EVENT_NAME', 'GITHUB_REF', 'RUNNER_TEMP')) {
            $script:savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        }
        $env:GITHUB_RUN_ID = '123'
        $env:GITHUB_EVENT_NAME = 'workflow_dispatch'
        $env:GITHUB_REF = 'refs/heads/aholstrup1-parallel-publishing-ci-experiment'
        $env:RUNNER_TEMP = $TestDrive
        & $script:module { $script:RuntimeDownloads = @{} }
    }
    AfterEach {
        foreach ($name in $script:savedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:savedEnvironment[$name])
        }
    }
    It 'activates all actual matrix modes with either separator, but not compilation/main/PR jobs' {
        foreach ($project in @('build\projects\Test Apps W1', 'build/projects/Test Apps W1', 'build\projects\Apps W1')) {
            foreach ($mode in @('Default', 'IntegrationTests', 'UncategorizedTests', 'LegacyTestsBucket1', 'LegacyTestsBucket2')) {
                foreach ($context in @(@{ Branch = 'aholstrup1-parallel-publishing-ci-experiment'; Trigger = 'workflow_dispatch' },
                    @{ Branch = 'main'; Trigger = 'workflow_dispatch' }, @{ Branch = 'main'; Trigger = 'pull_request' })) {
                    $resolved = ReadSettings -baseFolder $script:repoRoot -repoName 'microsoft/BCApps' -project $project `
                        -buildMode $mode -workflowName ' CI/CD' -branchName $context.Branch -trigger $context.Trigger `
                        -orgSettingsVariableValue '' -repoSettingsVariableValue '' -environmentSettingsVariableValue ''
                    $expected = $project -like '*Test Apps*' -and $context.Branch -ne 'main'
                    [bool]$resolved.nstPublishExperiment | Should -Be $expected -Because "$project / $mode / $($context.Branch)"
                }
            }
        }
    }
    It 'passes real Windows-path settings to both hooks and selects folder publishing for separate batches' {
        $resolved = ReadSettings -baseFolder $script:repoRoot -repoName 'microsoft/BCApps' -project 'build\projects\Test Apps W1' `
            -buildMode IntegrationTests -workflowName ' CI/CD' -branchName 'aholstrup1-parallel-publishing-ci-experiment' `
            -trigger workflow_dispatch -orgSettingsVariableValue '' -repoSettingsVariableValue '' -environmentSettingsVariableValue ''
        $env:settings = $resolved | ConvertTo-Json -Depth 99 -Compress
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { throw 'Approved payload download boundary' }
        foreach ($hook in @($script:newHook, $script:publishHook)) {
            { Invoke-Command -ScriptBlock $hook -ArgumentList @{ ContainerName = 'test'; appFile = @() } } | Should -Throw '*Approved payload download boundary*'
        }
        Should -Invoke Invoke-WebRequest -ModuleName NstPublishExperiment -Times 2 -Exactly -ParameterFilter {
            $Uri -eq 'https://github.com/aholstrup1/BCApps/releases/download/nst-parallel-publish-59099-experiment-1/nst-publish-runtime-only-59099.zip'
        }
        Mock Invoke-WebRequest -ModuleName NstPublishExperiment { Set-Content -LiteralPath $OutFile -Value 'external payload stub' }
        Mock Get-FileHash -ModuleName NstPublishExperiment { @{ Hash = 'C534FDD9E0905B4B6A26D0B35DADFFB53243C3477C91C884B7A67431CD590E82' } }
        Mock docker -ModuleName NstPublishExperiment { $global:LASTEXITCODE = 0; 'id|process' }
        Mock Copy-FileToBcContainer -ModuleName NstPublishExperiment {}
        Mock Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment {}
        Mock Publish-BcContainerApp { throw 'Stock publisher must not run' }
        & $script:module { $script:PreparedContainers['test'] = @{ Root = 'C:\run\my\test'; Identity = 'id|process' } }
        foreach ($phase in @('production', 'tests')) {
            $files = 1..2 | ForEach-Object { (New-Item -Path (Join-Path $TestDrive "$phase-$_.app") -ItemType File).FullName }
            Invoke-Command -ScriptBlock $script:publishHook -ArgumentList @{ containerName = 'test'; appFile = $files; skipVerification = $true }
        }
        Should -Invoke Publish-BcContainerApp -Times 0
        Should -Invoke Invoke-ScriptInBcContainer -ModuleName NstPublishExperiment -Times 2 -Exactly -ParameterFilter {
            @($argumentList[2] | ConvertFrom-Json).Count -eq 2 -and $scriptblock.ToString().Contains('-ThrottleLimit 4')
        }
    }
}

Describe 'NST remote batch contract' {
    BeforeAll {
        New-Module -Name Microsoft.BusinessCentral.Apps.Management -ScriptBlock {
            function Publish-NAVApp { [CmdletBinding()]param($ServerInstance, $Path, $ThrottleLimit, [switch]$UseDefaultCredentials, [switch]$SkipVerification, [switch]$PassThru) }
            function Get-NAVAppInfo { [CmdletBinding()]param($ServerInstance, $Path, $Tenant, [switch]$TenantSpecificProperties, [switch]$UseDefaultCredentials) }
            function Sync-NAVApp { [CmdletBinding()]param($ServerInstance, $Tenant, $AppId, $Name, $Publisher, $Version, $Mode, [switch]$Force, [switch]$UseDefaultCredentials) }
        } | Import-Module -Force
        New-Module -Name Microsoft.BusinessCentral.Management -ScriptBlock {
            function Sync-NAVTenant { [CmdletBinding()]param($ServerInstance, $Tenant, [switch]$Force, [switch]$UseDefaultCredentials) }
        } | Import-Module -Force
        $script:remote = [scriptblock]::Create((& $script:module { $script:PublishBatch }).ToString())
        if ($SyncInventoryPath) { $script:inventories = Get-Content -LiteralPath $SyncInventoryPath -Raw | ConvertFrom-Json }
    }
    BeforeEach {
        $script:events = [Collections.Generic.List[string]]::new()
        $script:apps = @(
            [pscustomobject]@{ AppId = 'child'; Name = 'Child'; Publisher = 'Microsoft'; Version = '1.0.0.0'; Scope = 'Global'; SyncState = 'NotSynced'; Dependencies = @([pscustomobject]@{ AppId = 'parent'; Name = 'Parent'; MinVersion = '1.0.0.0' }) },
            [pscustomobject]@{ AppId = 'parent'; Name = 'Parent'; Publisher = 'Microsoft'; Version = '1.0.0.0'; Scope = 'Global'; SyncState = 'NotSynced'; Dependencies = @() }
        )
        $script:catalogApps = $script:apps
        $script:existing = @()
        $script:published = $false
        $script:inputJson = '[{"Name":"0.app","Source":"child.app","SHA256":"hash"},{"Name":"1.app","Source":"parent.app","SHA256":"hash"}]'
        Mock Import-Module {}
        Mock Get-Command { @{ CommandType = 'Function'; Parameters = @{ ThrottleLimit = $null } } } -ParameterFilter {
            $Name -eq 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp'
        }
        Mock Get-Item { [pscustomobject]@{ FullName = 'C:\fake\Service' } }
        Mock Get-Content {
            if ($LiteralPath -like '*manifest.json') { '{"payloadFiles":[{"path":"Service/api.dll","sha256":"hash"}]}' }
            else { '<appSettings><add key="ServerInstance" value="BC" /></appSettings>' }
        }
        Mock Get-FileHash { @{ Hash = 'hash' } }
        Mock Get-ChildItem { @('0.app', '1.app') }
        Mock 'Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo' {
            if ($Path) {
                if ($Path -like '*0.app') { $script:apps[0] } else { $script:apps[1] }
            } elseif ($script:published) { $script:catalogApps; $script:existing } else { $script:existing }
        }
        Mock 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' {
            $script:events.Add('publish')
            $script:published = $true
            @([pscustomobject]@{ status = 'Succeeded' }, [pscustomobject]@{ status = 'Succeeded' })
        }
        Mock 'Microsoft.BusinessCentral.Management\Sync-NAVTenant' { $script:events.Add('tenant') }
        Mock 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' { $script:events.Add($Name) }
    }
    It 'publishes a folder once with Windows auth then syncs dependency-first without installing' {
        & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'tenant1' $true
        ($script:events -join ',') | Should -Be 'publish,tenant,Parent,tenant,Child'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' -Times 1 -Exactly -ParameterFilter {
            $Path -eq 'C:\batch' -and $ThrottleLimit -eq 4 -and $UseDefaultCredentials -and $SkipVerification -and $PassThru
        }
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 2 -Exactly -ParameterFilter {
            $UseDefaultCredentials -and $Tenant -eq 'tenant1' -and $Mode -eq 'Add'
        }
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo' -Times 1 -Exactly -ParameterFilter {
            $TenantSpecificProperties -and $Tenant -eq 'tenant1' -and $UseDefaultCredentials
        }
    }
    It 'orders catalog-only Application dependencies instead of the incomplete local-file graph' {
        $script:apps[0].Name = 'A consumer'
        $script:apps[0].Dependencies = @()
        $script:apps[1].Name = 'Application'
        $script:catalogApps = $script:apps | ConvertTo-Json -Depth 8 | ConvertFrom-Json
        $script:catalogApps[0].Dependencies = @([pscustomobject]@{
            AppId = '00000000-0000-0000-0000-000000000000'; Name = 'Application'; Publisher = 'Microsoft'; MinVersion = '1.0.0.0'
        })
        & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'tenant1' $true
        ($script:events -join ',') | Should -Be 'publish,tenant,Application,tenant,A consumer'
    }
    It 'rejects unsynchronized dependencies from an earlier batch without trying to install them' {
        $script:existing = @([pscustomobject]@{
            AppId = 'application'; Name = 'Application'; Publisher = 'Microsoft'; Version = '1.0.0.0'; Scope = 'Global'; SyncState = 'NotSynced'
        })
        $script:catalogApps[0].Dependencies = @([pscustomobject]@{
            AppId = 'application'; Name = 'Application'; Publisher = 'Microsoft'; MinVersion = '1.0.0.0'
        })
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*outside this batch is not synchronized*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 0
    }
    It 'rejects catalog version drift before synchronization' {
        $script:catalogApps = $script:apps | ConvertTo-Json -Depth 8 | ConvertFrom-Json
        $script:catalogApps[1].Version = '2.0.0.0'
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*catalog entry* mismatched*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 0
    }
    It 'propagates publication failures and never syncs or falls back' {
        Mock 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' { throw 'publish failed' }
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*publish failed*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 0
    }
    It 'rejects a legacy binary cmdlet instead of silently publishing serially' {
        Mock Get-Command { @{ CommandType = 'Cmdlet'; Parameters = @{} } } -ParameterFilter {
            $Name -eq 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp'
        }
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*function was not loaded*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' -Times 0
    }
    It 'rejects partial success before serial sync' {
        Mock 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' { [pscustomobject]@{ status = 'Failed' } }
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*every input*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 0
    }
    It 'rejects duplicates instead of allowing BCH dependency sorting to discard differing bytes' {
        $script:apps[1] = $script:apps[0]
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*Duplicate/competing*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' -Times 0
    }
    It 'rejects already-published packages even when version numbers match' {
        $script:published = $true
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*already published*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' -Times 0
    }
    It 'propagates sync failures without installing or publishing again' {
        Mock 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' { throw 'sync failed' }
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*sync failed*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' -Times 1 -Exactly
    }
    It 'fails diagnostically on an unresolved dependency' {
        $script:apps[0].Dependencies[0].AppId = 'missing'
        { & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $false } | Should -Throw '*Missing, ambiguous*'
        Should -Invoke 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' -Times 0
    }
    It 'respects every independent manifest edge across actual production/test inventories' -Skip:(-not $SyncInventoryPath) {
        Mock 'Microsoft.BusinessCentral.Management\Sync-NAVTenant' {}
        foreach ($inventory in $script:inventories) {
            $script:existing = @()
            $script:syncedIds = @{}
            foreach ($phase in $inventory.Phases) {
                $script:published = $false
                $script:apps = @($phase.LocalApps)
                $script:catalogApps = @($phase.CatalogApps)
                $script:expectedEdges = $phase.Edges
                $script:events.Clear()
                $script:inputJson = $phase.Inputs | ConvertTo-Json -Depth 5 -Compress
                Mock Get-ChildItem { $script:apps | ForEach-Object { $_.FileName } }
                Mock Get-FileHash { @{ Hash = 'hash' } }
                Mock 'Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo' {
                    if ($Path) { $script:apps | Where-Object FileName -eq ([IO.Path]::GetFileName($Path)) }
                    elseif ($script:published) { $script:catalogApps; $script:existing } else { $script:existing }
                }
                Mock 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp' {
                    $script:published = $true
                    $script:apps | ForEach-Object { [pscustomobject]@{ status = 'Succeeded' } }
                }
                Mock 'Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp' {
                    foreach ($edge in @($script:expectedEdges | Where-Object AppId -eq "$AppId")) {
                        $script:syncedIds.ContainsKey($edge.DependencyId) | Should -BeTrue -Because "$Name depends on $($edge.DependencyId)"
                    }
                    $script:syncedIds["$AppId"] = $true
                    $script:events.Add("$AppId")
                }
                & $script:remote 'C:\root' 'C:\batch' $script:inputJson 'default' $true
                $script:events.Count | Should -Be $phase.LocalApps.Count
                foreach ($app in $script:catalogApps) { $app.SyncState = 'Synced' }
                $script:existing += $script:catalogApps
            }
        }
    }
}

Describe 'NST service file-release gate' {
    BeforeAll {
        $overlay = & $script:module { $script:ApplyOverlay }
        $waitFunction = $overlay.Ast.Find({
            param($node)
            $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Wait-NstFilesReleased'
        }, $true)
        . ([scriptblock]::Create($waitFunction.Extent.Text))
    }
    BeforeEach {
        $script:target = (New-Item -Path (Join-Path $TestDrive 'api.dll') -ItemType File -Force).FullName
        Mock Get-Process { $null }
    }
    It 'requires process exit even if service status already says Stopped' {
        Mock Get-Process { @{ Path = 'NST.exe' } }
        { Wait-NstFilesReleased -ServiceProcessId 42 -ExpectedExe NST.exe -Paths $script:target -TimeoutSeconds 0 } | Should -Throw '*not released*'
    }
    It 'waits for actual exclusive file access after process exit' {
        $stream = [IO.File]::Open($script:target, 'Open', 'Read', 'None')
        try {
            { Wait-NstFilesReleased -ServiceProcessId 42 -ExpectedExe NST.exe -Paths $script:target -TimeoutSeconds 0 } | Should -Throw '*not released*'
        } finally { $stream.Dispose() }
        { Wait-NstFilesReleased -ServiceProcessId 42 -ExpectedExe NST.exe -Paths $script:target -TimeoutSeconds 0 } | Should -Not -Throw
    }
    It 'rejects PID reuse rather than killing an unrelated process' {
        Mock Get-Process { @{ Path = 'another.exe' } }
        { Wait-NstFilesReleased -ServiceProcessId 42 -ExpectedExe NST.exe -Paths $script:target -TimeoutSeconds 0 } | Should -Throw '*PID was reused*'
    }
    It 'rejects an image-mapped DLL that allows exclusive reads but cannot be overwritten' {
        $dll = Join-Path $TestDrive 'OwnedOverlayProbe.dll'
        Add-Type -TypeDefinition 'public class OwnedOverlayProbe { public static int Value => 1; }' -OutputAssembly $dll
        $code = $waitFunction.Extent.Text + @'

function Get-Process { param($Id, $ErrorAction) $null }
$path = '__DLL__'
$null = [Reflection.Assembly]::LoadFrom($path)
$read = [IO.File]::Open($path, 'Open', 'Read', 'None')
$read.Dispose()
try {
    Wait-NstFilesReleased -ServiceProcessId 42 -ExpectedExe NST.exe -Paths $path -TimeoutSeconds 0
    throw 'Gate incorrectly accepted an image-mapped DLL.'
} catch {
    if ($_.Exception.Message -notlike '*not released*') { throw }
}
'image lock rejected'
'@
        $code = $code.Replace('__DLL__', $dll.Replace("'", "''"))
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
        $output = & ([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) -NoProfile -NonInteractive -EncodedCommand $encoded 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($output -join "`n")
        $output | Should -Contain 'image lock rejected'
        $write = [IO.File]::Open($dll, 'Open', 'ReadWrite', 'None')
        $write.Dispose()
    }
}

AfterAll {
    Remove-Module Microsoft.BusinessCentral.Apps.Management, Microsoft.BusinessCentral.Management -ErrorAction SilentlyContinue
    Remove-Item Function:\Publish-BcContainerApp, Function:\Copy-FileToBcContainer, Function:\Invoke-ScriptInBcContainer, Function:\Remove-BcContainerSession, Function:\docker
}
