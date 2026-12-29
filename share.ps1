# Makes a zip of the addon that you can send to someone.
# It lands in Downloads as share-Housemate-<version>.zip.
# (The name can't start with "Housemate": deploy.ps1 would unpack it into this folder.)
$ErrorActionPreference = "Stop"
$RepoDir = $PSScriptRoot
$AddonName = "Housemate"
$OutDir = Join-Path $env:USERPROFILE "Downloads"

# Name, version and file list from the .toc
$Toc = Join-Path $RepoDir "$AddonName.toc"
if (-not (Test-Path -LiteralPath $Toc)) {
    Write-Host "Can't find $AddonName.toc next to this script." -ForegroundColor Red
    exit 1
}
$Version = $null
$Author = ""
$Listed = @()
foreach ($Line in Get-Content -LiteralPath $Toc -Encoding UTF8) {
    if ($Line -match '^##\s*Version:\s*(.+?)\s*$') { $Version = $Matches[1] }
    elseif ($Line -match '^##\s*Author:\s*(.+?)\s*$') { $Author = $Matches[1] }
    elseif ($Line.Trim() -and -not $Line.StartsWith("#")) { $Listed += $Line.Trim().Replace("\", "/") }
}
if (-not $Version) {
    Write-Host "$AddonName.toc has no version." -ForegroundColor Red
    exit 1
}

# Everything the game needs. Left out: scripts, notes, zips, and files or folders that start with a dot.
$Files = @()
foreach ($File in Get-ChildItem -LiteralPath $RepoDir -Recurse -File) {
    $Path = $File.FullName.Substring($RepoDir.Length).TrimStart("\", "/").Replace("\", "/")
    if ($Path -match '(^|/)\.' -or $File.Extension -in ".ps1", ".md", ".zip") { continue }
    $Files += [pscustomobject]@{ Path = $Path; Full = $File.FullName; Text = $File.Extension -in ".lua", ".toc", ".xml", ".txt" }
}

# A file the .toc lists but the folder doesn't have would break the addon
$Missing = @($Listed | Where-Object { $_ -notin $Files.Path })
if ($Missing) {
    Write-Host "No zip made. These files are in the .toc but not in the folder:" -ForegroundColor Red
    $Missing | ForEach-Object { Write-Host "  $_" }
    exit 1
}

# Your Windows and Git names shouldn't be in what you share
$Names = @($env:USERNAME)
if (Get-Command git -ErrorAction SilentlyContinue) {
    $Names += @(git -C $RepoDir config user.name) -split '\s+'
    $Names += @(git -C $RepoDir config user.email)
}
$Names = @($Names | Where-Object { $_ -and $_.Length -ge 3 -and $_ -notin ($Author -split '\s+') } | Select-Object -Unique)
$Found = @()
if ($Names) {
    $Pattern = '(?<!\w)(' + (($Names | ForEach-Object { [regex]::Escape($_) }) -join "|") + ')(?!\w)'
    foreach ($File in $Files | Where-Object { $_.Text }) {
        foreach ($Hit in Select-String -LiteralPath $File.Full -Pattern $Pattern -Encoding UTF8) {
            $Found += "  $($File.Path), line $($Hit.LineNumber): $($Hit.Matches[0].Value)"
        }
    }
}

# The zip: one Housemate folder, ready to go into AddOns
if (-not (Test-Path -LiteralPath $OutDir)) {
    Write-Host "Can't find $OutDir." -ForegroundColor Red
    exit 1
}
$Zip = Join-Path $OutDir "share-$AddonName-$Version.zip"
if (Test-Path -LiteralPath $Zip) { Remove-Item -LiteralPath $Zip }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$Archive = [System.IO.Compression.ZipFile]::Open($Zip, "Create")
try {
    foreach ($File in $Files) {
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($Archive, $File.Full, "$AddonName/$($File.Path)", "Optimal")
    }
} finally {
    $Archive.Dispose()
}

$Size = [math]::Round((Get-Item -LiteralPath $Zip).Length / 1KB)
Write-Host "Done. $AddonName $Version, $($Files.Count) files, $Size KB:" -ForegroundColor Green
Write-Host "  $Zip"
if ($Found) {
    Write-Host "Check before you share. Your name is in:" -ForegroundColor Yellow
    $Found | ForEach-Object { Write-Host $_ }
}
exit 0
