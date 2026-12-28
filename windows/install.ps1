# Biên dịch và cài Corgi Cursor cho người dùng hiện tại. Không cần quyền admin, không tải gì từ mạng.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$target = Join-Path $env:LOCALAPPDATA 'Programs\CorgiCursor'
$exe = Join-Path $target 'CorgiCursor.exe'
$build = Join-Path $env:TEMP ('CorgiCursor-' + [guid]::NewGuid().ToString('N'))

try {
    # Sprite nằm cạnh file này trong bản zip, hoặc ở thư mục macOS trong repo.
    $sprites = @((Join-Path $here 'sprites'), (Join-Path $here '..\CorgiCursor\Sprites')) |
        Where-Object { Test-Path (Join-Path $_ 'idle.png') } | Select-Object -First 1
    if (-not $sprites -or -not (Test-Path (Join-Path $here 'src\Program.cs'))) {
        throw 'Thiếu file. Hãy giải nén toàn bộ file zip ra một thư mục rồi chạy lại install.bat.'
    }

    # csc.exe và WPF của .NET Framework 4.7.2 trở lên có sẵn trong Windows 10 (1803+) và Windows 11.
    $release = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue).Release
    if (-not $release -or $release -lt 461808) { throw 'Cần .NET Framework 4.7.2 trở lên. Hãy chạy Windows Update rồi thử lại.' }
    $net = @("$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319", "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319") |
        Where-Object { Test-Path (Join-Path $_ 'csc.exe') } | Select-Object -First 1
    if (-not $net) { throw 'Không tìm thấy csc.exe của .NET Framework.' }

    Write-Host 'Đang biên dịch...'
    New-Item -ItemType Directory -Force $build | Out-Null
    $built = Join-Path $build 'CorgiCursor.exe'
    $references = 'System.dll', 'System.Core.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll', 'System.Xaml.dll',
        'WPF\WindowsBase.dll', 'WPF\PresentationCore.dll', 'WPF\PresentationFramework.dll' | ForEach-Object { '/reference:' + (Join-Path $net $_) }
    $arguments = @('/nologo', '/target:winexe', '/platform:anycpu', '/optimize+', '/codepage:65001', "/out:$built",
        ('/win32manifest:' + (Join-Path $here 'app.manifest')), ('/win32icon:' + (Join-Path $here 'corgi.ico'))) + $references +
        (Get-ChildItem (Join-Path $here 'src') -Filter *.cs | ForEach-Object { $_.FullName })
    & (Join-Path $net 'csc.exe') $arguments
    if ($LASTEXITCODE -ne 0) { throw 'Biên dịch lỗi. Hãy chụp lại phần chữ ở trên.' }

    Write-Host 'Đang cài...'
    Get-Process CorgiCursor -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force -PassThru | Wait-Process -Timeout 10
    New-Item -ItemType Directory -Force (Join-Path $target 'sprites') | Out-Null
    Copy-Item $built $exe -Force
    Copy-Item (Join-Path $sprites '*.png') (Join-Path $target 'sprites') -Force
    Copy-Item (Join-Path $here 'thumbs.png') (Join-Path $target 'sprites') -Force
    Copy-Item (Join-Path $here 'cat_thumbs.png') (Join-Path $target 'sprites') -Force
    Copy-Item (Join-Path $here 'uninstall.ps1') $target -Force

    $shell = New-Object -ComObject WScript.Shell
    foreach ($folder in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
        try {
            $link = $shell.CreateShortcut((Join-Path $folder 'Corgi Cursor.lnk'))
            $link.TargetPath = $exe
            $link.WorkingDirectory = $target
            $link.Save()
        }
        catch { Write-Host "Không tạo được lối tắt trong $folder, bỏ qua." -ForegroundColor Yellow }
    }

    # Mục trong Settings > Apps để gỡ cài đặt.
    $entry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\CorgiCursor'
    New-Item $entry -Force | Out-Null
    Set-ItemProperty $entry DisplayName 'Corgi Cursor'
    Set-ItemProperty $entry DisplayVersion '0.4'
    Set-ItemProperty $entry DisplayIcon $exe
    Set-ItemProperty $entry InstallLocation $target
    Set-ItemProperty $entry UninstallString ('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $target 'uninstall.ps1') + '"')
    Set-ItemProperty $entry NoModify 1 -Type DWord
    Set-ItemProperty $entry NoRepair 1 -Type DWord

    Start-Process $exe -WorkingDirectory $target
    Write-Host 'Xong! Corgi đang chạy. Bấm biểu tượng corgi ở khay hệ thống (góc phải thanh taskbar) để mở bảng điều khiển.' -ForegroundColor Green
}
catch {
    Write-Host ('LỖI: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
finally {
    if (Test-Path $build) { Remove-Item $build -Recurse -Force -ErrorAction SilentlyContinue }
}
