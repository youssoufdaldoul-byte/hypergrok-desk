# ============================================================================
#  Jarvis HUD - interface Mark-LVIII branchee sur ton OpenJarvis (Windows)
#   1. telecharge Mark-LVIII (FatihMakes, licence CC BY-NC : usage perso)
#   2. cree son environnement Python + installe ses dependances
#      (+ faster-whisper pour l'ecoute, piper-tts pour la voix)
#   3. cree un lanceur : demarre le serveur Jarvis (Claude + outils) puis le HUD
#   4. cree le raccourci "Jarvis HUD" sur le Bureau
#  A lancer APRES installer-jarvis-voix.ps1 et connecter-jarvis.ps1.
# ============================================================================
$ErrorActionPreference = 'Stop'

$jroot = Join-Path $env:LOCALAPPDATA 'OpenJarvis'
$shim  = Join-Path $jroot 'bin\jarvis.cmd'
$mark  = Join-Path $env:LOCALAPPDATA 'MarkLVIII'
$py    = Join-Path $mark '.venv\Scripts\python.exe'

function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [ok] $m" -ForegroundColor Green }

if (-not (Test-Path $shim)) { throw "OpenJarvis introuvable ($shim). Lance d'abord l'installeur officiel." }

$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
            [Environment]::GetEnvironmentVariable('Path', 'User')

# ---------------------------------------------------------------------------
Step "1/4 Telechargement de Mark-LVIII"
if (Test-Path (Join-Path $mark '.git')) {
    & git -C $mark pull --ff-only
} else {
    & git clone --depth 1 https://github.com/FatihMakes/Mark-LVIII.git $mark
}
if ($LASTEXITCODE -ne 0) { throw "git a echoue (code $LASTEXITCODE)" }
Ok "Mark-LVIII dans $mark"

# ---------------------------------------------------------------------------
Step "2/4 Environnement Python + dependances (5 a 15 minutes)"
Push-Location $mark
try {
    if (-not (Test-Path $py)) {
        & uv venv --seed --python 3.12 .venv
        if ($LASTEXITCODE -ne 0) { throw "creation de l'environnement Python echouee" }
    }
    & $py setup.py
    if ($LASTEXITCODE -ne 0) { throw "setup.py de Mark-LVIII a echoue" }
    & $py -m pip install faster-whisper piper-tts
    if ($LASTEXITCODE -ne 0) { throw "installation ecoute/voix echouee" }
} finally { Pop-Location }
Ok "Dependances installees"

# ---------------------------------------------------------------------------
Step "3/4 Creation du lanceur"
$launcher = Join-Path $mark 'lancer-jarvis-hud.ps1'
$launcherCode = @'
# Lanceur Jarvis HUD : serveur OpenJarvis (port 8000) puis interface Mark-LVIII
$shim = Join-Path $env:LOCALAPPDATA 'OpenJarvis\bin\jarvis.cmd'
$mark = Join-Path $env:LOCALAPPDATA 'MarkLVIII'
function Test-Jarvis {
    try { Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8000/health' -TimeoutSec 2 | Out-Null; return $true }
    catch { return $false }
}
if (-not (Test-Jarvis)) {
    Write-Host "Demarrage du cerveau Jarvis (serveur)..." -ForegroundColor Cyan
    $env:JARVIS_SKIP_MODEL_PICK = '1'
    Start-Process -FilePath $shim -ArgumentList 'serve', '--port', '8000', '-a', 'orchestrator' -WindowStyle Minimized
    for ($i = 0; $i -lt 60 -and -not (Test-Jarvis); $i++) { Start-Sleep -Seconds 2 }
}
if (Test-Jarvis) { Write-Host "Cerveau Jarvis pret sur http://127.0.0.1:8000/v1" -ForegroundColor Green }
else { Write-Host "Le serveur Jarvis ne repond pas : ouvre sa fenetre (barre des taches) pour voir l'erreur." -ForegroundColor Yellow }
Set-Location $mark
& (Join-Path $mark '.venv\Scripts\python.exe') main.py
'@
[IO.File]::WriteAllText($launcher, $launcherCode, (New-Object System.Text.UTF8Encoding $false))
Ok "Lanceur : $launcher"

# ---------------------------------------------------------------------------
Step "4/4 Raccourci 'Jarvis HUD' sur le Bureau"
$wsh = New-Object -ComObject WScript.Shell
$lnk = $wsh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Jarvis HUD.lnk'))
$lnk.TargetPath       = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$lnk.Arguments        = "-ExecutionPolicy Bypass -File `"$launcher`""
$lnk.WorkingDirectory = $mark
$ico = Join-Path $mark 'config\jarvis.ico'
if (Test-Path $ico) { $lnk.IconLocation = $ico }
$lnk.Save()
Ok "Raccourci 'Jarvis HUD' cree"

Write-Host "`n=============================================" -ForegroundColor Green
Write-Host " Termine ! Double-clique sur 'Jarvis HUD'."        -ForegroundColor Green
Write-Host " Au 1er lancement, regle le moteur dans le HUD :"  -ForegroundColor Green
Write-Host "   adresse http://127.0.0.1:8000/v1"                -ForegroundColor Green
Write-Host "   modele  claude-sonnet-5-5"                       -ForegroundColor Green
Write-Host "=============================================`n"   -ForegroundColor Green
