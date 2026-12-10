Import-Module (Join-Path $PSScriptRoot 'EnlistmentHelperFunctions.psm1') -ErrorAction Stop

$script:RuntimeSha256 = 'C534FDD9E0905B4B6A26D0B35DADFFB53243C3477C91C884B7A67431CD590E82'
$script:PreparedContainers = @{}
$script:RuntimeDownloads = @{}

function Get-NstPublishExperiment {
    <# .SYNOPSIS
    Validates opt-in test settings and stages the pinned payload before container creation.
    #>
    $enabled = Get-ALGoSetting -Key 'nstPublishExperiment'
    $testType = Get-ALGoSetting -Key 'testType'
    $experimentJob = $env:GITHUB_RUN_ID -and $env:GITHUB_EVENT_NAME -eq 'workflow_dispatch' -and
        $env:GITHUB_REF -eq 'refs/heads/aholstrup1-parallel-publishing-ci-experiment' -and
        $testType -in @('UnitTest', 'IntegrationTest', 'Uncategorized', 'Legacy')
    if ($experimentJob -and ($enabled -isnot [bool] -or -not $enabled)) {
        throw 'NST experiment activation is missing for this test job. Check AL-Go project-path conditions; refusing stock publication.'
    }
    if ($null -eq $enabled -or $enabled -ceq $false) { return }
    if ($enabled -isnot [bool] -or -not $enabled) { throw 'nstPublishExperiment must be a JSON boolean.' }
    if ((Get-ALGoSetting -Key 'useCompilerFolder') -ne $false -or
        (Get-ALGoSetting -Key 'doNotRunTests') -ne $false -or
        $testType -notin @('UnitTest', 'IntegrationTest', 'Uncategorized', 'Legacy')) {
        throw 'NST publication is restricted to test-container projects.'
    }
    if ($env:GITHUB_RUN_ID -and ($env:GITHUB_EVENT_NAME -ne 'workflow_dispatch' -or
        $env:GITHUB_REF -ne 'refs/heads/aholstrup1-parallel-publishing-ci-experiment')) {
        throw 'NST publication is restricted to manual CI on the experiment branch.'
    }
    $path = Get-ALGoSetting -Key 'nstPublishRuntimeZip'
    $url = Get-ALGoSetting -Key 'nstPublishRuntimeUrl'
    if (-not $path -and $url) {
        if ($url -notmatch '^https://') { throw 'nstPublishRuntimeUrl must use HTTPS.' }
        if ($script:RuntimeDownloads.ContainsKey($url)) {
            $path = $script:RuntimeDownloads[$url]
        } else {
            $temp = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
            $folder = Join-Path $temp "bcapps-nst-publish-$([guid]::NewGuid().ToString('N'))"
            $null = New-Item -Path $folder -ItemType Directory -ErrorAction Stop
            $path = Join-Path $folder 'runtime.zip'
            Write-Host "Downloading NST experiment runtime: $url"
            Invoke-WebRequest -Uri $url -OutFile $path -UseBasicParsing -ErrorAction Stop
        }
    }
    if (-not $path -or -not [IO.Path]::IsPathRooted($path) -or -not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw 'Set AL-Go nstPublishRuntimeZip to a runner-staged absolute ZIP path, or configure nstPublishRuntimeUrl. No stock fallback is performed.'
    }
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $script:RuntimeSha256) {
        throw 'NST runtime ZIP SHA256 differs from the pinned runtime-only 59099 payload.'
    }
    if ($url) { $script:RuntimeDownloads[$url] = $path }
    Write-Host "NST experiment selected: testType=$testType payload=$script:RuntimeSha256"
    [pscustomobject]@{ RuntimeZip = $path }
}

