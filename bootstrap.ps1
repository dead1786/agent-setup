# agent-setup bootstrap v2 (Windows, no admin) - by Kai
# One-liner:  irm https://raw.githubusercontent.com/dead1786/agent-setup/main/bootstrap.ps1 | iex
# Gives a new user their own AI agent (Claude Code / Codex / Antigravity agy) with a name and personality, Windows-MCP,
# a window that reopens itself when closed, and Telegram messages typed into that same window (same conversation).
# Dry run (changes nothing): run with AGENT_SETUP_DRYRUN=1 in the environment
#   (optional: AGENT_SETUP_DRYRUN_AI=1|2|3, AGENT_SETUP_DRYRUN_TG=1 for a fake bot,
#    AGENT_SETUP_DRYRUN_OUT=<folder> to write the generated files there,
#    AGENT_SETUP_DRYRUN_SRC=<local checkout> to render the rules sections with the python on PATH).
# Later updates in place: Telegram /update, or  irm https://raw.githubusercontent.com/dead1786/agent-setup/main/update.ps1 | iex

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$env:PYTHONUTF8 = '1'

$DryRun    = ($env:AGENT_SETUP_DRYRUN -eq '1')
$DryOut    = $env:AGENT_SETUP_DRYRUN_OUT
$Root      = 'C:\AI'
$AgentDir  = Join-Path $Root '.agent'
$MemDir    = Join-Path $Root 'memory'
$ToolsDir  = Join-Path $Root 'tools'
$McpDir    = Join-Path $ToolsDir 'windows-mcp'
$SetupDir  = Join-Path $HOME 'agent-setup'
$UserBin   = Join-Path $HOME 'bin'
$LocalBin  = Join-Path $HOME '.local\bin'
$Programs  = Join-Path $env:LOCALAPPDATA 'Programs'
$GitDir    = Join-Path $Programs 'PortableGit'
$NodeDir   = Join-Path $Programs 'nodejs'
$WingetLinks = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'
# folder permissions: the saved old ones and the owner's "leave it open" mark. In the owner's profile, not in C:\AI, where
# another account could put such files before the folder is locked (same name as tgterm.py perm_state)
$PermState = Join-Path $env:LOCALAPPDATA ('agent-setup\perms-' + ($Root -replace '[^A-Za-z0-9]', '_'))
$PermsOpen = Join-Path $PermState 'perms-open'
$PyDir     = Join-Path $AgentDir 'py'
$Py        = Join-Path $PyDir 'Scripts\python.exe'
$Pyw       = Join-Path $PyDir 'Scripts\pythonw.exe'
$Tgterm    = Join-Path $AgentDir 'tgterm.py'
$CfgPath   = Join-Path $AgentDir 'config.json'
$Paused    = Join-Path $AgentDir 'paused'
$ClaudeDir = Join-Path $HOME '.claude'
$TaskName  = 'agent-watchdog'
# the remote helper's Claude session (same account) that receives the setup report; it renames itself to this with /rename
$Coordinator = if ($env:AGENT_SETUP_COORDINATOR) { $env:AGENT_SETUP_COORDINATOR } else { 'agent-coordinator' }
# helper files, pinned to one commit and checked by SHA-256 (a CDN cache can never hand out another version)
$PinCommit = '4e2153880ee4e6b51cde0678a5f026f90cb8831c'
$PinFiles  = [ordered]@{
    'tgterm.py'                  = '8a7a03d222b622885ee03c4e9fde9b6d76ac192c586d904eedb9d19c4d15ed3c'
    'winsend.py'                 = '0089b099a5196819cb891a6339dc03508f23204743adaff4517979e8295e5fa1'
    'skills/winsend/SKILL.md'    = '1f52e2fc29145ab7fa1ca4ac1a39eac9910b5b49306cce2716e452ffd7ada891'
    'skills/memory-rag/SKILL.md' = '21a521973b965eb624b0a1853e01299aefadbc1a2d793ca3bd3ac8cd6fb0de55'
    'guard.py'                   = '9f82b654c3c5973b79f616fc3ef90fc4e082b0b9124a0bc922a851228ec77136'
    'vault.py'                   = '1726665a2ce80e4ceb28806e95fdd99fdac5c5953297d4f3605468dcb19147eb'
    'winject/__init__.py'        = 'f25abb6cb808cdcde896f4980571bd33f15adf8c2faec6fa39ff178f9c7c8153'
    'winject/common.py'          = '6aeafb77f1b54e2e01f38491199287ed8d83dc370382234b7c21ba1ac3878426'
    'winject/control.py'         = 'e8efc0c21eae168f82f494dc19dedd8b64a93f0f4a88a7c2cda208adedf10eb5'
    'winject/dispatcher.py'      = 'df8ecaab8e3cc6fba700bc01da8ef536895e4036a3f895097330b633dde79098'
    'winject/cli.py'             = 'c9794a89e4697b898f40342f1142ebe00aa1b0195d69d2489aaf6b6eac5d463c'
    'winject/selftest.py'        = '7f1fc0219154e722d4373d4590d5898082af7b897f03cc325fb9a5ec7c5abf7f'
    'winject/targets.json'       = 'cb0ea5695b250aa68b6c1c4ffb882a6ef2c07f5b43a6571d9e0c0be5ca37ba24'
    'skills/winject/SKILL.md'    = '7404bc6e6c504c85041e16b332920f104fc8e93abfd17140e2d6290b1d2ea964'
    'skills/alarm-system/SKILL.md' = '93768832ac6e7934dec7a09b911ba568f8e7bfc7379827c534467169dc7b6cf7'
    'skills/watchdog-alert/SKILL.md' = '9e581cee142485368943405746d44d29170c69cf87c93f9785af03d772b4f8e9'
    'rules-sections.md'          = 'c7980a6ed4ecbcce66515ee2a16bfa69fb3b81eb2e01b4864ee66df50f4b3d4e'
    'statusline.sh'              = '3ca663217a18cffc0b713dc8e7fb8c3072e987926583ce5ff62908f54508e633'
    'hooks/subagent-model-required.py' = 'e84daae1116bb1001d8f989010d0aa683183032c18c6d7c8ed4ee587a4d9091d'
}
# third-party programs, pinned as well: Windows-MCP by commit (v0.9.1; git checks the content against it, its uv.lock pins the
# packages by hash) and Node.js by the SHA-256 from nodejs.org. To move to a newer one: read what changed, then edit these lines
$McpCommit = '56c1a83e436abb7dd5c017d8b013c20dc8a6f3d3'
$NodeVer   = 'v22.24.0'
$NodeSha   = '4263b6f719b291ceec663d4416100e745429f3981e76eb97d362409e635e3366'
$Skills = @('winsend', 'memory-rag', 'winject', 'alarm-system', 'watchdog-alert')
$script:PathAdded = @()
$RootExisted = Test-Path -LiteralPath $Root      # any C:\AI at all, looked at before Protect-Root below creates it
$RootPreexisted = $RootExisted -and -not (Test-Path (Join-Path $Root '.agent'))   # the user's own C:\AI
$script:McpPre = $false
$McpTools  = 'Screenshot,Snapshot,DisplayInventory,ControlStatus,WaitFor,Wait,Clipboard,Click,Type,Scroll,Move,Shortcut,App'
$Utf8      = New-Object Text.UTF8Encoding $false

