[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'feedbackEvent', Justification = 'Pester shares the event fixture between BeforeEach and test scopes.')]
param()

BeforeAll {
    $triageScripts = Join-Path $PSScriptRoot '..\..\..\.github\scripts\bc-extrequest-triage'
    . (Join-Path $triageScripts 'Test-NotAccurateFeedback.ps1')
    function gh { throw 'GitHub calls must be mocked.' }
}

Describe 'Extensibility feedback command detection' {
    It '<Name>' -TestCases @(
        @{ Name = 'ignores the quoted agent footer followed by Updated'; Body = "> Agent response`n> Use /not-accurate to give feedback`n`nUpdated"; Expected = $false }
        @{ Name = 'ignores indented nested quotes'; Body = "  >> /not-accurate`r`nUpdated"; Expected = $false }
        @{ Name = 'accepts a leading command'; Body = '/not-accurate Explanation'; Expected = $true }
        @{ Name = 'accepts a trailing command'; Body = 'Explanation /not-accurate'; Expected = $true }
        @{ Name = 'accepts a command in the middle'; Body = 'This /not-accurate needs review'; Expected = $true }
        @{ Name = 'accepts an own command after a quote'; Body = "> /not-accurate`nExplanation /not-accurate"; Expected = $true }
        @{ Name = 'accepts case-insensitive commands'; Body = 'Explanation /NOT-ACCURATE'; Expected = $true }
        @{ Name = 'rejects a longer word'; Body = '/not-accurately'; Expected = $false }
        @{ Name = 'rejects a hyphenated suffix'; Body = '/not-accurate-extra'; Expected = $false }
        @{ Name = 'rejects a prefixed command'; Body = 'prefix/not-accurate'; Expected = $false }
        @{ Name = 'rejects an empty body'; Body = ''; Expected = $false }
    ) {
        param($Body, $Expected)
        Test-NotAccurateFeedback -Body $Body | Should -Be $Expected
    }
}

