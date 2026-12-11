# ============================================================================
#  Jarvis - configuration en une seule etape (Windows)
#   1. installe le module voix (Kokoro + Whisper)
#   2. regle la config : moteur Ollama, modele, voix francaise
#   3. verifie que le modele est present
#   4. cree les raccourcis "Jarvis" (voix) et "Jarvis (texte)" sur le Bureau
#  Prerequis : l'installeur officiel OpenJarvis doit deja avoir tourne.
# ============================================================================
$ErrorActionPreference = 'Stop'

$Model   = 'qwen3.5:2b'   # mettre 'qwen3.5:9b' si le PC a 16 Go de RAM ou plus
$VoiceId = 'ff_siwis'     # voix francaise ; 'bm_george' = voix "Jarvis" anglaise

$root   = Join-Path $env:LOCALAPPDATA 'OpenJarvis'
$src    = Join-Path $root 'src'
$shim   = Join-Path $root 'bin\jarvis.cmd'
$cfgDir = Join-Path $env:USERPROFILE '.openjarvis'
$cfg    = Join-Path $cfgDir 'config.toml'
$utf8   = New-Object System.Text.UTF8Encoding $false

function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [ok] $m" -ForegroundColor Green }

if (-not (Test-Path $shim)) {
    throw "OpenJarvis introuvable ($shim). Lance d'abord : irm https://open-jarvis.github.io/OpenJarvis/install.ps1 | iex"
}

# Recharge le PATH (uv, ollama) sans avoir a rouvrir PowerShell
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
            [Environment]::GetEnvironmentVariable('Path', 'User')

# ---------------------------------------------------------------------------
Step "1/4 Installation du module voix (5 a 10 minutes la premiere fois)"
Push-Location $src
try {
    & uv sync --extra desktop --extra voice --group desktop-native
    if ($LASTEXITCODE -ne 0) { throw "uv sync a echoue (code $LASTEXITCODE)" }
} finally { Pop-Location }
Ok "Module voix installe"

# ---------------------------------------------------------------------------
Step "2/4 Configuration : moteur Ollama + voix francaise"
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
$text = ''
if (Test-Path $cfg) {
    Copy-Item $cfg "$cfg.bak" -Force
    $text = [IO.File]::ReadAllText($cfg)
    Ok "Sauvegarde de l'ancienne config : $cfg.bak"
}
# Retire les anciennes sections [engine], [intelligence], [speech]
# (les sous-sections comme [engine.ollama] sont conservees)
foreach ($s in 'engine', 'intelligence', 'speech') {
    $text = [regex]::Replace($text, "(?ms)^\[$s\][ \t]*\r?\n.*?(?=^\[|\z)", '')
}
$block = @"

[engine]
default = "ollama"

[intelligence]
default_model = "$Model"

[speech]
backend = "faster-whisper"
model = "small"
language = "fr"
compute_type = "int8"
tts_backend = "kokoro"
voice_id = "$VoiceId"
voice_speed = 1.0
"@
[IO.File]::WriteAllText($cfg, $text.TrimEnd() + "`r`n" + $block + "`r`n", $utf8)
Ok "Config ecrite : $cfg"

# ---------------------------------------------------------------------------
Step "3/4 Verification du modele $Model"
$list = (& ollama list) -join "`n"
if ($list -notmatch [regex]::Escape($Model)) {
    & ollama pull $Model
    if ($LASTEXITCODE -ne 0) { throw "ollama pull $Model a echoue" }
}
Ok "Modele $Model disponible"

# ---------------------------------------------------------------------------
Step "4/4 Creation des raccourcis sur le Bureau"
$desktop = [Environment]::GetFolderPath('Desktop')
$icon    = Join-Path $src 'frontend\src-tauri\icons\icon.ico'
$wsh     = New-Object -ComObject WScript.Shell

function New-JarvisShortcut($name, $jarvisArgs) {
    $lnk = $wsh.CreateShortcut((Join-Path $desktop "$name.lnk"))
    $lnk.TargetPath       = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments        = "-NoExit -ExecutionPolicy Bypass -Command `"`$env:JARVIS_SKIP_MODEL_PICK='1'; & '$shim' $jarvisArgs`""
    $lnk.WorkingDirectory = $env:USERPROFILE
    if (Test-Path $icon) { $lnk.IconLocation = $icon }
    $lnk.Save()
    Ok "Raccourci '$name' cree"
}
New-JarvisShortcut 'Jarvis'         'chat --voice'
New-JarvisShortcut 'Jarvis (texte)' 'chat'

Write-Host "`n=============================================" -ForegroundColor Green
Write-Host " Termine ! Double-clique sur 'Jarvis' sur ton Bureau." -ForegroundColor Green
Write-Host " Parle, fais une pause : il repond a voix haute."    -ForegroundColor Green
Write-Host "=============================================`n"     -ForegroundColor Green
