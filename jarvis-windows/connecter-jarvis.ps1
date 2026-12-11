# ============================================================================
#  Jarvis - connexions en une seule etape (Windows)
#   1. cles API Claude (Anthropic) et ChatGPT (OpenAI), saisies masquees
#   2. modules : cloud, recherche web, navigateur (Playwright/Chromium)
#   3. Obsidian : detection automatique du coffre + indexation
#   4. agent avec outils : web, navigateur, fichiers, commandes (installations)
#   5. raccourcis Bureau : Jarvis / Jarvis Claude / Jarvis GPT / Jarvis local
#  A lancer APRES installer-jarvis-voix.ps1.
# ============================================================================
$ErrorActionPreference = 'Stop'

$ClaudeModel = 'claude-sonnet-5-5'
$GptModel    = 'gpt-5'
$LocalModel  = 'qwen3.5:2b'

$root   = Join-Path $env:LOCALAPPDATA 'OpenJarvis'
$src    = Join-Path $root 'src'
$shim   = Join-Path $root 'bin\jarvis.cmd'
$cfg    = Join-Path $env:USERPROFILE '.openjarvis\config.toml'
$utf8   = New-Object System.Text.UTF8Encoding $false

function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [ok] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "    [!] $m"  -ForegroundColor Yellow }

if (-not (Test-Path $shim)) { throw "OpenJarvis introuvable ($shim). Lance d'abord l'installeur officiel." }
if (-not (Test-Path $cfg))  { throw "Config introuvable ($cfg). Lance d'abord installer-jarvis-voix.ps1." }

$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
            [Environment]::GetEnvironmentVariable('Path', 'User')

function Read-Secret($prompt) {
    $s = Read-Host -AsSecureString $prompt
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringAuto($b).Trim() }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}
function Save-Key($name, $value) {
    [Environment]::SetEnvironmentVariable($name, $value, 'User')
    Set-Item -Path "Env:$name" -Value $value
}

# ---------------------------------------------------------------------------
Step "1/5 Cles API (laisser vide + Entree pour passer / garder l'actuelle)"
Write-Host "    Claude  : https://console.anthropic.com  -> API Keys (commence par sk-ant-)"
Write-Host "    ChatGPT : https://platform.openai.com/api-keys (commence par sk-)"
Write-Host "    Attention : un abonnement Claude Pro / ChatGPT Plus ne suffit pas, il faut des credits API."
$k = Read-Secret "    Cle Anthropic (Claude)"
if ($k) { Save-Key 'ANTHROPIC_API_KEY' $k; Ok "Cle Claude enregistree" }
$k = Read-Secret "    Cle OpenAI (ChatGPT)"
if ($k) { Save-Key 'OPENAI_API_KEY' $k; Ok "Cle ChatGPT enregistree" }
$k = $null
$hasClaude = [bool][Environment]::GetEnvironmentVariable('ANTHROPIC_API_KEY', 'User')
$hasGpt    = [bool][Environment]::GetEnvironmentVariable('OPENAI_API_KEY', 'User')

# ---------------------------------------------------------------------------
Step "2/5 Modules : cloud + recherche web + navigateur (quelques minutes)"
Push-Location $src
try {
    & uv sync --extra desktop --extra voice --extra inference-cloud --extra tools-search --extra browser --group desktop-native
    if ($LASTEXITCODE -ne 0) { throw "uv sync a echoue (code $LASTEXITCODE)" }
    & uv run playwright install chromium
    if ($LASTEXITCODE -ne 0) { throw "installation de Chromium (Playwright) a echoue" }
} finally { Pop-Location }
Ok "Modules installes"

# ---------------------------------------------------------------------------
Step "3/5 Obsidian"
$vaults = @()
$obsJson = Join-Path $env:APPDATA 'obsidian\obsidian.json'
if (Test-Path $obsJson) {
    $j = Get-Content $obsJson -Raw | ConvertFrom-Json
    if ($j.vaults) { $vaults = @($j.vaults.PSObject.Properties | ForEach-Object { $_.Value.path } | Where-Object { Test-Path $_ }) }
}
$vault = $null
if ($vaults.Count -eq 1) {
    $vault = $vaults[0]
} elseif ($vaults.Count -gt 1) {
    for ($i = 0; $i -lt $vaults.Count; $i++) { Write-Host "    [$($i+1)] $($vaults[$i])" }
    $n = Read-Host "    Numero du coffre a connecter"
    $vault = $vaults[[int]$n - 1]
} else {
    $vault = Read-Host "    Chemin de ton coffre Obsidian (vide = passer)"
}
if ($vault) {
    & $shim connect --path "$vault" obsidian
    if ($LASTEXITCODE -eq 0) { Ok "Obsidian connecte : $vault" } else { Warn "Connexion Obsidian echouee (voir message ci-dessus)" }
} else { Warn "Obsidian passe" }

# ---------------------------------------------------------------------------
Step "4/5 Agent avec outils (web, navigateur, fichiers, commandes)"
if     ($hasClaude) { $engine = 'cloud';  $model = $ClaudeModel }
elseif ($hasGpt)    { $engine = 'cloud';  $model = $GptModel }
else                { $engine = 'ollama'; $model = $LocalModel }

Copy-Item $cfg "$cfg.bak2" -Force
$text = [IO.File]::ReadAllText($cfg)
foreach ($s in 'engine', 'intelligence', 'agent', 'tools') {
    $text = [regex]::Replace($text, "(?ms)^\[$s\][ \t]*\r?\n.*?(?=^\[|\z)", '')
}
$block = @"

[engine]
default = "$engine"

[intelligence]
default_model = "$model"

[agent]
default_agent = "orchestrator"
max_turns = 15

[tools]
enabled = [
    "web_search",
    "browser_navigate", "browser_extract", "browser_click", "browser_type", "browser_screenshot",
    "knowledge_search",
    "shell_exec", "file_read", "file_write", "code_interpreter",
    "think", "calculator",
]
"@
[IO.File]::WriteAllText($cfg, $text.TrimEnd() + "`r`n" + $block + "`r`n", $utf8)
Ok "Modele par defaut : $model ($engine) - ancienne config : $cfg.bak2"

# ---------------------------------------------------------------------------
Step "5/5 Raccourcis sur le Bureau"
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
    Ok "Raccourci '$name'"
}
New-JarvisShortcut 'Jarvis'         'chat --voice'
New-JarvisShortcut 'Jarvis (texte)' 'chat'
New-JarvisShortcut 'Jarvis local'   "chat --voice -e ollama -m $LocalModel"
if ($hasClaude) { New-JarvisShortcut 'Jarvis Claude' "chat --voice -e cloud -m $ClaudeModel" }
if ($hasGpt)    { New-JarvisShortcut 'Jarvis GPT'    "chat --voice -e cloud -m $GptModel" }

Write-Host "`n=============================================" -ForegroundColor Green
Write-Host " Termine ! Raccourcis sur le Bureau."             -ForegroundColor Green
Write-Host " Avant chaque commande systeme (installation...)," -ForegroundColor Green
Write-Host " Jarvis te demande confirmation : reponds o / n."  -ForegroundColor Green
Write-Host "=============================================`n"   -ForegroundColor Green
