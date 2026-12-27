<# : batch portion
@echo off
setlocal
chcp 65001 >nul
set "SD_SELF=%~f0"
rem всегда 64-битный PowerShell (из 32-битного процесса нет модуля SmbShare)
set "SD_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "SD_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%SD_PS%" -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:SD_SELF,[Text.Encoding]::UTF8); Invoke-Expression $s"
exit /b %errorlevel%
#>
# =====================================================================
#  Connect-Drive.cmd — подключить общий диск/папку с другого ПК как букву диска
#  Запускать ОБЫЧНЫМ двойным щелчком, НЕ «от имени администратора».
# =====================================================================

$ErrorActionPreference = 'Stop'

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
function Test-Port([string]$h, [int]$port, [int]$ms = 3000) {
    $c = New-Object Net.Sockets.TcpClient
    try {
        $ar = $c.BeginConnect($h, $port, $null, $null)
        if (-not $ar.AsyncWaitHandle.WaitOne($ms)) { return $false }
        $c.EndConnect($ar); return $true
    } catch { return $false } finally { $c.Close() }
}
function Get-FreeLetters {
    $used = @((Get-PSDrive -PSProvider FileSystem).Name)
    $used += @(Get-SmbMapping -ErrorAction SilentlyContinue | ForEach-Object { $_.LocalPath.TrimEnd(':') })
    $used += @(Get-ChildItem HKCU:\Network -ErrorAction SilentlyContinue | ForEach-Object PSChildName)   # сохранённые, но сейчас отключённые
    [char[]](90..68) | ForEach-Object { [string]$_ } | Where-Object { $used -notcontains $_ }            # Z..D
}
function Invoke-Exe([string]$exe, [string[]]$exeArgs) {
    # Запуск net / cmdkey с перехватом stderr. В Windows PowerShell 5.1 при ErrorActionPreference=Stop
    # любая строка stderr (например «подключение не найдено» при удалении несуществующего) обрывает скрипт —
    # поэтому здесь Continue, а ошибки превращаем в обычный текст. Код возврата — в $LASTEXITCODE.
    $ErrorActionPreference = 'Continue'
    & $exe @exeArgs 2>&1 | ForEach-Object {
        if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { "$_" }
    } | Where-Object { $_ -match '\S' -and $_ -ne 'System.Management.Automation.RemoteException' }
}
function Get-RemoteShares([string]$srv) {
    # net view выводит список ресурсов; парсим строки после линии "-----"
    $out = @(Invoke-Exe net @('view', "\\$srv"))
    $i = [Array]::FindIndex([string[]]$out, [Predicate[string]] { param($l) $l -match '^-{5,}' })
    if ($i -lt 0) { return @() }
    $out[($i + 1)..($out.Count - 1)] | Where-Object { $_ -match '\S' -and $_ -match '\s{2,}' } |
        ForEach-Object { ($_ -split '\s{2,}')[0].Trim() } | Where-Object { $_ -and $_ -notmatch '\$$' }
}

function Quote-Arg([string]$s) {
    # PowerShell 5.1 не экранирует кавычки внутри аргументов внешних программ — делаем сами
    if ($s -match '[\s"]' -or -not $s) { '"' + ($s -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' } else { $s }
}
function Invoke-NetUse([string[]]$netArgs) {
    $out  = @(Invoke-Exe net $netArgs)
    $ok   = ($LASTEXITCODE -eq 0)
    $code = 0
    if (-not $ok -and (($out -join ' ') -match '\b(\d{1,5})\b')) { $code = [int]$Matches[1] }
    [pscustomobject]@{ Ok = $ok; Code = $code; Text = ($out -join ' ').Trim() }
}

# ---------- Не от администратора ----------
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue).EnableLUA
    if ($uac -ne 0) {
        Warn "Скрипт запущен ОТ ИМЕНИ АДМИНИСТРАТОРА. Диск, подключённый так, НЕ будет виден в Проводнике."
        if ((Ask-Choice "Что делать?" @("Выйти (запущу заново обычным двойным щелчком)", "Всё равно продолжить")) -eq 1) { exit 0 }
    }
}

Write-Host "=============================================" -ForegroundColor White
Write-Host "   Подключение сетевого диска" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor White

$mode = Ask-Choice "Что сделать?" @("Подключить сетевой диск", "Отключить сетевой диск", "Выход")
if ($mode -eq 3) { exit 0 }

