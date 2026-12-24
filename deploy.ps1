$RepoDir = "F:\wow-code\housemate-addon"
$Target = "F:\WoW\World of Warcraft\_retail_\Interface\AddOns\Housemate"
$DownloadsDir = "$env:USERPROFILE\Downloads"

$LatestZip = Get-ChildItem -Path $DownloadsDir -Filter "Housemate*.zip" |
    Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-10) } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if ($LatestZip) {
    Write-Host "Extracting $($LatestZip.Name) into $RepoDir..." -ForegroundColor Cyan
    Expand-Archive -Path $LatestZip.FullName -DestinationPath $RepoDir -Force
} else {
    Write-Host "No new Housemate ZIP in Downloads, so using the current repo files..." -ForegroundColor Yellow
}

# The name and version in a .toc file.
function Get-AddonInfo($Toc) {
    $Info = @{ Name = "?"; Version = "?" }
    if (Test-Path $Toc) {
        foreach ($Line in Get-Content $Toc -Encoding UTF8) {
            if ($Line -match '^##\s*Title:\s*(.+?)\s*$') { $Info.Name = $Matches[1] }
            if ($Line -match '^##\s*Version:\s*(.+?)\s*$') { $Info.Version = $Matches[1] }
        }
    }
    return $Info
}

$RepoToc = Join-Path $RepoDir "Housemate.toc"
$TargetToc = Join-Path $Target "Housemate.toc"
$New = Get-AddonInfo $RepoToc
$IsNew = -not (Test-Path $TargetToc)
$TocChanged = $IsNew -or ((Get-FileHash $RepoToc).Hash -ne (Get-FileHash $TargetToc).Hash)
$OldVersion = if ($IsNew) { "not installed" } else { (Get-AddonInfo $TargetToc).Version }
Write-Host "Deploying $($New.Name) $($New.Version) (installed now: $OldVersion)" -ForegroundColor Cyan

robocopy $RepoDir $Target /MIR /XD .git .vscode /XF *.md .claudeignore .ignore deploy.ps1 | Out-Null
if ($LASTEXITCODE -ge 8) {
    Write-Host "Copy failed (robocopy code $LASTEXITCODE)." -ForegroundColor Red
    exit 1
}

# Read back from the AddOns folder, so this is what WoW will really load.
$Installed = Get-AddonInfo $TargetToc
Write-Host "Done. $($Installed.Name) $($Installed.Version) is in $Target" -ForegroundColor Green
if ($TocChanged) {
    Write-Host "Quit WoW and start it again. After only a /reload, WoW still shows the old version number and skips new files." -ForegroundColor Yellow
} else {
    Write-Host "Type /reload in WoW. If the game shows another version, quit WoW and start it again." -ForegroundColor Green
}
Write-Host "Then type /hmate"
exit 0
