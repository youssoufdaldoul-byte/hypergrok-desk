# JARVIS_ROBLOX_AUDIT — État des lieux technique

*Audit réalisé le 11/12/2026 par Claude Code. Aucune modification de JARVIS, aucune dépense, aucun secret dans ce document.*

---

## 0. Méthode et limites de l'audit (à lire en premier)

**Claude Code n'a aucun accès à ton PC Windows.** Aucun ordinateur n'est relié à cette session. Tout ce qui suit repose donc sur trois sources, toujours indiquées :

| Source | Abréviation | Valeur de preuve |
|---|---|---|
| Lecture du **code source** d'OpenJarvis, au **même commit** que ton installation (`5d8352a`) | **[code]** | Forte sur le comportement prévu |
| **Tests réels** dans le conteneur cloud de Claude Code (Linux), sur ce même code, dans un dossier temporaire | **[test-conteneur]** | Forte, mais sous Linux et pas sur ton PC |
| **Sorties PowerShell** que tu m'as envoyées | **[ton PC]** | Preuve réelle, limitée à ce qui a été affiché |

**Légende des statuts**
- ✅ **Opérationnelle et testée** (preuve affichée)
- 🟡 **Partiellement opérationnelle** (une partie seulement prouvée)
- ⚪ **Non testée** (installée ou possible en théorie, sans preuve)
- 🔌 **Non connectée** (existe, mais pas branchée)
- ❌ **Non implémentée** (n'existe pas)

### Distinction Claude Code / JARVIS

| | **Claude Code (moi)** | **JARVIS (OpenJarvis sur ton PC)** |
|---|---|---|
| Où il tourne | Conteneur Linux temporaire dans le cloud | Ton PC Windows |
| Accès à ton PC, tes fichiers, Roblox Studio | ❌ Aucun | ✅ Oui (selon les outils) |
| Ce qu'il peut faire | Lire et écrire du code, faire des tests Linux, publier sur ton GitHub (dépôt `hypergrok-desk`), rechercher sur le web (résumés seulement) | Exécuter des tâches sur ton PC avec un modèle IA et ses outils |
| Mémoire | Aucune d'une session à l'autre (hors fichiers GitHub) | Bases SQLite locales (voir §5) |

---

## 1. Architecture actuelle

### 1.1 Schéma

```
            ┌──────────────── TON PC WINDOWS ─────────────────────────────┐
 Toi (voix) │  Jarvis HUD (Mark-LVIII, PyQt6)                              │
 ─────────► │     │  écoute Whisper / voix Piper (dans Mark-LVIII)        │
            │     ▼  HTTP  http://127.0.0.1:8000/v1/chat/completions       │
            │  jarvis serve (OpenJarvis, agent "orchestrator")             │
 Toi (texte)│     ▲                                                        │
 ─────────► │  jarvis chat  (raccourci "Jarvis (texte)", voix Kokoro)      │
            │     │                                                        │
            │     ├─ outils natifs : web, navigateur, fichiers, shell…     │
            │     ├─ serveurs MCP (stdio) : GitHub (si script lancé)       │
            │     ├─ mémoire : memory.db / knowledge.db (SQLite)           │
            │     └─ moteurs : cloud (Claude, GPT) | ollama (qwen3.5:2b)   │
            └──────────────────────────────────────────────────────────────┘
```

### 1.2 Arborescence des fichiers principaux (ton PC, d'après les scripts et tes sorties)

```
%LOCALAPPDATA%\OpenJarvis\
├─ src\                      ← code OpenJarvis (commit 5d8352a) + .venv\ (Python 3.12)
│  └─ src\openjarvis\        ← agents\, tools\, mcp\, connectors\, server\, speech\, memory\…
└─ bin\jarvis.cmd            ← commande `jarvis` (ajoutée au PATH)

%USERPROFILE%\.openjarvis\
├─ config.toml               ← configuration (+ sauvegardes .bak, .bak2, .bak3)
├─ mcp-servers.json          ← seulement si connecter-outils-jarvis.ps1 a été lancé
├─ memory.db / knowledge.db  ← créés UNIQUEMENT lors d'une indexation (voir §4)
└─ (traces.db, telemetry.db…) ← journaux d'exécution

%LOCALAPPDATA%\MarkLVIII\    ← HUD (licence CC BY-NC 4.0)
├─ .venv\                    ← Python 3.12 dédié
├─ config\api_keys.json      ← réglages du HUD (dont la clé Gemini, en clair)
└─ lancer-jarvis-hud.ps1     ← démarre `jarvis serve` puis le HUD

%LOCALAPPDATA%\github-mcp-server\github-mcp-server.exe   ← si le script outils a été lancé
%LOCALAPPDATA%\Programs\Ollama\                          ← moteur local + qwen3.5:2b
%LOCALAPPDATA%\ms-playwright\                            ← navigateurs Chromium/Firefox

Coffre Obsidian : <chemin de ton coffre Obsidian>
Scripts d'installation : github.com/youssoufdaldoul-byte/hypergrok-desk, branche claude/eloquent-albattani-w9d0or, dossier jarvis-windows/
```

### 1.3 Configuration attendue (`config.toml`, écrite par les scripts)
- `[engine] default = "cloud"`, `[intelligence] default_model = "claude-sonnet-5-5"`
- `[agent] default_agent = "orchestrator"`, `max_turns = 15`
- `[tools] enabled` = `web_search`, `browser_navigate`, `browser_extract`, `browser_click`, `browser_type`, `browser_screenshot`, `knowledge_search`, `shell_exec`, `file_read`, `file_write`, `code_interpreter`, `think`, `calculator`
- `[speech]` : Whisper `small` en `fr`, Kokoro voix `ff_siwis`
- `[tools.mcp]` : seulement si le script outils a été lancé
- `[security] allowed_dirs` : **absent**, donc les fichiers ne sont **pas restreints** (voir §9)

> ⚠️ Je n'ai jamais vu le contenu réel de ton `config.toml`. Pour le vérifier : `Get-Content "$env:USERPROFILE\.openjarvis\config.toml"`. Ce fichier ne contient pas de clé.

---

## 2. Inventaire des outils et accès de JARVIS

### 2.1 Outils activés dans la config

| Outil | Rôle | Mode texte (`jarvis chat`) | HUD (`jarvis serve`) | Preuve |
|---|---|---|---|---|
| `web_search` | Recherche web (DuckDuckGo sans clé, ou Tavily) | ⚪ | ⚪ | [code] |
| `browser_*` (5 outils) | Navigateur Chromium piloté : ouvrir, cliquer, taper, extraire, capturer | ⚪ | ⚪ | [code] + Chromium installé [ton PC] |
| `knowledge_search` | Recherche dans les documents indexés (`knowledge.db`) | ✅ testée [test-conteneur] / 🔌 sur ton PC (rien d'indexé) | idem | §4 |
| `file_read` / `file_write` | Lire, écrire, ajouter, créer des dossiers (`create_dirs`) | ✅ [test-conteneur] | ✅ [test-conteneur] | §8 |
| `shell_exec` | Commandes Windows (winget, git…) | ✅ **avec ta confirmation** [test-conteneur] | ❌ **refusé automatiquement** [test-conteneur + code] | §8 |
| `code_interpreter` | Python **restreint** (imports limités, pas de `open`/`exec`) | ⚪ | ⚪ | [code] |
| `think`, `calculator` | Raisonnement, calculs | ⚪ | ⚪ | [code] |

### 2.2 Outils qui existent dans OpenJarvis mais ne sont pas activés
`http_request` (appels d'API, utile pour Roblox), `git_status`/`git_diff`/`git_commit`/`git_log`, `apply_patch`, `memory_store`/`memory_search`/`memory_retrieve` (mémoire durable), `record_decision`, `pdf_extract`, `llm`, `skill_manage`, `kg_*` (graphe de connaissances), `agent_spawn` (sous-agents : exclu, tu ne veux pas de multi-agents). Statut : 🔌 non connectés.

### 2.3 Accès système

| Accès | Statut | Détail |
|---|---|---|
| **Fichiers** | ✅ [test-conteneur] | Lecture et écriture **partout**, car `allowed_dirs` est vide. Seule protection : les fichiers sensibles (`.env`, clés) sont bloqués (testé). Pas de déplacement, renommage ni suppression sans `shell_exec`. |
| **Terminal Windows** | 🟡 | Texte : oui, après confirmation `o`/`n`. HUD : **non**, car le serveur n'a aucun moyen de te demander confirmation. |
| **Navigateur** | ⚪ | Chromium installé [ton PC], outils chargés [code]. Jamais testé en vrai. |
| **Installer des logiciels** | 🟡 | Mode texte seulement (`winget` via `shell_exec`). |
| **Contrôle souris/clavier** | ❌ dans JARVIS | Existait dans les outils propres de Mark-LVIII, désactivés si le script outils a été lancé. |

### 2.4 Programmation et exécution
- **Écrire du code** (Luau, Python…) dans des fichiers : ✅ via `file_write` [test-conteneur].
- **Exécuter du Python** : 🟡, Python restreint via `code_interpreter` ; Python complet via `shell_exec`, en mode texte seulement.
- **Exécuter du Luau ou tester un jeu Roblox** : 🔌, nécessite le MCP de Roblox Studio (§6).
- **Git / GitHub** : ⚪ avec le serveur MCP GitHub, si le script a été lancé ; jamais confirmé.

### 2.5 Mémoire et autonomie

| Capacité | Statut | Détail |
|---|---|---|
| Mémoire de conversation | 🟡 [code] | Session en cours seulement (historique de chat). |
| Mémoire durable de documents (`memory.db`) | ✅ [test-conteneur] / 🔌 ton PC | `jarvis memory index <dossier>` puis recherche : retrouvé depuis un **autre processus**, donc ça survit au redémarrage. Injectée automatiquement dans les prompts (`context_from_memory = true` par défaut). **Rien d'indexé sur ton PC.** |
| Base de connaissances (`knowledge.db`) | ✅ [test-conteneur] / 🔌 ton PC | `jarvis deep-research-setup --obsidian-vault … --skip-chat` puis `knowledge_search` retrouve la note. |
| Mise à jour automatique de l'index | ❌ | Une note écrite par JARVIS n'est **pas** réindexée toute seule. |
| Autonomie | 🟡 | Jusqu'à 15 étapes d'outils par demande (`max_turns`). Pas de boucle longue sans toi. Un planificateur (`scheduler`) existe mais n'est pas configuré. |

---

## 3. État réel des connexions IA

| Modèle | Où | Statut | Preuve |
|---|---|---|---|
| **Claude** `claude-sonnet-5-5` | OpenJarvis (moteur cloud, clé dans une variable Windows) | 🟡 | Tu as écrit « c'est connecté » pour le HUD, mais je n'ai vu aucune réponse affichée. Le nom de modèle est accepté par le code (toute chaîne contenant « claude » part vers Anthropic) [code]. |
| **ChatGPT** `gpt-5` | OpenJarvis (clé dans une variable Windows) | ⚪ | Clé enregistrée [ton PC], jamais appelée. |
| **Gemini** | **Mark-LVIII uniquement** (clé dans `config\api_keys.json`) | ⚪ | Clé saisie pour passer l'écran d'accueil ; jamais utilisée comme moteur. **Non branchée dans OpenJarvis.** |
| **Qwen** `qwen3.5:2b` | Ollama local | 🟡 | Modèle téléchargé (`success`) [ton PC]. Ton premier `jarvis ask` a affiché le logo puis un avertissement, mais aucune réponse n'a été montrée. |

**Utiliser plusieurs modèles pour une même mission**
- ❌ Pas automatiquement : un agent utilise **un seul modèle par exécution**. L'outil `llm` existe, mais il réutilise le même modèle [code].
- 🟡 C'est possible **en séquence** : chaque appel peut viser un modèle différent (`jarvis ask -e cloud -m gpt-5 …` puis `-m claude-sonnet-5-5 …`), et le serveur accepte le modèle à chaque requête. Il faudrait un petit script de « pipeline » (recherche → conception → code → vérification). Non testé.

**Solliciter Claude Code depuis JARVIS** (trois voies)
1. **Agent `claude_code` intégré à OpenJarvis** [code] : il lance le Claude Agent SDK (Node.js 22+ et npm requis), avec `ANTHROPIC_API_KEY`, jusqu'à 30 tours, dans un dossier de travail donné. Commande : `jarvis ask -a claude_code "…"`. ⚪ non testé, Node.js n'est pas installé sur ton PC. **Coûte des crédits API.**
2. **CLI Claude Code** (`claude -p "mission"`) appelée par `shell_exec` : en mode texte seulement (confirmation requise). Nécessite d'installer Claude Code sur ton PC. ⚪
3. **Claude Code directement avec Roblox Studio** : c'est la configuration la plus documentée par la communauté (§6). Elle se fait hors de JARVIS, mais JARVIS peut garder la mémoire et la documentation dans Obsidian.

---

## 4. État réel de la connexion Obsidian

### 4.1 Constat important : correction de mes instructions précédentes
- `jarvis connect --path "<coffre>" obsidian` a affiché « connected » [ton PC]. **Mais le code montre que cette commande vérifie seulement que le dossier existe : elle n'enregistre rien et n'indexe rien** [code + test-conteneur : `connect --list` affiche ensuite `obsidian … disconnected`].
- `jarvis connect --sync`, que je t'avais donné, renvoie « **Sync not yet implemented in CLI** » [test-conteneur]. **C'était une erreur de ma part.**
- **Conséquence : aujourd'hui, JARVIS ne « connaît » pas ton coffre.** Il ne peut le lire que si on lui donne un chemin de fichier précis (`file_read`).

### 4.2 Ce qui fonctionne réellement (testé dans le conteneur, dossier temporaire isolé)

| Opération demandée | Comment | Statut |
|---|---|---|
| Créer des dossiers et des notes | `file_write` avec `create_dirs=true` | ✅ [test-conteneur] |
| Ajouter à une note (journal, suivi) | `file_write` avec `mode=append` | ✅ [test-conteneur] |
| Lire une note | `file_read` | ✅ [test-conteneur] |
| Enregistrer recherches, idées, cahiers des charges, décisions, erreurs, rapports | Notes Markdown via `file_write` | ✅ techniquement (même mécanisme), ⚪ jamais fait par un vrai modèle |
| Organiser : déplacer, renommer, supprimer | `shell_exec` seulement | 🟡 texte avec confirmation / ❌ HUD |
| Retrouver ses connaissances après redémarrage | Indexation puis `knowledge_search` ou injection automatique | ✅ [test-conteneur], recherche réussie depuis un nouveau processus / 🔌 sur ton PC |
| Indexation automatique des nouvelles notes | n/a | ❌ à relancer manuellement ou à planifier |
| Gérer tâches et objectifs | Notes Markdown (cases `- [ ]`) | ✅ techniquement, sans outil dédié |

**HUD vocal ou texte :** les opérations de fichiers fonctionnent dans les deux modes [code + test-conteneur]. Déplacer, renommer et supprimer ne marchent qu'en mode texte.

### 4.3 Sauvegardes, permissions, restauration
- **Sauvegardes : ❌ aucune.** `file_write` en mode `write` **écrase** le fichier sans copie [code]. Obsidian a un plugin intégré de **récupération de fichiers** (instantanés locaux), à vérifier dans tes réglages Obsidian. Je n'ai pas pu le vérifier.
- **Permissions : ⚠️ aucune restriction de dossier** (`allowed_dirs` vide). JARVIS peut écrire n'importe où sur ton PC [test-conteneur : écriture hors du dossier réussie avec une liste vide, refusée avec une liste définie].
- **Restauration : ❌** rien d'automatique. Recommandation : un **dossier `JARVIS/` dédié** dans le coffre, `allowed_dirs` limité à ce dossier et au dossier des projets Roblox, et un historique **git** de ce dossier.

---

## 5. État des connexions GitHub et MCP

| Élément | Statut | Preuve |
|---|---|---|
| Mécanisme MCP d'OpenJarvis (stdio) | ✅ [test-conteneur] | Serveur MCP de référence `mcp-server-time` chargé : 3 outils découverts, appel réussi via l'exécuteur de JARVIS. `jarvis serve` charge tous les outils MCP pour l'agent du HUD [code]. |
| Serveur MCP GitHub officiel | ⚪ | Script fourni (`connecter-outils-jarvis.ps1`) ; je n'ai pas reçu sa sortie. Le binaire Windows existe bien (lien de téléchargement vérifié). |
| HUD qui utilise les outils de JARVIS | ⚪ | Même script (il met `tools: false` dans la config du HUD). Ce comportement repose sur ma lecture du code de Mark-LVIII, pas sur un essai. |
| Serveur MCP Roblox Studio | 🔌 | Non installé (§6). |
| **Serveurs MCP accessibles directement à JARVIS aujourd'hui** | **GitHub uniquement, et seulement si le script a réussi** | — |

---

## 6. Possibilités d'intégration Roblox Studio

### 6.1 Les trois briques disponibles

| Brique | Ce que c'est | Coût |
|---|---|---|
| **MCP intégré à Roblox Studio** (officiel) | Serveur MCP livré **dans Studio**, activé via l'Assistant puis **Manage MCP Servers**. Il remplace l'ancien dépôt open source `studio-rust-mcp-server`, qui n'est plus mis à jour. Connexion stdio sous Windows : `cmd.exe /c %LOCALAPPDATA%\Roblox\mcp.bat` (d'après des guides tiers). | Gratuit |
| **Rojo 7.7** (open source) | Synchronise des fichiers `.luau` sur disque avec Studio. Permet git/GitHub et les sauvegardes. La version 7.7 ajoute le *syncback* (de Studio vers les fichiers). | Gratuit |
| **Open Cloud** (API officielles) | Exécution Luau sans Studio (**bêta**, ~5 min par tâche), publication de places `.rbxl`/`.rbxlx` par API. Nécessite une clé API Roblox avec permissions. | Gratuit (selon les limites Roblox) |

Outils du MCP Studio rapportés par des sources tierces (**noms exacts non vérifiés** : les pages officielles sont bloquées depuis ma session) : `execute_luau`, `insert_asset`, `save_place`, `upload_image`, plus des fonctions de playtest, de lecture de la console, de captures d'écran et de simulation d'entrées. Chaque appel vise une instance de Studio (`studio_id`). `execute_luau` exécute **n'importe quel code** dans ta session.

### 6.2 Ce que JARVIS pourrait faire

| Capacité | Aujourd'hui | Avec MCP Studio branché dans JARVIS | Avec Rojo / Open Cloud en plus |
|---|---|---|---|
| Ouvrir Roblox Studio | 🟡 `shell_exec` (texte) | idem | idem |
| Créer un projet / une place | ❌ | ⚪ à vérifier (Studio doit avoir une place ouverte) | ✅ par fichier Rojo |
| Explorer un jeu (DataModel) | ❌ | ⚪ `execute_luau` | — |
| Créer et modifier des cartes, objets, interfaces | ❌ | ⚪ `execute_luau` / `insert_asset` | ✅ Rojo (fichiers) |
| Écrire des scripts Luau | 🟡 fichiers seulement | ⚪ directement dans Studio | ✅ fichiers `.luau` + synchronisation |
| Mécaniques de gameplay | ❌ | ⚪ | ⚪ |
| Exécuter des tests | ❌ | ⚪ playtest + console | ⚪ Luau Execution (bêta) |
| Identifier et corriger des bugs | ❌ | ⚪ lecture de la console | ⚪ |
| Sauvegarder | ❌ | ⚪ `save_place` (irréversible) | ✅ git |
| Préparer la publication | ❌ | ⚪ | ⚪ API de publication (**tu as interdit de publier : ne pas activer**) |

**Intégration à faire :** ajouter Studio dans `mcp-servers.json` (`"command": "cmd.exe", "args": ["/c", "%LOCALAPPDATA%\\Roblox\\mcp.bat"]`), Studio ouvert avec une place. Dans le HUD, `execute_luau` n'a pas besoin de confirmation côté JARVIS, mais **Studio peut demander sa propre autorisation** (à vérifier).

---

## 7. Possibilités d'intégration Buildblox (builblox.com)

Je n'ai pas pu ouvrir le site (bloqué depuis ma session). Les informations ci-dessous viennent des **résumés de recherche** de ses propres pages ; ce sont des déclarations du vendeur, non vérifiées.

| Point | Constat |
|---|---|
| Ce que c'est | Service tiers, **non officiel Roblox** : il génère un jeu (Luau, carte, GUI) à partir d'une phrase, puis l'applique dans Studio. |
| Fonctionnement | Plugin Studio **gratuit** (Creator Store), lié au compte par un **code d'appairage**. Les opérations s'appliquent dans un dossier « Builblox » de la place ouverte, avec annulation possible dans Studio. |
| API officielle | **Introuvable** |
| Serveur MCP | **Introuvable** |
| Export | Le résultat vit dans ta place Studio, donc exportable comme n'importe quelle place (`.rbxl`, Rojo *syncback*). Pas d'export dédié trouvé. |
| Compatibilité Studio | ✅ (par plugin) |
| Automatisation autorisée | **Inconnue** : conditions d'utilisation non lues |
| Coûts | Starter 15,90 €/mois (1 600 crédits), Pro 49 €/mois (7 500), Studio 189 €/mois (20 000). Prix en dollars incohérents selon les pages. Clé API personnelle possible sur Pro et Studio. |
| Limites | Inconnues en détail ; dépend des crédits et du modèle choisi. |

**Conclusion :** JARVIS **ne peut pas piloter Buildblox** : pas d'API, pas de MCP, et piloter son interface à la souris serait fragile et possiblement contraire à ses conditions. **Roblox Studio avec son MCP officiel est plus efficace, gratuit et pilotable par JARVIS.** Buildblox reste utilisable **à la main**, en complément, si tu acceptes son coût.

---

## 8. Résultats des tests

Tous les tests ont été faits dans `…/scratchpad/audit/` (dossier temporaire, coffre factice), avec `OPENJARVIS_HOME` isolé. Aucun de tes documents n'a été touché.

| # | Test | Résultat |
|---|---|---|
| T1 | `jarvis connect --path <coffre> obsidian` puis `--list` | « connected », puis `obsidian disconnected` : **rien n'est persisté** |
| T2 | `jarvis connect --sync` | « Sync not yet implemented in CLI » |
| T3 | Compilation de l'extension Rust (requise pour la mémoire) | ✅ `RUST True` (déjà compilée sur ton PC [ton PC]) |
| T4 | `jarvis memory index <coffre>` puis `memory search` dans un **autre processus** | ✅ note retrouvée (mot-clé unique) |
| T5 | `deep-research-setup --obsidian-vault … --skip-chat` puis `knowledge_search` | ✅ 2 fragments indexés, note retrouvée |
| T6 | `file_write` dans un nouveau sous-dossier (`create_dirs`), puis `append`, puis `file_read` | ✅ |
| T7 | `file_write` sans `create_dirs` dans un nouveau dossier | Refusé, avec un message clair |
| T8 | `file_write` hors du dossier autorisé | ✅ refusé (`outside allowed directories`) |
| T9 | `file_write` sur `.env` | ✅ refusé (`sensitive file`) |
| T10 | `file_write` avec la liste de dossiers **vide** (ta config actuelle) | ⚠️ écriture **hors coffre réussie** |
| T11 | `shell_exec` sans confirmation (= HUD) | Refusé automatiquement |
| T12 | `shell_exec` avec confirmation (= mode texte) | ✅ exécuté |
| T13 | Serveur MCP stdio (`mcp-server-time`) chargé par le chargeur MCP de JARVIS, puis appel d'outil | ✅ 3 outils, appel réussi |

**Non testé (impossible depuis ici) :** tout appel réel à Claude, GPT, Gemini ou Qwen (pas de clé dans le conteneur, et aucune dépense), le navigateur sur un vrai site, le HUD, Windows, GitHub MCP, Roblox Studio.

---

## 9. Limitations et problèmes de sécurité

1. **Écriture de fichiers non restreinte** (T10) : JARVIS peut écraser n'importe quel fichier de ton compte. → Définir `[security] allowed_dirs`.
2. **Aucune sauvegarde avant écrasement** : → git sur le dossier de travail, ou fichiers en `append` et datés.
3. **Clés API en variables d'environnement Windows** : lisibles par tout programme lancé sous ton compte. La clé Gemini est **en clair** dans `MarkLVIII\config\api_keys.json`.
4. **Injection par le web** : une page visitée peut contenir des instructions. En mode texte, `shell_exec` reste confirmé ; dans le HUD, il est bloqué, mais `file_write` ne l'est pas.
5. **MCP Roblox `execute_luau`** : exécute du code arbitraire dans Studio ; `save_place` est irréversible. → Travailler sur une **copie de place** dédiée.
6. **Le HUD ne peut pas exécuter de commandes** (T11) : c'est voulu côté sécurité, mais ça limite l'autonomie à la voix.
7. **Mark-LVIII** : code tiers sous licence non commerciale (CC BY-NC). Si tu monétises un jeu, le HUD reste un outil personnel ; la licence concerne le HUD, pas tes jeux, mais à vérifier si tu le modifies. Son tableau de bord téléphone passe en HTTP sur le réseau local.
8. **Coûts** : chaque requête Claude ou GPT consomme des crédits ; une mission longue (15 étapes, navigateur) peut coûter plus que prévu. Aucune limite de budget n'est configurée.
9. **Mes erreurs d'instructions** : `connect --sync` n'existe pas, et `connect obsidian` ne persiste rien (§4.1).

---

## 10. Fonctionnalités indispensables manquantes (par priorité)

| Priorité | Manque | Solution minimale |
|---|---|---|
| P0 | Coffre Obsidian **non indexé** | `jarvis deep-research-setup --obsidian-vault "<coffre>" --skip-chat` + `jarvis memory index "<coffre>\JARVIS"`, à relancer régulièrement (tâche planifiée Windows) |
| P0 | Dossiers non restreints, pas de sauvegarde | `allowed_dirs` = coffre + `Documents\RobloxProjects` ; git sur ces dossiers |
| P0 | **Pas de connexion Roblox Studio** | MCP intégré de Studio ajouté à `mcp-servers.json` |
| P0 | Pas de méthode de travail Roblox | Une **persona** ou un prompt système « développeur Roblox » + des modèles de notes (idée, cahier des charges, décision, bug, rapport) dans `JARVIS/` |
| P1 | Pas de projet sous forme de fichiers ni de versions | Rojo 7.7 + dépôt GitHub privé |
| P1 | Pas de données de tendances Roblox | Activer `http_request`. Endpoints `games.roblox.com` **non officiels**, plus la recherche web. Échantillonnage planifié, car les API ne donnent qu'un instantané. |
| P1 | Choix du mode de travail | **Mode texte** pour le développement (commandes confirmées, MCP, fichiers) ; HUD pour les échanges vocaux |
| P2 | Mission multi-modèles | Petit script « pipeline » (recherche → conception → code → vérification), un modèle par étape |
| P2 | Analytics après publication | Pas d'API analytics Open Cloud trouvée ; Creator Dashboard consulté par le navigateur |
| — | Buildblox | Non intégrable (pas d'API) ; usage manuel optionnel et payant |

---

## 11. Plan de développement minimal pour un premier jeu Roblox jouable

*Chaque étape se termine par un test avec preuve. Rien n'est publié, rien n'est acheté.*

**Étape 1 : fondations (environ 30 min, script unique)**
1. Créer `<coffre>\JARVIS\` avec `00-Objectifs`, `01-Recherches`, `02-Idees`, `03-Cahiers-des-charges`, `04-Decisions`, `05-Bugs`, `06-Rapports`, `07-Journal`, plus des modèles de notes.
2. Créer `Documents\RobloxProjects\` et y initialiser git.
3. `config.toml` : `allowed_dirs` = ces deux dossiers ; activer `http_request` et `memory_store`/`memory_search`.
4. Indexer le coffre, puis tâche planifiée de réindexation (par exemple toutes les heures).
5. **Test** : en mode texte, « Crée une note de test dans JARVIS/07-Journal », puis redémarrer, puis « Que dit la note de test ? ».

**Étape 2 : Roblox Studio (environ 30 min)**
1. Dans Studio : Assistant, puis **Manage MCP Servers**, activer le serveur.
2. Ajouter `roblox_studio` dans `mcp-servers.json`.
3. Installer Rojo 7.7 et son plugin Studio.
4. **Test** : place vide « JARVIS-Sandbox », puis « Liste tes outils Roblox », puis « Crée une Part rouge au centre et lis la console ».

**Étape 3 : méthode de travail (persona)**
- Fichier de persona « Développeur Roblox » qui impose le cycle : recherche → note → cahier des charges → décision → code → playtest → bug → correction → rapport.

**Étape 4 : premier prototype**
1. Recherche des tendances (web + navigateur), puis note dans `01-Recherches`.
2. Trois concepts originaux avec score de potentiel, puis ton choix dans `04-Decisions`.
3. Cahier des charges, puis prototype minimal (par exemple un obby à mécanique originale) dans « JARVIS-Sandbox ».
4. Playtest via MCP, puis bugs dans `05-Bugs`, corrections, et rapport final.
5. **Critère de réussite** : une place jouable sauvegardée, le code dans git, toutes les notes dans Obsidian, aucune publication.

---

### Sources
- Roblox Studio MCP : [mcp.so](https://mcp.so/servers/studio-rust-mcp-server), [luismori.dev](https://luismori.dev/article/roblox-game-development-with-mcp/), [excellent.so](https://www.excellent.so/mcp/roblox), [greenlitbooks.com](https://greenlitbooks.com/field-notes/should-you-still-use-roblox-studio-mcp), [space-node.net](https://space-node.net/blog/connect-claude-to-roblox-studio-2026), [aigamer.gg](https://www.aigamer.gg/guides/roblox-ai-studio-assistant-mcp), [rocode.app](https://www.rocode.app/guides/claude-code-roblox-studio), [voyager.so](https://voyager.so/resources/apps/roblox-studio)
- Open Cloud : [DevForum Luau Execution (bêta)](https://devforum.roblox.com/t/beta-open-cloud-engine-api-for-executing-luau/3172185?page=5), [roblox-agent cloud skill](https://github.com/m4bwav/roblox-agent/blob/main/skills/roblox-agent-cloud/SKILL.md)
- Rojo : [releases](https://github.com/rojo-rbx/rojo/releases), [doc Roblox](https://create.roblox.com/docs/en-us/projects/external-tools), [Script Sync](https://create.roblox.com/docs/en-us/scripting/sync)
- Buildblox : [accueil](https://www.builblox.com/en), [tarifs](https://www.builblox.com/en/pricing), [Studio AI](https://www.builblox.com/en/roblox-studio-ai), [générateur](https://www.builblox.com/en/roblox-game-generator), [Roblox AI](https://www.builblox.com/en/roblox-ai), [générateur de scripts](https://www.builblox.com/en/ai-roblox-script-generator)
- Tendances : [DevForum sorts](https://devforum.roblox.com/t/how-do-i-get-the-most-popular-games-with-the-api/1661297), [Popular sort](https://devforum.roblox.com/t/popular-by-playercount-sort/3005257), [RoTrends](https://devforum.roblox.com/t/rotrends-%E2%80%93-research-whats-trending-on-roblox/3471292/30)