# ---------- Отключение ----------
if ($mode -eq 2) {
    try {
        $maps = @(Get-SmbMapping)
        if (-not $maps.Count) { Warn "Подключённых сетевых дисков нет."; Pause-Exit 0 }
        $opts = @($maps | ForEach-Object { "{0}  ->  {1}  ({2})" -f $_.LocalPath, $_.RemotePath, $_.Status }) + "Отмена"
        $n = Ask-Choice "Какой диск отключить?" $opts
        if ($n -eq $opts.Count) { exit 0 }
        $m = $maps[$n - 1]
        Remove-SmbMapping -LocalPath $m.LocalPath -UpdateProfile -Force
        Ok "Диск $($m.LocalPath) отключён."
        $srv = ($m.RemotePath -split '\\')[2]
        if ((Ask-Choice "Удалить и сохранённый пароль для '$srv'?" @("Да", "Нет")) -eq 1) {
            $null = Invoke-Exe cmdkey @("/delete:$srv")
            Ok "Сохранённые учётные данные для '$srv' удалены (если были)."
        }
    } catch { Err $_.Exception.Message }
    Pause-Exit 0
}

try {
    # ---------- 1. Компьютер ----------
    $share = $null
    while ($true) {
        $in = (Read-Host "`nИмя или IP компьютера с общим диском (можно вставить путь вида \\PC\Disk_D)").Trim().Trim('"')
        $parts = @(($in -replace '^\\\\', '') -split '\\' | Where-Object { $_ })
        if (-not $parts.Count) { continue }
        $srv = $parts[0]
        if ($parts.Count -ge 2) { $share = $parts[1] }

        try { $null = [Net.Dns]::GetHostAddresses($srv) }
        catch { Warn "Имя '$srv' не находится в сети. Введите IP-адрес (он есть в файле, который создал первый скрипт)."; continue }

        Info "Проверяю доступность $srv (порт 445)..."
        if (Test-Port $srv 445) { Ok "Компьютер $srv отвечает."; break }
        Warn "Порт 445 на '$srv' недоступен. Возможные причины:"
        Warn "  - тот компьютер выключен / спит, или IP изменился;"
        Warn "  - на нём сеть помечена как Общедоступная, или брандмауэр (в т.ч. антивирусный) блокирует;"
        Warn "  - компьютеры в разных сетях (гостевой Wi-Fi, изоляция клиентов на роутере, другой VLAN)."
        $n = Ask-Choice "Что делать?" @("Ввести адрес заново", "Всё равно продолжить", "Выход")
        if ($n -eq 3) { exit 0 }
        if ($n -eq 2) { break }
    }

    # ---------- 2. Учётные данные ----------
    $auth = Ask-Choice "Под какой учётной записью подключаться?" @(
        "Логин и пароль пользователя ТОГО компьютера (домашняя сеть)",
        "Моя текущая учётная запись Windows (корпоративный домен)")

    # уже есть подключения к этому серверу? (с другими учётными данными будет ошибка 1219)
    $existing = @(Get-SmbMapping -ErrorAction SilentlyContinue | Where-Object { $_.RemotePath -like "\\$srv\*" })
    if ($existing.Count) {
        Warn ("К '$srv' уже подключено: " + (($existing | ForEach-Object { "$($_.LocalPath) -> $($_.RemotePath)" }) -join '; '))
        if ((Ask-Choice "Отключить их перед новым подключением? (иначе возможна ошибка 'несколько подключений')" @("Да", "Нет")) -eq 1) {
            $existing | ForEach-Object { $null = Invoke-Exe net @('use', $_.RemotePath, '/delete', '/y') }
        }
    }

    # Логин и пароль спрашиваем и сразу проверяем входом на \\srv\IPC$ (как Проводник при «Подключить сетевой диск»).
    # Для локального пользователя пробуем варианты имени: <адрес как введён>\имя, <имя ПК по DNS>\имя, просто имя.
    $user = $null; $pass = $null
    if ($auth -eq 1) {
        while (-not $user) {
            $u = (Read-Host "`nИмя пользователя на '$srv' (локальный пользователь — просто имя; учётка Microsoft — e-mail)").Trim()
            if (-not $u) { continue }
            $sec = Read-Host "Пароль этого пользователя (символы не отображаются; ПИН-код НЕ подходит)" -AsSecureString
            $pw  = (New-Object System.Management.Automation.PSCredential('x', $sec)).GetNetworkCredential().Password

            $variants = @()
            if ($u -match '[\\@]') { $variants = @($u) }
            else {
                $variants += "$srv\$u"
                if ($srv -match '^\d{1,3}(\.\d{1,3}){3}$') {
                    try { $hn = ([Net.Dns]::GetHostEntry($srv).HostName -split '\.')[0]; if ($hn -and $hn -ne $srv) { $variants += "$hn\$u" } } catch { }
                }
                $variants += $u
            }

            Info "Проверяю логин и пароль на $srv..."
            $lastErr = $null
            foreach ($v in $variants) {
                $null = Invoke-Exe net @('use', "\\$srv\IPC`$", '/delete', '/y')
                $r = Invoke-NetUse @('use', "\\$srv\IPC`$", (Quote-Arg $pw), "/user:$v", '/persistent:no')
                if ($r.Ok) { $user = $v; $pass = $pw; break }
                $lastErr = $r.Text
                if ($r.Code -notin 1326, 86, 1327, 1330, 1331, 1909) { break }   # не ошибка логина/пароля — другие варианты не помогут
            }
            if ($user) { Ok "Вход выполнен как $user"; break }

            Err "Не удалось войти на '$srv': $lastErr"
            Warn "Проверьте:"
            Warn "  - имя и пароль пользователя ТОГО компьютера (не этого);"
            Warn "  - у пользователя на том ПК должен быть пароль — без пароля Windows не пускает по сети;"
            Warn "  - если там вход через учётку Microsoft — e-mail и пароль от неё (не ПИН)."
            if ((Ask-Choice "Что делать?" @("Ввести логин и пароль заново", "Выход")) -eq 2) { exit 0 }
        }
    }

    # ---------- 3. Ресурс ----------
    try {
        if (-not $share) {
            Info "Получаю список общих ресурсов на $srv..."
            $list = @(Get-RemoteShares $srv)
            if ($list.Count) {
                $n = Ask-Choice "Какой ресурс подключить?" (@($list) + "Ввести имя вручную")
                if ($n -le $list.Count) { $share = $list[$n - 1] }
            } else { Warn "Список ресурсов получить не удалось — введите имя вручную." }
            while (-not $share) { $share = (Read-Host "Имя общего ресурса (например Disk_D)").Trim() }
        }
        $remote = "\\$srv\$share"

        # ---------- 4. Буква диска ----------
        $free = @(Get-FreeLetters)
        if (-not $free.Count) { throw "Нет свободных букв дисков." }
        while ($true) {
            $l = (Read-Host "Буква для диска [Enter = $($free[0])]").Trim().TrimEnd(':', '\').ToUpper()
            if (-not $l) { $l = $free[0] }
            if ($free -contains $l) { break }
            Warn "Буква '$l' занята или недопустима. Свободные: $($free -join ' ')"
        }

        # ---------- 5. Подключение (net use — то же, что «Подключить сетевой диск» в Проводнике) ----------
        Info "Подключаю $remote как ${l}: ..."
        $a = @('use', "${l}:", $remote)
        if ($user) { $a += @((Quote-Arg $pass), "/user:$user") }
        $a += '/persistent:yes'
        $r = Invoke-NetUse $a
        if (-not $r.Ok) {
            Err $r.Text
            Write-Host ""
            Warn "Частые причины:"
            Warn "  - неверное имя ресурса (ошибка 67);"
            Warn "  - у этого пользователя нет доступа к ресурсу (ошибка 5) — проверьте разрешения на том ПК;"
            Warn "  - к этому ПК уже есть подключение под другим логином (ошибка 1219): отключите его через пункт 2 меню"
            Warn "    или выполните в cmd:  net use \\$srv\IPC`$ /delete   и перезапустите скрипт."
            Pause-Exit 1
        }
        # сохранить пароль в Диспетчере учётных данных, чтобы диск переподключался после перезагрузки
        if ($user) { $null = Invoke-Exe cmdkey @("/add:$srv", "/user:$user", "/pass:$pass") }
    } finally {
        $pass = $null
        if ($user) { $null = Invoke-Exe net @('use', "\\$srv\IPC`$", '/delete', '/y') }
    }

    if (Test-Path "${l}:\") {
        Ok "Готово: $remote подключён как диск ${l}:  (будет переподключаться при входе в Windows)"
        Start-Process explorer.exe "${l}:\"
    } else {
        Warn "Подключение создано, но диск ${l}: пока не открывается. Откройте его в Проводнике вручную."
    }
}
catch {
    Err $_.Exception.Message
    Pause-Exit 1
}
Pause-Exit 0
