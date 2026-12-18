# Prepended to the pinned SetupDatabase.ps1; start.ps1 supplies the downloaded artifact's databasePath.
if (!$restartingInstance -and $env:initializeEmptyDatabase -eq 'Y') {
    if ([string]::IsNullOrWhiteSpace($databasePath) -or !(Test-Path -LiteralPath $databasePath -PathType Leaf)) {
        throw "Cannot preserve artifact collation: the downloaded database backup was not found."
    }
    $escapedBackupPath = $databasePath.Replace("'", "''")
    $backupHeaders = @(Invoke-Sqlcmd -ServerInstance "$databaseServer\$databaseInstance" `
        -Query "RESTORE HEADERONLY FROM DISK = N'$escapedBackupPath'" -QueryTimeout 30 -ErrorAction Stop)
    if ($backupHeaders.Count -ne 1 -or $backupHeaders[0].BackupType -ne 1 -or
        $backupHeaders[0].Position -ne 1 -or [string]::IsNullOrWhiteSpace($backupHeaders[0].Collation)) {
        throw "Cannot preserve artifact collation: expected one full database backup with a collation."
    }
    $artifactCollation = $backupHeaders[0].Collation.Trim()
    if ($env:databaseCollation -and $env:databaseCollation.Trim() -cne $artifactCollation) {
        throw "databaseCollation differs from the artifact backup collation '$artifactCollation'."
    }
    $env:databaseCollation = $artifactCollation
    Write-Host "Using artifact database collation: $artifactCollation"
}
