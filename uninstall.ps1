# agent-setup uninstall (Windows, no admin) - by Kai
# One-liner:  irm https://raw.githubusercontent.com/dead1786/agent-setup/main/uninstall.ps1 | iex
# Removes the AI assistant and puts back the settings the installer changed. Programs are removed only if
# the installer added them (recorded in C:\AI\.agent\installed.json); anything that was there before is left alone.
# Shows everything first and asks before doing anything. Dry run (changes nothing): AGENT_SETUP_DRYRUN=1

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$env:PYTHONUTF8 = '1'
$DryRun = ($env:AGENT_SETUP_DRYRUN -eq '1')
function Say($msg, $color = 'Cyan') { Write-Host $msg -ForegroundColor $color }
function Read-JsonObject($path) {
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}
function Remove-Path($p) {
    if (-not (Test-Path -LiteralPath $p)) { return }
    Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $p) { Start-Sleep -Seconds 2; Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $p) { $script:Failed += $p; Say ('  刪不掉：' + $p) 'Red' } else { Say ('  已刪除：' + $p) 'Gray' }
}

if (-not $DryRun -and [Console]::IsInputRedirected) {
    throw 'uninstall must be run in an interactive PowerShell window (or set AGENT_SETUP_DRYRUN=1 for a dry run).'
}

$Root      = 'C:\AI'
$AgentDir  = Join-Path $Root '.agent'
$Py        = Join-Path $AgentDir 'py\Scripts\python.exe'
$Tgterm    = Join-Path $AgentDir 'tgterm.py'
$SetupDir  = Join-Path $HOME 'agent-setup'
$ClaudeDir = Join-Path $HOME '.claude'
$LocalBin  = Join-Path $HOME '.local\bin'
$UserBin   = Join-Path $HOME 'bin'
$GitDir    = Join-Path $env:LOCALAPPDATA 'Programs\PortableGit'
$NodeDir   = Join-Path $env:LOCALAPPDATA 'Programs\nodejs'
$Man       = Read-JsonObject (Join-Path $AgentDir 'installed.json')
$script:Failed = @(); $script:Kept = @()
# what was here before the install (written by the installer). Only a clear "was not there" (false) lets a whole folder go:
# true, an install from before this record existed, or an unreadable record keeps it, and only our own entries come out
$Before = Read-JsonObject (Join-Path $AgentDir 'preexisting.json')
function Was-Absent($key) { return [bool]($Before -and $Before.PSObject.Properties[$key] -and $Before.$key -is [bool] -and -not $Before.$key) }
function Remove-Ours($key, $p) {
    if (-not (Test-Path -LiteralPath $p)) { return }
    if (Was-Absent $key) { Remove-Path $p } else { $script:Kept += $p }
}
function Remove-OwnData($key, $p) {                     # sign-in, conversations, settings: only when the owner typed DELETE
    if ($dropData) { Remove-Ours $key $p } elseif (Test-Path -LiteralPath $p) { $script:Kept += $p }
}
function Remove-IfEmpty($p) {
    if ((Test-Path -LiteralPath $p) -and -not (Get-ChildItem -LiteralPath $p -Force | Select-Object -First 1)) { Remove-Path $p }
}

if (-not (Test-Path $Root) -and -not (Test-Path $SetupDir)) { Say '這台電腦沒有找到 AI 助理的安裝。' 'Green'; return }

# programs this installer added (never the ones that were already here)
$names = [ordered]@{ claude = 'Claude Code'; codex = 'Codex'; node = 'Node.js'; agy = 'Antigravity（agy）'; git = 'Git（PortableGit）'; jq = 'jq'; uv = 'uv（Python 工具）' }
$ours = @($names.Keys | Where-Object { $Man -and $Man.ours -and $Man.ours.$_ })

Say ''
Say '=================================================' 'Yellow'
Say '  移除 AI 助理' 'Yellow'
Say '                                       by Kai' 'Yellow'
Say '=================================================' 'Yellow'
Say '會做的事：' 'Yellow'
Say '  ・關掉 AI 視窗、Telegram 連線，移除「自動重開」排程' 'Gray'
Say $(if (Was-Absent 'root') { '  ・刪除 C:\AI（AI 的規則、記憶、工具，還有它在裡面做的檔案）和安裝紀錄' } else { '  ・刪除 C:\AI 裡 AI 的規則、工具和安裝紀錄（資料夾裡其他檔案留著）' }) 'Gray'
Say '  ・把安裝時改過的設定改回原本的樣子（Claude／Codex／Antigravity 的設定）' 'Gray'
if ($ours.Count) {
    Say '  ・（可選）移除安裝時才裝的程式：' 'Gray'
    $ours | ForEach-Object { Say ('      ' + $names[$_]) 'Gray' }
}
Say '  你原本就有的、或分不出是不是你原本就有的資料夾會留著，最後會列出來' 'Gray'
if (-not $Man) { Say '  （找不到安裝紀錄：只會移除 AI 助理本身，不會動任何程式）' 'DarkGray' }

