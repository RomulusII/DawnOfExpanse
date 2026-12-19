# Dawn of Expanse telemetri sunucusunu kurar ya da gunceller.
#   powershell -ExecutionPolicy Bypass -File tools\telemetry\install.ps1
#
# 1. Token'lar yoksa uretir (3 adet: web yazma, native yazma, okuma) ve
#    tools\telemetry\tokens.local.json'a yazar (git'e girmez).
# 2. Oyunun okuyacagi res://telemetry.json'i yazar: uc nokta + YALNIZ yazma
#    token'lari (oyunla birlikte disa aktarilir; gizli degildir, bkz. log.php).
# 3. pull.js'in okuyacagi tools\telemetry\pull.config.json'i yazar: uc nokta +
#    YALNIZ okuma token'i (hicbir build'e girmez).
# 4. log.php'yi token'larla doldurup sunucuya koyar:
#    C:\inetpub\vhosts\akinayan.de\httpdocs\dawnlog\log.php
#    Oyunun klasorunun (D:\dawn\www) disinda: o klasor her dagitimda silinip
#    yeniden kopyalanir.
# Token'lar varsa yeniden uretilmez: dagitilmis build'ler yazmaya devam etsin.
# Bu dosya ASCII kalir (PowerShell 5.1 ANSI okur).
$ErrorActionPreference = 'Stop'
# Cift tiklayinca pencere sonucu gostermeden kapanmasin.
trap { Write-Host "HATA: $_" -ForegroundColor Red; Read-Host 'Kapatmak icin Enter'; exit 1 }
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$here = $PSScriptRoot
$sshHost = if ($env:DOE_DEPLOY_HOST) { $env:DOE_DEPLOY_HOST } else { 'Administrator@akinayan.de' }
$key = if ($env:DOE_DEPLOY_KEY) { $env:DOE_DEPLOY_KEY } else { "$env:USERPROFILE\.ssh\akinayan_server" }
$sshOpts = @('-i', $key, '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=20')
$endpoint = 'https://akinayan.de/dawnlog/log.php'
$remoteDir = 'C:\inetpub\vhosts\akinayan.de\httpdocs\dawnlog'

function New-Token {
  $bytes = New-Object byte[] 24
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  return ([BitConverter]::ToString($bytes) -replace '-', '').ToLower()
}
function Write-Utf8([string] $path, [string] $text) {
  [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false))
}

$tokPath = Join-Path $here 'tokens.local.json'
if (Test-Path $tokPath) {
  $tok = Get-Content $tokPath -Raw | ConvertFrom-Json
  Write-Host "token'lar var: $tokPath"
} else {
  $tok = [pscustomobject]@{ web = New-Token; native = New-Token; read = New-Token }
  Write-Utf8 $tokPath ($tok | ConvertTo-Json)
  Write-Host "token'lar uretildi: $tokPath"
}

Write-Utf8 (Join-Path $root 'telemetry.json') (@{ endpoint = $endpoint; web = $tok.web; native = $tok.native } | ConvertTo-Json)
Write-Utf8 (Join-Path $here 'pull.config.json') (@{ endpoint = $endpoint; readToken = $tok.read } | ConvertTo-Json)
Write-Host 'telemetry.json ve pull.config.json yazildi'

$php = [IO.File]::ReadAllText((Join-Path $here 'server\log.php'))
$php = $php.Replace("'BUNU_DEGISTIR_NATIVE'", "'$($tok.native)'").Replace("'BUNU_DEGISTIR_WEB'", "'$($tok.web)'").Replace("'BUNU_DEGISTIR_OKUMA'", "'$($tok.read)'")
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'dawnlog-log.php'
Write-Utf8 $tmp $php
try {
  # Uzak kabuk cmd'dir: boru (|) ve tirnak kullanilmaz.
  ssh @sshOpts $sshHost "if not exist $remoteDir mkdir $remoteDir"
  if ($LASTEXITCODE -ne 0) { throw 'ssh (klasor) basarisiz' }
  scp -q @sshOpts $tmp "${sshHost}:$($remoteDir -replace '\\','/')/log.php"
  if ($LASTEXITCODE -ne 0) { throw 'scp basarisiz' }
  # Kayit klasoru: yalniz ona site havuzunun (IIS APPPOOL\akinayan.de) yazma
  # izni verilir; log.php'nin kendisi web kullanicisina salt okunur kalir.
  # Komut uzak PowerShell'e kodlu gider: cmd tirnak ve bosluklari bozmasin.
  $grant = "New-Item -ItemType Directory -Force -Path '$remoteDir\logs' | Out-Null; " +
    "icacls '$remoteDir\logs' /grant 'IIS APPPOOL\akinayan.de:(OI)(CI)M' | Out-Null"
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($grant))
  ssh @sshOpts $sshHost "powershell -NoProfile -EncodedCommand $enc"
  if ($LASTEXITCODE -ne 0) { throw 'ssh (kayit klasoru izni) basarisiz' }
} finally {
  Remove-Item $tmp -ErrorAction SilentlyContinue
}
Write-Host "log.php yuklendi -> $endpoint"

$ping = Invoke-WebRequest -UseBasicParsing "$endpoint`?ping=1" -TimeoutSec 30
Write-Host "ping: $($ping.Content.Trim())"
$state = Invoke-WebRequest -UseBasicParsing "$endpoint`?t=$($tok.read)&ping=1" -TimeoutSec 30
Write-Host $state.Content
Read-Host 'Bitti. Kapatmak icin Enter'
