param(
    [Parameter(Mandatory = $false)]
    [string]$RootPath = ".",

    [Parameter(Mandatory = $false)]
    [switch]$ClearBuildCache
)

$ErrorActionPreference = "Stop"

function Update-CodeBehindToPartial {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CodeBehindPath
    )

    $original = Get-Content -LiteralPath $CodeBehindPath -Raw
    $updated = $original

    # Ensure class is Partial
    $updated = [regex]::Replace(
        $updated,
        '(?m)^(\s*)Public\s+Class\s+([A-Za-z_][A-Za-z0-9_]*)\b',
        '$1Partial Public Class $2'
    )

    $updated = [regex]::Replace(
        $updated,
        '(?m)^(\s*)Friend\s+Class\s+([A-Za-z_][A-Za-z0-9_]*)\b',
        '$1Partial Friend Class $2'
    )

    # Remove duplicate explicit inheritance from code-behind (designer already has it)
    $updated = [regex]::Replace(
        $updated,
        '(?m)^\s*Inherits\s+System\.Windows\.Forms\.Form\s*\r?\n',
        ''
    )

    if ($updated -ne $original) {
        Copy-Item -LiteralPath $CodeBehindPath -Destination ($CodeBehindPath + ".bak") -Force
        Set-Content -LiteralPath $CodeBehindPath -Value $updated -Encoding UTF8
        return $true
    }

    return $false
}

$root = (Resolve-Path -LiteralPath $RootPath).Path
Write-Host "Scanning: $root"

$designerFiles = Get-ChildItem -Path $root -Recurse -Filter "*.Designer.vb" -File
if (-not $designerFiles) {
    Write-Host "No .Designer.vb files found."
    exit 0
}

$changedCount = 0

foreach ($designer in $designerFiles) {
    $codeBehindName = $designer.Name -replace '\.Designer\.vb$', '.vb'
    $codeBehindPath = Join-Path $designer.DirectoryName $codeBehindName

    if (-not (Test-Path -LiteralPath $codeBehindPath)) {
        continue
    }

    $changed = Update-CodeBehindToPartial -CodeBehindPath $codeBehindPath
    if ($changed) {
        $changedCount++
        Write-Host "Updated: $codeBehindPath"
    }
}

if ($ClearBuildCache) {
    Get-ChildItem -Path $root -Recurse -Directory -Force |
        Where-Object { $_.Name -in @("bin", "obj") } |
        ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "Removed: $($_.FullName)"
        }

    $vsPath = Join-Path $root ".vs"
    if (Test-Path -LiteralPath $vsPath) {
        Remove-Item -LiteralPath $vsPath -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "Removed: $vsPath"
    }
}

Write-Host "Done. Files changed: $changedCount"
Write-Host "Next steps: reopen solution, Build, then open form with View Designer."
