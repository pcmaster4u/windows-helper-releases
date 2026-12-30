<# : batch portion
@echo off
setlocal
chcp 65001 >nul
set "SD_SELF=%~f0"
rem всегда 64-битный PowerShell (из 32-битного процесса нет модулей LocalAccounts / SMB)
set "SD_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "SD_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%SD_PS%" -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:SD_SELF,[Text.Encoding]::UTF8); Invoke-Expression $s"
exit /b %errorlevel%
#>
# =====================================================================
#  Share-Drive.cmd — открыть общий доступ (SMB) к диску или папке
#  Запускается двойным щелчком. Сам запросит права администратора.
# =====================================================================

$ErrorActionPreference = 'Stop'
$MARK    = 'ShareDrive-script'                       # метка шар, созданных этим скриптом
$FW_RULE = 'ShareDrive - SMB-In (TCP 445)'           # имя правила брандмауэра

# ---------- Шрифт консоли ----------
# На Windows с другим языком системы консоль часто открывается растровым шрифтом без кириллицы —
# тогда русский текст выглядит как "????". Переключаем окно на TrueType-шрифт с кириллицей.
try {
    if (-not ('SDConFont' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class SDConFont {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CFI { public uint cbSize; public uint nFont; public short X; public short Y; public int FontFamily; public int FontWeight;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FaceName; }
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool GetCurrentConsoleFontEx(IntPtr h, bool max, ref CFI f);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool SetCurrentConsoleFontEx(IntPtr h, bool max, ref CFI f);
    public static string Get() {
        CFI f = new CFI(); f.cbSize = (uint)Marshal.SizeOf(typeof(CFI));
        return GetCurrentConsoleFontEx(GetStdHandle(-11), false, ref f) ? f.FaceName : null;
    }
    public static string Set(string face, short size) {
        IntPtr h = GetStdHandle(-11);
        CFI f = new CFI(); f.cbSize = (uint)Marshal.SizeOf(typeof(CFI));
        if (!GetCurrentConsoleFontEx(h, false, ref f)) return null;
        f.FaceName = face; f.nFont = 0; f.X = 0; f.Y = size; f.FontFamily = 54; f.FontWeight = 400;
        SetCurrentConsoleFontEx(h, false, ref f);
        return Get();
    }
}
"@
    }
    $cur = [SDConFont]::Get()
    if ($cur -and $cur -notin 'Courier New', 'Lucida Console', 'Consolas', 'Cascadia Mono', 'Cascadia Code') {
        foreach ($face in 'Courier New', 'Lucida Console', 'Consolas') { if ([SDConFont]::Set($face, 16) -eq $face) { break } }
    }
} catch { }

function Info($m) { Write-Host $m -ForegroundColor Cyan }
function Ok($m)   { Write-Host "[OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "[!] $m" -ForegroundColor Yellow }
function Err($m)  { Write-Host "[ОШИБКА] $m" -ForegroundColor Red }
function Pause-Exit([int]$code = 0) {
    Write-Host ""
    Read-Host "Нажмите Enter, чтобы закрыть окно" | Out-Null
    exit $code
}
function Ask-Choice([string]$prompt, [string[]]$options) {
    while ($true) {
        Write-Host ""
        Write-Host $prompt -ForegroundColor White
        for ($i = 0; $i -lt $options.Count; $i++) { Write-Host ("  {0}) {1}" -f ($i + 1), $options[$i]) }
        $a = Read-Host "Ваш выбор (цифра)"
        $n = 0
        if ([int]::TryParse($a.Trim(), [ref]$n) -and $n -ge 1 -and $n -le $options.Count) { return $n }
        Warn "Введите число от 1 до $($options.Count)."
    }
}

function Read-NewPassword {
    while ($true) {
        $a = Read-Host "Пароль (символы не отображаются)" -AsSecureString
        $b = Read-Host "Повторите пароль" -AsSecureString
        $pa = (New-Object System.Management.Automation.PSCredential('x', $a)).GetNetworkCredential().Password
        $pb = (New-Object System.Management.Automation.PSCredential('x', $b)).GetNetworkCredential().Password
        if (-not $pa)      { Warn "Пустой пароль не годится — именно из-за него Windows не пускает по сети."; continue }
        if ($pa -cne $pb)  { Warn "Пароли не совпадают, ещё раз."; continue }
        return $a
    }
}

# Проверка «есть ли у локальной учётки пароль»: пробуем сетевой вход с ПУСТЫМ паролем.
#   1326 = неверный пароль  -> пароль ЕСТЬ
#   1327 / 0 = вход с пустым паролем (запрещён/разрешён) -> пароля НЕТ
# Побочный эффект: одна неудачная попытка входа в журнале безопасности.
$sdLogonSrc = @"
using System; using System.Runtime.InteropServices;
public static class SDLogon {
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool LogonUser(string u, string d, string p, int type, int prov, out IntPtr tok);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    public static int TryBlank(string user) {
        IntPtr t;
        if (LogonUser(user, ".", "", 3, 0, out t)) { CloseHandle(t); return 0; }
        return Marshal.GetLastWin32Error();
    }
    public static bool TryPwd(string user, string pwd) {
        IntPtr t;
        if (LogonUser(user, ".", pwd, 3, 0, out t)) { CloseHandle(t); return true; }
        return false;
    }
}
"@
# Пароль учётки, записанный этим скриптом раньше в «Подключение_*.txt» (ищем рядом со скриптом),
# и только если он подходит сейчас. Нужен, чтобы НЕ менять пароль: иначе уже подключённые ПК отвалятся.
function Find-SavedPassword([string]$userName) {
    if (-not ('SDLogon' -as [type])) { Add-Type -TypeDefinition $sdLogonSrc }
    $dir = Split-Path -Parent $env:SD_SELF
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter 'Подключение_*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
        $t = Get-Content -LiteralPath $f.FullName -Encoding UTF8 -ErrorAction SilentlyContinue
        $u  = ($t | Where-Object { $_ -match '^Логин\s*:\s*(\S+)' } | ForEach-Object { $Matches[1] } | Select-Object -First 1)
        $pw = ($t | Where-Object { $_ -match '^Пароль\s*:\s*(\S+)\s*$' } | ForEach-Object { $Matches[1] } | Select-Object -First 1)
        if ($u -ieq $userName -and $pw -and [SDLogon]::TryPwd($userName, $pw)) { return $pw }
    }
    return $null
}
# ---------- Локальные пользователи без модуля LocalAccounts ----------
# Get-LocalUser / New-LocalUser есть не везде (32-битный PowerShell, урезанные сборки) — тогда список берём через WMI,
# а создание / пароль / включение всегда делаем через ADSI (WinNT://), он есть в любой Windows.
$script:HasLA = $false
try { Import-Module Microsoft.PowerShell.LocalAccounts -ErrorAction Stop; $script:HasLA = [bool](Get-Command Get-LocalUser -ErrorAction SilentlyContinue) } catch { }
function Get-LU([string]$name) {
    # Name, Enabled, PrincipalSource ('MicrosoftAccount' или $null)
    if ($script:HasLA) {
        $u = if ($name) { Get-LocalUser -Name $name -ErrorAction SilentlyContinue } else { Get-LocalUser }
        $u | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Enabled = $_.Enabled; PrincipalSource = "$($_.PrincipalSource)" } }
    } else {
        $f = "LocalAccount=True" + $(if ($name) { " AND Name='$($name -replace "'", "''")'" })
        Get-CimInstance Win32_UserAccount -Filter $f -ErrorAction SilentlyContinue |
            ForEach-Object { [pscustomobject]@{ Name = $_.Name; Enabled = -not $_.Disabled; PrincipalSource = $null } }
    }
}
function Set-LU([string]$name, [string]$plain, [switch]$Create) {
    # создать / задать пароль ($plain пустой — не менять), включить, «пароль не истекает», в группу «Пользователи»
    $pc = [ADSI]"WinNT://$env:COMPUTERNAME,computer"
    # [void] везде: методы ADSI возвращают пустые значения, иначе они попадут в вывод вызывающей функции
    if ($Create) { $u = $pc.Create('User', $name); [void]$u.SetPassword($plain); [void]$u.Put('Description', 'Network share access (ShareDrive)'); [void]$u.SetInfo() }
    else         { $u = [ADSI]"WinNT://$env:COMPUTERNAME/$name,user"; if ($plain) { [void]$u.SetPassword($plain) } }
    $fl = [int]$u.Get('UserFlags')
    [void]$u.Put('UserFlags', (($fl -bor 0x10000) -band (-bnot 0x2)))      # 0x10000 пароль не истекает, 0x2 отключена
    [void]$u.SetInfo()
    try {
        $g = ((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-545')).Translate([Security.Principal.NTAccount]).Value -split '\\')[-1]
        [void]([ADSI]"WinNT://$env:COMPUTERNAME/$g,group").Add("WinNT://$env:COMPUTERNAME/$name,user")
    } catch { }   # уже в группе
}
function Get-LocalAccounts {
    if (-not ('SDLogon' -as [type])) { Add-Type -TypeDefinition $sdLogonSrc }
    Get-LU | Where-Object { $_.Enabled } | ForEach-Object {
        $ms = ($_.PrincipalSource -eq 'MicrosoftAccount')
        $st = if ($ms) { 'MS' } else {
            switch ([SDLogon]::TryBlank($_.Name)) { 0 { 'NoPwd' } 1327 { 'NoPwd' } 1326 { 'Pwd' } default { 'Unknown' } }
        }
        [pscustomobject]@{ Name = $_.Name; Status = $st }
    }
}
function Invoke-NewShareUser {
    # из вывода New-ShareUser берём только итог «ПК\имя» (защита от случайного лишнего вывода внутри)
    @(New-ShareUser) | Where-Object { $_ -is [string] -and $_ -match '^[^\\\s]+\\[^\\\s]+$' } | Select-Object -Last 1
}
function New-SharePassword {
    # простой для диктовки пароль, но проходит политику сложности: Share-4827
    'Share-' + (Get-Random -Minimum 1000 -Maximum 10000)
}
function New-ShareUser {
    if (-not ('SDLogon' -as [type])) { Add-Type -TypeDefinition $sdLogonSrc }
    $reuse = $false; $keep = $false; $plain = $null
    while ($true) {
        $n = (Read-Host "Имя учётной записи для сети (латиница) [Enter = smbuser]").Trim()
        if (-not $n) { $n = 'smbuser' }
        if ($n -notmatch '^[A-Za-z0-9._-]{1,20}$') { Warn "Только латиница, цифры, . _ - ; до 20 символов."; continue }
        if (Get-LU $n) {
            $reuse = $true
            $plain = Find-SavedPassword $n
            if ($plain) { Ok "Учётная запись '$n' уже есть, её пароль найден в сохранённом файле — пароль не меняю."; $keep = $true; break }
            Warn "Учётная запись '$n' уже есть. Если другие компьютеры подключены под ней — смена пароля их отключит."
            $c = Ask-Choice "Что делать?" @("Ввести её текущий пароль (ничего не сломается)", "Задать новый пароль (другие ПК под '$n' придётся переподключить)", "Ввести другое имя")
            if ($c -eq 3) { $reuse = $false; continue }
            if ($c -eq 1) {
                $s1 = Read-Host "Текущий пароль '$n'" -AsSecureString
                $t1 = (New-Object System.Management.Automation.PSCredential('x', $s1)).GetNetworkCredential().Password
                if ([SDLogon]::TryPwd($n, $t1)) { $plain = $t1; $keep = $true; Ok "Пароль верный."; break }
                Warn "Пароль не подходит."; $reuse = $false; continue
            }
        }
        break
    }
    if (-not $keep) {
        if ((Ask-Choice "Пароль для '$n':" @("Сгенерировать простой (вида Share-4827) (рекомендуется)", "Ввести самому")) -eq 1) {
            $plain = New-SharePassword
        } else {
            $sec = Read-NewPassword
            $plain = (New-Object System.Management.Automation.PSCredential('x', $sec)).GetNetworkCredential().Password
        }
    }
    try {
        if ($keep)      { $null = Set-LU $n $null }
        elseif ($reuse) { $null = Set-LU $n $plain }
        else            { $null = Set-LU $n $plain -Create }
    } catch {
        $m = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        Warn "Не удалось $(if ($reuse) {'сменить пароль'} else {'создать учётную запись'}): $m"
        Warn "Чаще всего — пароль не проходит политику сложности (длина, цифры, заглавные)."
        return $null
    }
    $script:sharePass = $plain
    $script:shareUserCreated = $true
    Ok "Учётная запись '$n' $(if ($keep) {'используется'} elseif ($reuse) {'обновлена'} else {'создана'}) (обычный пользователь, НЕ администратор). Пароль: $plain"
    # учётка нужна только для сети — прячем с экрана входа Windows
    $k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\SpecialAccounts\UserList'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    New-ItemProperty -Path $k -Name $n -PropertyType DWord -Value 0 -Force | Out-Null
    return "$env:COMPUTERNAME\$n"
}

# ---------- 1. Права администратора ----------
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Info "Нужны права администратора — сейчас Windows спросит разрешение..."
    try { Start-Process -FilePath $env:SD_SELF -Verb RunAs }
    catch { Err "Права администратора не получены. Без них открыть общий доступ нельзя."; Pause-Exit 1 }
    exit 0
}

Write-Host "=============================================" -ForegroundColor White
Write-Host "   Общий доступ к диску / папке (SMB)" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor White

# ---------- Удаление шары ----------
function Remove-ScriptShare {
    $mine = @(Get-SmbShare | Where-Object { $_.Description -eq $MARK })
    if ($mine.Count -eq 0) {
        Warn "Шар, созданных этим скриптом, нет."
    } else {
        $opts = @($mine | ForEach-Object { "{0}  ->  {1}" -f $_.Name, $_.Path }) + "Отмена"
        $n = Ask-Choice "Какой общий ресурс убрать?" $opts
        if ($n -eq $opts.Count) { return }
        $s = $mine[$n - 1]
        Remove-SmbShare -Name $s.Name -Force
        Ok "Общий доступ '$($s.Name)' убран (сами файлы не тронуты)."
    }
    if (@(Get-SmbShare | Where-Object { $_.Description -eq $MARK }).Count -eq 0) {
        if (Get-NetFirewallRule -DisplayName $FW_RULE -ErrorAction SilentlyContinue) {
            Remove-NetFirewallRule -DisplayName $FW_RULE
            Ok "Правило брандмауэра '$FW_RULE' удалено."
        }
    }
}

$mode = Ask-Choice "Что сделать?" @("Открыть общий доступ к диску/папке", "Убрать общий доступ (созданный этим скриптом)", "Выход")
if ($mode -eq 3) { exit 0 }
if ($mode -eq 2) { try { Remove-ScriptShare } catch { Err $_.Exception.Message }; Pause-Exit 0 }

try {
    # ---------- 1а. Выбор диска / папки ----------
    Write-Host ""
    Info "Диски на этом компьютере:"
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=2 OR DriveType=3" | ForEach-Object {
        $sz = if ($_.Size) { "{0:N0} ГБ, свободно {1:N0} ГБ" -f ($_.Size / 1GB), ($_.FreeSpace / 1GB) } else { "" }
        Write-Host ("  {0}  {1,-20} {2}  {3}" -f $_.DeviceID, $_.VolumeName, $_.FileSystem, $sz)
    }
    $sysRoot = ($env:SystemDrive.TrimEnd('\') + '\').ToUpper()
    while ($true) {
        $p = (Read-Host "`nВведите букву диска (например D) или полный путь к папке").Trim().Trim('"')
        if ($p -match '^[A-Za-z]:?\\?$') { $p = $p.Substring(0, 1).ToUpper() + ':\' }
        if (-not $p -or -not (Test-Path -LiteralPath $p -PathType Container)) { Warn "Такого диска/папки нет. Попробуйте ещё раз."; continue }
        $p = (Get-Item -LiteralPath $p).FullName
        break
    }
    $isRoot = ($p -match '^[A-Za-z]:\\$')

    # Уже открыт в сети? Тогда ничего не пересоздаём и не настраиваем заново — только добавляем пользователя.
    # Существующие права остаются, уже подключённые компьютеры продолжают работать.
    $existShare = Get-SmbShare -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $p -and -not $_.Special } | Select-Object -First 1
    $pcName = $env:COMPUTERNAME; $renamePending = $false; $isWork = $false
    $cs = Get-CimInstance Win32_ComputerSystem
    if ($existShare) {
        $name = $existShare.Name
        $who = @(Get-SmbShareAccess -Name $name -ErrorAction SilentlyContinue | ForEach-Object { "$($_.AccountName) ($($_.AccessRight))" }) -join ', '
        Write-Host ""
        Ok "'$p' УЖЕ открыт в сети: \\$pcName\$name   доступ: $who"
        Info "Сеть, брандмауэр и имя ПК уже настроены — перехожу к пользователю для сети. Текущий доступ не меняется."
    }

    if (-not $existShare) {
    # ---------- 2. Тип сети ----------
    $net = Ask-Choice "В какой сети этот компьютер?" @(
        "Домашняя сеть (рабочая группа, без домена)",
        "Рабочая / корпоративная сеть")
    $isWork = ($net -eq 2)
    if ($isWork) {
        Warn "В корпоративной сети групповые политики могут запрещать общий доступ или локальные правила"
        Warn "брандмауэра. Делайте это с согласия IT-отдела. Скрипт проверит и предупредит, если что-то заблокировано."
    }

    # ---------- 2а. Имя компьютера (не меняем — смена требует перезагрузки; подключаемся по IP) ----------
    Write-Host ""
    Info "Имя этого компьютера в сети: $pcName"

    }   # конец: шаги 2 и 2а только для нового ресурса

    # ---------- 4. Имя шары (автоматически: Disk_D или имя папки) ----------
    if (-not $existShare) {
    # Ресурс с таким именем на ту же папку — пересоздаём; на другую папку — берём Disk_D_2, Disk_D_3...
    $def = if ($isRoot) { "Disk_" + $p.Substring(0, 1) } else { ((Split-Path $p -Leaf) -replace '[^\w\-\.]', '_') }
    if ($def.Length -gt 70) { $def = $def.Substring(0, 70) }
    $name = $def; $k = 1
    while (($exist = Get-SmbShare -Name $name -ErrorAction SilentlyContinue) -and $exist.Path -ne $p) { $k++; $name = "${def}_$k" }
    Info "Сетевое имя ресурса: $name"
    }

    # ---------- 5. Учётная запись ----------
    $console = (Get-CimInstance Win32_ComputerSystem).UserName      # кто сидит за компьютером (даже если права админа от другой учётки)
    if (-not $console) { $console = "$env:USERDOMAIN\$env:USERNAME" }
    $consoleDom, $consoleUser = $console.Split('\', 2)
    $acct = $null
    if (-not $isWork) {
        # домашняя сеть: всегда отдельный пользователь для сети — пароль владельца не нужен (ПИН по сети не подходит)
        $script:sharePass = $null; $script:shareUserCreated = $false
        Write-Host ""
        Info "Создаю отдельного пользователя для сети (по сети без пароля войти нельзя, ПИН не подходит)."
        while (-not $acct) { $acct = Invoke-NewShareUser }
    } else {
        while (-not $acct) {
            Write-Host ""
            Info "Проверяю учётные записи этого компьютера (нужен пароль, без него вход по сети невозможен)..."
            $accts = @(Get-LocalAccounts)
            foreach ($a in $accts) {
                $label = switch ($a.Status) {
                    'Pwd'     { 'есть пароль' }
                    'MS'      { 'учётная запись Microsoft (пароль есть)' }
                    'NoPwd'   { 'НЕТ ПАРОЛЯ' }
                    default   { 'не удалось проверить' }
                }
                $col = if ($a.Status -eq 'NoPwd') { 'Yellow' } else { 'Gray' }
                Write-Host ("  {0,-22} {1}{2}" -f $a.Name, $label, $(if ($a.Name -ieq $consoleUser -and $consoleDom -ieq $env:COMPUTERNAME) { '   <- вы' } else { '' })) -ForegroundColor $col
            }
            $usable = @($accts | Where-Object { $_.Status -in 'Pwd', 'MS', 'Unknown' })
            $consoleLocal = ($consoleDom -ieq $env:COMPUTERNAME)
            $consoleNoPwd = $consoleLocal -and @($accts | Where-Object { $_.Name -ieq $consoleUser -and $_.Status -eq 'NoPwd' }).Count -gt 0

            if (-not ($usable | Where-Object { $_.Status -ne 'Unknown' })) {
                Warn "На компьютере нет ни одной учётной записи с паролем — подключиться по сети будет невозможно."
            }
            # отдельная учётка для сети — всегда первой: не нужно знать пароль владельца (ПИН по сети не подходит)
            $script:sharePass = $null; $script:shareUserCreated = $false
            $opts = @("Создать отдельного пользователя для сети — пароль будет известен и записан в файл (рекомендуется)"); $acts = @('new')
            if (-not $consoleLocal) { $opts += "Текущему пользователю: $console"; $acts += "acct:$console" }
            foreach ($u in $usable) {
                $t = "Дать доступ: $($u.Name)"; if ($u.Status -eq 'Unknown') { $t += " (пароль не проверен)" }
                $opts += $t; $acts += "acct:$env:COMPUTERNAME\$($u.Name)"
            }
            $opts += "Другая учётная запись (ввести имя, например доменная DOMAIN\user)"; $acts += 'other'

            $act = $acts[(Ask-Choice "Кому дать доступ по сети?" $opts) - 1]
            $cand = $null
            switch -Wildcard ($act) {
                'new'    { $cand = Invoke-NewShareUser }
                'other'  { $cand = (Read-Host "Имя пользователя (локальный: user, доменный: DOMAIN\user)").Trim() }
                'acct:*' { $cand = $act.Substring(5) }
            }
            if (-not $cand) { continue }
            if ($cand -notmatch '\\') { $cand = "$env:COMPUTERNAME\$cand" }
            try {
                $null = (New-Object Security.Principal.NTAccount($cand)).Translate([Security.Principal.SecurityIdentifier])
                $acct = $cand
            } catch { Warn "Учётная запись '$cand' не найдена." }
        }
    }

    # подсказка, каким логином подключаться с другого компьютера
    $loginHint = $acct
    $acctDom, $acctUser = $acct.Split('\', 2)
    if ($acctDom -ieq $env:COMPUTERNAME) {
        try {
            $lu = Get-LU $acctUser
            if (-not $lu) { throw "нет такой локальной учётки" }
            if ($lu.PrincipalSource -eq 'MicrosoftAccount') {
                $email = $null
                if ($acct -ieq "$env:USERDOMAIN\$env:USERNAME") {
                    $k = Get-ChildItem 'HKCU:\Software\Microsoft\IdentityCRL\UserExtendedProperties' -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($k) { $email = $k.PSChildName }
                }
                if (-not $email) { $email = "<ваш e-mail учётной записи Microsoft>" }
                $loginHint = "$email   (пароль — от учётной записи Microsoft, НЕ ПИН-код)"
                Warn "Это учётная запись Microsoft. С другого компьютера вводите e-mail и пароль Microsoft, а не ПИН."
            } else {
                $loginHint = "$acctUser   (пароль этой учётной записи Windows)"
            }
        } catch { }
    } elseif ($acctDom -ieq 'AzureAD') {
        Warn "Учётная запись Entra ID (AzureAD): подключение по сети к такому компьютеру часто не работает без настроек IT."
    }

    # ---------- 6. Права ----------
    $rw = $true     # всегда чтение и запись

    # ---------- 6а. Права NTFS для выбранной учётки ----------
    # Системный диск целиком: права выдаём не на C:\, а на каждую НЕсистемную папку в корне
    # (туда обычно ставят программы учёта и их базы).
    # Windows, Program Files, ProgramData, Users и скрытые/системные папки не трогаем.
    $ntfsTargets = @()
    $fs = $null
    try { $fs = (Get-Volume -DriveLetter $p.Substring(0, 1) -ErrorAction Stop).FileSystem } catch { }
    if ($fs -eq 'NTFS' -and $acct -ine $console) {
        $pu = $p.TrimEnd('\').ToUpper() + '\'
        $sysDirs = @($env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, (Split-Path $env:PUBLIC -Parent)) |
            Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\').ToUpper() + '\' }
        if ($pu -eq $sysRoot) {
            $ntfsTargets = @(Get-ChildItem -LiteralPath $p -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
                -not ($_.Attributes -band [IO.FileAttributes]'Hidden, System, ReparsePoint') -and
                $sysDirs -notcontains ($_.FullName.ToUpper() + '\') -and
                $_.Name -notmatch '^(\$|Windows\.old$|PerfLogs$|Recovery$|OneDriveTemp$|MSOCache$|Boot$|inetpub$)'
            } | ForEach-Object FullName)
        } elseif (-not ($pu.StartsWith($sysDirs[0]) -or $sysDirs -contains $pu)) {
            $ntfsTargets = @($p)           # обычная папка (в т.ч. подпапка Program Files, напр. программа бухгалтерии)
        }
        # права NTFS (полный доступ) выдаются всегда, без вопроса
    }

    # ---------- 7. Брандмауэр: откуда пускать ----------
    $remote = 'LocalSubnet'
    if ($isWork) {
        if ((Ask-Choice "Откуда разрешить подключения?" @(
            "Только из моей подсети (безопаснее; подходит, если оба ПК в одном сегменте сети)",
            "Из любой сети предприятия (если второй ПК в другой подсети / VLAN)")) -eq 2) { $remote = 'Any' }
    }

    # ---------- 7а. Постоянный IP-адрес ----------
    $ipPlan = 'none'          # none | static
    $nic = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
           Sort-Object { ($_.IPv4DefaultGateway | Select-Object -First 1).RouteMetric + $_.NetIPv4Interface.InterfaceMetric } | Select-Object -First 1
    if ($nic) {
        $ifIdx  = $nic.InterfaceIndex
        $curIp  = ($nic.IPv4Address | Select-Object -First 1).IPAddress
        $prefix = ($nic.IPv4Address | Select-Object -First 1).PrefixLength
        $gw     = ($nic.IPv4DefaultGateway | Select-Object -First 1).NextHop
        $dnsSrv = @((Get-DnsClientServerAddress -InterfaceIndex $ifIdx -AddressFamily IPv4).ServerAddresses)
        if (-not $dnsSrv.Count) { $dnsSrv = @($gw) }
        $mac    = $nic.NetAdapter.MacAddress
        $isWifi = ("$($nic.NetAdapter.PhysicalMediaType) $($nic.NetAdapter.InterfaceDescription)" -match '802\.11|Wi-?Fi|Wireless|WLAN')
        $isDhcp = ((Get-NetIPInterface -InterfaceIndex $ifIdx -AddressFamily IPv4).Dhcp -eq 'Enabled')
        Write-Host ""
        Info ("Сетевой адаптер: {0} ({1}), IP {2}/{3}, шлюз {4}, MAC {5}" -f $nic.InterfaceAlias, $(if ($isWifi) {'Wi-Fi'} else {'кабель'}), $curIp, $prefix, $gw, $mac)
        if (-not $isDhcp) {
            Ok "IP-адрес уже задан вручную (статический) — менять ничего не нужно."
        } elseif ($isWork -or $cs.PartOfDomain) {
            # в корпоративной сети адреса раздаёт IT — сами не закрепляем, чтобы не занять чужой
            Warn "IP получен автоматически (DHCP) и может смениться. Корпоративная сеть: закрепить адрес — через IT-отдел."
        } else {
            # домашняя сеть: закрепляем текущий адрес автоматически (выполняется после «Выполнить?»)
            $newIp = $curIp; $ipPlan = 'static'
            Info "IP $curIp получен автоматически и может смениться — закреплю его как постоянный (статический)."
            if ($isWifi) { Warn "Это Wi-Fi: постоянный адрес действует в ЛЮБОЙ сети Wi-Fi — если ноутбук уносят в другое место, там не будет интернета." }
        }
    }

    if (-not $existShare) {   # шаги «Итог» и 8–10 только для нового ресурса
    # ---------- Итог перед выполнением ----------
    Write-Host ""
    Info "Будет сделано:"
    Write-Host "  Папка/диск : $p"
    Write-Host "  Имя в сети : \\$pcName\$name$(if ($renamePending) {'   (новое имя — после перезагрузки)'})"
    if ($ntfsTargets.Count) { Write-Host "  NTFS       : выдать права '$acct' на $p" }
    Write-Host "  Доступ     : $acct  ($(if ($rw) {'чтение и запись'} else {'только чтение'}))"
    Write-Host "  Брандмауэр : TCP 445, профили Частная/Домен, источник: $(if ($remote -eq 'Any') {'любой'} else {'своя подсеть'}); профиль 'Общедоступная' НЕ открывается"
    if ($ipPlan -eq 'static') { Write-Host "  IP-адрес   : статический $newIp/$prefix, шлюз $gw, DNS $($dnsSrv -join ', ') на адаптере '$($nic.InterfaceAlias)'" }
    if ((Ask-Choice "Выполнить?" @("Да", "Нет, выйти")) -eq 2) { exit 0 }
    Write-Host ""

    # ---------- 8. Профиль сети ----------
    $profiles = @(Get-NetConnectionProfile | Where-Object { $_.IPv4Connectivity -ne 'Disconnected' -or $_.IPv6Connectivity -ne 'Disconnected' })
    foreach ($np in $profiles) {
        Write-Host ("  Сеть '{0}' ({1}): профиль {2}" -f $np.Name, $np.InterfaceAlias, $np.NetworkCategory)
        if ($np.NetworkCategory -eq 'Public') {
            $q = if ($isWork) { "Сеть '$($np.Name)' помечена как Общедоступная — в ней общий доступ закрыт. Сделать её Частной? (в корпоративной сети это может быть запрещено политикой)" }
                 else         { "Сеть '$($np.Name)' помечена как Общедоступная — в ней общий доступ закрыт. Сделать её Частной (рекомендуется для дома)?" }
            if ((Ask-Choice $q @("Да, сделать Частной", "Нет, оставить")) -eq 1) {
                try { Set-NetConnectionProfile -InterfaceIndex $np.InterfaceIndex -NetworkCategory Private; Ok "Сеть '$($np.Name)' теперь Частная." }
                catch { Warn "Не удалось сменить профиль: $($_.Exception.Message)" }
            } else {
                Warn "Через сеть '$($np.Name)' подключиться не получится, пока она Общедоступная."
            }
        }
    }

    # ---------- 9. Служба «Сервер» и SMB2 ----------
    Set-Service -Name LanmanServer -StartupType Automatic
    if ((Get-Service LanmanServer).Status -ne 'Running') { Start-Service LanmanServer }
    Ok "Служба 'Сервер' (LanmanServer) запущена, автозапуск включён."
    $cfg = Get-SmbServerConfiguration
    if (-not $cfg.EnableSMB2Protocol) {
        Set-SmbServerConfiguration -EnableSMB2Protocol $true -Force
        Ok "Протокол SMB2/3 был выключен — включил."
    }

    # ---------- 10. Брандмауэр ----------
    $rule = Get-NetFirewallRule -DisplayName $FW_RULE -ErrorAction SilentlyContinue
    if ($rule) {
        $rule | Set-NetFirewallRule -Enabled True -Action Allow -Profile Domain, Private
        $rule | Get-NetFirewallAddressFilter | Set-NetFirewallAddressFilter -RemoteAddress $remote
    } else {
        New-NetFirewallRule -DisplayName $FW_RULE -Group $MARK -Direction Inbound -Protocol TCP -LocalPort 445 `
            -Action Allow -Profile Domain, Private -RemoteAddress $remote | Out-Null
    }
    Ok "Правило брандмауэра Windows для TCP 445 включено."
    try {
        $blocked = @(Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object { $_.Name -in 'Domain', 'Private' -and $_.AllowLocalFirewallRules -eq 'False' })
        if ($blocked.Count) { Warn ("Групповая политика ИГНОРИРУЕТ локальные правила брандмауэра для профиля: " + (($blocked | ForEach-Object Name) -join ', ') + ". Нужен IT-отдел.") }
    } catch { }
    $av = Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct -ErrorAction SilentlyContinue
    if ($av) { Warn ("Стоит сторонний брандмауэр: " + (($av | ForEach-Object displayName) -join ', ') + ". В нём тоже может понадобиться разрешить порт TCP 445.") }

    }

    # ---------- 11. Создание шары / добавление пользователя к уже открытой ----------
    if ($existShare) {
        # Grant ДОБАВЛЯЕТ право: остальные пользователи и подключённые компьютеры не затрагиваются
        Grant-SmbShareAccess -Name $name -AccountName $acct -AccessRight $(if ($rw) {'Full'} else {'Read'}) -Force | Out-Null
        Ok "Пользователь '$acct' добавлен к общему ресурсу '$name' (прежний доступ сохранён)."
    } else {
        $params = @{ Name = $name; Path = $p; Description = $MARK; FolderEnumerationMode = 'Unrestricted'; CachingMode = 'Manual' }
        if ($rw) { $params.FullAccess = $acct } else { $params.ReadAccess = $acct }
        New-SmbShare @params | Out-Null
        Ok "Общий ресурс '$name' создан."
    }

    # ---------- 12. Права NTFS ----------
    $rights = if ($rw) { 'FullControl' } else { 'ReadAndExecute' }
    if ($ntfsTargets.Count) { Info "Выдаю '$acct' $(if ($rw) {'полный доступ'} else {'доступ на чтение'}) к $p (может занять время)..." }
    $ntfsFail = 0
    foreach ($t in $ntfsTargets) {
        try {
            $di   = New-Object IO.DirectoryInfo($t)
            $acl  = $di.GetAccessControl('Access')
            $rule = New-Object Security.AccessControl.FileSystemAccessRule($acct, $rights, 'ContainerInherit,ObjectInherit', 'None', 'Allow')
            $acl.AddAccessRule($rule)
            $di.SetAccessControl($acl)
        } catch { $ntfsFail++; Warn "Не удалось выдать права на '$t': $($_.Exception.Message)" }
    }
    if ($ntfsTargets.Count -and -not $ntfsFail) { Ok "Доступ выдан." }

    # ---------- 12а. Статический IP ----------
    if ($ipPlan -eq 'static') {
        Info "Задаю статический IP $newIp на '$($nic.InterfaceAlias)' (сеть на несколько секунд пропадёт)..."
        try {
            Set-NetIPInterface -InterfaceIndex $ifIdx -AddressFamily IPv4 -Dhcp Disabled
            Get-NetIPAddress -InterfaceIndex $ifIdx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
            Get-NetRoute -InterfaceIndex $ifIdx -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
            New-NetIPAddress -InterfaceIndex $ifIdx -IPAddress $newIp -PrefixLength $prefix -DefaultGateway $gw | Out-Null
            Set-DnsClientServerAddress -InterfaceIndex $ifIdx -ServerAddresses $dnsSrv
            Start-Sleep -Seconds 4
            if (Test-Connection -ComputerName $gw -Count 3 -Quiet -ErrorAction SilentlyContinue) {
                Ok "Статический IP $newIp задан, роутер $gw отвечает."
            } else { throw "после смены адреса роутер $gw не отвечает" }
        } catch {
            Err "Статический IP не применился: $($_.Exception.Message). Возвращаю автоматическое получение адреса (DHCP)..."
            Get-NetIPAddress -InterfaceIndex $ifIdx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
            Get-NetRoute -InterfaceIndex $ifIdx -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
            Set-NetIPInterface -InterfaceIndex $ifIdx -AddressFamily IPv4 -Dhcp Enabled -ErrorAction SilentlyContinue
            Set-DnsClientServerAddress -InterfaceIndex $ifIdx -ResetServerAddresses -ErrorAction SilentlyContinue
            & ipconfig /renew "$($nic.InterfaceAlias)" | Out-Null
            Warn "Возвращено автоматическое получение адреса. Задайте IP вручную в свойствах сетевой карты."
            $ipPlan = 'none'
        }
    }

    # ---------- 13. Результат ----------
    $ips = @(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
             ForEach-Object { $_.IPv4Address.IPAddress })
    if (-not $ips.Count) {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' } | ForEach-Object IPAddress)
    }
    $lines = @(
        "Данные для подключения (создано $(Get-Date -Format 'yyyy-MM-dd HH:mm'))",
        "------------------------------------------------",
        "Компьютер : $pcName$(if ($renamePending) {"   (новое имя заработает после перезагрузки; до неё — $env:COMPUTERNAME или IP)"})",
        "IP-адрес  : $($ips -join ', ')",
        "Ресурс    : $name",
        "Путь      : \\$pcName\$name",
        "Путь по IP: $(($ips | ForEach-Object { "\\$_\$name" }) -join '   ')",
        "Логин     : $(if ($script:sharePass) { $acct.Split('\', 2)[1] } else { $loginHint })",
        "Пароль    : $(if ($script:sharePass) { $script:sharePass } else { '(пароль владельца учётной записи — не записан)' })",
        "Доступ    : $(if ($rw) {'чтение и запись'} else {'только чтение'})",
        "",
        "MAC-адрес : $(if ($nic) { $mac } else { '-' })",
        "Тип IP    : $(if (-not $nic) { 'не определён' } elseif ($ipPlan -eq 'static' -or -not $isDhcp) { 'статический' } else { 'автоматический (DHCP) — может смениться' })"
    )
    Write-Host ""
    Write-Host "=============================================" -ForegroundColor Green
    $lines | ForEach-Object { Write-Host $_ -ForegroundColor Green }
    Write-Host "=============================================" -ForegroundColor Green
    $out = Join-Path (Split-Path -Parent $env:SD_SELF) "Подключение_$name.txt"
    try { $lines | Set-Content -LiteralPath $out -Encoding UTF8; Info "Эти данные сохранены в файл: $out" } catch { }

    if ($renamePending) {
        Write-Host ""
        Warn "Чтобы новое имя '$pcName' заработало, компьютер нужно перезагрузить."
        if ((Ask-Choice "Перезагрузить сейчас?" @("Да, перезагрузить сейчас (сохраните открытые файлы!)", "Нет, перезагружу позже сам")) -eq 1) {
            Restart-Computer -Force
            exit 0
        }
    }
}
catch {
    Err $_.Exception.Message
    Pause-Exit 1
}
Pause-Exit 0
