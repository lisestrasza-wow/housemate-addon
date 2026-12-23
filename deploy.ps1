$RepoDir = "F:\wow-code\housemate-addon"
$WowAddonDir = "F:\WoW\World of Warcraft\_retail_\Interface\AddOns\DecorAppraisalDev"
$DownloadsDir = "$env:USERPROFILE\Downloads"

$LatestZip = Get-ChildItem -Path $DownloadsDir -Filter "*.zip" |
    Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-10) } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if ($LatestZip) {
    Write-Host "[1/2] Extracting $($LatestZip.Name) into $RepoDir..." -ForegroundColor Cyan
    Expand-Archive -Path $LatestZip.FullName -DestinationPath $RepoDir -Force
} else {
    Write-Host "[1/2] No recent ZIP in Downloads - syncing current repo files..." -ForegroundColor Yellow
}

Write-Host "[2/2] Deploying to WoW AddOns ($WowAddonDir)..." -ForegroundColor Green
robocopy $RepoDir $WowAddonDir /MIR /XD .git .vscode /XF *.md .claudeignore .ignore deploy.ps1 | Out-Null

Write-Host "[DONE] Ready to /reload in World of Warcraft!" -ForegroundColor Green
