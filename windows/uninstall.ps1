# Removes Corgi Cursor of the current user.
$ErrorActionPreference = 'Stop'
$target = Join-Path $env:LOCALAPPDATA 'Programs\CorgiCursor'
$exe = Join-Path $target 'CorgiCursor.exe'
Get-Process CorgiCursor -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force -PassThru | Wait-Process -Timeout 10
Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' CorgiCursor -ErrorAction SilentlyContinue
foreach ($key in 'HKCU:\Software\CorgiCursor', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\CorgiCursor') {
    if (Test-Path $key) { Remove-Item $key -Recurse -Force }
}
foreach ($folder in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    $link = Join-Path $folder 'Corgi Cursor.lnk'
    if (Test-Path $link) { Remove-Item $link -Force }
}
Set-Location $env:TEMP
if (Test-Path $target) { Remove-Item $target -Recurse -Force }
Write-Host 'Đã gỡ Corgi Cursor.'
