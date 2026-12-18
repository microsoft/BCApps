Describe 'Country-scoped environment-update installation' {
    BeforeAll {
        $script:originalInetRoot = $env:INETROOT
        $env:INETROOT = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $script:buildModule = Import-Module (Join-Path $PSScriptRoot '..\ALAppBuild.psm1') -Force -PassThru
    }

    AfterAll {
        $env:INETROOT = $script:originalInetRoot
    }

    It 'automatically installs Delivery Reminders only in <Country>' -ForEach @(
        @{ Country = 'AT'; Expected = $true }
        @{ Country = 'DE'; Expected = $true }
        @{ Country = 'CH'; Expected = $true }
        @{ Country = 'de'; Expected = $true }
        @{ Country = 'W1'; Expected = $false }
        @{ Country = 'US'; Expected = $false }
        @{ Country = 'FR'; Expected = $false }
    ) {
        $metadata = & $script:buildModule {
            param($Country)
            [BuildMetadataProvider]::GetProject($Country, 'Delivery Reminders', $false)
        } $Country

        $metadata.InstallOnEnvironmentUpdate | Should -Be $Expected
        $metadata.SupportedCountries | Should -Contain 'All'
    }

    It 'preserves existing global installation defaults' {
        $defaults = & $script:buildModule {
            [BuildMetadataProvider]::LoadBuildInfo()
            $projects = [BuildMetadataProvider]::ApplicationBuildInfo.projects.PSObject.Properties
            foreach ($value in @($true, $false)) {
                $project = $projects | Where-Object {
                    [bool]$_.Value.installOnEnvironmentUpdate -eq $value -and
                    -not $_.Value.installOnEnvironmentUpdateCountries
                } | Select-Object -First 1
                $metadata = [BuildMetadataProvider]::GetProject('W1', $project.Name, $false)
                [PSCustomObject]@{ Expected = $value; Actual = $metadata.InstallOnEnvironmentUpdate }
            }
        }

        foreach ($default in $defaults) {
            $default.Actual | Should -Be $default.Expected
        }
    }
}
