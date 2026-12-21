Import-Module (Join-Path $PSScriptRoot "EnlistmentHelperFunctions.psm1" -Resolve)

<#
.SYNOPSIS
    Gets BCApps disabled-test entries for an app.
.PARAMETER AppName
    Application name used to locate its DisabledTests folder.
#>
function Get-DisabledTests {
    param(
        [Parameter(Mandatory = $true)]
        [string] $AppName
    )

    $appFolderName = $AppName -replace ' ', '_'
    $disabledTests = @()

    $disabledTestsFolders = Get-ChildItem -Path (Get-BaseFolder) -Filter "DisabledTests" -Recurse -Directory
    foreach ($disabledTestsFolder in $disabledTestsFolders) {
        $appFolder = Join-Path $disabledTestsFolder.FullName $appFolderName
        if (-not (Test-Path $appFolder)) {
            continue
        }

        foreach ($jsonFile in (Get-ChildItem -Path $appFolder -Filter "*.json" | Sort-Object FullName)) {
            try {
                $entries = @(Get-Content -Raw -Path $jsonFile.FullName | ConvertFrom-Json)
            } catch {
                throw "Invalid disabled-test file '$($jsonFile.FullName)': $($_.Exception.Message)"
            }

            $entryIndex = 0
            foreach ($entry in $entries) {
                $entryIndex++
                $scope = ""
                if ($entry.PSObject.Properties.Name -contains "scope") {
                    if ($entry.scope -isnot [string] -or $entry.scope -cnotin @("", "BCApps", "NAV")) {
                        throw "Invalid disabled-test file '$($jsonFile.FullName)' entry $entryIndex`: scope must be empty, BCApps, or NAV."
                    }
                    $scope = $entry.scope
                }

                if ($scope -cne "NAV") {
                    $disabledTests += [PSCustomObject]@{
                        codeunitId   = $entry.codeunitId
                        codeunitName = $entry.codeunitName
                        method       = $entry.method
                    }
                }
            }
        }
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    return @(
        $disabledTests | Where-Object {
            $key = "$($_.codeunitId)|$($_.codeunitName)|$($_.method)"
            $seen.Add($key)
        }
    )
}

Export-ModuleMember -Function Get-DisabledTests