if ($DryRun) { Say '[dry-run] nothing changed.' 'DarkGray'; return }
if ((Read-Host '確定要移除嗎？輸入 YES 開始（其他任何字＝取消）') -cne 'YES') { Say '已取消，什麼都沒動。' 'Green'; return }
$keepMemory = (Test-Path (Join-Path $Root 'memory')) -and ((Read-Host '要先把 AI 的記憶備份到桌面嗎？ [Y/n]') -notmatch '^\s*[nN]')
$dropPrograms = $ours.Count -and ((Read-Host '也移除上面列的「安裝時才裝的」程式嗎？（你原本就有的不會動） [Y/n]') -notmatch '^\s*[nN]')
$drop = @{}; if ($dropPrograms) { $ours | ForEach-Object { $drop[$_] = $true } }
# sign-in, conversations and settings are never part of "the program": they go only when the owner types it, Enter keeps them
$ownData = @(@(@('claude', '.claude'), @('codex', '.codex'), @('agy', '.gemini\antigravity-cli')) | Where-Object {
    $drop[$_[0]] -and (Was-Absent $(if ($_[0] -eq 'agy') { 'gemini' } else { $_[0] })) -and (Test-Path -LiteralPath (Join-Path $HOME $_[1])) } | ForEach-Object { Join-Path $HOME $_[1] })
$dropData = $false
if ($ownData.Count) {
    Say '這些資料夾裡有你的登入、對話紀錄，還有你後來自己加的設定：' 'Yellow'
    $ownData | ForEach-Object { Say ('  ' + $_) 'Gray' }
    $dropData = (Read-Host '直接按 Enter＝保留。要連登入、對話、設定一起刪掉（救不回來），請輸入 DELETE') -ceq 'DELETE'
    Say $(if ($dropData) { '  → 會一起刪掉' } else { '  → 保留' }) 'Gray'
}

# 1. stop everything that would reopen or lock files (the task only if it is the one this installer made)
$taskXml = cmd /c "schtasks /Query /TN agent-watchdog /XML 2>nul" | Out-String
if ($taskXml -match 'tgterm\.py') { cmd /c "schtasks /Delete /TN agent-watchdog /F >nul 2>&1" }
# C:\AI was the user's own folder, or nobody can tell: touch only what we put in it
$rootPre = -not (Was-Absent 'root')
# the folders with the owner's own settings, conversations and sign-in: gone only if the owner typed it, and only if we made them
$wipeClaude = $dropData -and $drop.claude -and (Was-Absent 'claude'); $wipeCodex = $dropData -and $drop.codex -and (Was-Absent 'codex')
$ownDirs = if ($rootPre) { @((Join-Path $AgentDir '*'), (Join-Path $Root 'tools\windows-mcp\*')) } else { @('C:\AI\*') }
if ((Test-Path $Py) -and (Test-Path $Tgterm)) { & $Py $Tgterm close-window 2>$null | Out-Null; Start-Sleep -Seconds 2 }
$all = @(Get-CimInstance Win32_Process)
$keep = @{}; $p = [long]$PID                            # never stop this window or what it runs inside
while ($p -and -not $keep.ContainsKey($p)) {
    $keep[$p] = 1
    $parent = $all | Where-Object { [long]$_.ProcessId -eq $p } | Select-Object -First 1
    $p = if ($parent) { [long]$parent.ParentProcessId } else { 0 }
}
foreach ($proc in $all) {
    if ($keep.ContainsKey([long]$proc.ProcessId)) { continue }
    $cmdline, $exe = [string]$proc.CommandLine, [string]$proc.ExecutablePath
    $isOurs = $cmdline -like '*run-agent.ps1*' -or $cmdline -like '*tgterm.py*' -or $cmdline -like '*winsend.py*' -or
              $cmdline -like '*winject*dispatcher*' -or
              $cmdline -like '*--remote-control agent-setup*' -or ($exe -and @($ownDirs | Where-Object { $exe -like $_ }).Count)
    if ($isOurs) { cmd /c "taskkill /PID $($proc.ProcessId) /T /F >nul 2>&1" }
}
Start-Sleep -Seconds 2
Say '已關閉 AI 視窗與背景程式、移除自動重開排程。' 'Green'

