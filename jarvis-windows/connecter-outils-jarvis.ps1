# ============================================================================
#  Jarvis - outils supplementaires (Windows)
#   1. GitHub : serveur MCP officiel (github/github-mcp-server) + ton token
#   2. Jarvis : active les serveurs MCP dans la config
#   3. HUD Mark-LVIII : utilise les outils de Jarvis (Obsidian, web,
#      navigateur, GitHub, installations) au lieu des siens
#  FERME le HUD et la fenetre du serveur Jarvis AVANT de lancer ce script.
# ============================================================================
$ErrorActionPreference = 'Stop'

$cfgDir  = Join-Path $env:USERPROFILE '.openjarvis'
$cfg     = Join-Path $cfgDir 'config.toml'
$mcpJson = Join-Path $cfgDir 'mcp-servers.json'
$ghDir   = Join-Path $env:LOCALAPPDATA 'github-mcp-server'
$ghExe   = Join-Path $ghDir 'github-mcp-server.exe'
$markCfg = Join-Path $env:LOCALAPPDATA 'MarkLVIII\config\api_keys.json'
$utf8    = New-Object System.Text.UTF8Encoding $false

function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [ok] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "    [!] $m"  -ForegroundColor Yellow }

if (-not (Test-Path $cfg)) { throw "Config Jarvis introuvable ($cfg)." }

# ---------------------------------------------------------------------------
Step "1/3 GitHub"
Write-Host "    Cree un token : https://github.com/settings/personal-access-tokens/new"
Write-Host "    (Fine-grained, acces a tes depots, droits Contents/Issues/Pull requests en Read and write)"
$s = Read-Host -AsSecureString "    Token GitHub (vide + Entree = passer / garder l'actuel)"
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $tok = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b).Trim() }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
if ($tok) {
    [Environment]::SetEnvironmentVariable('GITHUB_PERSONAL_ACCESS_TOKEN', $tok, 'User')
    Ok "Token GitHub enregistre"
}
$tok = $null
$hasGh = [bool][Environment]::GetEnvironmentVariable('GITHUB_PERSONAL_ACCESS_TOKEN', 'User')

$servers = @()
if ($hasGh) {
    if (-not (Test-Path $ghExe)) {
        $rel   = Invoke-RestMethod 'https://api.github.com/repos/github/github-mcp-server/releases/latest' -Headers @{ 'User-Agent' = 'jarvis-setup' }
        $asset = $rel.assets | Where-Object { $_.name -match 'Windows_x86_64\.zip$' } | Select-Object -First 1
        if (-not $asset) { throw "Binaire Windows de github-mcp-server introuvable dans la derniere version." }
        $zip = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip
        New-Item -ItemType Directory -Force -Path $ghDir | Out-Null
        Expand-Archive $zip -DestinationPath $ghDir -Force
        Remove-Item $zip -ErrorAction SilentlyContinue
        $found = Get-ChildItem $ghDir -Recurse -Filter 'github-mcp-server.exe' | Select-Object -First 1
        if (-not $found) { throw "github-mcp-server.exe introuvable apres extraction." }
        if ($found.FullName -ne $ghExe) { Copy-Item $found.FullName $ghExe -Force }
        Ok "Serveur MCP GitHub $($rel.tag_name) installe"
    } else { Ok "Serveur MCP GitHub deja installe" }
    $servers += [pscustomobject]@{ name = 'github'; command = $ghExe; args = @('stdio') }
} else { Warn "GitHub passe (pas de token)" }

# ---------------------------------------------------------------------------
Step "2/3 Activation des serveurs MCP dans Jarvis"
if ($servers.Count -gt 0) {
    [IO.File]::WriteAllText($mcpJson, (ConvertTo-Json -InputObject @($servers) -Depth 8), $utf8)
    Copy-Item $cfg "$cfg.bak3" -Force
    $text = [IO.File]::ReadAllText($cfg)
    $text = [regex]::Replace($text, '(?ms)^\[tools\.mcp\][ \t]*\r?\n.*?(?=^\[|\z)', '')
    $block = "`r`n[tools.mcp]`r`nenabled = true`r`nservers = `"mcp-servers.json`"`r`n"
    [IO.File]::WriteAllText($cfg, $text.TrimEnd() + "`r`n" + $block, $utf8)
    Ok "Serveurs MCP : $($servers.name -join ', ') (ancienne config : $cfg.bak3)"
} else { Warn "Aucun serveur MCP a activer" }

# ---------------------------------------------------------------------------
Step "3/3 HUD : utiliser les outils de Jarvis"
if (Test-Path $markCfg) {
    Copy-Item $markCfg "$markCfg.bak" -Force
    $j = Get-Content $markCfg -Raw | ConvertFrom-Json
    $n = 0
    if ($j.providers -and $j.providers.creds) {
        foreach ($p in $j.providers.creds.PSObject.Properties) {
            if ($p.Value.base_url -match '127\.0\.0\.1:8000|localhost:8000') {
                $p.Value | Add-Member -NotePropertyName tools -NotePropertyValue $false -Force
                $n++
            }
        }
    }
    if ($n -gt 0) {
        [IO.File]::WriteAllText($markCfg, (ConvertTo-Json -InputObject $j -Depth 32), $utf8)
        Ok "HUD regle sur les outils de Jarvis (sauvegarde : $markCfg.bak)"
    } else { Warn "Moteur Jarvis (127.0.0.1:8000) non trouve dans la config du HUD : rien change" }
} else { Warn "Config du HUD introuvable ($markCfg) : lance et regle le HUD une fois d'abord" }

Write-Host "`n=============================================" -ForegroundColor Green
Write-Host " Termine ! Relance 'Jarvis HUD' depuis le Bureau." -ForegroundColor Green
Write-Host "=============================================`n"   -ForegroundColor Green
