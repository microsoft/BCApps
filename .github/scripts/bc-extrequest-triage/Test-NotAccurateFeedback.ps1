function Test-NotAccurateFeedback {
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string] $Body
    )

    $unquotedBody = (($Body -split '\r?\n') | Where-Object { $_ -notmatch '^\s*>' }) -join "`n"
    return $unquotedBody -match '(?i)(^|\s)/not-accurate(?=\s|$)'
}