# 2. keep the memories if asked
if ($keepMemory) {
    $dest = Join-Path ([Environment]::GetFolderPath('Desktop')) ('AI記憶備份-' + (Get-Date).ToString('yyyyMMdd-HHmm'))
    Copy-Item -LiteralPath (Join-Path $Root 'memory') -Destination $dest -Recurse -Force
    Say ('記憶已備份到：' + $dest) 'Green'
}

# 3. put back the settings the installer changed (needs the installer's Python, so before C:\AI goes)
# the safety guard's hooks first (with the "subagent must name a model" hook, also `guard.py ...`): only our entries
# go, hooks the user added stay
$guard = Join-Path $AgentDir 'guard.py'
if ((Test-Path $Py) -and (Test-Path $guard)) { & $Py $guard remove | Out-Host }
# C:\AI was here before the install and stays: give it back the permissions it had (not when nobody can tell)
$permState = Join-Path $env:LOCALAPPDATA ('agent-setup\perms-' + ($Root -replace '[^A-Za-z0-9]', '_'))
if ($Man -and $Man.root_preexisted -and (Test-Path $Py) -and (Test-Path (Join-Path $permState 'acl-*.txt')) -and -not (Test-Path (Join-Path $permState 'perms-open'))) { & $Py $Tgterm unlock-folder | Out-Host }
if ((Test-Path $Py) -and (Test-Path $Tgterm)) {
    $restore = { param($file, [string[]]$keys)
        if (Test-Path -LiteralPath $file) {
            & $Py $Tgterm restore-keys $file ($file + '.bak-agent-setup') @keys | Out-Host
            Remove-Item -LiteralPath ($file + '.bak-agent-setup') -Force -ErrorAction SilentlyContinue
        }
    }
    if (-not ($wipeClaude -and (Was-Absent 'claude_json'))) {
        & $restore (Join-Path $ClaudeDir 'settings.json') @('crossSessionInbound', 'skipDangerousModePermissionPrompt', 'disableClaudeAiConnectors', 'permissions|defaultMode', 'statusLine')
        & $restore (Join-Path $HOME '.claude.json') @('hasCompletedOnboarding', 'projects|C:/AI', ('projects|' + ($SetupDir -replace '\\', '/')))
        if ((Get-Command claude -ErrorAction SilentlyContinue) -and -not ($Man -and $Man.mcp_preexisting)) {
            cmd /c "claude mcp remove windows-mcp --scope user >nul 2>&1"
        }
        # the skills this installer copied, plus any a later update added (listed in the install record)
        $skillNames = @('winsend', 'memory-rag', 'winject', 'alarm-system', 'watchdog-alert')
        if ($Man -and $Man.file_hashes) {
            $skillNames += @($Man.file_hashes.PSObject.Properties.Name | Where-Object { $_ -match '^skills/[A-Za-z0-9_-]+/SKILL\.md$' } | ForEach-Object { ($_ -split '/')[1] })
        }
        foreach ($s in ($skillNames | Select-Object -Unique)) {
            Remove-Path (Join-Path $ClaudeDir "skills\$s\SKILL.md")
            Remove-IfEmpty (Join-Path $ClaudeDir "skills\$s")      # files somebody else put there stay
        }
        Remove-Path (Join-Path $ClaudeDir 'agent-setup-statusline.sh')
    }
    # ~/.gemini\config stays even when Antigravity itself is removed, so always put it back
    & $restore (Join-Path $HOME '.gemini\config\mcp_config.json') @('mcpServers|windows-mcp')
    & $restore (Join-Path $HOME '.gemini\antigravity-cli\settings.json') @('trustedWorkspaces')
}
$codexCfg = Join-Path $HOME '.codex\config.toml'
if ((Test-Path $codexCfg) -and -not $wipeCodex) {
    $t = [IO.File]::ReadAllText($codexCfg)
    $t2 = $t -replace '(?ms)\r?\n\[mcp_servers\.windows-mcp\]\r?\n.*?(?=\r?\n\[|\z)', '' -replace "(?m)\r?\n\[projects\.'C:\\AI'\]\r?\ntrust_level = 'trusted'\r?\n?", "`n"
    if ($t2 -ne $t) { [IO.File]::WriteAllText($codexCfg, $t2.TrimEnd() + "`n", (New-Object Text.UTF8Encoding $false)) }
}
Say '安裝時改過的設定已還原。' 'Green'