Describe 'Extensibility feedback dispatch and eligibility' {
    BeforeEach {
        $savedEnvironment = @{}
        foreach ($name in 'GITHUB_EVENT_PATH', 'GITHUB_OUTPUT', 'GITHUB_REPOSITORY', 'NOW_EPOCH') {
            $savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        }
        $env:GITHUB_EVENT_PATH = Join-Path $TestDrive 'event.json'
        $env:GITHUB_OUTPUT = Join-Path $TestDrive 'output.txt'
        $env:GITHUB_REPOSITORY = 'microsoft/BCApps'
        $env:NOW_EPOCH = '1800000000'
        Remove-Item $env:GITHUB_OUTPUT -ErrorAction SilentlyContinue
        $feedbackEvent = @{ comment = @{ id = 42; body = 'Explanation /not-accurate' }; issue = @{ number = 123 } }
        Mock gh { '[]' }
    }

    AfterEach {
        foreach ($name in $savedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $savedEnvironment[$name])
        }
    }

    It 'does not dispatch or acknowledge quoted-only feedback' {
        $feedbackEvent.comment.body = "> Footer /not-accurate`nUpdated"
        $feedbackEvent | ConvertTo-Json -Depth 5 | Set-Content $env:GITHUB_EVENT_PATH

        & (Join-Path $triageScripts 'detect-feedback.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'process=false'
        Should -Invoke gh -Times 0
    }

    It 'processes genuine trailing feedback' {
        $feedbackEvent | ConvertTo-Json -Depth 5 | Set-Content $env:GITHUB_EVENT_PATH

        & (Join-Path $triageScripts 'detect-feedback.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'process=true'
        Should -Invoke gh -Times 1 -Exactly
    }

    It 'does not process feedback already acknowledged for the same comment' {
        Mock gh { '<!-- bc-extrequest-feedback-recorded:42 -->' }
        $feedbackEvent | ConvertTo-Json -Depth 5 | Set-Content $env:GITHUB_EVENT_PATH

        & (Join-Path $triageScripts 'detect-feedback.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'process=false'
    }

    It 'does not treat another comment acknowledgement as a duplicate' {
        Mock gh { '<!-- bc-extrequest-feedback-recorded:41 -->' }
        $feedbackEvent | ConvertTo-Json -Depth 5 | Set-Content $env:GITHUB_EVENT_PATH

        & (Join-Path $triageScripts 'detect-feedback.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'process=true'
    }

    It 'does not enable dispatch when duplicate lookup fails' {
        Mock gh { throw 'Comment lookup failed.' }
        $feedbackEvent | ConvertTo-Json -Depth 5 | Set-Content $env:GITHUB_EVENT_PATH

        { & (Join-Path $triageScripts 'detect-feedback.ps1') } | Should -Throw '*Comment lookup failed*'

        Test-Path $env:GITHUB_OUTPUT | Should -BeFalse
    }

    It 'keeps <Scenario> eligible but excludes genuine feedback' -TestCases @(
        @{ Scenario = 'quoted-only feedback'; Body = "> /not-accurate`nUpdated"; Login = 'author' }
        @{ Scenario = 'a longer token'; Body = '/not-accurately'; Login = 'author' }
        @{ Scenario = 'bot feedback'; Body = '/not-accurate'; Login = 'triage[bot]' }
    ) {
        param($Body, $Login)
        $feedback = @{ Body = $Body; Login = $Login }
        Mock gh {
            if ($args[1] -eq 'repos/microsoft/BCApps/issues') {
                return '[[{"number":1,"labels":[],"created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"},{"number":2,"labels":[],"created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}]]'
            }
            if ($args[1] -eq 'repos/microsoft/BCApps/issues/1/comments') {
                $comment = @{ user = @{ login = $feedback.Login }; body = $feedback.Body; updated_at = '2026-01-01T00:00:00Z' }
                return ConvertTo-Json -InputObject @(, @($comment)) -Depth 5 -Compress
            }
            return '[[{"user":{"login":"author"},"body":"Explanation /not-accurate","updated_at":"2026-01-01T00:00:00Z"}]]'
        }

        & (Join-Path $triageScripts 'find-eligible-issues.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'issues=[1]'
    }
}

Describe 'Extensibility downstream processing failures' {
    BeforeEach {
        $savedEnvironment = @{}
        foreach ($name in 'AGENT_REPO', 'AGENT_WORKFLOW', 'RUN_TOKEN', 'GITHUB_OUTPUT') {
            $savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        }
        $env:AGENT_REPO = 'microsoft/BCAppsTriage'
        $env:AGENT_WORKFLOW = 'bc-extrequest-triage-feedback.yml'
        $env:RUN_TOKEN = 'test-token'
        $env:GITHUB_OUTPUT = Join-Path $TestDrive 'run-output.txt'
        Remove-Item $env:GITHUB_OUTPUT -ErrorAction SilentlyContinue
    }

    AfterEach {
        foreach ($name in $savedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $savedEnvironment[$name])
        }
    }

    It 'propagates a failed or cancelled run instead of continuing to acknowledge' {
        Mock gh {
            if ($args[1] -eq 'list') {
                return '[{"databaseId":123,"displayTitle":"Feedback [test-token]"}]'
            }
            if ($args -contains '--exit-status') {
                throw 'Downstream workflow did not succeed.'
            }
        }
        $processing = @{ Acknowledged = $false }

        {
            & (Join-Path $triageScripts 'await-agent-run.ps1')
            $processing.Acknowledged = $true
        } | Should -Throw '*Downstream workflow did not succeed*'

        $processing.Acknowledged | Should -BeFalse
        Should -Invoke gh -Times 1 -Exactly -ParameterFilter {
            $args[1] -eq 'watch' -and $args -contains '--exit-status'
        }
    }

    It 'continues after successful processing' {
        Mock gh {
            if ($args[1] -eq 'list') {
                return '[{"databaseId":123,"displayTitle":"Feedback [test-token]"}]'
            }
        }

        & (Join-Path $triageScripts 'await-agent-run.ps1')

        Get-Content $env:GITHUB_OUTPUT | Should -Be 'run_id=123'
        Should -Invoke gh -Times 1 -Exactly -ParameterFilter {
            $args[1] -eq 'watch' -and $args -contains '--exit-status'
        }
    }
}
