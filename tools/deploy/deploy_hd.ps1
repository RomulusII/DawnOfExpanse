# Yuksek cozunurluklu uzay dokularini (game/hd_tex.gd) test sunucusuna yukler.
# Oyunun deploy'undan ayridir: dosyalar D:\dawn\hd altinda durur, /dawn-hd/ adresinden sunulur
# (IIS sanal dizini bir kez elle kurulur). Dosyalar tools/make_space_tex.gd "hd" ile uretilir.
# SSH anahtari bu repoya asla girmez; yalnizca yolu kullanilir. Bu dosya ASCII kalir.
param(
  [Parameter(Mandatory)] [string] $From,   # uretilen klasor (icinde *.bin)
  [int] $Version = 4                       # HdTex.VERSION
)
$ErrorActionPreference = 'Stop'
$sshHost = if ($env:DOE_DEPLOY_HOST) { $env:DOE_DEPLOY_HOST } else { 'Administrator@akinayan.de' }
$key = if ($env:DOE_DEPLOY_KEY) { $env:DOE_DEPLOY_KEY } else { "$env:USERPROFILE\.ssh\akinayan_server" }
$sshOpts = @('-i', $key, '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=20')
if (-not (Test-Path $key)) { Write-Host "SSH anahtari yok: $key" -ForegroundColor Red; exit 1 }
$files = Get-ChildItem $From -Filter *.bin
if (-not $files) { Write-Host "$From icinde .bin yok" -ForegroundColor Red; exit 1 }
$dir = "D:\dawn\hd\v$Version"
ssh @sshOpts $sshHost "powershell -NoProfile -Command New-Item -ItemType Directory -Force -Path $dir" | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host 'ssh (klasor)' -ForegroundColor Red; exit 1 }
# Surumlu adres degismez: tarayici uzun sure onbellekte tutsun.
$cfg = Join-Path (Get-Item $env:TEMP).FullName 'dawn-hd-web.config'
Set-Content $cfg '<?xml version="1.0" encoding="UTF-8"?><configuration><system.webServer><staticContent><clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="365.00:00:00" /></staticContent></system.webServer></configuration>' -Encoding ASCII
scp -q @sshOpts $cfg "${sshHost}:D:/dawn/hd/web.config"
if ($LASTEXITCODE -ne 0) { Write-Host 'scp (web.config)' -ForegroundColor Red; exit 1 }
foreach ($f in $files) {
  '{0} {1:N1} MB' -f $f.Name, ($f.Length / 1MB)
  scp -q @sshOpts $f.FullName "${sshHost}:D:/dawn/hd/v$Version/$($f.Name)"
  if ($LASTEXITCODE -ne 0) { Write-Host "scp $($f.Name)" -ForegroundColor Red; exit 1 }
}
Write-Host "Yuklendi: $dir" -ForegroundColor Green