# 4. programs the installer added (only if asked)
if ($drop.codex) {
    $npm = if (Test-Path (Join-Path $NodeDir 'npm.cmd')) { Join-Path $NodeDir 'npm.cmd' } else { 'npm' }
    cmd /c "`"$npm`" uninstall -g @openai/codex >nul 2>&1"
    Remove-OwnData 'codex' (Join-Path $HOME '.codex')
}
if ($drop.agy) {
    if (Get-Command winget -ErrorAction SilentlyContinue) { cmd /c "winget uninstall --id Google.AntigravityCLI -e --disable-interactivity >nul 2>&1" }
    Remove-OwnData 'gemini' (Join-Path $HOME '.gemini\antigravity-cli')
}
if ($drop.claude) {
    foreach ($x in (Join-Path $LocalBin 'claude.exe'), (Join-Path $HOME '.local\share\claude')) { Remove-Path $x }
    Remove-OwnData 'claude' $ClaudeDir
    Remove-OwnData 'claude_json' (Join-Path $HOME '.claude.json')
    Remove-Path (Join-Path $HOME '.claude.json.bak-agent-setup')
}
if ($drop.node) { Remove-Path $NodeDir }
if ($drop.git) { Remove-Path $GitDir }
if ($drop.jq) { Remove-Path (Join-Path $UserBin 'jq.exe') }

# 5. the assistant itself
if ($rootPre) {
    $rulesFile = switch ($Man.ai) { 'claude' { 'CLAUDE.md' } 'codex' { 'AGENTS.md' } 'gemini' { 'GEMINI.md' } default { $null } }
    foreach ($x in $AgentDir, (Join-Path $Root 'tools\windows-mcp')) { Remove-Path $x }
    Remove-Ours 'memory' (Join-Path $Root 'memory')         # the AI's memory, unless the owner may have had a folder of that name
    # the rules file and what the updater may have put beside it (backups live in C:\AI\.agent, removed above)
    if ($rulesFile) { foreach ($x in '', '.new-sections.md', '.update-suggestion.md') { Remove-Path (Join-Path $Root ($rulesFile + $x)) } }
    if ($rulesFile) {
        # copies the installer made before it wrote its own rules: the oldest one without our marks is the owner's own file
        $own = $null
        foreach ($f in @(Get-ChildItem -LiteralPath $Root -Filter ($rulesFile + '.bak-*') -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
            if ([IO.File]::ReadAllText($f.FullName) -match 'agent-setup:begin') { Remove-Path $f.FullName }
            elseif (-not $own) { $own = $f.FullName; Move-Item -LiteralPath $own -Destination (Join-Path $Root $rulesFile); Say ('  放回你原本的：' + (Join-Path $Root $rulesFile)) 'Gray' }
        }
    }
    Remove-IfEmpty (Join-Path $Root 'tools')
    Remove-IfEmpty $Root
    if (Test-Path -LiteralPath $Root) { $script:Kept += $Root }
} else {
    Remove-Path $Root
}
Remove-Path $SetupDir
Remove-Path (Join-Path $env:LOCALAPPDATA 'agent-setup')  # saved folder permissions; a later install starts fresh
Remove-Path (Join-Path ([Environment]::GetFolderPath('Startup')) 'agent-tg-bridge.vbs')
Remove-Ours 'voice_model' (Join-Path $HOME '.cache\huggingface\hub\models--Systran--faster-whisper-small')   # ~500MB
if ($drop.uv) {                                         # last: nothing above needs uv any more
    foreach ($x in 'uv.exe', 'uvx.exe', 'uvw.exe') { Remove-Path (Join-Path $LocalBin $x) }
    Remove-Ours 'uv_data' (Join-Path $env:APPDATA 'uv')
    Remove-Ours 'uv_data' (Join-Path $env:LOCALAPPDATA 'uv')
}

# 6. PATH entries the installer added, once their folders are gone or empty
if ($Man -and $Man.path_added) {
    $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @($cur -split ';' | Where-Object { $_ })
    $gone = @($parts | Where-Object { @($Man.path_added) -contains $_ -and (-not (Test-Path -LiteralPath $_) -or -not (Get-ChildItem -LiteralPath $_ -Force | Select-Object -First 1)) })
    if ($gone.Count) { [Environment]::SetEnvironmentVariable('Path', (($parts | Where-Object { $gone -notcontains $_ }) -join ';'), 'User') }
}

Say ''
if ($script:Kept.Count) {
    Say '這些留著沒刪（可能有你自己的設定、登入或檔案；確定不要的話可以自己刪）：' 'Yellow'
    $script:Kept | ForEach-Object { Say ('  ' + $_) 'Gray' }
}
if ($script:Failed.Count) {
    Say ('還有 ' + $script:Failed.Count + ' 項刪不掉（多半是還有視窗開著）。關掉其他終端視窗後，再貼一次這行指令。') 'Yellow'
} else {
    Say '✅ AI 助理已移除完成，可以關閉這個視窗了。' 'Green'
}