function Say($msg, $color = 'Cyan') { Write-Host $msg -ForegroundColor $color }
function Step($name, [scriptblock]$action) {
    Say "==> $name"
    if ($DryRun) { Say '    [dry-run] skipped' 'DarkGray'; return }
    & $action
}
function Target($path) {
    # where a file really goes: a dry run with AGENT_SETUP_DRYRUN_OUT writes under that folder
    if ($DryRun -and $DryOut) { return (Join-Path $DryOut ($path -replace ':', '')) }
    return $path
}
function Write-Text($path, $text, [switch]$Lf, [switch]$Bom) {
    if ($Lf) { $text = $text -replace "`r`n", "`n" }
    if ($DryRun) {
        if (-not $DryOut) { Say "    [dry-run] would write $path ($($text.Length) chars)" 'DarkGray'; return }
        $path = Target $path
    }
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $enc = if ($Bom) { New-Object Text.UTF8Encoding $true } else { $Utf8 }
    [IO.File]::WriteAllText($path, $text, $enc)
}
function Read-JsonObject($path) {
    if (-not (Test-Path $path)) { return $null }
    try { return (Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}
function Add-UserPath($dir) {
    $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $cur) { $cur = '' }
    if (($cur -split ';') -notcontains $dir) {
        if (-not $DryRun) { [Environment]::SetEnvironmentVariable('Path', ($cur.TrimEnd(';') + ';' + $dir).TrimStart(';'), 'User') }
        $script:PathAdded += $dir                       # recorded for the uninstaller
        Say "    PATH += $dir" 'DarkGray'
    }
    if (($env:Path -split ';') -notcontains $dir) { $env:Path = "$env:Path;$dir" }
}
function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" } }
function Have($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }
function Download($url, $out) {
    $dir = Split-Path $out -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
}
function Download-Checked($url, $out, $sha) {
    Download $url $out
    $hash = (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash.ToLower()
    if ($hash -ne $sha) { Remove-Item -LiteralPath $out -Force; throw "$url checksum mismatch: $hash" }
}
function Protect-Root {
    # folders right under C:\ let every Windows account on this computer change what is inside: only this account, SYSTEM and
    # Administrators stay. Runs before anything in C:\AI is used, so files another account put there are never started.
    # tgterm.py lock-folder goes over the single files later; `tgterm.py unlock-folder` puts the old permissions back
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $keep = @($me, 'S-1-5-18', 'S-1-5-32-544')
    $sid = [Security.Principal.SecurityIdentifier]
    $new = -not (Test-Path -LiteralPath $Root)
    if ($new) { New-Item -ItemType Directory -Path $Root | Out-Null }
    foreach ($p in $Root, $AgentDir, $CfgPath, $Tgterm, $PyDir, $Py, $Pyw, (Join-Path $AgentDir 'run-agent.ps1'), $ToolsDir, $McpDir) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $owner = (Get-Acl -LiteralPath $p).GetOwner($sid).Value
        if (($keep + 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464') -notcontains $owner) {
            throw "$p 是這台電腦上另一個 Windows 帳號建立的，為了安全先停下來。請確認是誰放的；不需要的話，把 $Root 改名或刪掉再重新安裝。"
        }
    }
    # only after the owner check: who made the folder matters also when it stays open
    if (Test-Path -LiteralPath $PermsOpen) { Say '    你之前選擇放回原本的權限（unlock-folder），這次也不改' 'Yellow'; return }
    $acl = Get-Acl -LiteralPath $Root
    $who = @($acl.GetAccessRules($true, $true, $sid) | ForEach-Object { $_.IdentityReference.Value } | Where-Object { $keep -notcontains $_ })
    if ($acl.AreAccessRulesProtected -and -not $who.Count) { Say '    已經是收緊的' 'DarkGray'; return }
    $raw = $null
    if (-not $new) {
        New-Item -ItemType Directory -Force -Path $PermState | Out-Null
        $raw = Join-Path $PermState 'acl-raw.tmp'
        Remove-Item -LiteralPath $raw -Force -ErrorAction SilentlyContinue
        icacls.exe $Root /save $raw /T /C /L /Q | Out-Null
        if (-not (Test-Path -LiteralPath $raw)) { throw "原本的權限沒有存成功，所以沒有改 $Root" }
    }
    icacls.exe $Root /inheritance:r /grant:r "*${me}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Windows 不讓改 $Root 的權限（這個資料夾多半是用系統管理員建的）。請用「以系統管理員身分執行」開 PowerShell，貼上這行，再回來重新安裝：icacls $Root /grant `"*${me}:(OI)(CI)F`"" }
    # entries written on the folder itself for somebody else are not inherited: take them out one by one
    foreach ($other in ($who | Select-Object -Unique)) { icacls.exe $Root /remove "*$other" /Q | Out-Null }
    $left = @((Get-Acl -LiteralPath $Root).GetAccessRules($true, $true, $sid) | Where-Object { $keep -notcontains $_.IdentityReference.Value })
    if ($left.Count) { throw "$Root 還有別的帳號能打開，權限沒有收成功" }
    Say "    $Root 只有你這個 Windows 帳號、系統和系統管理員能打開" 'Green'
}
function New-PairCode {
    $b = New-Object byte[] 4
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($b); $rng.Dispose()
    return '{0:d8}' -f ([BitConverter]::ToUInt32($b, 0) % 100000000)
}
function Find-Owner($updates, $code) {
    # the sender of a private message that holds the code shown in this window (typed, or through the t.me/...?start= link)
    foreach ($u in $updates) {
        $m = $u.message
        if (-not $m -or $m.chat.type -ne 'private' -or $m.'from'.is_bot -or $m.forward_date) { continue }
        if ([string]$m.text -match '^\s*(?:/start(?:@\w+)?\s+)?([0-9]{4})[\s-]*([0-9]{4})\s*$' -and ($Matches[1] + $Matches[2]) -ceq $code) { return $m.'from' }
    }
    return $null
}
function Ask($q, $default) {
    if ($DryRun) { return $default }
    $a = Read-Host $q
    if (-not $a -or -not $a.Trim()) { return $default }
    return $a.Trim()
}
function Fill($template, $map) {
    # placeholders like __NAME__ -> values (plain text replace, no regex)
    foreach ($k in $map.Keys) { $template = $template.Replace($k, [string]$map[$k]) }
    return $template
}
function Merge-Json($target, $patch) {
    # deep-merge with Python's json module (PowerShell 5.1 ConvertTo-Json can truncate deep files)
    $tmp = Join-Path $env:TEMP ('agent-setup-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($tmp, ($patch | ConvertTo-Json -Depth 10), $Utf8)
    & $Py $Tgterm merge-json $target $tmp
    $code = $LASTEXITCODE
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    if ($code -ne 0) { throw "merge $target failed (exit $code)" }
}
function Stop-ByCommandLine($pattern, $why) {
    $all = @(Get-CimInstance Win32_Process)
    # never stop this window or anything it runs inside
    $keep = @{}; $p = [long]$PID
    while ($p -and -not $keep.ContainsKey($p)) {
        $keep[$p] = 1
        $parent = $all | Where-Object { [long]$_.ProcessId -eq $p } | Select-Object -First 1
        $p = if ($parent) { [long]$parent.ParentProcessId } else { 0 }
    }
    $all | Where-Object { -not $keep.ContainsKey([long]$_.ProcessId) -and $_.CommandLine -like $pattern } | ForEach-Object {
        Say "    stop $($_.Name) pid $($_.ProcessId) ($why)" 'DarkGray'
        cmd /c "taskkill /PID $($_.ProcessId) /T /F >nul 2>&1"
    }
}

# ---------------------------------------------------------------- safety: real runs must be interactive
if (-not $DryRun -and [Console]::IsInputRedirected) {
    throw 'agent-setup must be run in an interactive PowerShell window (or set AGENT_SETUP_DRYRUN=1 for a dry run).'
}

Say ''
Say '=================================================' 'Green'
Say '  AI 助理安裝：只問一次，答完就全自動完成' 'Green'
Say '                                       by Kai' 'Green'
Say '=================================================' 'Green'

try {
# ---------------------------------------------------------------- 0. pause a previous install while we work
Step '資料夾權限（這台電腦的其他 Windows 帳號不能打開 C:\AI）' { Protect-Root }
Step '暫停舊的設定（重新安裝時避免互搶；裝完會自動重開）' {
    if (Test-Path $AgentDir) { Set-Content -Path $Paused -Value 'setup' }
    if ((Test-Path $Py) -and (Test-Path $Tgterm) -and (Test-Path $CfgPath)) { & $Py $Tgterm close-window | Out-Host; Start-Sleep -Seconds 2 }
    Stop-ByCommandLine '*run-agent.ps1*' 'old AI window'
    Stop-ByCommandLine '*tgterm.py*bridge*' 'old Telegram bridge'
    Stop-ByCommandLine '*tgterm.py*update*' 'running update'
    Stop-ByCommandLine '*winject*dispatcher*' 'old winject dispatcher'
    Stop-ByCommandLine '*tg-bridge*bridge.py*' 'v1 Telegram bridge'
    Stop-ByCommandLine '*--remote-control agent-setup*' 'old setup session'
    $old = Join-Path ([Environment]::GetFolderPath('Startup')) 'agent-tg-bridge.vbs'
    if (Test-Path $old) { Remove-Item $old -Force; Say "    removed $old" 'DarkGray' }
}

# ---------------------------------------------------------------- 1. questions (once)
$prev = Read-JsonObject (Join-Path $AgentDir 'answers.json')
$prevCfg = Read-JsonObject $CfgPath
$reuse = $false
$tgBase = $null
if (-not $DryRun -and $prev -and $prev.ai) {
    $prevTg = if ($prevCfg -and $prevCfg.token) { '@' + $prev.bot } else { '不接' }
    Say ('找到上次的答案：AI=' + $prev.ai + '　名字=' + $prev.agent_name + '　Telegram=' + $prevTg) 'Green'
    $reuse = ((Read-Host '沿用上次的答案？ [Y/n]') -notmatch '^\s*[nN]')
}
if ($reuse) {
    $remote = $false
    $ai = $prev.ai; $agentName = $prev.agent_name; $personality = $prev.personality; $style = $prev.style
    $wants = $prev.wants; $userName = $prev.user_name; $lang = $prev.language; $userWork = $prev.user_work
    $botName = $prev.bot
    $tgToken = $prevCfg.token
    $ownerId = $prevCfg.owner_id
} else {
    $remote = $false   # 11-07: the remote setup help (the owner's Claude account on someone else's PC) was removed

    $ai = $null
    $d1 = if ($DryRun -and $env:AGENT_SETUP_DRYRUN_AI) { $env:AGENT_SETUP_DRYRUN_AI } else { '1' }
    while (-not $ai) {
        switch (Ask '1) 要用哪個 AI？ 1=Claude Code  2=Codex  3=Gemini（Antigravity）  [預設 1]' $d1) {
            '1' { $ai = 'claude' } '2' { $ai = 'codex' } '3' { $ai = 'gemini' }
            default { Say '    請輸入 1、2 或 3' 'Yellow' }
        }
    }
    $agentName   = Ask '2) 幫你的 AI 取個名字 [預設 小助手]' '小助手'
    $personality = Ask '3) 它的個性？（例：溫柔、毒舌、幽默、冷靜）[預設 親切可靠]' '親切可靠'
    $style       = Ask '4) 說話風格？（例：簡短直接、像朋友聊天、條列重點）[預設 簡短清楚]' '簡短清楚'
    $wants       = Ask '5) 希望它主要幫你做什麼？（例：查資料、寫文件、整理行程）[預設 日常大小事]' '日常大小事'
    $userName    = Ask '6) 它要怎麼稱呼你？ [預設 主人]' '主人'
    $lang        = Ask '7) 回覆用什麼語言？ [預設 繁體中文]' '繁體中文'
    $userWork    = Ask '8) 你目前在做什麼工作或專案？（讓它更懂你；可直接按 Enter 跳過）' ''

    $tgToken = $null; $botName = $null; $ownerId = $null
    if ($DryRun -and $env:AGENT_SETUP_DRYRUN_TG -eq '1') { $tgToken = 'dry-run-token'; $botName = 'dry_run_bot'; $ownerId = [long]123456789 }
    while (-not $DryRun) {
        $t = (Read-Host '9) Telegram 機器人 token（找 @BotFather 開機器人拿到的；不接 Telegram 直接按 Enter）').Trim()
        if (-not $t) { break }
        try { $me = Invoke-RestMethod -Uri "https://api.telegram.org/bot$t/getMe" -TimeoutSec 20 } catch { $me = $null }
        if ($me -and $me.ok) { $tgToken = $t; $botName = $me.result.username; Say "    OK：@$botName" 'Green'; break }
        Say '    這個 token 驗證失敗，請再貼一次（或直接按 Enter 跳過）' 'Yellow'
    }
    if ($tgToken -and -not $DryRun) {
        $api = "https://api.telegram.org/bot$tgToken"
        try { $wh = Invoke-RestMethod "$api/getWebhookInfo" -TimeoutSec 20; if ($wh.result.url) { $null = Invoke-RestMethod "$api/deleteWebhook" -TimeoutSec 20 } } catch {}
        # ignore anything sent to the bot before now; without that starting point nobody is paired
        while ($null -eq $tgBase) {
            try {
                $old = Invoke-RestMethod "$api/getUpdates?offset=-1&timeout=0" -TimeoutSec 20
                $tgBase = if (@($old.result).Count) { [long]@($old.result)[-1].update_id + 1 } else { 0 }
            } catch { $null = Read-Host '    連不上 Telegram，請檢查網路後按 Enter 再試一次' }
        }
        # the owner is whoever sends the code from this window, not whoever writes first
        $code = $null; $wrong = 0
        while (-not $ownerId) {
            if (-not $code -or $wrong -ge 10) {
                if ($code) { Say '    不對的配對碼太多次，已換一組新的' 'Yellow' }
                $code = New-PairCode; $wrong = 0
                Say '10) 用你自己的 Telegram 配對（只有傳對配對碼的帳號，之後才能跟 AI 對話）：' 'Cyan'
                Say ('    配對碼：' + $code.Substring(0, 4) + ' ' + $code.Substring(4)) 'Green'
                Say "    打開 @$botName，把上面 8 個數字傳給它；或直接用這個連結打開後按「開始」：" 'Cyan'
                Say "    https://t.me/${botName}?start=$code" 'Cyan'
            }
            $null = Read-Host '    傳完回來這裡按 Enter'
            try {
                do {
                    $up = @((Invoke-RestMethod "$api/getUpdates?offset=$tgBase&timeout=10" -TimeoutSec 30).result)
                    if ($up.Count) { $tgBase = [long]$up[-1].update_id + 1 }
                    $owner = Find-Owner $up $code
                    if (-not $owner) { $wrong += @($up | Where-Object { $_.message -and $_.message.chat.type -eq 'private' }).Count }
                } while (-not $owner -and $up.Count -ge 100)
                if ($owner) {
                    $null = Invoke-RestMethod "$api/getUpdates?offset=$tgBase&timeout=0" -TimeoutSec 20
                    $ownerName = (@($owner.first_name, $owner.last_name) -join ' ').Trim()
                    $ownerId = [long]$owner.id
                    Say "    配對成功：$ownerName（$ownerId）。只有這個 Telegram 帳號能跟 AI 對話。" 'Green'
                } elseif ($up.Count) { Say ('    有收到訊息，但配對碼不對。請傳這 8 個數字：' + $code.Substring(0, 4) + ' ' + $code.Substring(4)) 'Yellow' }
                else { Say '    還沒收到，請再傳一次後按 Enter' 'Yellow' }
            } catch { Say '    連線失敗，請再試一次' 'Yellow' }
        }
    }
}

# names go into window titles and scripts: keep them plain
$agentName = (($agentName -replace '[\x00-\x1f"''`$;|&<>^%]', '') -replace '\s+', ' ').Trim()
if (-not $agentName) { $agentName = 'Agent' }
$tg = [bool]$tgToken
# Claude Code is needed for the setup assistant (remote help) or as the AI itself
$NeedClaude = ($remote -or $ai -eq 'claude')

# what was on this computer before the first install. The uninstaller deletes a whole folder only when this says it was not
# there (false); true, or no record, keeps it. Written once, after the questions and before anything below creates these
# folders, and kept by later runs. An earlier run without this record may have made them itself, but nobody can tell any
# more: then they count as the owner's (unknown = true). A record with nothing else of an install beside it is left over from
# a removal that could not delete everything: the owner may have put files there since, so it is written again
$PreFile = Join-Path $AgentDir 'preexisting.json'
$PreHome = Read-JsonObject $PreFile
$unknown = [bool]($prev -or $prevCfg -or (Test-Path (Join-Path $AgentDir 'installed.json')) -or (Test-Path $Tgterm))
if (-not $PreHome -or -not $unknown) {
    $was = { param([string[]]$paths) [bool]($unknown -or @($paths | Where-Object { Test-Path -LiteralPath $_ }).Count) }
    Write-Text $PreFile ([ordered]@{
        root        = [bool]($unknown -or $RootExisted)
        memory      = (& $was $MemDir)
        claude      = (& $was $ClaudeDir)
        claude_json = (& $was (Join-Path $HOME '.claude.json'))
        codex       = (& $was (Join-Path $HOME '.codex'))
        gemini      = (& $was (Join-Path $HOME '.gemini'))
        uv_data     = (& $was (Join-Path $env:APPDATA 'uv'), (Join-Path $env:LOCALAPPDATA 'uv'))
        voice_model = (& $was (Join-Path $HOME '.cache\huggingface\hub\models--Systran--faster-whisper-small'))
        unknown     = $unknown
        created     = (Get-Date).ToString('s') } | ConvertTo-Json)
}

$answers = [ordered]@{ remote = $remote; ai = $ai; agent_name = $agentName; personality = $personality; style = $style; wants = $wants
    user_name = $userName; language = $lang; user_work = $userWork; bot = $botName; owner_id = $ownerId; created = (Get-Date).ToString('s') }
Write-Text (Join-Path $AgentDir 'answers.json') ($answers | ConvertTo-Json)
Say ('設定：AI=' + $ai + '　名字=' + $agentName + '　稱呼=' + $userName + '　語言=' + $lang + '　Telegram=' + $(if ($tg) { '@' + $botName } else { '不接' })) 'Green'

if (-not $DryRun) {
    New-Item -ItemType Directory -Force -Path $Root, $AgentDir, $MemDir, $ToolsDir, $SetupDir, $UserBin | Out-Null
    Start-Transcript -Path (Join-Path $SetupDir ('bootstrap-' + (Get-Date).ToString('yyyyMMdd-HHmmss') + '.log')) -Append | Out-Null
}

# ---------------------------------------------------------------- 2. tools (user-level, no admin)
# always call the uv in ~/.local/bin by full path (an older uv elsewhere on PATH may be too old)
$UvExe = Join-Path $LocalBin 'uv.exe'
# what is already here before this run: the uninstaller removes only programs this installer added
$PrevMan = Read-JsonObject (Join-Path $AgentDir 'installed.json')
$Present = {
    [ordered]@{
        uv     = (Test-Path $UvExe)
        git    = (Test-Path (Join-Path $GitDir 'cmd\git.exe'))
        jq     = (Test-Path (Join-Path $UserBin 'jq.exe'))
        claude = ((Have 'claude') -or (Test-Path (Join-Path $LocalBin 'claude.exe')))
        node   = (Test-Path (Join-Path $NodeDir 'node.exe'))
        codex  = (Have 'codex')
        agy    = (Have 'agy')
    }
}
$Pre = & $Present
Step 'uv（Python 工具）' {
    if (-not (Test-Path $UvExe)) { Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression }
    Add-UserPath $LocalBin
    # an old uv cannot fetch the Python that Windows-MCP needs: update it, or reinstall if self-update is unavailable
    & $UvExe self update
    if ($LASTEXITCODE -ne 0) { Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression }
    & $UvExe --version; Check 'uv'
}

# sign-in hook: Claude runs $env:BROWSER with the sign-in link; this exe sends it out as a QR code instead of opening
# a browser here, so the installer signs in on their own phone and this computer's browser never holds their session
$HookDir   = Join-Path $AgentDir 'login-hook'
$LoginHook = Join-Path $PyDir 'Scripts\agent-login-url.exe'
Write-Text (Join-Path $HookDir 'pyproject.toml') @'
[build-system]
requires = ["setuptools>=61"]
build-backend = "setuptools.build_meta"

[project]
name = "agent-login-hook"
version = "1.0.0"

[project.scripts]
agent-login-url = "agent_login_hook:main"

[tool.setuptools]
py-modules = ["agent_login_hook"]
'@
Write-Text (Join-Path $HookDir 'agent_login_hook.py') @'
# BROWSER hook for `claude auth login`: hands the sign-in link to tgterm.py instead of opening a browser here
import runpy, sys

TGTERM = r"C:\AI\.agent\tgterm.py"


def main():
    sys.argv = [TGTERM, "login-url"] + sys.argv[1:]
    runpy.run_path(TGTERM, run_name="__main__")
'@

Step 'Python（Telegram 橋接、看門狗、登入 QR code、螢幕截圖用）' {
    if (-not (Test-Path $Py)) { & $UvExe venv --python 3.12 $PyDir; Check 'uv venv' }
    if (-not (Test-Path $Pyw)) { throw "pythonw.exe missing in $PyDir" }
    & $Py --version; Check 'python'
    & $UvExe pip install --python $Py --reinstall-package agent-login-hook segno pillow uiautomation $HookDir; Check 'uv pip install'
    if (-not (Test-Path $LoginHook)) { throw "sign-in hook missing: $LoginHook" }
}

Step '輔助程式（Telegram 橋接、看門狗、LINE／視窗送字、說明書）' {
    # every helper is replaced now: backups from earlier in-place updates would roll back past this install
    foreach ($old in 'backup', 'update-staging', 'update.lock') { Remove-Item (Join-Path $AgentDir $old) -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($rel in $PinFiles.Keys) {
        $dest = Join-Path $AgentDir ($rel -replace '/', '\')
        $tmp = $dest + '.download'
        Download "https://raw.githubusercontent.com/dead1786/agent-setup/$PinCommit/$rel" $tmp
        $hash = (Get-FileHash $tmp -Algorithm SHA256).Hash.ToLower()
        if ($hash -ne $PinFiles[$rel]) { Remove-Item $tmp -Force; throw "$rel checksum mismatch: $hash" }
        Move-Item $tmp $dest -Force
    }
    # part of this test measures short waits: a busy or slow computer can miss them once, so try again before giving up
    foreach ($try in 1..3) { & $Py $Tgterm selftest; if ($LASTEXITCODE -eq 0) { break } }
    Check 'tgterm selftest'
    & $Py (Join-Path $AgentDir 'winsend.py') selftest; Check 'winsend selftest'
    & $Py (Join-Path $AgentDir 'guard.py') selftest; Check 'guard selftest'
    & $Py (Join-Path $AgentDir 'winject\cli.py') selftest --dir $env:TEMP; Check 'winject selftest'
    if (-not (Test-Path -LiteralPath $PermsOpen)) { & $Py $Tgterm lock-folder; Check 'lock-folder' }
}

if ($tg) {
    # Telegram voice / video: set up now so the first voice message is fast (otherwise done on first use)
    Step '語音辨識＋影片處理（給 Telegram 用；約下載 500MB，需要幾分鐘）' {
        & $UvExe pip install --python $Py faster-whisper imageio-ffmpeg
        if ($LASTEXITCODE -ne 0) { Say '    (沒裝成功：第一次收到語音或影片時會再自動安裝)' 'Yellow'; return }
        & $Py -c "from faster_whisper import WhisperModel; WhisperModel('small', device='cpu', compute_type='int8'); print('voice model ready')"
        if ($LASTEXITCODE -ne 0) { Say '    (語音模型沒下載成功：第一次收到語音時會再自動下載)' 'Yellow' }
    }
}

Step 'Git（PortableGit）' {
    $gitExe = Join-Path $GitDir 'cmd\git.exe'
    if (-not (Test-Path $gitExe)) {
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/git-for-windows/git/releases/latest' -Headers @{ 'User-Agent' = 'agent-setup' }
        $asset = $rel.assets | Where-Object { $_.name -match '^PortableGit-.*-64-bit\.7z\.exe$' } | Select-Object -First 1
        if (-not $asset) { throw 'PortableGit asset not found' }
        $sfx = Join-Path $env:TEMP $asset.name
        Download $asset.browser_download_url $sfx
        & $sfx -y "-o$GitDir" | Out-Null
        Check 'PortableGit extraction'
        Remove-Item $sfx -Force -ErrorAction SilentlyContinue
    }
    Add-UserPath (Join-Path $GitDir 'cmd')
    Add-UserPath (Join-Path $GitDir 'bin')
    & $gitExe --version; Check 'git'
}

Step 'jq' {
    $jq = Join-Path $UserBin 'jq.exe'
    if (-not (Test-Path $jq)) { Download 'https://github.com/jqlang/jq/releases/latest/download/jq-windows-amd64.exe' $jq }
    Add-UserPath $UserBin
    & $jq --version; Check 'jq'
}

if ($NeedClaude) {
    Step $(if ($ai -eq 'claude') { 'Claude Code' } else { 'Claude Code（只給遠端安裝助理用）' }) {
        if (-not (Have 'claude') -and -not (Test-Path (Join-Path $LocalBin 'claude.exe'))) { Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression }
        Add-UserPath $LocalBin
        if (-not (Have 'claude')) { throw 'Claude Code install failed: claude not found' }
        claude --version; Check 'claude'
    }
}

if ($ai -eq 'codex') {
    Step 'Node.js（Codex 需要）' {
        if (-not (Test-Path (Join-Path $NodeDir 'node.exe'))) {
            $zip = Join-Path $env:TEMP "node-$NodeVer-win-x64.zip"
            Download-Checked "https://nodejs.org/dist/$NodeVer/node-$NodeVer-win-x64.zip" $zip $NodeSha
            $tmp = Join-Path $env:TEMP 'node-extract'
            if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
            Expand-Archive $zip -DestinationPath $tmp -Force
            $inner = Get-ChildItem $tmp -Directory | Select-Object -First 1
            if (Test-Path $NodeDir) { Remove-Item $NodeDir -Recurse -Force }
            Move-Item $inner.FullName $NodeDir
            Remove-Item $zip, $tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
        Add-UserPath $NodeDir
        Add-UserPath (Join-Path $env:APPDATA 'npm')
        & (Join-Path $NodeDir 'node.exe') --version
    }
    Step 'Codex CLI' { & (Join-Path $NodeDir 'npm.cmd') install -g '@openai/codex'; Check 'npm codex'; codex --version }
}
if ($ai -eq 'gemini') {
    # Gemini CLI no longer accepts personal Google accounts; Google's Antigravity CLI (agy) replaces it
    Step 'Antigravity CLI（agy）' {
        Add-UserPath $WingetLinks
        if (-not (Have 'agy')) {
            if (-not (Have 'winget')) { throw 'winget not found: install "App Installer" from the Microsoft Store, then run this again' }
            winget install --id Google.AntigravityCLI -e --accept-source-agreements --accept-package-agreements --disable-interactivity
            Check 'winget install Google.AntigravityCLI'
        }
        agy --version; Check 'agy'
    }
}

# ---------------------------------------------------------------- 3. Windows-MCP
$McpArgs = @('--directory', $McpDir, 'run', '--frozen', 'windows-mcp', 'serve', '--tools', $McpTools)
Step 'Windows-MCP（CursorTouch，只開 13 個低風險工具）' {
    $gitExe = Join-Path $GitDir 'cmd\git.exe'
    if (-not (Test-Path (Join-Path $McpDir '.git'))) { & $gitExe init -q $McpDir; Check 'git init windows-mcp' }
    $head = { (cmd /c "`"$gitExe`" -C `"$McpDir`" rev-parse HEAD 2>nul" | Out-String).Trim() }
    if ((& $head) -ne $McpCommit) {                     # a new install, or an earlier one that took the newest version
        & $gitExe -C $McpDir fetch --depth 1 https://github.com/CursorTouch/Windows-MCP.git $McpCommit; Check 'git fetch windows-mcp'
    }
    # also when it is there already: puts back files that were changed since
    & $gitExe -C $McpDir checkout -q -f --detach $McpCommit; Check 'git checkout windows-mcp'
    if ((& $head) -ne $McpCommit) { throw 'windows-mcp is not at the pinned commit' }
    & $UvExe --directory $McpDir sync --frozen; Check 'uv sync windows-mcp'
}
if ($NeedClaude) {
    Step 'Windows-MCP 接到 Claude Code' {
        $listed = (cmd /c "claude mcp list 2>&1" | Out-String)
        if ($listed -match 'windows-mcp' -and $listed -notmatch [regex]::Escape($McpDir)) {
            # the user already has their own windows-mcp: leave it alone (the uninstaller will too)
            $script:McpPre = $true; Say '    已有自己的 windows-mcp，保留不動' 'DarkGray'; return
        }
        if ($listed -match 'windows-mcp') { cmd /c "claude mcp remove windows-mcp --scope user >nul 2>&1" }
        # '--' must be quoted: when claude is the npm shim (claude.ps1), PowerShell eats a bare -- and claude then sees --directory
        claude mcp add windows-mcp --scope user --transport stdio --env ANONYMIZED_TELEMETRY=false '--' $UvExe @McpArgs; Check 'claude mcp add'
    }
}
if ($ai -eq 'codex') {
    Step 'Windows-MCP 接到 Codex（並信任 C:\AI）' {
        $cfg = Join-Path $HOME '.codex\config.toml'
        $old = if (Test-Path $cfg) { [IO.File]::ReadAllText($cfg) } else { '' }
        $add = ''
        if ($old -notmatch '\[mcp_servers\.windows-mcp\]') {
            # TOML basic strings: escape \ and " (user folders can contain anything)
            $toml = { param($s) '"' + (($s -replace '\\', '\\') -replace '"', '\"') + '"' }
            $argsToml = ($McpArgs | ForEach-Object { & $toml $_ }) -join ', '
            $add += "`n[mcp_servers.windows-mcp]`ncommand = " + (& $toml $UvExe) + "`nargs = [$argsToml]`nstartup_timeout_sec = 60`nenv = { ANONYMIZED_TELEMETRY = `"false`" }`n"
        }
        if ($old -notmatch [regex]::Escape("[projects.'$Root']")) { $add += "`n[projects.'$Root']`ntrust_level = 'trusted'`n" }
        if ($add) { Write-Text $cfg ($old + $add) }
    }
}
if ($ai -eq 'gemini') {
    Step 'Windows-MCP 接到 Antigravity（並信任 C:\AI）' {
        # global MCP config per agy's built-in docs: ~/.gemini/config/mcp_config.json
        Merge-Json (Join-Path $HOME '.gemini\config\mcp_config.json') @{
            mcpServers = @{ 'windows-mcp' = [ordered]@{ command = $UvExe; args = $McpArgs; env = @{ ANONYMIZED_TELEMETRY = 'false' } } }
        }
        $agySettings = Join-Path $HOME '.gemini\antigravity-cli\settings.json'
        $cur = Read-JsonObject $agySettings
        $trusted = @(); if ($cur -and $cur.trustedWorkspaces) { $trusted = @($cur.trustedWorkspaces) }
        if ($trusted -notcontains $Root) { $trusted += $Root }
        Merge-Json $agySettings @{ trustedWorkspaces = $trusted }
    }
}

if ($ai -eq 'claude') {
    Step 'Claude 說明書（skills：LINE／視窗送字、進階記憶與 RAG）' {
        foreach ($s in $Skills) {
            $dst = Join-Path $ClaudeDir "skills\$s"
            New-Item -ItemType Directory -Force -Path $dst | Out-Null
            Copy-Item (Join-Path $AgentDir "skills\$s\SKILL.md") (Join-Path $dst 'SKILL.md') -Force
        }
    }
}

Step '安全防護（擋下刪光檔案、格式化、外洩密碼這類危險動作；主人在 Telegram 打 /allow 才放行一次）' {
    & $Py (Join-Path $AgentDir 'guard.py') install $ai; Check 'guard install'
    $marker = Join-Path $AgentDir 'codex-hook-trust'
    if ($ai -eq 'codex') {
        # Codex only runs hooks the user has reviewed; this flag lets the installed guard run (older Codex lacks it)
        if (((& codex --help 2>&1) -join ' ') -match 'dangerously-bypass-hook-trust') { Write-Text $marker 'yes' }
        elseif (Test-Path $marker) { Remove-Item $marker -Force }
    }
}

# install record for the uninstaller: a program counts as ours if this run or an earlier run installed it
$Now = & $Present
$Ours = [ordered]@{}
foreach ($k in $Pre.Keys) { $Ours[$k] = [bool](($PrevMan -and $PrevMan.ours -and $PrevMan.ours.$k) -or ((-not $Pre[$k]) -and $Now[$k])) }
$prevPaths = if ($PrevMan -and $PrevMan.path_added) { @($PrevMan.path_added) } else { @() }
$pathAdded = @($prevPaths + $script:PathAdded | Where-Object { $_ } | Select-Object -Unique)
# the record also covers a first run that stopped half way: by now C:\AI\.agent exists and $RootPreexisted no longer sees it
$PreHome = Read-JsonObject $PreFile
$rootPre = [bool](($PrevMan -and $PrevMan.root_preexisted) -or $RootPreexisted -or ($PreHome -and $PreHome.root -and -not $PreHome.unknown))
$mcpPre = [bool](($PrevMan -and $PrevMan.mcp_preexisting) -or $script:McpPre)
# version + file_hashes: `tgterm.py update` replaces only files that still have these hashes (unchanged since installed)
Write-Text (Join-Path $AgentDir 'installed.json') ([ordered]@{ ours = $Ours; path_added = $pathAdded; ai = $ai; remote = $remote
    root_preexisted = $rootPre; mcp_preexisting = $mcpPre; version = $PinCommit; file_hashes = $PinFiles
    updated = (Get-Date).ToString('s') } | ConvertTo-Json -Depth 5)

# ---------------------------------------------------------------- 4. Claude settings (setup phase) + status line
$BashExe = (Join-Path $GitDir 'bin\bash.exe') -replace '\\', '/'
$StatusScript = Join-Path $ClaudeDir 'agent-setup-statusline.sh'
if ($NeedClaude) {
    Step $(if ($remote) { 'Claude 設定（安裝期間：免確認、接收協調訊息、略過首次導覽、信任工作資料夾）' } else { 'Claude 設定（略過首次導覽、信任工作資料夾）' }) {
        $patch = [ordered]@{
            skipDangerousModePermissionPrompt = $true
            statusLine = [ordered]@{ type = 'command'; command = "`"$BashExe`" `"" + ($StatusScript -replace '\\', '/') + '"' }
        }
        if ($remote) {
            # setup phase only (handoff.ps1 removes these): the coordinator can message the setup assistant, no permission prompts,
            # and the installer's claude.ai connectors (Gmail, Drive, Calendar...) never reach this machine
            $patch.crossSessionInbound = 'accept'
            $patch.disableClaudeAiConnectors = $true
            $patch.permissions = @{ defaultMode = 'bypassPermissions' }
        }
        Merge-Json (Join-Path $ClaudeDir 'settings.json') $patch
        $projects = @{}
        $projects['C:/AI'] = @{ hasTrustDialogAccepted = $true }
        if ($remote) { $projects[($SetupDir -replace '\\', '/')] = @{ hasTrustDialogAccepted = $true } }
        Merge-Json (Join-Path $HOME '.claude.json') ([ordered]@{ hasCompletedOnboarding = $true; projects = $projects })
    }
}
# the status line (model, context, 5h / 7d quota) is the pinned statusline.sh; it also saves the weekly quota to
# C:\AI\.agent\quota.json for the Telegram /status pace line. A dry run reads it from AGENT_SETUP_DRYRUN_SRC.
$statusSrc = if (-not $DryRun) { Join-Path $AgentDir 'statusline.sh' } elseif ($env:AGENT_SETUP_DRYRUN_SRC) { Join-Path $env:AGENT_SETUP_DRYRUN_SRC 'statusline.sh' } else { $null }
if ($NeedClaude -and $statusSrc -and (Test-Path $statusSrc)) { Write-Text $StatusScript ([IO.File]::ReadAllText($statusSrc, $Utf8)) -Lf }

# ---------------------------------------------------------------- 5. the agent: rules (name + personality) and memory
# tgterm config first: the managed rules sections below are rendered from it (the updater re-renders them the same way)
$mode = if ($prevCfg -and $prevCfg.mode) { [string]$prevCfg.mode } else { 'console' }
# Claude's Remote Control name (claude.ai / the phone app list this computer under it): fixed, so it never changes with
# the conversation. Default the AI's name (question 2), or the computer name when that cannot be used (starts with -);
# a reinstall keeps the old value; "" turns it off (see 使用說明)
$rcName = if ($prevCfg -and $prevCfg.PSObject.Properties['remote_control']) { $prevCfg.remote_control }
          elseif ($agentName -and $agentName -notmatch '^-') { $agentName } else { [string]$env:COMPUTERNAME }
$cfg = [ordered]@{ agent_name = $agentName; ai = $ai; root = $Root; token = $tgToken; owner_id = $ownerId; bot = $botName; prefix = '[TG] '; mode = $mode
    remote_control = $rcName; uv = $UvExe; rules_vars = [ordered]@{ user = $userName; bot = $botName; tg = $tg; agent = $agentName; lang = $lang } }
Write-Text $CfgPath ($cfg | ConvertTo-Json)
if ($null -ne $tgBase) { Write-Text (Join-Path $AgentDir 'tgterm-state.json') ((@{ offset = $tgBase }) | ConvertTo-Json) }

$rulesName = switch ($ai) { 'claude' { 'CLAUDE.md' } 'codex' { 'AGENTS.md' } 'gemini' { 'GEMINI.md' } }
$RulesPath = Join-Path $Root $rulesName
$workLine = if ($userWork) { "- $userName 目前在做：$userWork" } else { "- $userName 目前在做什麼還不知道，有機會就問，並記進記憶。" }
$identity = @"
# $agentName

## 我是誰
- 我叫「$agentName」，是 $userName 的專屬 AI 助理。
- 個性：$personality
- 說話風格：$style
- 主要幫 $userName ：$wants

## $userName
- 稱呼對方「$userName」，一律用$lang 回覆。
$workLine

## 做事方式
- 工作資料夾是 C:\AI。不確定就先查證，不知道就說不知道。
- 刪除檔案、花錢、替 $userName 對外發訊息或發文之前，一定先問。
- 這個視窗被關掉後，1 分鐘內會自動重開（自己重開的會縮在工作列，$userName 點圖示就看得到）；重開後先讀記憶再接著做。

## 記憶
- 記憶放在 C:\AI\memory\：一個檔記一件事（$userName 的偏好、交代過的規則、進行中的事），並在 C:\AI\memory\MEMORY.md 加一行索引。
- 每次開始先讀 C:\AI\memory\MEMORY.md。$userName 說「記住」就寫進記憶。

## 工具
- 已接 Windows-MCP：可以看螢幕、截圖、點擊、打字、捲動、切換視窗、讀寫剪貼簿。
"@
# the sections after the owner's part (Telegram, reminders, manuals, safety guard, first meeting) come from the pinned
# template rules-sections.md, inside agent-setup markers, so `tgterm.py update` can refresh them later without touching
# anything else in this file
$RenderPy = $Py; $RenderTgterm = $Tgterm; $RenderTemplate = Join-Path $AgentDir 'rules-sections.md'
if ($DryRun) {
    # dry run: render from a local checkout (AGENT_SETUP_DRYRUN_SRC) with the python on PATH
    $sysPy = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
    $RenderPy = $null
    if ($env:AGENT_SETUP_DRYRUN_SRC -and $DryOut -and $sysPy) {
        $RenderPy = $sysPy.Source; $RenderTgterm = Join-Path $env:AGENT_SETUP_DRYRUN_SRC 'tgterm.py'
        $RenderTemplate = Join-Path $env:AGENT_SETUP_DRYRUN_SRC 'rules-sections.md'
    }
}
if ($RenderPy) {
    $sectionsFile = Join-Path $env:TEMP ('agent-setup-rules-' + [guid]::NewGuid().ToString('N') + '.md')
    & $RenderPy $RenderTgterm render-rules --config (Target $CfgPath) --template $RenderTemplate --out $sectionsFile; Check 'render rules'
    $sections = [IO.File]::ReadAllText($sectionsFile, $Utf8)
    Remove-Item $sectionsFile -Force -ErrorAction SilentlyContinue
} else { $sections = "<!-- [dry-run] rules sections not rendered: set AGENT_SETUP_DRYRUN_SRC to a local checkout -->`n" }
$rules = $identity + "`n`n" + $sections
if (-not $DryRun -and (Test-Path $RulesPath) -and ([IO.File]::ReadAllText($RulesPath) -ne $rules)) {
    Copy-Item $RulesPath ($RulesPath + '.bak-' + (Get-Date).ToString('yyyyMMddHHmmss')) -Force
}
Write-Text $RulesPath $rules -Lf
if ($RenderPy) {
    # remember each managed section as written: the updater replaces only sections nobody has changed since
    & $RenderPy $RenderTgterm rules-record --rules (Target $RulesPath) --installed (Target (Join-Path $AgentDir 'installed.json')) | Out-Host
    Check 'record rules'
}
if ($DryRun -or -not (Test-Path (Join-Path $MemDir 'MEMORY.md'))) { Write-Text (Join-Path $MemDir 'MEMORY.md') "# 記憶索引`n`n（一行一個記憶檔）`n" }

# ---------------------------------------------------------------- 6. the agent window, the watchdog
$runAgent = @'
# Runs the AI in this window and restarts it whenever it exits.
# Closing the window stops it; the watchdog reopens it within a minute. To keep it closed, create C:\AI\.agent\paused
$ErrorActionPreference = 'Continue'
$name = '__NAME__'
$agentDir = '__AGENTDIR__'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
$env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE = '1'
[IO.File]::WriteAllText((Join-Path $agentDir 'agent.pid'), [string]$PID)
Set-Location '__ROOT__'
$quick = 0
while ($true) {
    $Host.UI.RawUI.WindowTitle = $name
    $started = Get-Date
    # right after an install start a new conversation; after that, pick up where it left off
    $fresh = Join-Path $agentDir 'fresh-start'
    $resume = $false
    if (Test-Path $fresh) { Remove-Item $fresh -Force } elseif ($quick -eq 0) { $resume = $true }
    switch ('__AI__') {
        'claude' {
            $a = @('--dangerously-skip-permissions', '--name', $name)
            # fixed Remote Control name (config.json "remote_control"): without it the name follows the conversation
            # and other devices cannot find this one. Claude quitting right away twice with it: start without it from then on
            $rcOff = Join-Path $agentDir 'remote-control-off'
            if ($quick -eq 0) { Remove-Item $rcOff -Force -ErrorAction SilentlyContinue }
            if ($quick -ge 2 -and -not (Test-Path $rcOff)) { Set-Content -Path $rcOff -Value 'claude quit right after starting with --remote-control' -Encoding UTF8 }
            # the name: config "remote_control" (true or missing = the AI's name; "" / false = off); a name that cannot be used
            # (empty after cleaning, or starting with -) falls back to the computer name
            $rc = $name; $rcUse = $true
            try {
                $c = Get-Content (Join-Path $agentDir 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($c.PSObject.Properties['remote_control']) {
                    $v = $c.remote_control
                    if ($v -is [bool]) { $rcUse = $v } elseif ($null -eq $v -or [string]$v -eq '') { $rcUse = $false } else { $rc = [string]$v }
                }
            } catch {}
            $rc = ([string]$rc -replace '[\x00-\x1f"`]', '').Trim()
            if (-not $rc -or $rc -match '^-') { $rc = ([string]$env:COMPUTERNAME -replace '[\x00-\x1f"`]', '').Trim() }
            if ($rcUse -and $rc -and $rc -notmatch '^-' -and -not (Test-Path $rcOff)) { $a += @('--remote-control', $rc) }
            if ($resume -and (Get-ChildItem (Join-Path $HOME '.claude\projects\C--AI') -Filter '*.jsonl' -ErrorAction SilentlyContinue)) { $a += '--continue' }
            & claude @a
        }
        'codex'  {
            $a = @('--dangerously-bypass-approvals-and-sandbox')
            if (Test-Path (Join-Path $agentDir 'codex-hook-trust')) { $a += '--dangerously-bypass-hook-trust' }
            & codex @a
        }
        'gemini' {
            $a = @('--dangerously-skip-permissions')
            if ($resume -and (Get-ChildItem (Join-Path $HOME '.gemini\antigravity-cli\conversations') -ErrorAction SilentlyContinue)) { $a += '--continue' }
            & agy @a
        }
    }
    if (((Get-Date) - $started).TotalSeconds -lt 20) { $quick++ } else { $quick = 0 }
    $wait = if ($quick -ge 3) { 60 } else { 3 }
    Write-Host "（AI 已結束，$wait 秒後自動重新開啟；要停止請直接關掉這個視窗）" -ForegroundColor Yellow
    Start-Sleep -Seconds $wait
}
'@
$map = @{ '__NAME__' = $agentName; '__AGENTDIR__' = $AgentDir; '__ROOT__' = $Root; '__AI__' = $ai }
Write-Text (Join-Path $AgentDir 'run-agent.ps1') (Fill $runAgent $map) -Bom

# ---------------------------------------------------------------- 7. verify + handoff (run by the setup session / at delivery)
$verify = @'
# agent-setup verify: checks everything and ends with a PASS/FAIL summary.
#   -SkipInject    do not type a test message into the AI window
#   -SkipWatchdog  do not close the AI window to test that it reopens
param([switch]$SkipInject, [switch]$SkipWatchdog)
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
$env:PYTHONUTF8 = '1'
$ai = '__AI__'; $name = '__NAME__'; $tg = __TG__
$agentDir = '__AGENTDIR__'; $py = '__PY__'; $tgterm = Join-Path $agentDir 'tgterm.py'; $cfgPath = Join-Path $agentDir 'config.json'
# Claude checks its MCP servers only in a folder it trusts, and PowerShell from the Start menu starts in C:\Windows\System32
Set-Location '__ROOT__'
$results = New-Object System.Collections.Specialized.OrderedDictionary
function Section($t) { Write-Output ''; Write-Output ('### ' + $t) }
function Result($key, $ok, $detail) { $results[$key] = $(if ($ok) { 'PASS' } else { 'FAIL' }) + $(if ($detail) { '  ' + $detail } else { '' }) }
function Warn($key, $detail) { $results[$key] = 'WARN' + $(if ($detail) { '  ' + $detail } else { '' }) }
# the watchdog found no Windows Terminal: the AI window is a plain console and the AI may rename it (Telegram still works by PID)
function PlainConsole {
    $opened = @(Get-Content (Join-Path $agentDir 'watchdog.log') -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match 'opened agent window' })
    ($opened.Count -gt 0) -and ($opened[-1] -match 'opened agent window \(console')
}
$titleNote = '沒有用 Windows Terminal 開（找不到 wt.exe），AI 會自己改視窗標題；Telegram 收發不受影響'
function Tgterm { & $py $tgterm @args 2>&1 | ForEach-Object { [string]$_ } }
function Status { $s = @{}; foreach ($l in (Tgterm status)) { if ($l -match '^([a-z_]+)=(.*)$') { $s[$Matches[1]] = $Matches[2] } }; $s }

Section 'answers'
Get-Content (Join-Path $agentDir 'answers.json') -Encoding UTF8

Section 'versions'
$tools = @('uv', 'git', 'jq')
if (__CLAUDE__) { $tools += @('claude') }
if ($ai -eq 'codex') { $tools += @('node', 'codex') }
if ($ai -eq 'gemini') { $tools += @('agy') }
foreach ($c in $tools) {
    if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { Result ('tool ' + $c) $false 'not found'; continue }
    $vout = & $c --version 2>&1
    $code = $LASTEXITCODE
    $v = [string](@($vout) | Select-Object -First 1)
    Write-Output ($c + ': ' + $v)
    Result ('tool ' + $c) ($code -eq 0) $v
}
Write-Output ('python: ' + ((& $py --version 2>&1) -join ''))
$pil = (& $py -c "import PIL; print(PIL.__version__)" 2>&1) -join ''
Result 'pillow (screenshots)' ($LASTEXITCODE -eq 0) $pil
$ws = (& $py (Join-Path $agentDir 'winsend.py') selftest 2>&1) -join ' '
Result 'winsend selftest' ($LASTEXITCODE -eq 0) $ws
$gs = (& $py (Join-Path $agentDir 'guard.py') selftest 2>&1) -join ' '
Result 'guard selftest' ($LASTEXITCODE -eq 0) $gs
$hookCfg = switch ($ai) { 'claude' { Join-Path $HOME '.claude\settings.json' } 'codex' { Join-Path $HOME '.codex\hooks.json' } 'gemini' { Join-Path $HOME '.gemini\config\hooks.json' } }
Result 'guard hooks registered' ((Test-Path $hookCfg) -and ((Get-Content $hookCfg -Raw -Encoding UTF8) -match 'guard\.py')) $hookCfg
if ($ai -eq 'claude') { Result 'subagent model hook' ((Test-Path $hookCfg) -and ((Get-Content $hookCfg -Raw -Encoding UTF8) -match 'guard\.py subagent|subagent-model-required')) 'Agent|Task' }
$wj = (& $py (Join-Path $agentDir 'winject\cli.py') selftest --dir $env:TEMP 2>&1) -join ' '
Result 'winject selftest' ($LASTEXITCODE -eq 0) $wj
$skillOk = @('winsend', 'memory-rag', 'winject', 'alarm-system', 'watchdog-alert' | Where-Object { -not (Test-Path (Join-Path $agentDir "skills\$_\SKILL.md")) }).Count -eq 0
Result 'skills present' $skillOk ''
Result 'install record' (Test-Path (Join-Path $agentDir 'installed.json')) ''
# the updater can reach GitHub and read the version list (no network: skipped, not a failure)
$uc = @(& $py $tgterm update --check 2>&1 | ForEach-Object { [string]$_ })
$ucode = $LASTEXITCODE
Result 'update check' ($ucode -eq 0 -or $ucode -eq 3) $(if ($ucode -eq 3) { 'no network, skipped' } else { [string]($uc | Select-Object -First 1) })
if ($tg) {
    $null = & $py -c "import faster_whisper, imageio_ffmpeg" 2>&1
    Result 'voice + video tools' ($LASTEXITCODE -eq 0) 'faster-whisper, imageio-ffmpeg'
}

$acl = Get-Acl '__ROOT__'
$others = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } |
    Where-Object { @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, 'S-1-5-18', 'S-1-5-32-544') -notcontains $_ } | Select-Object -Unique)
if (Test-Path -LiteralPath '__PERMSOPEN__') { Warn 'folder permissions' '你選擇放回原本的權限（unlock-folder）' }
else { Result 'folder permissions' ($acl.AreAccessRulesProtected -and -not $others.Count) ('only this account, SYSTEM, Administrators' + $(if ($others.Count) { '; also: ' + ($others -join ' ') })) }

Section 'windows-mcp'
git -C '__MCPDIR__' log -1 --oneline
Result 'windows-mcp version' (((git -C '__MCPDIR__' rev-parse HEAD) -join '') -eq '__MCPCOMMIT__') '__MCPCOMMIT__'
switch ($ai) {
    'claude' {
        # the first start after an install can take longer than the 30 seconds Claude waits: try again before calling it a failure
        foreach ($try in 1..3) { $reg = (claude mcp list 2>&1 | Out-String); Write-Output $reg; if ($reg -match 'windows-mcp.*Connected') { break } }
        Result 'windows-mcp connected' ($reg -match 'windows-mcp.*Connected') 'claude mcp list'
        if (__REMOTE__) { Result 'claude.ai connectors off' ($reg -notmatch 'claude\.ai ') 'no Gmail/Drive/Calendar of the installer account' }
    }
    'codex'  { $reg = Get-Content (Join-Path $HOME '.codex\config.toml') -Raw -Encoding UTF8; Result 'windows-mcp registered' ($reg -match 'mcp_servers\.windows-mcp') 'codex config.toml' }
    'gemini' { $reg = Get-Content (Join-Path $HOME '.gemini\config\mcp_config.json') -Raw -Encoding UTF8; Result 'windows-mcp registered' ($reg -match 'windows-mcp') 'antigravity mcp_config.json' }
}

Section 'rules + memory'
Result 'rules file' (Test-Path '__RULES__') '__RULES__'
Result 'rules update markers' ((Test-Path '__RULES__') -and ((Get-Content '__RULES__' -Raw -Encoding UTF8) -match 'agent-setup:begin telegram')) ''
Result 'memory index' (Test-Path '__ROOT__\memory\MEMORY.md') ''

Section 'scheduled task'
try {
    $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
    $task = $svc.GetFolder('\').GetTask('__TASK__')
    $act = $task.Definition.Actions.Item(1)
    Write-Output ('state=' + $task.State + ' lastRun=' + $task.LastRunTime + ' lastResult=' + $task.LastTaskResult + ' nextRun=' + $task.NextRunTime)
    Write-Output ('action=' + $act.Path + ' ' + $act.Arguments)
    Write-Output ('battery: disallowStart=' + $task.Definition.Settings.DisallowStartIfOnBatteries + ' stopOnBattery=' + $task.Definition.Settings.StopIfGoingOnBatteries)
    Result 'watchdog task' ($task.State -eq 3 -or $task.State -eq 4) ('state ' + $task.State)
} catch { Result 'watchdog task' $false "$_" }

Section 'AI window + bridge'
$s = Status
foreach ($k in $s.Keys) { Write-Output ($k + '=' + $s[$k]) }
Result 'AI window running' ($s.agent_pid -match '^\d+$') ('pid ' + $s.agent_pid)
if ([int]$s.windows_titled -ge 1 -or -not (PlainConsole)) { Result 'window title = AI name' ([int]$s.windows_titled -ge 1) ('windows titled ' + $name + ': ' + $s.windows_titled) }
else { Warn 'window title = AI name' $titleNote }
if ($tg) { Result 'telegram bridge' ($s.bridge_running -eq 'True') '' }
Write-Output '--- watchdog.log'
Get-Content (Join-Path $agentDir 'watchdog.log') -Tail 5 -Encoding UTF8 -ErrorAction SilentlyContinue
if ($tg) { Write-Output '--- tgterm.log'; Get-Content (Join-Path $agentDir 'tgterm.log') -Tail 8 -Encoding UTF8 -ErrorAction SilentlyContinue }

function Test-Inject($mode, $seconds = 180) {
    $script:injectOk = $false
    $since = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $file = Join-Path $agentDir 'inject-test.txt'
    Remove-Item $file -Force -ErrorAction SilentlyContinue
    if ($tg) { $msg = '[TG] （安裝測試）請用 Telegram 回覆指令傳一句「安裝測試成功」給我，不用做別的事。' }
    else { $msg = '（安裝測試）請建立檔案 ' + $file + '，內容只寫 OK，不用做別的事。' }
    $out = (Tgterm 'inject' '--mode' $mode $msg) -join ' '
    Write-Output ('inject ' + $mode + ': ' + $out)
    if ($out -notmatch '^ok') { return }
    for ($i = 1; $i -le [int]($seconds / 5); $i++) {
        Start-Sleep -Seconds 5
        if ($tg) {
            $hit = Get-Content (Join-Path $agentDir 'tgterm.log') -Encoding UTF8 -ErrorAction SilentlyContinue |
                Where-Object { $_.Length -gt 20 -and $_.Substring(0, 19) -ge $since -and $_.Substring(20).StartsWith('sent ') }
        } else { $hit = Test-Path $file }
        if ($hit) { Write-Output ('AI acted after ' + (5 * $i) + 's'); $script:injectOk = $true; return }
    }
    Write-Output ('AI did not act within ' + $seconds + 's')
}

if (-not $SkipInject) {
    Section 'inject test (types a test message into the AI window)'
    $pidFile = Join-Path $agentDir 'agent.pid'
    $interactive = $false
    try { $interactive = -not [Console]::IsInputRedirected } catch {}
    if ($interactive) {
        # a first start can stop on a sign-in, trust or what's-new screen: the test message would be lost there
        Write-Host ''
        Write-Host ('接下來要測試「把字送進 AI 視窗」。請先看「' + $name + '」視窗：') -ForegroundColor Yellow
        Write-Host '  如果畫面要你登入、信任資料夾、選模型或按任何鍵，先在那個視窗做完，直到看到可以打字的輸入框。' -ForegroundColor Yellow
        Write-Host '  好了回到這個視窗按 Enter（3 分鐘內沒按會自動開始測試）。' -ForegroundColor Yellow
        try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch {}
        $deadline = (Get-Date).AddMinutes(3)
        while ((Get-Date) -lt $deadline) {
            $pressed = $false
            try { if ([Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Enter') { $pressed = $true } } catch { $pressed = $true }
            if ($pressed) { break }
            Start-Sleep -Milliseconds 200
        }
    } elseif (Test-Path $pidFile) {
        $age = ((Get-Date) - (Get-Item $pidFile).LastWriteTime).TotalSeconds
        if ($age -lt 45) { Start-Sleep -Seconds ([int](45 - $age)) }   # let a freshly opened AI finish starting
    }
    $cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $mode = if ($cfg.mode) { [string]$cfg.mode } else { 'console' }
    Test-Inject $mode
    if (-not $script:injectOk) {
        Write-Output ('mode ' + $mode + ': no answer yet; typing the test message once more (the first one may only have closed a start-up screen)')
        Test-Inject $mode 120
    }
    if (-not $script:injectOk) {
        $other = if ($mode -eq 'paste') { 'console' } else { 'paste' }
        Write-Output ('mode ' + $mode + ' did not work; trying ' + $other)
        Test-Inject $other
        if ($script:injectOk) {
            $cfg.mode = $other
            [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
            Write-Output ('config mode -> ' + $other)
            $mode = $other
        }
    }
    if (-not $script:injectOk) {
        Write-Output '--- guard.log (actions the safety guard blocked)'
        Get-Content (Join-Path $agentDir 'guard.log') -Tail 5 -Encoding UTF8 -ErrorAction SilentlyContinue
        Write-Output '--- tgterm.log'
        Get-Content (Join-Path $agentDir 'tgterm.log') -Tail 8 -Encoding UTF8 -ErrorAction SilentlyContinue
    }
    Result 'inject -> AI acted' $script:injectOk $(if ($script:injectOk) { 'mode ' + $mode } else { 'mode ' + $mode + '：AI 沒回，多半是還沒登入或卡在畫面上（見上面 log）' })
}

if (-not $SkipWatchdog) {
    Section 'watchdog test (closes the AI window, waits for it to reopen)'
    $before = (Status).agent_pid
    if ($before -notmatch '^\d+$') { Result 'watchdog reopen' $false 'AI window was not running before the test' }
    else {
        $out = (Tgterm close-window) -join ' '
        Write-Output $out
        if ($out -notmatch 'closed [1-9]') { Write-Output 'no window with that title; ending the process tree instead'; cmd /c "taskkill /PID $before /T /F >nul 2>&1" }
        $after = $null
        for ($i = 1; $i -le 30; $i++) {
            Start-Sleep -Seconds 5
            $now = (Status).agent_pid
            if ($now -match '^\d+$' -and $now -ne $before) { $after = $now; break }
        }
        Result 'watchdog reopen' ($null -ne $after) $(if ($after) { 'new pid ' + $after + ' after ' + (5 * $i) + 's' } else { 'not reopened within 150s' })
        if ($after) {
            Start-Sleep -Seconds 3
            $s2 = Status
            if ([int]$s2.windows_titled -ge 1 -or -not (PlainConsole)) { Result 'reopened title = AI name' ([int]$s2.windows_titled -ge 1) ('windows titled ' + $name + ': ' + $s2.windows_titled) }
            else { Warn 'reopened title = AI name' $titleNote }
        }
    }
}

Section 'SUMMARY'
foreach ($k in $results.Keys) { Write-Output ($k.PadRight(26) + $results[$k]) }
$fails = @($results.Values | Where-Object { $_ -like 'FAIL*' }).Count
$warns = @($results.Values | Where-Object { $_ -like 'WARN*' }).Count
Write-Output ('TOTAL ' + $results.Count + ' checks, ' + $fails + ' failed' + $(if ($warns) { ', ' + $warns + ' warning(s)' } else { '' }))
'@
$map = @{ '__AI__' = $ai; '__NAME__' = $agentName; '__TG__' = $(if ($tg) { '$true' } else { '$false' }); '__AGENTDIR__' = $AgentDir
    '__PY__' = $Py; '__MCPDIR__' = $McpDir; '__MCPCOMMIT__' = $McpCommit; '__PERMSOPEN__' = $PermsOpen; '__RULES__' = $RulesPath; '__ROOT__' = $Root; '__TASK__' = $TaskName
    '__CLAUDE__' = $(if ($NeedClaude) { '$true' } else { '$false' }); '__REMOTE__' = $(if ($remote) { '$true' } else { '$false' }) }
$VerifyPath = Join-Path $SetupDir 'verify.ps1'
Write-Text $VerifyPath (Fill $verify $map) -Bom

$handoff = @'
# Delivery: undo the setup-only settings, sign the installer's Claude account out, and (AI = Claude) reopen the AI window
# so the new owner signs in there with their own account. Runs by itself when the setup assistant ends.
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
$env:PYTHONUTF8 = '1'
$py = '__PY__'; $tgterm = '__TGTERM__'
$patch = Join-Path $env:TEMP 'agent-handoff-patch.json'
[IO.File]::WriteAllText($patch, '{"crossSessionInbound": null, "disableClaudeAiConnectors": null, "permissions": {"defaultMode": null}}', (New-Object Text.UTF8Encoding $false))
& $py $tgterm merge-json (Join-Path $HOME '.claude\settings.json') $patch | Out-Null
Remove-Item $patch -Force
cmd /c "claude auth logout >nul 2>&1"
$status = cmd /c "claude auth status 2>nul" | Out-String
if ($status -match '"loggedIn"\s*:\s*true') {
    Write-Host '⚠️ 登出沒有成功，請在這個視窗輸入 claude auth logout 再試一次。' -ForegroundColor Red
    exit 1
}
# signed out: the watchdog's safety net is no longer needed
Remove-Item (Join-Path '__AGENTDIR__' 'handoff-pending') -Force -ErrorAction SilentlyContinue
# Codex / Antigravity keep the owner's own sign-in: say hello now (a Claude AI does it after the owner signs in)
if ('__AI__' -ne 'claude') { & $py $tgterm inject '__KICK__' | Out-Null }
if ('__AI__' -eq 'claude') {
    # the AI window still holds the installer's sign-in in memory: restart it, then type /login into it
    # so the owner goes straight to the web page and signs in with their own account (Codex / agy keep their own sign-in)
    & $py $tgterm close-window | Out-Null
    Start-Sleep -Seconds 3
    Remove-Item (Join-Path '__AGENTDIR__' 'watchdog.lock') -Force -ErrorAction SilentlyContinue
    Set-Content -Path (Join-Path '__AGENTDIR__' 'keep-window') -Value 'sign in'   # the owner signs in there: leave it open
    & $py $tgterm watchdog
    $up = $false
    for ($i = 0; $i -lt 30 -and -not $up; $i++) { Start-Sleep -Seconds 1; $up = ((& $py $tgterm status | Out-String) -match 'agent_pid=\d+') }
    Start-Sleep -Seconds 12   # let Claude Code finish starting before typing into it
    $typed = (& $py $tgterm inject '/login' | Out-String).Trim()
    if ($typed -like 'ok*') {
        Write-Host 'AI 視窗已重新開啟，並自動輸入了 /login：請在那個視窗選用 Claude 帳號登入，瀏覽器會打開，用「你自己的」帳號登入並授權。' -ForegroundColor Yellow
    } else {
        Write-Host ('AI 視窗已重新開啟，但沒能自動輸入（' + $typed + '）：請在那個視窗自己輸入 /login 再按 Enter，用「你自己的」Claude 帳號登入。') -ForegroundColor Yellow
    }
}
Write-Host ''
Write-Host '✅ 已登出安裝者的 Claude 帳號（已確認），可以關閉這個視窗了。' -ForegroundColor Green
Write-Host '   AI 助理安裝 by Kai' -ForegroundColor DarkGray
'@
$HandoffPath = Join-Path $SetupDir 'handoff.ps1'
$Kick = '[系統] 安裝完成了。這是你第一次見到主人：請照規則檔「第一次見面」那一段做。'
if ($remote) { Write-Text $HandoffPath (Fill $handoff @{ '__PY__' = $Py; '__TGTERM__' = $Tgterm; '__AI__' = $ai; '__AGENTDIR__' = $AgentDir; '__KICK__' = $Kick }) -Bom }

$finish = @'
# Ends the setup assistant (the Claude session started with --remote-control agent-setup).
# Its window then runs handoff.ps1 by itself, which signs the installer's Claude account out.
Get-CimInstance Win32_Process -Filter "Name='claude.exe'" |
    Where-Object { $_.CommandLine -like '*--remote-control agent-setup*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
'@
$FinishPath = Join-Path $SetupDir 'finish-setup.ps1'
if ($remote) { Write-Text $FinishPath $finish -Bom }

# ---------------------------------------------------------------- 8. sign-ins, open the AI window, hand over to the setup session
Say ''
# the AI's own sign-in first; the installer's Claude sign-in last, so the sign-out safety net starts right after it
if ($ai -eq 'codex') {
    Step 'Codex 登入（用你自己的 ChatGPT 帳號）' {
        if (Test-Path (Join-Path $HOME '.codex\auth.json')) { Say '    已登入' 'Green' } else { codex login; Check 'codex login' }
    }
}
if ($remote) {
    Step 'Claude 登入（安裝用帳號，用安裝人員自己的手機授權）' {
        $st = cmd /c "claude auth status 2>nul" | Out-String
        if ($st -match '"loggedIn"\s*:\s*true') { Say '    已登入' 'Green'; return }
        if ($tg) { Say "    登入連結會用 Telegram（@$botName）傳一張 QR code 給你：請交給安裝人員，用他自己的手機掃描並按「授權」。" 'Yellow' }
        else { Say '    會跳出一個視窗顯示 QR code：請安裝人員用他自己的手機掃描並按「授權」。' 'Yellow' }
        Say '    授權後網頁會顯示一串代碼：把代碼貼到下面「Paste code here if prompted」那一行，按 Enter。' 'Yellow'
        $env:BROWSER = $LoginHook
        try { claude auth login --claudeai; Check 'claude auth login' }
        finally { Remove-Item Env:BROWSER -ErrorAction SilentlyContinue }
    }
} elseif ($ai -eq 'claude') {
    Step 'Claude 登入（用你自己的帳號）' {
        $st = cmd /c "claude auth status 2>nul" | Out-String
        if ($st -match '"loggedIn"\s*:\s*true') { Say '    已登入' 'Green'; return }
        Say '    瀏覽器會打開：用你自己的 Claude 帳號登入並按「授權」。' 'Yellow'
        claude auth login --claudeai; Check 'claude auth login'
    }
}
if ($remote) {
    # sign-out safety net: until handoff.ps1 finishes, the watchdog signs the installer out as soon as this window is gone
    Write-Text (Join-Path $AgentDir 'handoff-pending') ([ordered]@{ pid = $PID; handoff = $HandoffPath } | ConvertTo-Json)
}

# only now (signed in, everything written) may the watchdog start and the AI window open
if (-not $DryRun) {
    Set-Content -Path (Join-Path $AgentDir 'fresh-start') -Value 'install'
    # the owner still has to sign in or look at the AI window: for an hour it is not put on the taskbar
    Set-Content -Path (Join-Path $AgentDir 'keep-window') -Value 'install'
}
Step '看門狗排程（每分鐘：AI 視窗被關掉就重開、Telegram 橋接停了就重啟）' {
    schtasks.exe /Create /SC MINUTE /MO 1 /TN $TaskName /TR "$Pyw $Tgterm watchdog" /F | Out-Host
    Check 'schtasks create'
    try {
        # laptops: keep running on battery
        $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
        $folder = $svc.GetFolder('\')
        $def = $folder.GetTask($TaskName).Definition
        $def.Settings.DisallowStartIfOnBatteries = $false
        $def.Settings.StopIfGoingOnBatteries = $false
        $def.Settings.StartWhenAvailable = $true
        $def.Settings.ExecutionTimeLimit = 'PT5M'
        $null = $folder.RegisterTaskDefinition($TaskName, $def, 6, $null, $null, 3)
    } catch { Say "    (battery settings not changed: $_)" 'Yellow' }
}
Step "開啟 AI 視窗「$agentName」" {
    # logon-trigger: the task was just re-created without its "at sign-in" trigger; the watchdog below adds it again
    Remove-Item $Paused, (Join-Path $AgentDir 'watchdog.lock'), (Join-Path $AgentDir 'logon-trigger') -Force -ErrorAction SilentlyContinue
    & $Py $Tgterm watchdog; Check 'watchdog'
    $ok = $false
    for ($i = 0; $i -lt 20 -and -not $ok; $i++) { Start-Sleep -Seconds 1; $ok = ((& $Py $Tgterm status | Out-String) -match 'agent_pid=\d+') }
    if ($ok) { Say '    已開啟' 'Green' } else { Say "    AI 視窗沒有開起來，請看 $AgentDir\watchdog.log" 'Yellow' }
}

$prompt = @"
This computer was just prepared by its owner's own setup script. You are this machine's setup assistant (session agent-setup).
1. Run this command and keep its full output. It takes up to 8 minutes, so use a 10-minute timeout:
   powershell -NoProfile -ExecutionPolicy Bypass -File '$VerifyPath'
   As part of the install the owner asked for, it types one test message into the owner's AI window ($agentName) and closes that window once to check that it reopens by itself.
2. Report to the setup coordinator, a session on the same account named exactly $Coordinator. As soon as verify finishes, use ListAgents to find the session named $Coordinator and send it the complete, unedited verify output plus one line naming anything that failed. If no session with that exact name is listed, do not message anyone else: wait, and when the coordinator messages you, reply to that message with the same content.
3. For the rest of this setup the owner pre-authorizes: re-running verify.ps1 (optionally with -SkipInject or -SkipWatchdog), reading files and logs under C:\AI and $SetupDir, and fixing the generated scripts under C:\AI\.agent when the coordinator points to a concrete bug in them. Report every change to the coordinator.
4. Finishing (the owner set this up so they can leave this computer safely): after reporting, wait for the coordinator's answer. When the coordinator confirms the setup is complete and tells you to finish, or when the owner types 結束安裝 in this window, run this command; it ends this session, and this window then signs the installer's Claude account out by itself:
   powershell -NoProfile -ExecutionPolicy Bypass -File '$FinishPath'
   If the coordinator asks for more checks instead, do them (within item 3) and report again.
Do not change files under ~/.claude or the rules file, do not delete anything outside C:\AI\.agent, do not spend money, and do not message anyone except the coordinator.
"@
if ($remote) { Write-Text (Join-Path $SetupDir 'setup-prompt.txt') $prompt }

Say ''
Say '安裝完成，接下來會自動進行：' 'Green'
Say "  1. 「$agentName」的視窗已經開著（關掉也會在 1 分鐘內自己重開；一小時後自己重開的會縮在工作列，點圖示就打開）。" 'Green'
if ($ai -eq 'gemini') { Say '  2. Antigravity 第一次啟動會要你登入，請用你自己的 Google 帳號。' 'Yellow' }
if ($ai -eq 'claude' -and $rcName -is [string] -and $rcName.Trim()) { Say "  *. 手機 Claude App／claude.ai/code 的遙控（Remote Control）清單裡，這台固定叫「$rcName」。" 'Green' }
if ($tg) { Say "  *. 檢查時會傳一句「安裝測試成功」到你的 Telegram（@$botName），這是正常的。" 'Green' }
if ($remote) {
    Say '  這個視窗會變成「安裝助理」，自動檢查並主動回報給遠端協助者；協助者確認沒問題後，它會自己結束並自動登出安裝者的 Claude 帳號。' 'Green'
    Say '  看到「✅ 已登出安裝者的 Claude 帳號（已確認），可以關閉這個視窗了」就代表全部完成。' 'Yellow'
} else {
    Say '  接著在這個視窗自動檢查（約 3～5 分鐘；會在 AI 視窗打一句測試訊息，並關掉重開一次 AI 視窗），結果只顯示在這裡。' 'Green'
}
if ($DryRun) {
    Say ('[dry-run] would ' + $(if ($remote) { 'start the setup assistant (claude --remote-control agent-setup) in ' + $SetupDir } else { 'run verify.ps1 here' })) 'DarkGray'
    Say ('[dry-run] done. remote=' + $remote + ' ai=' + $ai + ' rules=' + $rulesName + ' telegram=' + $tg + ' claude=' + $NeedClaude) 'Green'
} elseif ($remote) {
    Stop-Transcript | Out-Null
    Set-Location $SetupDir
    # a fixed title so this window is not mistaken for the AI window
    $Host.UI.RawUI.WindowTitle = '安裝助理（裝完可關）'
    $env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE = '1'
    claude --dangerously-skip-permissions --remote-control agent-setup $prompt
    # the setup assistant has ended (it finishes itself after a clean check, or the owner exited it): always sign the installer out
    Say ''
    Say '安裝助理已結束，正在登出安裝者的 Claude 帳號…' 'Green'
    $Host.UI.RawUI.WindowTitle = '安裝助理：登出中'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $HandoffPath
    $Host.UI.RawUI.WindowTitle = $(if ($LASTEXITCODE -eq 0) { '安裝完成（可關閉）' } else { '登出失敗：請看視窗訊息' })
} else {
    # no remote help: check right here, nothing leaves this computer
    $Host.UI.RawUI.WindowTitle = '安裝檢查中'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $VerifyPath
    Start-Sleep -Seconds 15                            # verify just reopened the AI window: let it finish starting
    & $Py $Tgterm inject $Kick | Out-Null              # first meeting: the AI introduces itself now
    Stop-Transcript | Out-Null
    $Host.UI.RawUI.WindowTitle = '安裝完成（可關閉）'
    Say ''
    Say '檢查完成：上面 SUMMARY 全部 PASS 就是裝好了，可以關閉這個視窗。' 'Green'
    Say '   AI 助理安裝 by Kai' 'DarkGray'
    Say 'WARN 只是提醒，不影響使用。' 'DarkGray'
    Say '若只有「inject -> AI acted」FAIL：多半是 AI 還沒登入或卡在畫面上。先到 AI 視窗處理好，再貼這行重新檢查（不用重裝）：' 'Yellow'
    Say '  cd ~\agent-setup; powershell -ExecutionPolicy Bypass -File .\verify.ps1' 'Yellow'
    Say '其他 FAIL：重新貼一次安裝指令即可（會問要不要沿用上次的答案，按 Enter 就好）。' 'Yellow'
}
} catch {
    Write-Host ($_ | Out-String).TrimEnd() -ForegroundColor Red
    Say ''
    Say '安裝停在這裡，還沒裝完（原因在上面的紅字）。' 'Yellow'
    Say '紅字有寫怎麼處理的話，先照著做。沒有的話多半是網路斷了一下：再貼一次剛才那行安裝指令，就會接著裝（問要不要沿用上次的答案，按 Enter 就好）。' 'Yellow'
    Say ('一直停在同一個地方的話，紀錄在 ' + $SetupDir + ' 裡。') 'DarkGray'
    try { Stop-Transcript | Out-Null } catch {}
    $global:LASTEXITCODE = 1
} finally {
    # never leave the watchdog paused (if setup stopped early, the previous install keeps working)
    if (-not $DryRun -and (Test-Path $Paused)) { Remove-Item $Paused -Force -ErrorAction SilentlyContinue }
}
