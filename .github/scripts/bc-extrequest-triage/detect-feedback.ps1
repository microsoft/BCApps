$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-StrictMode -Version Latest

. (Join-Path $PSScriptRoot 'Test-NotAccurateFeedback.ps1')

$feedbackEvent = Get-Content -Path $env:GITHUB_EVENT_PATH -Raw | ConvertFrom-Json
if (-not (Test-NotAccurateFeedback -Body $feedbackEvent.comment.body)) {
    Add-Content -Path $env:GITHUB_OUTPUT -Value 'process=false'
    Write-Host 'No unquoted /not-accurate command was found.'
    exit 0
}

$marker = "<!-- bc-extrequest-feedback-recorded:$($feedbackEvent.comment.id) -->"
$comments = (gh api `
    "repos/$env:GITHUB_REPOSITORY/issues/$($feedbackEvent.issue.number)/comments" `
    --paginate --jq '.[].body // ""') -join "`n"
if ($comments.Contains($marker)) {
    Add-Content -Path $env:GITHUB_OUTPUT -Value 'process=false'
    Write-Host 'Feedback was already recorded for this comment.'
    exit 0
}

Add-Content -Path $env:GITHUB_OUTPUT -Value 'process=true'
