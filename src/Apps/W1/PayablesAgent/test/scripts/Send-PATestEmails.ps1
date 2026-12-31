# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License. See License.txt in the project root for license information.

<#
.SYNOPSIS
Preview a synthetic invoice message for a dedicated Payables Agent test mailbox.
.DESCRIPTION
Use the same RunId for TwoInvoices and NoAttachment. Sending requires -Send,
an approved delegated Microsoft Graph sign-in with Mail.Send, and confirmation.
Example: Connect-MgGraph -Scopes Mail.Send -ContextScope Process
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('TwoInvoices', 'NoAttachment', 'MixedAttachments')]
    [string] $Scenario,

    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]{0,79}\z')]
    [string] $RunId,

    [Parameter(Mandatory)]
    [Alias('Sender')]
    [mailaddress] $SenderAddress,

    [Parameter(Mandatory)]
    [mailaddress] $Recipient,

    [switch] $Send
)

$ErrorActionPreference = 'Stop'
$pdfRoot = Join-Path $PSScriptRoot '..\..\..\PayablesAgentDevelopmentTools\app\.resources\Pdfs'
$suffix = @{ TwoInvoices = 'A'; NoAttachment = 'B'; MixedAttachments = 'C' }[$Scenario]
$subject = "$RunId-$suffix - $Scenario"
$attachments = @()

function ConvertTo-GraphAttachment([string] $Name, [string] $ContentType, [byte[]] $Bytes) {
    @{
        '@odata.type' = '#microsoft.graph.fileAttachment'
        name = $Name
        contentType = $ContentType
        contentBytes = [Convert]::ToBase64String($Bytes)
    }
}

if ($Scenario -ne 'NoAttachment') {
    $names = @('InvoiceNoOrder.BASE.pdf')
    if ($Scenario -eq 'TwoInvoices') {
        $names += 'InvoiceUtilityBill.BASE.pdf'
    }
    foreach ($name in $names) {
        $bytes = [IO.File]::ReadAllBytes((Join-Path $pdfRoot $name))
        if ($bytes.Length -lt 5 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 5) -ne '%PDF-') {
            throw "Invalid test PDF: $name"
        }
        $attachments += ConvertTo-GraphAttachment -Name $name -ContentType 'application/pdf' -Bytes $bytes
    }
}
if ($Scenario -eq 'MixedAttachments') {
    $logo = [Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
    $attachments += ConvertTo-GraphAttachment -Name 'logo.png' -ContentType 'image/png' -Bytes $logo
}

$message = @{
    subject = $subject
    body = @{ contentType = 'Text'; content = "Payables Agent test $RunId. Synthetic data only." }
    toRecipients = @(@{ emailAddress = @{ address = $Recipient.Address } })
    attachments = $attachments
}
[pscustomobject]@{
    RunId = $RunId
    Scenario = $Scenario
    Sender = $SenderAddress.Address
    Recipient = $Recipient.Address
    Subject = $subject
    Body = $message.body.content
    Attachments = @($attachments | ForEach-Object { $_.name })
    AttachmentCount = $attachments.Count
}
if (-not $Send -or -not $PSCmdlet.ShouldProcess($Recipient.Address, "Send '$subject' from $($SenderAddress.Address)")) {
    return
}
if (-not $PSCmdlet.ShouldContinue("Send '$subject' from $($SenderAddress.Address) to $($Recipient.Address)?", 'Confirm dedicated test mailbox')) {
    return
}
$context = Get-MgContext
if ($context.AuthType -ne 'Delegated' -or $context.Account -ne $SenderAddress.Address -or $context.Scopes -notcontains 'Mail.Send') {
    throw 'Sign in to Microsoft Graph as the approved sender with delegated Mail.Send permission.'
}
$payload = @{ message = $message } | ConvertTo-Json -Depth 8 -Compress
Invoke-MgGraphRequest -Method POST -Uri 'https://graph.microsoft.com/v1.0/me/sendMail' -Body $payload -ContentType 'application/json'