function Initialize-NstPublishExperiment {
    <# .SYNOPSIS
    Applies the matched runtime overlay only to this job's newly cleaned test container.
    #>
    param([Parameter(Mandatory)][string]$ContainerName, [Parameter(Mandatory)][string]$RuntimeZip)
    $ErrorActionPreference = 'Stop'
    $watch = [Diagnostics.Stopwatch]::StartNew()
    if ((Get-FileHash -LiteralPath $RuntimeZip).Hash -ne $script:RuntimeSha256) { throw 'NST runtime ZIP changed.' }
    $identity = docker inspect $ContainerName --format '{{.Id}}|{{.HostConfig.Isolation}}'
    if ($LASTEXITCODE -ne 0) { throw "Cannot inspect experiment container $ContainerName." }
    $root = "C:\run\my\nst-publish-$([guid]::NewGuid().ToString('N'))"
    Copy-FileToBcContainer -containerName $ContainerName -localPath $RuntimeZip -containerPath "$root\runtime.zip"
    $overlayScript = New-TemporaryFile
    try {
        [IO.File]::WriteAllText($overlayScript.FullName, $script:ApplyOverlay.ToString())
        Copy-FileToBcContainer -containerName $ContainerName -localPath $overlayScript.FullName -containerPath "$root\apply-overlay.ps1"
    } finally {
        Remove-Item -LiteralPath $overlayScript.FullName -ErrorAction Stop
    }
    Remove-BcContainerSession -containerName $ContainerName
    # Both BCH transports bootstrap BC admin modules. Replacement must run before any such imports.
    docker exec $ContainerName pwsh -NoLogo -NoProfile -NonInteractive -File "$root\apply-overlay.ps1" `
        -root $root -expectedHash $script:RuntimeSha256
    if ($LASTEXITCODE -ne 0) { throw "NST overlay process failed in container $ContainerName (exit $LASTEXITCODE). No publication attempted." }
    $script:PreparedContainers[$ContainerName] = @{ Root = $root; Identity = "$identity" }
    Write-Host "NST experiment ready: container=$ContainerName identity=$identity payload=$script:RuntimeSha256 overlaySeconds=$($watch.Elapsed.TotalSeconds) throttle=4"
}

$script:ApplyOverlay = {
    param([string]$root, [string]$expectedHash)
    $ErrorActionPreference = 'Stop'
    Set-StrictMode -Version Latest
    function Wait-NstFilesReleased {
        param([int]$ServiceProcessId, [string]$ExpectedExe, [string[]]$Paths, [int]$TimeoutSeconds = 120)
        $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
        do {
            $process = Get-Process -Id $ServiceProcessId -ErrorAction SilentlyContinue
            if ($process -and $process.Path -ne $ExpectedExe) { throw 'Captured NST PID was reused; refusing replacement.' }
            $released = -not $process
            if ($released) {
                foreach ($path in $Paths) {
                    try {
                        $stream = [IO.File]::Open($path, 'Open', 'ReadWrite', 'None')
                        $stream.Dispose()
                    } catch [IO.IOException] { $released = $false }
                }
            }
            if ($released) { return }
            if ([datetime]::UtcNow -ge $deadline) { throw "NST PID $ServiceProcessId/files not released after ${TimeoutSeconds}s; no files copied or processes killed." }
            Start-Sleep -Milliseconds 250
        } while ($true)
    }
    if ((Get-FileHash -LiteralPath "$root\runtime.zip").Hash -ne $expectedHash) { throw 'Staged runtime ZIP hash mismatch.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead("$root\runtime.zip")
    try {
        $expectedEntries = @('manifest.json', 'Service/Microsoft.Dynamics.Nav.Service.ManagementApi.dll',
            'Service/Admin/ManagementScript/Apps/Public/Publish-NAVApp.ps1')
        if ($archive.Entries.Count -ne 3 -or @(Compare-Object $expectedEntries @($archive.Entries.FullName)).Count) {
            throw 'Expected exactly the manifest, Management API DLL and REST publication script.'
        }
    } finally { $archive.Dispose() }
    Expand-Archive -LiteralPath "$root\runtime.zip" -DestinationPath "$root\overlay"
    $manifest = Get-Content -Raw -LiteralPath "$root\overlay\manifest.json" | ConvertFrom-Json
    if ($manifest.schemaVersion -ne 1 -or $manifest.packageKind -ne 'runtime-only-overlay' -or
        $manifest.targetPlatformVersion -ne '30.0.59099.0' -or
        $manifest.compatibility.requiredBaseFiles.Count -ne 44 -or $manifest.payloadFiles.Count -ne 2) {
        throw 'Unsupported runtime manifest; expected the pinned minimal 59099 overlay.'
    }
    $folders = @(Get-Item 'C:\Program Files\Microsoft Dynamics NAV\*\Service')
    if ($folders.Count -ne 1) { throw 'Expected exactly one NST service folder.' }
    $service = $folders[0].FullName
    $exe = Join-Path $service 'Microsoft.Dynamics.Nav.Server.exe'
    $apiPath = Join-Path $service 'Microsoft.Dynamics.Nav.Service.ManagementApi.dll'
    if (@([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { -not $_.IsDynamic -and $_.Location -eq $apiPath }).Count) {
        throw "Overlay process PID $PID already loaded the target API assembly; refusing replacement."
    }
    Write-Host "NST overlay bootstrap: PID=$PID; target API assembly is not loaded."
    if ((Get-Item -LiteralPath $exe).VersionInfo.FileVersion -ne $manifest.targetPlatformVersion) {
        throw 'Actual NST platform does not match 59099.'
    }
    foreach ($file in $manifest.compatibility.requiredBaseFiles) {
        if ((Get-FileHash -LiteralPath (Join-Path $service $file.path.Replace('/', '\'))).Hash -ne $file.sha256) {
            throw "Stock platform fingerprint mismatch: $($file.path)"
        }
    }
    foreach ($file in $manifest.payloadFiles) {
        if ((Get-FileHash -LiteralPath (Join-Path "$root\overlay" $file.path.Replace('/', '\'))).Hash -ne $file.sha256) {
            throw "Overlay payload fingerprint mismatch: $($file.path)"
        }
    }
    if ((Get-ExecutionPolicy) -eq 'AllSigned') { throw 'AllSigned blocks the experimental script; no policy was changed.' }
    [xml]$config = Get-Content -LiteralPath (Join-Path $service 'CustomSettings.config')
    $instance = ($config.appSettings.add | Where-Object key -eq 'ServerInstance').value
    $serviceName = "MicrosoftDynamicsNavServer`$$instance"
    $serviceInfo = Get-CimInstance Win32_Service | Where-Object Name -eq $serviceName
    $serviceProcessId = [int]$serviceInfo.ProcessId
    if ($serviceProcessId -eq 0 -or (Get-Process -Id $serviceProcessId).Path -ne $exe) {
        throw 'Cannot identify the exact running NST service process.'
    }
    $svc = Get-Service -Name $serviceName
    Stop-Service -InputObject $svc
    $svc.WaitForStatus('Stopped', [timespan]::FromMinutes(2))
    # Image mappings can allow exclusive reads while still denying overwrite.
    Write-Host "Waiting for NST PID $serviceProcessId and overlay file handles to release."
    Wait-NstFilesReleased -ServiceProcessId $serviceProcessId -ExpectedExe $exe `
        -Paths @($manifest.payloadFiles | ForEach-Object { Join-Path $service $_.path.Substring(8).Replace('/', '\') })
    foreach ($file in $manifest.payloadFiles) {
        $target = Join-Path $service $file.path.Substring(8).Replace('/', '\')
        Copy-Item -LiteralPath (Join-Path "$root\overlay" $file.path.Replace('/', '\')) -Destination $target -Force
        if ((Get-FileHash -LiteralPath $target).Hash -ne $file.sha256) { throw 'Deployed payload hash mismatch; NST not restarted.' }
    }
    Start-Service -InputObject $svc
    $svc.WaitForStatus('Running', [timespan]::FromMinutes(2))
    Import-Module (Join-Path $service 'Admin\Microsoft.BusinessCentral.Apps.Management.psd1') -Force
    $command = Get-Command 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp'
    if ($command.CommandType -ne 'Function' -or -not $command.Parameters.ContainsKey('ThrottleLimit')) {
        throw 'REST folder publication function was not loaded.'
    }
    $deadline = [datetime]::UtcNow.AddMinutes(3)
    do {
        try {
            $catalog = @(Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo -ServerInstance $instance -UseDefaultCredentials -ErrorAction Stop)
            break
        } catch {
            if ([datetime]::UtcNow -ge $deadline) { throw }
            Write-Host "Waiting for Windows-authenticated management REST readiness: $($_.Exception.Message)"
            Start-Sleep -Seconds 2
        }
    } while ($true)
    if ($catalog.Count) { throw 'Expected an empty catalog after BCApps cleanup; refusing an already-published/no-op experiment.' }
    Write-Host "NST overlay verified: platform=$($manifest.targetPlatformVersion) CPUs=$([Environment]::ProcessorCount) logicalCPUs=$((Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors) authentication=Windows-default"
}

function Publish-NstExperimentApps {
    <# .SYNOPSIS
    Stages one filtered AL-Go batch for folder publication and dependency-ordered serial sync.
    #>
    param([Parameter(Mandatory)][hashtable]$Parameters)
    $ErrorActionPreference = 'Stop'
    $allowed = @('containerName', 'appFile', 'tenant', 'credential', 'skipVerification', 'scope', 'install', 'upgrade', 'sync', 'ignoreIfAppExists', 'copyInstalledAppsToFolder')
    foreach ($key in $Parameters.Keys) {
        if ($key -notin $allowed) { throw "NST experiment does not support publisher parameter '$key'." }
    }
    if ($Parameters.scope -ne 'Global' -or $Parameters.install -or $Parameters.upgrade -or -not $Parameters.sync) {
        throw 'NST experiment requires Global publish + serial sync, without installation or upgrade.'
    }
    $containerName = $Parameters.containerName
    if (-not $script:PreparedContainers.ContainsKey($containerName)) { throw 'Container was not prepared by the NST experiment hook.' }
    $prepared = $script:PreparedContainers[$containerName]
    $identity = docker inspect $containerName --format '{{.Id}}|{{.HostConfig.Isolation}}'
    if ($LASTEXITCODE -ne 0 -or "$identity" -ne $prepared.Identity) { throw 'Experiment container identity changed.' }
    $files = @($Parameters.appFile | Where-Object { $_ })
    if (-not $files.Count) {
        Write-Host 'NST batch: inputPackages=0; nothing to publish or sync.'
        return
    }
    $batch = "$($prepared.Root)\batch-$([guid]::NewGuid().ToString('N'))"
    $inputs = @(for ($i = 0; $i -lt $files.Count; $i++) {
        $file = Get-Item -LiteralPath $files[$i]
        if ($file.PSIsContainer -or $file.Extension -ne '.app') { throw "Expected a local regular app file: $($files[$i])" }
        $name = '{0:D4}.app' -f $i
        $hash = (Get-FileHash -LiteralPath $file.FullName).Hash
        Write-Host "NST input: $($file.Name) sha256=$hash"
        if ($Parameters.copyInstalledAppsToFolder) {
            if (-not (Test-Path -LiteralPath $Parameters.copyInstalledAppsToFolder)) {
                New-Item -Path $Parameters.copyInstalledAppsToFolder -ItemType Directory | Out-Null
            }
            Write-Host "Copy $($file.FullName) to $($Parameters.copyInstalledAppsToFolder)"
            Copy-Item -LiteralPath $file.FullName -Destination $Parameters.copyInstalledAppsToFolder -Force
        }
        Copy-FileToBcContainer -containerName $containerName -localPath $file.FullName -containerPath "$batch\$name"
        [pscustomobject]@{ Name = $name; Source = $file.Name; SHA256 = $hash }
    })
    $tenant = if ($Parameters.tenant) { $Parameters.tenant } else { 'default' }
    $inputJson = ConvertTo-Json -InputObject $inputs -Compress
    Invoke-ScriptInBcContainer -containerName $containerName -usePwsh $true -scriptblock $script:PublishBatch `
        -argumentList $prepared.Root, $batch, $inputJson, $tenant, ([bool]$Parameters.skipVerification)
}

