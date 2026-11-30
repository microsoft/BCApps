[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Stub signatures match the container hook dependencies.')]
param()

Describe 'Country test container isolation' {
    BeforeAll {
        function Get-ConfigValue { param($Key, $ConfigType) @{ Version = '30.0.58836.0' } }
        function Resolve-PlatformVersion { param($Version) $Version }
        function Get-PlatformVersionUrl { param($Version) "https://example.invalid/platform/$Version" }
        function New-BcContainer {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'This stub only throws; it cannot change container state.')]
            param($Isolation, $ContainerName, $Multitenant, $RunSandboxAsOnPrem, $MemoryLimit, $PlatformArtifactUrl)
            throw 'Container creation must be mocked.'
        }
    }

    BeforeEach {
        $script:savedIsolation = $env:BC_CONTAINER_ISOLATION
        $script:savedRunId = $env:GITHUB_RUN_ID
        $env:GITHUB_RUN_ID = 'mock-run'
        Mock Import-Module {}
        Mock New-BcContainer { throw 'Container creation intercepted.' }
    }

    AfterEach {
        $env:BC_CONTAINER_ISOLATION = $script:savedIsolation
        $env:GITHUB_RUN_ID = $script:savedRunId
    }

    It 'forwards <Expected> when the variable is <Name>' -ForEach @(
        @{ Name = 'missing'; Value = $null; Expected = 'process' }
        @{ Name = 'empty'; Value = ''; Expected = 'process' }
        @{ Name = 'whitespace'; Value = '  '; Expected = 'process' }
        @{ Name = 'process'; Value = 'process'; Expected = 'process' }
        @{ Name = 'hyperv'; Value = 'hyperv'; Expected = 'hyperv' }
    ) {
        $env:BC_CONTAINER_ISOLATION = $Value
        foreach ($country in @('US', 'CA', 'W1', 'IN')) {
            $parameters = @{ ContainerName = 'mock-country'; isolation = 'hyperv'; memoryLimit = '8G' }
            $wrapper = Join-Path $PSScriptRoot "..\..\projects\Test Apps $country\.AL-Go\NewBcContainer.ps1"

            { & $wrapper -parameters $parameters } | Should -Throw '*Container creation intercepted.*'

            $parameters.isolation | Should -BeExactly $Expected
            $parameters.multitenant | Should -BeTrue
            $parameters.RunSandboxAsOnPrem | Should -BeTrue
            $parameters.memoryLimit | Should -Be '16G'
            $parameters.platformArtifactUrl | Should -Be 'https://example.invalid/platform/30.0.58836.0/platform'
        }
        Should -Invoke New-BcContainer -Times 4 -Exactly -ParameterFilter {
            $Isolation -ceq $Expected -and $ContainerName -eq 'mock-country'
        }
    }

    It 'rejects invalid isolation before importing modules or creating a container' {
        $env:BC_CONTAINER_ISOLATION = 'invalid'

        { & "$PSScriptRoot\..\NewBcContainer.ps1" -parameters @{} } |
            Should -Throw "*BC_CONTAINER_ISOLATION must be 'process' or 'hyperv'*"

        Should -Invoke Import-Module -Times 0
        Should -Invoke New-BcContainer -Times 0
    }

    It 'binds the repository variable inside the reusable container workflow' {
        $workflowRoot = Join-Path $PSScriptRoot '..\..\..\.github\workflows'
        $build = Get-Content (Join-Path $workflowRoot '_BuildALGoProject.yaml') -Raw
        $build | Should -Match '(?m)^  workflow_call:'
        $build | Should -Match '(?m)^env:\r?\n(?:  .*\r?\n)*  BC_CONTAINER_ISOLATION: \$\{\{ vars\.BC_CONTAINER_ISOLATION \}\}'
        foreach ($caller in @('CICD.yaml', 'PullRequestHandler.yaml')) {
            $content = Get-Content (Join-Path $workflowRoot $caller) -Raw
            $content | Should -Match 'uses: \./\.github/workflows/_BuildALGoProject\.yaml'
        }
    }
}
