Param(
    [Hashtable]$parameters,
    [string[]]$AppsToUnpublish = @("All")
)

$parameters.multitenant = $true
$parameters.RunSandboxAsOnPrem = $true
$parameters.memoryLimit = "16G"
if ("$env:GITHUB_RUN_ID" -eq "") {
    $parameters.includeAL = $true
    $parameters.doNotExportObjectsToText = $true
    $parameters.shortcuts = "none"
}

Import-Module (Join-Path $PSScriptRoot 'PlatformHelper.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'EnlistmentHelperFunctions.psm1') -Force

$isolation = Get-ALGoSetting -Key 'BC_CONTAINER_ISOLATION'
if ([string]::IsNullOrWhiteSpace($isolation)) {
    $isolation = 'process'
}
elseif ($isolation -cnotin @('process', 'hyperv')) {
    throw "AL-Go setting BC_CONTAINER_ISOLATION must be 'process' or 'hyperv', or unset to use 'process'."
}

$parameters['isolation'] = $isolation
Write-Host "Using '$isolation' isolation for test container '$($parameters.ContainerName)'."

$platformVersion = (Get-ConfigValue -Key "BCPlatform" -ConfigType Packages).Version
if ($platformVersion) {
    $platformVersion = Resolve-PlatformVersion -Version $platformVersion
    $platformUrl = Get-PlatformVersionUrl -Version $platformVersion
    $parameters.platformArtifactUrl = "$platformUrl/platform"
}

$initializeEmptyDatabase = Test-EmptyDatabaseExperiment
if ($initializeEmptyDatabase) {
    if (!$platformVersion -or ([version]$platformVersion).Major -lt 30) {
        throw "The empty database experiment requires a resolved BC30+ platform."
    }

    $startupFiles = @('start.ps1', 'navinstall.ps1', 'SetupDatabase.ps1')
    foreach ($myScript in @($parameters['myScripts'])) {
        if ($null -eq $myScript) { continue }
        $names = if ($myScript -is [System.Collections.IDictionary]) {
            @($myScript.Keys)
        } elseif ($myScript -is [pscustomobject]) {
            @($myScript.PSObject.Properties.Name)
        } elseif (Test-Path -LiteralPath $myScript -PathType Container) {
            @(Get-ChildItem -LiteralPath $myScript -File | Select-Object -ExpandProperty Name)
        } else {
            @([System.IO.Path]::GetFileName(([string]$myScript -split '\?')[0]))
        }
        if ($names | Where-Object { $_ -in $startupFiles -or $_ -like '*.zip' }) {
            throw "The empty database experiment cannot replace existing startup overrides or script archives."
        }
    }

    $startupUrl = 'https://raw.githubusercontent.com/microsoft/nav-docker/33212a5d13689a5feba09b0dd2efbc214e0c88a7/generic/Run'
    $startupFolder = Join-Path (Get-ArtifactsCacheFolder -ContainerName $parameters.ContainerName) 'emptyDatabase'
    New-Item -ItemType Directory -Path $startupFolder -Force | Out-Null
    $setupDatabase = Join-Path $startupFolder 'SetupDatabase.ps1'
    Download-File -sourceUrl "$startupUrl/SetupDatabase.ps1" -destinationFile $setupDatabase
    $collationSetup = Get-Content (Join-Path $PSScriptRoot 'ReadArtifactDatabaseCollation.ps1') -Raw -Encoding UTF8
    $initializer = Get-Content $setupDatabase -Raw -Encoding UTF8
    # Decode each source before composing, then preserve UTF-8 for Windows PowerShell with a file-level BOM.
    [System.IO.File]::WriteAllText($setupDatabase, "$collationSetup`n$initializer", [System.Text.UTF8Encoding]::new($true))
    $parameters['myScripts'] = @($parameters['myScripts'] | Where-Object { $null -ne $_ }) + @(
        "$startupUrl/start.ps1",
        "$startupUrl/290/navinstall.ps1",
        $setupDatabase
    )
    $parameters['additionalParameters'] = @($parameters['additionalParameters'] | Where-Object { $null -ne $_ }) + @('--env initializeEmptyDatabase=Y')
}

$creationTimer = [System.Diagnostics.Stopwatch]::StartNew()
New-BcContainer @parameters
Write-Host "Test container creation took $([int]$creationTimer.Elapsed.TotalSeconds) seconds (empty database: $initializeEmptyDatabase)"

Set-BcContainerServerConfiguration -containerName $parameters.ContainerName -keyName "EnforceUserPathForAlFileOperations" -keyValue "false"
if (!$initializeEmptyDatabase) {
    Set-BcContainerServerConfiguration -containerName $parameters.ContainerName -keyName "UsePermissionSetsFromExtensions" -keyValue "true"
}
# API tests call the container's own web services through AL HttpClient, which anti-SSRF blocks for local addresses (same as NAV RunALTests.ps1).
Set-BcContainerServerConfiguration -containerName $parameters.ContainerName -keyName "NavHttpClientAntiSSRFEnabled" -keyValue "false"
Restart-BcContainer -containerName $parameters.ContainerName

$cleanupTimer = [System.Diagnostics.Stopwatch]::StartNew()
if (!$initializeEmptyDatabase) {
    $installedApps = Get-BcContainerAppInfo -containerName $parameters.ContainerName -tenantSpecificProperties -sort DependenciesLast

    # Clean the container for all apps. Apps will be installed by AL-Go
    foreach($app in $installedApps) {
        Write-Host "Removing $($app.Name)"
        UnInstall-BcContainerApp -containerName $parameters.ContainerName -name $app.Name -doNotSaveData -doNotSaveSchema -force

        if (($AppsToUnpublish -contains "All") -or ($AppsToUnpublish -contains $app.Name)) {
            Write-Host "Unpublishing $($app.Name)"
            Unpublish-BcContainerApp -containerName $parameters.ContainerName -name $app.Name -unInstall -doNotSaveData -doNotSaveSchema -force
        }
    }
}
Write-Host "Test container cleanup took $([int]$cleanupTimer.Elapsed.TotalSeconds) seconds (skipped: $initializeEmptyDatabase)"

Write-Host "Current installed apps in container $($parameters.ContainerName)"
foreach ($app in (Get-BcContainerAppInfo -containerName $parameters.ContainerName -tenantSpecificProperties -sort DependenciesLast)) {
    Write-Host "App: $($app.Name) ($($app.Version)) - Scope: $($app.Scope) - IsInstalled: $($app.IsInstalled) - IsPublished: $($app.IsPublished)"
}

Invoke-ScriptInBcContainer -containerName $parameters.ContainerName -scriptblock { $progressPreference = 'SilentlyContinue' }