$script:PublishBatch = {
    param([string]$root, [string]$batch, [string]$inputJson, [string]$tenant, [bool]$skipVerification)
    $ErrorActionPreference = 'Stop'
    Set-StrictMode -Version Latest
    $folders = @(Get-Item 'C:\Program Files\Microsoft Dynamics NAV\*\Service')
    if ($folders.Count -ne 1) { throw 'Expected exactly one NST service folder.' }
    $service = $folders[0].FullName
    $manifest = Get-Content -Raw -LiteralPath "$root\overlay\manifest.json" | ConvertFrom-Json
    foreach ($file in $manifest.payloadFiles) {
        if ((Get-FileHash -LiteralPath (Join-Path $service $file.path.Substring(8).Replace('/', '\'))).Hash -ne $file.sha256) {
            throw "Deployed overlay changed: $($file.path)"
        }
    }
    [xml]$config = Get-Content -LiteralPath (Join-Path $service 'CustomSettings.config')
    $instance = ($config.appSettings.add | Where-Object key -eq 'ServerInstance').value
    Import-Module (Join-Path $service 'Admin\Microsoft.BusinessCentral.Management.psd1') -Force
    Import-Module (Join-Path $service 'Admin\Microsoft.BusinessCentral.Apps.Management.psd1') -Force
    $command = Get-Command 'Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp'
    if ($command.CommandType -ne 'Function' -or -not $command.Parameters.ContainsKey('ThrottleLimit')) { throw 'REST folder publication function was not loaded.' }
    $inputs = @($inputJson | ConvertFrom-Json)
    if (@(Get-ChildItem -LiteralPath $batch -File).Count -ne $inputs.Count) { throw 'Staged batch file count changed.' }
    $catalog = @(Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo -ServerInstance $instance -UseDefaultCredentials -ErrorAction Stop)
    $byId = @{}
    foreach ($inputFile in $inputs) {
        $path = Join-Path $batch $inputFile.Name
        if ((Get-FileHash -LiteralPath $path).Hash -ne $inputFile.SHA256) { throw "Staged package hash mismatch: $($inputFile.Source)" }
        $app = Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo -Path $path -ErrorAction Stop
        $id = "$($app.AppId)"
        if ($byId.ContainsKey($id)) { throw "Duplicate/competing input AppId $id ($($inputFile.Source)); no input was silently dropped." }
        if (@($catalog | Where-Object { "$($_.AppId)" -eq $id }).Count) {
            throw "Input AppId $id ($($inputFile.Source)) is already published; same-version bytes cannot be assumed identical. No retry/no-op publication."
        }
        $byId[$id] = $app
    }
    Write-Host "NST batch: inputPackages=$($inputs.Count) throttle=4 CPUs=$([Environment]::ProcessorCount) tenant=$tenant skipVerification=$skipVerification"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $outcomes = @(Microsoft.BusinessCentral.Apps.Management\Publish-NAVApp -ServerInstance $instance -Path $batch `
            -ThrottleLimit 4 -UseDefaultCredentials -SkipVerification:$skipVerification -PassThru -ErrorAction Stop)
        if ($outcomes.Count -ne $inputs.Count -or @($outcomes | Where-Object status -ne 'Succeeded').Count) {
            throw 'NST folder publication did not succeed for every input; serial sync will not run.'
        }
    } finally {
        Write-Host "NST batch: inputPackages=$($inputs.Count) publishSeconds=$($watch.Elapsed.TotalSeconds)"
    }
    $catalog = @(Microsoft.BusinessCentral.Apps.Management\Get-NAVAppInfo -ServerInstance $instance `
        -Tenant $tenant -TenantSpecificProperties -UseDefaultCredentials -ErrorAction Stop)
    foreach ($id in @($byId.Keys)) {
        $match = @($catalog | Where-Object { "$($_.AppId)" -eq $id })
        if ($match.Count -ne 1 -or [version]$match[0].Version -ne [version]$byId[$id].Version -or $match[0].Scope -ne 'Global') {
            throw "Published catalog entry missing, ambiguous or mismatched: $($byId[$id].Name)."
        }
        $byId[$id] = $match[0]
    }
    Write-Host "NST publication verified: succeeded=$($outcomes.Count) catalogMatches=$($byId.Count)"
    # Local -Path metadata omits implicit Application dependencies; use the NST's published graph.
    $ordered = [Collections.Generic.List[object]]::new()
    $done = @{}
    while ($ordered.Count -lt $byId.Count) {
        $previousCount = $ordered.Count
        foreach ($app in ($byId.Values | Sort-Object Name, AppId)) {
            $id = "$($app.AppId)"
            if ($done.ContainsKey($id)) { continue }
            $ready = $true
            foreach ($dependency in $app.Dependencies) {
                $dependencyId = "$($dependency.AppId)"
                if ($dependencyId -eq '8874ed3a-0643-4247-9ced-7a7002f7135d') { continue }
                $candidates = @($catalog | Where-Object {
                    "$($_.AppId)" -eq $dependencyId -or
                    ($dependencyId -eq '00000000-0000-0000-0000-000000000000' -and
                        $dependency.Name -eq 'Application' -and $_.Name -eq 'Application' -and $_.Publisher -eq $dependency.Publisher)
                })
                if ($candidates.Count -ne 1 -or [version]$candidates[0].Version -lt [version]$dependency.MinVersion) {
                    throw "Missing, ambiguous or insufficient dependency '$($dependency.Name)' for '$($app.Name)'."
                }
                $dependencyId = "$($candidates[0].AppId)"
                if ($byId.ContainsKey($dependencyId) -and -not $done.ContainsKey($dependencyId)) { $ready = $false }
                if (-not $byId.ContainsKey($dependencyId) -and "$($candidates[0].SyncState)" -ne 'Synced') {
                    throw "Dependency '$($dependency.Name)' outside this batch is not synchronized on tenant '$tenant'."
                }
            }
            if ($ready) { $ordered.Add($app); $done[$id] = $true }
        }
        if ($ordered.Count -eq $previousCount) { throw 'Cannot resolve serial sync order: dependency cycle.' }
    }
    $watch.Restart()
    try {
        $syncIndex = 0
        foreach ($app in $ordered) {
            $syncIndex++
            Write-Host "NST sync $syncIndex/$($ordered.Count): $($app.Name) AppId=$($app.AppId) version=$($app.Version) tenant=$tenant"
            Microsoft.BusinessCentral.Management\Sync-NAVTenant -ServerInstance $instance -Tenant $tenant -Force -UseDefaultCredentials -ErrorAction Stop | Out-Null
            Microsoft.BusinessCentral.Apps.Management\Sync-NAVApp -ServerInstance $instance -Tenant $tenant `
                -AppId $app.AppId -Name $app.Name -Publisher $app.Publisher -Version $app.Version `
                -Mode Add -Force -UseDefaultCredentials -ErrorAction Stop | Out-Null
        }
    } finally {
        Write-Host "NST batch: inputPackages=$($inputs.Count) serialSyncSeconds=$($watch.Elapsed.TotalSeconds)"
    }
    Write-Host "NST batch succeeded: published=$($inputs.Count) synced=$($ordered.Count); fixture installation remains unchanged."
}

Export-ModuleMember -Function Get-NstPublishExperiment, Initialize-NstPublishExperiment, Publish-NstExperimentApps
