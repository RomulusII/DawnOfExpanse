# Dawn of Expanse test sunucusuna dagitim (https://akinayan.de/dawn/). deploy.bat cagirir.
# Adimlar: git kontrolu -> (-Test ile testler) -> basliksiz Godot web export -> zip -> scp
#          -> sunucuda D:\deploy\install-static.ps1 -Name dawn.
# Sunucu tarafi eski surumu www.prev olarak saklar, kokteki her dosyayi HTTPS'ten 200 bekler;
# gecmezse eski surume doner ve 1 ile cikar (cikti hangi dosyanin acilmadigini yazar).
# SSH anahtari bu repoya asla girmez (acik repo); yalnizca yolu kullanilir.
# Bu dosya ASCII kalir (Windows PowerShell 5.1 BOM'suz dosyayi ANSI okur).
param(
  [switch] $Test,        # dagitmadan once testleri ve UI duman testini kos (varsayilan: kosmaz)
  [switch] $AllowDirty,  # commit edilmemis degisiklik varken de dagit
  [switch] $AnyBranch    # main disindaki daldan dagit
)
$ErrorActionPreference = 'Stop'
$started = Get-Date
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
Set-Location $root

$sshHost = if ($env:DOE_DEPLOY_HOST) { $env:DOE_DEPLOY_HOST } else { 'Administrator@akinayan.de' }
$key = if ($env:DOE_DEPLOY_KEY) { $env:DOE_DEPLOY_KEY } else { "$env:USERPROFILE\.ssh\akinayan_server" }
$sshOpts = @('-i', $key, '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=20')
$siteName = 'dawn'
$siteUrl = 'https://akinayan.de/dawn/'
$godotVersion = '4.7.2'

function Step([string] $t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Fail([string] $t) { Write-Host "`nHATA: $t" -ForegroundColor Red; exit 1 }
function Check([string] $what) { if ($LASTEXITCODE -ne 0) { Fail "$what (cikis kodu $LASTEXITCODE)" } }

if (-not (Test-Path $key)) { Fail "SSH anahtari yok: $key" }

# Godot: DOE_GODOT, yoksa winget kurulumu (README). Surum determinizm geregi pinli.
$godot = $env:DOE_GODOT
if (-not $godot) {
  $godot = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*\Godot_v$godotVersion-stable_win64_console.exe" -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godot -or -not (Test-Path $godot)) { Fail "Godot $godotVersion konsol exe'si bulunamadi; DOE_GODOT ile yolunu ver" }
$templates = "$env:APPDATA\Godot\export_templates\$godotVersion.stable\web_nothreads_release.zip"
if (-not (Test-Path $templates)) { Fail "Godot web export sablonu yok: $templates" }

# --- git
Step 'Git'
$branch = git rev-parse --abbrev-ref HEAD
if ($branch -ne 'main' -and -not $AnyBranch) { Fail "main dalinda degilsin ($branch); yine de dagitmak icin -AnyBranch" }
# What the export reads: tracked changes anywhere, plus untracked files under the game folders.
# Checked again after the export: a parallel session may edit meanwhile.
function Get-Dirt { (@(git status --porcelain --untracked-files=no) + @(git status --porcelain --untracked-files=all -- core data game meta | Where-Object { $_ -like '`?`?*' })) -join "`n" }
$dirty = Get-Dirt
if ($dirty -and -not $AllowDirty) { Fail "commit edilmemis degisiklik var; yine de dagitmak icin -AllowDirty`n$dirty" }
git fetch -q origin
Check 'git fetch'
if ($branch -eq 'main') {
  $behind = [int](git rev-list --count HEAD..origin/main)
  if ($behind -gt 0) { Fail "origin/main $behind commit ileride; once git pull" }
  $ahead = [int](git rev-list --count origin/main..HEAD)
  if ($ahead -gt 0) { Write-Host "Uyari: $ahead commit henuz push edilmedi" -ForegroundColor Yellow }
}
$commit = (git rev-parse --short HEAD).Trim()
$subject = (git log -1 --format=%s).Trim()
if ($subject.Length -gt 70) { $subject = $subject.Substring(0, 70) + '...' }
if ($dirty) { $commit = "$commit+dirty" }
# Surum elle (project.godot), build numarasi commit sayisi (meta/build_info.gd).
$version = (Select-String -Path "$root\project.godot" -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
$build = [int](git rev-list --count HEAD)
Write-Host "$branch $commit $subject"
Write-Host "surum $version build $build"

# --- tests
if ($Test) {
  Step 'Testler'
  & $godot --headless --path $root --script res://tools/run_tests.gd | Out-Host
  Check 'testler'
  Step 'UI duman testi'
  & $godot --headless --path $root --script res://tools/ui_smoke.gd | Out-Host
  Check 'UI duman testi'
}

# --- export
Step "Web export (Godot $godotVersion, basliksiz)"
$out = Join-Path $root 'build\web'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory $out | Out-Null
$exportStart = Get-Date
# Oyun build kimligini res://build_info.json'dan okur; yalnizca export icin yazilir.
$buildInfo = Join-Path $root 'build_info.json'
Set-Content $buildInfo ('{"build": ' + $build + ', "commit": "' + $commit + '", "date": "' + (Get-Date -Format 'yyyy-MM-dd') + '"}') -Encoding ASCII
& $godot --headless --path $root --export-release 'Web' "$out\index.html" | Out-Host
$exportCode = $LASTEXITCODE
Remove-Item $buildInfo -ErrorAction SilentlyContinue
if ($exportCode -ne 0) { Fail "godot export (cikis kodu $exportCode)" }
# Godot can report an error and still return 0; the export must have written these just now.
foreach ($f in 'index.html', 'index.js', 'index.wasm', 'index.pck') {
  $item = Get-Item "$out\$f" -ErrorAction SilentlyContinue
  if (-not $item -or $item.LastWriteTime -lt $exportStart.AddSeconds(-2)) { Fail "export $f yazmadi (eski build dagitilmaz)" }
}
# Eski surumde kalan telefonlar: acilista version.txt ile karsilastirip onbellegi bosaltir.
$html = [IO.File]::ReadAllText("$out\index.html")
$check = [IO.File]::ReadAllText((Join-Path $root 'tools\deploy\stale_check.html')).Replace('__BUILD__', "$build")
if (-not $html.Contains('</head>')) { Fail 'index.html icinde </head> yok' }
[IO.File]::WriteAllText("$out\index.html", $html.Replace('</head>', $check + '</head>'), (New-Object Text.UTF8Encoding $false))
Set-Content "$out\version.txt" "version=$version`r`nbuild=$build`r`ncommit=$commit`r`nsubject=$subject`r`nbuilt=$(Get-Date -Format s)" -Encoding ASCII

# --- package
Step 'Paketleniyor'
# TEMP may be an 8.3 short path (AKIN~1...), which Remove-Item -Recurse in PS 5.1 cannot handle
$stage = Join-Path (Get-Item $env:TEMP).FullName 'deploy-dawn'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory $stage | Out-Null
# the folder CONTENTS, not the folder: the server expects files in the zip root
Compress-Archive "$out\*" "$stage\site.zip"
if ((Get-Dirt) -ne $dirty) { Fail "export sirasinda calisma agacinda dosyalar degisti (paralel oturum?); yeniden dene`n$(Get-Dirt)" }
'site.zip {0:N1} MB' -f ((Get-Item "$stage\site.zip").Length / 1MB)

# --- upload and install
Step "Yukleniyor ($sshHost)"
ssh @sshOpts $sshHost "powershell -NoProfile -Command New-Item -ItemType Directory -Force -Path C:\Windows\Temp\deploy-$siteName" | Out-Null
Check 'ssh (klasor)'
scp -q @sshOpts "$stage\site.zip" "${sshHost}:C:/Windows/Temp/deploy-$siteName/site.zip"
Check 'scp'

Step 'Sunucuda kuruluyor'
ssh @sshOpts $sshHost "powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File D:\deploy\install-static.ps1 -Name $siteName -Commit $commit"
Check 'sunucu kurulumu (saglik kontrolu gecmediyse eski surum geri geldi)'

Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
$took = [int]((Get-Date) - $started).TotalSeconds
Write-Host "`nDagitildi: $commit ($([int]($took / 60)) dk $($took % 60) sn) -> $siteUrl" -ForegroundColor Green
