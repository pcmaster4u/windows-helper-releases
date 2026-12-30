<#
.SYNOPSIS
  Расширяет системный (или любой) том на свободное место, даже если между ними стоят разделы восстановления.

.DESCRIPTION
  Типичный случай: образ с диска 500 ГБ развёрнут на диск 1 ТБ, и свободное место осталось за Recovery.

    A) свободное место сразу за томом  -> Resize-Partition до максимума;
    B) за томом один или несколько разделов восстановления (WinRE, заводской образ), за ними свободное место
       -> разделы переносятся в конец свободного места вместе с содержимым, том расширяется;
    C) всё остальное (раздел с данными между ними, динамический диск, внешний USB-диск...) -> ничего не меняет.

  Порядок в случае B: новые разделы создаются и заполняются ДО удаления старых, каждый файл сверяется по SHA256.
  Сбой до удаления: новые разделы убираются, старые остаются как были. Сбой после: содержимое уже в новых разделах,
  свободное место стоит сразу за томом, достаточно запустить скрипт ещё раз.

  Без -Apply — только план, на диске и в системе ничего не меняется.

  Коды выхода: 0 — готово (или план возможен); 1 — ошибка; 2 — расширять нечего или нельзя; 3 — отменено;
               4 — том расширен, но среда восстановления (WinRE) не включилась.

.PARAMETER DriveLetter  Буква расширяемого тома. По умолчанию системный диск.
.PARAMETER Apply        Выполнить изменения (без него только план).
.PARAMETER Yes          Не спрашивать подтверждение (для автоматического запуска).
.PARAMETER RecoveryMB   Наименьший размер нового раздела восстановления, МБ (прежний размер не уменьшается).
.PARAMETER MinGainGB    Не трогать диск, если выигрыш меньше этого значения.
.PARAMETER LogDir       Папка журнала. По умолчанию C:\ProgramData\Windows Helper\ExpandDisk\<дата>.
.PARAMETER Lang         Язык сообщений: RU или EN.
.PARAMETER Pause        Ждать Enter перед закрытием окна (для запуска из Helper и .cmd).

.PARAMETER Check        Только проверить разметку и вывести одну строку JSON (для Helper): status = ok | extend | blocked | skip.

.EXAMPLE
  .\Expand-SystemDisk.ps1                 # только показать план для C:
  .\Expand-SystemDisk.ps1 -Apply          # план, вопрос Y, выполнение
#>
[CmdletBinding()]
param(
    [string]$DriveLetter = $env:SystemDrive.TrimEnd(':'),
    [switch]$Apply,
    [switch]$Yes,
    [ValidateRange(300, 65536)][int]$RecoveryMB = 1024,
    [ValidateRange(0.1, 100000)][double]$MinGainGB = 1,
    [string]$LogDir,
    [ValidateSet('RU', 'EN')][string]$Lang = 'RU',
    [switch]$Pause,
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$RecoveryGptType = '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'
$script:LogFile = $null

function T([string]$Ru, [string]$En) { if ($Lang -eq 'EN') { $En } else { $Ru } }
function GB($Bytes) { '{0:N2} {1}' -f ($Bytes / 1GB), (T 'ГБ' 'GB') }

function Log([string]$Text, [string]$Level = 'INFO') {
    if ($Check) { return }   # в режиме проверки на выходе только JSON
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'HH:mm:ss'), $Level, $Text
    # Журнал не должен срывать работу с диском: не записался — продолжаем
    if ($script:LogFile) { try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 } catch { } }
    switch ($Level) {
        'ERR'   { Write-Host $line -ForegroundColor Red }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        'OK'    { Write-Host $line -ForegroundColor Green }
        default { Write-Host $line }
    }
}

function Set-ConsoleFont {
    # На Windows с другим языком системы консоль часто открывается растровым шрифтом без кириллицы — русский текст виден как «????»
    try {
        if (-not ('XDConFont' -as [type])) {
            Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class XDConFont {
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
        $cur = [XDConFont]::Get()
        if ($cur -and $cur -notin 'Courier New', 'Lucida Console', 'Consolas', 'Cascadia Mono', 'Cascadia Code') {
            foreach ($face in 'Courier New', 'Lucida Console', 'Consolas') { if ([XDConFont]::Set($face, 16) -eq $face) { break } }
        }
    } catch { }
}

# ---------- Разбор диска (только чтение) ----------
function Test-IsRecovery($Part) { ($Part.GptType -eq $RecoveryGptType) -or ($Part.MbrType -eq 39) }

function New-Refusal([string]$Why) { [pscustomobject]@{ Scenario = 'C'; Why = $Why } }

function Get-ExpandPlan {
    $target = Get-Partition -DriveLetter $DriveLetter -ErrorAction SilentlyContinue
    if (-not $target) { return (New-Refusal (T "Том ${DriveLetter}: не найден." "Volume ${DriveLetter}: was not found.")) }
    $disk = Get-Disk -Number $target.DiskNumber
    $parts = @(Get-Partition -DiskNumber $disk.Number | Sort-Object Offset)

    Log ((T 'Диск {0} ({1}), {2}, {3}; расширяем {4}: ({5})' 'Disk {0} ({1}), {2}, {3}; extending {4}: ({5})') -f
        $disk.Number, $disk.FriendlyName, (GB $disk.Size), $disk.PartitionStyle, $DriveLetter, (GB $target.Size))
    foreach ($p in $parts) {
        $mark = if ($p.Offset -eq $target.Offset) { '>' } else { ' ' }
        $kind = if (Test-IsRecovery $p) { 'Recovery' } else { [string]$p.Type }
        $let = if ([int][char]$p.DriveLetter) { "$($p.DriveLetter):" } else { '' }
        Log ('  {0} {1,-2} {2,-3} {3,-10} {4}' -f $mark, $p.PartitionNumber, $let, $kind, (GB $p.Size))
    }

    if ([string]$disk.PartitionStyle -notin 'GPT', 'MBR') { return (New-Refusal (T 'Неизвестный стиль разделов.' 'Unknown partition style.')) }
    if ($disk.IsOffline -or $disk.IsReadOnly) { return (New-Refusal (T 'Диск отключён или только для чтения.' 'The disk is offline or read-only.')) }
    # Внешний диск техника с образами трогать нельзя, даже если Windows загружена с него
    if ([string]$disk.BusType -in 'USB', '1394') {
        return (New-Refusal (T "Том ${DriveLetter}: находится на внешнем диске ($($disk.BusType)). Скрипт работает только с внутренним диском ПК." "Volume ${DriveLetter}: is on an external disk ($($disk.BusType)). The script only works with the internal disk."))
    }
    if ([string]$disk.BusType -eq 'Spaces') { return (New-Refusal (T 'Диск входит в Storage Spaces.' 'The disk belongs to Storage Spaces.')) }
    $ldm = '{5808c8aa-7e8f-42e0-85d2-e1e90434cfb3}', '{af9b60a0-1431-4f62-bc68-3311714a69ad}'
    if (@($parts | Where-Object { $ldm -contains $_.GptType -or $_.MbrType -eq 66 }).Count) { return (New-Refusal (T 'Динамический диск не поддерживается.' 'Dynamic disks are not supported.')) }
    if ([string]$disk.PartitionStyle -eq 'MBR' -and @($parts | Where-Object { $_.MbrType -in 5, 15 }).Count) { return (New-Refusal (T 'На диске есть расширенный раздел MBR.' 'The disk has an extended MBR partition.')) }

    # Последний 1 МБ Windows не отдаёт ни на GPT (копия таблицы), ни на MBR; кроме того, MBR не видит дальше 2^32 секторов
    $usableEnd = [int64]$disk.Size - 1MB
    if ([string]$disk.PartitionStyle -eq 'MBR') { $usableEnd = [Math]::Min($usableEnd, [int64]4294967296 * [int64]$disk.LogicalSectorSize) }
    $minGain = [int64]($MinGainGB * 1GB)

    # Идём вправо от тома через разделы восстановления и выбираем промежуток с наибольшим выигрышем.
    # Небольшой промежуток сразу за томом не должен заслонять большой за Recovery.
    $tEnd = [int64]($target.Offset + $target.Size)
    $pos = $tEnd
    $items = @(); $best = $null; $why = ''
    $right = @($parts | Where-Object { $_.Offset -gt $target.Offset })
    for ($n = 0; $n -le $right.Count; $n++) {
        $p = if ($n -lt $right.Count) { $right[$n] } else { $null }
        $gapEnd = if ($p) { [int64]$p.Offset } else { $usableEnd }
        $gap = $gapEnd - $pos
        if ($gap -ge $minGain) {
            $total = [int64]0; foreach ($i in $items) { $total += $i.Size }
            $start = [int64]([Math]::Floor($gapEnd / 1MB) * 1MB) - $total
            $gain = if ($items.Count) { $start - $tEnd } else { $gap }
            if ($items.Count -and $start -lt $pos) {
                $why = (T 'Свободного места ({0}) меньше, чем нужно для переноса разделов восстановления ({1}).' 'The free space ({0}) is smaller than needed to move the recovery partitions ({1}).') -f (GB $gap), (GB $total)
            } elseif ($items.Count -and [string]$disk.PartitionStyle -eq 'MBR' -and ($parts.Count + $items.Count) -gt 4) {
                $why = T 'На диске MBR нет свободной записи для нового раздела (не больше 4 основных).' 'The MBR disk has no free slot for the new partition (4 primary partitions at most).'
            } elseif ($gain -ge $minGain -and (-not $best -or $gain -ge $best.Gain + $minGain)) {
                $best = [pscustomobject]@{ Items = @($items); Start = $start; Gain = $gain }
            }
        }
        if (-not $p) { break }
        if (-not (Test-IsRecovery $p)) {
            if (-not $why) { $why = (T 'Справа от тома стоит раздел №{0} ({1}, {2}). Это не раздел восстановления, скрипт такие не двигает. Если свободное место слева от тома, нужна отдельная программа.' 'Partition {0} ({1}, {2}) is to the right of the volume. It is not a recovery partition, so the script will not move it. If the free space is to the left of the volume, a separate tool is needed.') -f $p.PartitionNumber, $p.Type, (GB $p.Size) }
            break
        }
        if ($p.IsBoot -or $p.IsSystem -or $p.IsActive) {
            $why = (T 'Раздел восстановления №{0} загрузочный, переносить его нельзя.' 'Recovery partition {0} is bootable and cannot be moved.') -f $p.PartitionNumber; break
        }
        $vol = $null
        try { $vol = $p | Get-Volume } catch { }
        $fs = if ($vol) { [string]$vol.FileSystemType } else { '' }
        if ($fs -notin 'NTFS', 'FAT32') {
            $why = (T 'Содержимое раздела восстановления №{0} не читается (файловая система: {1}).' 'Recovery partition {0} cannot be read (file system: {1}).') -f $p.PartitionNumber, $(if ($fs) { $fs } else { '?' }); break
        }
        $used = [int64]($vol.Size - $vol.SizeRemaining)
        $size = [Math]::Max([Math]::Max([int64]$p.Size, [int64]$RecoveryMB * 1MB), $used + 400MB)
        $size = [int64]([Math]::Ceiling($size / 1MB) * 1MB)
        $items += [pscustomobject]@{ Old = $p; Fs = $fs; Label = [string]$vol.FileSystemLabel; Used = $used; Size = $size; NewOffset = [int64]0 }
        $pos = [int64]($p.Offset + $p.Size)
    }
    if (-not $best) {
        if (-not $why) { $why = T 'Свободного места справа почти нет.' 'There is almost no free space on the right.' }
        return (New-Refusal $why)
    }

    $plan = [pscustomobject]@{ Scenario = $(if ($best.Items.Count) { 'B' } else { 'A' }); Why = ''; Disk = $disk; Target = $target; Parts = $parts; Group = $best.Items; NewStart = $best.Start; Gain = $best.Gain }
    $at = $best.Start
    foreach ($i in $plan.Group) { $i.NewOffset = $at; $at += $i.Size }
    return $plan
}

function Get-LayoutCheck {
    # Только чтение: есть ли за томом место, которое можно ему отдать
    $r = [ordered]@{ status = 'ok'; drive = $DriveLetter; why = ''; sizeGB = 0; newSizeGB = 0; gainGB = 0; move = 0; factory = $false }
    $plan = Get-ExpandPlan
    if ($plan.Scenario -eq 'C') {
        $r.why = $plan.Why
        $part = Get-Partition -DriveLetter $DriveLetter -ErrorAction SilentlyContinue
        $disk = if ($part) { Get-Disk -Number $part.DiskNumber } else { $null }
        if (-not $disk -or [string]$disk.BusType -in 'USB', '1394') { $r.status = 'skip' }
        elseif ([int64]$disk.LargestFreeExtent -ge [int64]($MinGainGB * 1GB)) { $r.status = 'blocked'; $r.gainGB = [Math]::Round($disk.LargestFreeExtent / 1GB, 1) }
    } else {
        $r.status = 'extend'
        $r.sizeGB = [Math]::Round($plan.Target.Size / 1GB, 1)
        $r.gainGB = [Math]::Round($plan.Gain / 1GB, 1)
        $r.newSizeGB = [Math]::Round(($plan.Target.Size + $plan.Gain) / 1GB, 1)
        $r.move = @($plan.Group).Count
        $r.factory = Test-FactoryImage $plan
    }
    # Кириллица — кодами \uXXXX: кодировка консоли у родителя может быть любой
    $json = $r | ConvertTo-Json -Compress
    return [regex]::Replace($json, '[^\x00-\x7F]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
}

function Test-FactoryImage($Plan) { @($Plan.Group).Count -gt 1 -or @($Plan.Group | Where-Object { $_.Used -gt 3GB }).Count -gt 0 }

# ---------- WinRE ----------
function Get-WinReLocation {
    # Путь в выводе reagentc одинаков в любом языке Windows; у выключенной среды он пуст
    $info = (& reagentc.exe /info) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "reagentc /info: $LASTEXITCODE" }
    if ($info -match '(?i)harddisk(\d+)\\partition(\d+)\\') { return [pscustomobject]@{ Disk = [int]$Matches[1]; Partition = [int]$Matches[2] } }
    return $null
}

function Enable-WinRe {
    # Возвращает расположение среды или $null. Одному коду возврата не верим: в режиме аудита reagentc без /auditmode
    # ничего не делает и может вернуть 0
    $state = ''
    try { $state = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State' -ErrorAction Stop).ImageState } catch { }
    $a = @('/enable'); if ($state -match 'AUDIT') { $a += '/auditmode' }
    Log "reagentc $($a -join ' ')"
    & reagentc.exe @a | Out-Null
    $code = $LASTEXITCODE
    $re = $null
    try { $re = Get-WinReLocation } catch { Log $_.Exception.Message 'WARN' }
    if (-not $re) { Log ((T 'Среда восстановления (WinRE) не включилась, код reagentc: {0}. Проверь: reagentc /info' 'The recovery environment (WinRE) was not turned on, reagentc code: {0}. Check: reagentc /info') -f $code) 'ERR' }
    return $re
}

function Restore-WinReImage($Group, [int]$DiskNumber) {
    # У перенесённых образов среда бывает выключена, а Winre.wim лежит только в разделе восстановления: reagentc ждёт его в System32
    if (Test-Path -LiteralPath $script:WimPath) { return $true }
    $script:Mounted = @()
    $script:MountRoot = Join-Path $env:TEMP ('expand-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        foreach ($i in $Group) {
            $dir = Mount-Part (Get-PartitionAt $DiskNumber $i.NewOffset) "re$($i.NewOffset)"
            $src = Join-Path $dir 'Recovery\WindowsRE\Winre.wim'
            if (Test-Path -LiteralPath $src) {
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:WimPath) | Out-Null
                Copy-Item -LiteralPath $src -Destination $script:WimPath -Force
                return $true
            }
        }
    } finally { Dismount-All }
    return $false
}

# ---------- Разделы ----------
function Get-PartitionAt([int]$DiskNumber, [int64]$Offset) {
    Get-Partition -DiskNumber $DiskNumber | Where-Object { [int64]$_.Offset -eq $Offset } | Select-Object -First 1
}

function Mount-Part($Part, [string]$Name) {
    $dir = Join-Path $script:MountRoot $Name
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Add-PartitionAccessPath -DiskNumber $Part.DiskNumber -PartitionNumber $Part.PartitionNumber -AccessPath $dir
    $script:Mounted += [pscustomobject]@{ Disk = $Part.DiskNumber; Offset = [int64]$Part.Offset; Dir = $dir }
    return $dir
}

function Dismount-All {
    foreach ($m in @($script:Mounted)) {
        try {
            $p = Get-PartitionAt $m.Disk $m.Offset
            if ($p) { Remove-PartitionAccessPath -DiskNumber $m.Disk -PartitionNumber $p.PartitionNumber -AccessPath $m.Dir }
        } catch { Log "$($m.Dir): $($_.Exception.Message)" 'WARN' }
        # Только пустая папка и без рекурсии: иначе при неснятом подключении стёрся бы сам раздел
        try { [IO.Directory]::Delete($m.Dir, $false) } catch { }
    }
    $script:Mounted = @()
    if ($script:MountRoot) { try { [IO.Directory]::Delete($script:MountRoot, $false) } catch { } }
}

function Get-FileTable([string]$Root) {
    # Относительный путь -> полный. Ошибка чтения любой папки прерывает работу: перенос был бы неполным
    $table = @{}
    $base = $Root.TrimEnd('\') + '\'
    foreach ($top in @(Get-ChildItem -LiteralPath $Root -Force | Where-Object { $_.Name -notin 'System Volume Information', '$RECYCLE.BIN' })) {
        $files = if ($top.PSIsContainer) { @(Get-ChildItem -LiteralPath $top.FullName -Recurse -Force -File) } else { @($top) }
        foreach ($f in $files) { $table[$f.FullName.Substring($base.Length)] = $f }
    }
    return $table
}

function Copy-PartitionContent([string]$From, [string]$To, [string]$Fs) {
    $what = if ($Fs -eq 'NTFS') { '/COPYALL' } else { '/COPY:DAT' }
    $out = @(& robocopy.exe $From $To /E $what /DCOPY:DAT /B /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /XD 'System Volume Information' '$RECYCLE.BIN')
    if ($LASTEXITCODE -ge 8) {
        $out | Where-Object { "$_".Trim() } | Select-Object -Last 8 | ForEach-Object { Log "  robocopy: $_" 'ERR' }
        throw ((T 'Копирование не удалось (robocopy: {0}).' 'Copy failed (robocopy: {0}).') -f $LASTEXITCODE)
    }
    $a = Get-FileTable $From; $b = Get-FileTable $To
    foreach ($k in $a.Keys) {
        $same = $b.ContainsKey($k) -and $b[$k].Length -eq $a[$k].Length
        if ($same) {
            $h1 = (Get-FileHash -LiteralPath $a[$k].FullName -Algorithm SHA256 -ErrorAction Stop).Hash
            $h2 = (Get-FileHash -LiteralPath $b[$k].FullName -Algorithm SHA256 -ErrorAction Stop).Hash
            $same = $h1 -and $h1 -eq $h2   # пустой хэш (файл не прочитался) — не совпадение
        }
        if (-not $same) {
            throw ((T 'Копия не совпала с оригиналом: {0}' 'The copy does not match the original: {0}') -f $k)
        }
    }
    return $a.Count
}

function Set-RecoveryAttributes([int]$DiskNumber, [int]$PartitionNumber, [bool]$IsGpt) {
    $cmd = if ($IsGpt) { 'gpt attributes=0x8000000000000001' } else { 'set id=27 override' }
    $file = Join-Path $env:TEMP "expand_attr_$PID.txt"
    "select disk $DiskNumber", "select partition $PartitionNumber", $cmd, 'exit' | Set-Content -LiteralPath $file -Encoding ASCII
    try {
        $out = @(& diskpart.exe /s $file)
        if ($LASTEXITCODE -ne 0) { throw "diskpart: $LASTEXITCODE. $(($out | Select-Object -Last 2) -join ' ')" }
    } finally { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
}

function Move-RecoveryGroup($Plan) {
    # Создать новые разделы, скопировать, сверить — и только потом удалить старые
    $num = $Plan.Disk.Number
    $isGpt = [string]$Plan.Disk.PartitionStyle -eq 'GPT'
    $script:MountRoot = Join-Path $env:TEMP ('expand-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $script:Mounted = @()
    $created = @()
    try {
        $n = 0
        foreach ($i in $Plan.Group) {
            $n++
            Log ((T 'Раздел восстановления №{0} ({1}, занято {2}): копирую на новое место, это может занять несколько минут...' 'Recovery partition {0} ({1}, used {2}): copying to the new place, this may take several minutes...') -f $i.Old.PartitionNumber, (GB $i.Old.Size), (GB $i.Used))
            $np = if ($isGpt) { New-Partition -DiskNumber $num -Offset $i.NewOffset -Size $i.Size -GptType $RecoveryGptType }
                  else { New-Partition -DiskNumber $num -Offset $i.NewOffset -Size $i.Size -MbrType IFS }
            $created += [int64]$np.Offset
            $label = if ($i.Label) { $i.Label } else { 'Recovery' }
            $np | Format-Volume -FileSystem $i.Fs -NewFileSystemLabel $label -Force -Confirm:$false | Out-Null
            $np = Get-PartitionAt $num $np.Offset
            foreach ($ap in @($np.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' })) {
                Remove-PartitionAccessPath -DiskNumber $num -PartitionNumber $np.PartitionNumber -AccessPath $ap
            }
            $from = Mount-Part (Get-PartitionAt $num $i.Old.Offset) "old$n"
            $to = Mount-Part $np "new$n"
            $count = Copy-PartitionContent $from $to $i.Fs
            Log ((T '  скопировано и сверено файлов: {0}' '  files copied and verified: {0}') -f $count) 'OK'
        }
        Dismount-All
        foreach ($o in $created) { Set-RecoveryAttributes $num (Get-PartitionAt $num $o).PartitionNumber $isGpt }
    }
    catch {
        $err = $_
        Dismount-All
        foreach ($o in $created) {
            try {
                $p = Get-PartitionAt $num $o
                if ($p) { Remove-Partition -DiskNumber $num -PartitionNumber $p.PartitionNumber -Confirm:$false }
            } catch { Log ((T 'Новый раздел не удалился: {0}' 'The new partition was not removed: {0}') -f $_.Exception.Message) 'WARN' }
        }
        Log (T 'Прежние разделы восстановления не тронуты.' 'The original recovery partitions are untouched.') 'WARN'
        throw $err
    }

    try {
        foreach ($i in $Plan.Group) {
            $p = Get-PartitionAt $num $i.Old.Offset
            # Удаляем только тот самый раздел: совпали место, размер и тип
            if (-not $p -or $p.Size -ne $i.Old.Size -or -not (Test-IsRecovery $p)) { throw (T 'Раскладка диска изменилась во время работы.' 'The disk layout changed while working.') }
            Log ((T 'Удаляю старый раздел №{0}.' 'Removing the old partition {0}.') -f $p.PartitionNumber)
            Remove-Partition -DiskNumber $num -PartitionNumber $p.PartitionNumber -Confirm:$false -ErrorAction Stop
            if (Get-PartitionAt $num $i.Old.Offset) { throw (T 'Раздел не удалился.' 'The partition was not removed.') }
        }
    } catch {
        Log (T 'Старые разделы восстановления удалены не все. Полные копии уже стоят в конце свободного места, файлы не потеряны. Перезагрузи ПК и запусти скрипт ещё раз.' 'Not all old recovery partitions were removed. Full copies are already at the end of the free space, no files are lost. Restart the PC and run the script again.') 'WARN'
        throw
    }
}

# ---------- Основной ход ----------
function Invoke-Expand {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { Log (T 'Нужен запуск от имени администратора.' 'Administrator rights are required.') 'ERR'; return 1 }
    if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT') {
        Log (T 'Это WinPE. Запусти скрипт в установленной Windows на самом ПК.' 'This is WinPE. Run the script in the installed Windows on the PC itself.') 'WARN'; return 2
    }

    $plan = Get-ExpandPlan
    if ($plan.Scenario -eq 'C') {
        Log ((T 'Расширять нечего или нельзя. {0}' 'Nothing to extend, or it is not possible. {0}') -f $plan.Why) 'WARN'
        return 2
    }
    if ($plan.Scenario -eq 'A') {
        Log ((T 'План: свободное место сразу за томом, {0}: +{1}.' 'Plan: the free space is right after the volume, {0}: +{1}.') -f $DriveLetter, (GB $plan.Gain)) 'OK'
    } else {
        Log ((T 'План: перенести разделы восстановления ({0}) в конец свободного места вместе с содержимым, {1}: +{2}.' 'Plan: move the recovery partitions ({0}) with their contents to the end of the free space, {1}: +{2}.') -f $plan.Group.Count, $DriveLetter, (GB $plan.Gain)) 'OK'
        foreach ($i in $plan.Group) { Log ((T '  №{0} {1}: {2}, занято {3} -> новый размер {4}' '  {0} {1}: {2}, used {3} -> new size {4}') -f $i.Old.PartitionNumber, $i.Label, (GB $i.Old.Size), (GB $i.Used), (GB $i.Size)) }
        if (Test-FactoryImage $plan) {
            Log (T 'Похоже, есть заводской образ. Файлы сохранятся, но запуск заводского восстановления клавишей производителя после переноса не гарантирован.' 'There seems to be a factory image. Its files are kept, but starting the factory recovery with the vendor key is not guaranteed after the move.') 'WARN'
        }
    }

    # Шифрование: во время шифрования или расшифровки размер тома не меняем
    $sys = $env:windir.Substring(0, 2)
    foreach ($v in @("${DriveLetter}:", $sys | Select-Object -Unique)) {
        try {
            $bl = Get-BitLockerVolume -MountPoint $v -ErrorAction Stop
            if ([string]$bl.VolumeStatus -match 'InProgress') {
                Log ((T 'BitLocker сейчас шифрует или расшифровывает {0} ({1}%). Дождись окончания и запусти снова.' 'BitLocker is encrypting or decrypting {0} ({1}%). Wait until it finishes and run again.') -f $v, $bl.EncryptionPercentage) 'WARN'
                return 2
            }
        } catch { Log ((T 'Состояние BitLocker на {0} не прочиталось. Если диск зашифрован, сначала сохрани ключ восстановления.' 'The BitLocker state of {0} could not be read. If the drive is encrypted, save the recovery key first.') -f $v) 'WARN' }
    }

    # Всё, что может помешать расширению, проверяем до переноса разделов
    $vol = Get-CimInstance Win32_Volume -Filter "DriveLetter='${DriveLetter}:'"
    if ([string]$vol.FileSystem -ne 'NTFS') { Log ((T 'Файловая система тома: {0}. Скрипт расширяет только NTFS.' 'The volume file system is {0}. The script only extends NTFS.') -f $vol.FileSystem) 'WARN'; return 2 }
    if ($vol.DirtyBitSet) { Log ((T 'Том {0}: помечен как повреждённый. Сначала проверь его: chkdsk {0}: /f' 'Volume {0}: is marked as damaged. Check it first: chkdsk {0}: /f') -f $DriveLetter) 'WARN'; return 2 }
    $defrag = Get-Service defragsvc -ErrorAction SilentlyContinue
    if ($defrag -and [string]$defrag.StartType -eq 'Disabled') { Log (T 'Служба «Оптимизация дисков» (defragsvc) отключена, без неё Windows не расширяет том. Поставь ей запуск «Вручную» и повтори.' 'The "Optimize drives" service (defragsvc) is disabled, and Windows cannot extend a volume without it. Set it to Manual and try again.') 'WARN'; return 2 }

    $re = $null
    $winReHere = $false      # среда включена и лежит в переносимом разделе
    $winReRevive = $false    # среда выключена: после переноса включаем
    if ($plan.Scenario -eq 'B') {
        $re = Get-WinReLocation
        $winReHere = $re -and $re.Disk -eq $plan.Disk.Number -and @($plan.Group | Where-Object { $_.Old.PartitionNumber -eq $re.Partition }).Count -gt 0
        $winReRevive = -not $re -and [int](Get-Partition -DriveLetter $sys.Substring(0, 1)).DiskNumber -eq $plan.Disk.Number
        if ($winReRevive) { Log (T 'Среда восстановления (WinRE) сейчас выключена. После переноса попробую её включить.' 'The recovery environment (WinRE) is currently off. I will try to turn it on after the move.') 'WARN' }
    }

    if (-not $Apply) { Log (T 'Это только план, ничего не изменено.' 'This is only a plan, nothing was changed.') 'WARN'; return 0 }

    if (@(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Where-Object { $_.BatteryStatus -in 1, 4, 5 }).Count) {
        Log (T 'Ноутбук работает от батареи. Подключи питание и запусти снова.' 'The laptop is on battery. Connect the power and run again.') 'WARN'; return 2
    }
    if (-not $Yes) {
        Write-Host ''
        Write-Host (T 'Не выключай компьютер до сообщения о завершении.' 'Do not turn the computer off until the finish message.') -ForegroundColor Yellow
        if ((Read-Host (T 'Выполнить? Введи Y и нажми Enter' 'Proceed? Type Y and press Enter')) -notmatch '^\s*[Yy]\s*$') { Log (T 'Отменено.' 'Cancelled.') 'WARN'; return 3 }
    }

    # Журнал — на самом ПК; прежняя раскладка сохраняется рядом
    if (-not $LogDir) { $LogDir = Join-Path $env:ProgramData ('Windows Helper\ExpandDisk\' + (Get-Date -Format 'yyyyMMdd-HHmmss')) }
    try {
        New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
        $script:LogFile = Join-Path $LogDir 'expand.log'
        $plan.Parts | Select-Object DiskNumber, PartitionNumber, DriveLetter, Offset, Size, Type, GptType, MbrType, Guid, IsBoot, IsSystem |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $LogDir 'layout-before.json') -Encoding UTF8
        Log ((T 'Журнал: {0}' 'Log: {0}') -f $script:LogFile)
    } catch { Log ((T 'Журнал не создан: {0}' 'The log was not created: {0}') -f $_.Exception.Message) 'WARN' }

    $winReOff = $false
    $num = $plan.Disk.Number
    if ($plan.Scenario -eq 'B') {
        [void](Get-PartitionSupportedSize -DriveLetter $DriveLetter -ErrorAction Stop)   # не ответит — остановимся здесь, ничего не изменив
        $bl = $null
        try { $bl = Get-BitLockerVolume -MountPoint $sys -ErrorAction Stop } catch { }
        if ($bl -and [string]$bl.ProtectionStatus -eq 'On') {
            Suspend-BitLocker -MountPoint $sys -RebootCount 1 -ErrorAction Stop | Out-Null
            if ([string](Get-BitLockerVolume -MountPoint $sys).ProtectionStatus -eq 'On') { throw (T 'BitLocker не приостановился, диск не изменён.' 'BitLocker was not suspended, the disk was not changed.') }
            Log (T 'BitLocker приостановлен до следующей перезагрузки, потом включится сам.' 'BitLocker is suspended until the next restart, then it turns on by itself.') 'WARN'
        }
        try {
            if ($winReHere) {
                Log 'reagentc /disable'
                $winReOff = $true
                & reagentc.exe /disable | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "reagentc /disable: $LASTEXITCODE" }
                # Windows сама переносит Winre.wim на системный том; без него включить среду обратно будет нечем
                if (-not (Test-Path -LiteralPath $script:WimPath)) { throw ((T 'После отключения WinRE нет файла {0}.' 'File {0} is missing after disabling WinRE.') -f $script:WimPath) }
            }
            Move-RecoveryGroup $plan
        } catch {
            if ($winReOff) { [void](Enable-WinRe) }
            throw
        }
    }

    $resizeError = $null
    try {
        Update-Disk -Number $num
        $max = [int64](Get-PartitionSupportedSize -DriveLetter $DriveLetter).SizeMax
        $size = if ($plan.Scenario -eq 'B') { [Math]::Min($max, $plan.NewStart - [int64]$plan.Target.Offset) } else { $max }
        if ($size -le [int64]$plan.Target.Size) { throw (T 'Windows не даёт расширить том.' 'Windows does not allow extending the volume.') }
        Log ((T 'Расширяю {0}: до {1}' 'Extending {0}: to {1}') -f $DriveLetter, (GB $size))
        Resize-Partition -DriveLetter $DriveLetter -Size $size -ErrorAction Stop
        # Проверяем результат: вырасти должны и раздел, и файловая система
        $now = [int64](Get-Partition -DriveLetter $DriveLetter).Size
        $fsSize = [int64](Get-CimInstance Win32_Volume -Filter "DriveLetter='${DriveLetter}:'").Capacity
        if ($now -lt $size - 2MB) { throw ((T 'Раздел получился меньше ожидаемого: {0}.' 'The partition is smaller than expected: {0}.') -f (GB $now)) }
        if ($fsSize -lt $now - 256MB) { throw ((T 'Раздел вырос, а файловая система нет ({0}). Команда в diskpart: extend filesystem.' 'The partition has grown but the file system has not ({0}). Command in diskpart: extend filesystem.') -f (GB $fsSize)) }
    } catch { $resizeError = $_ }

    # WinRE включаем и при неудачном расширении: старого раздела уже нет, новый на месте
    $winReOk = $true
    if ($winReOff -or $winReRevive) {
        $re = $null
        $have = $false
        try { $have = Restore-WinReImage $plan.Group $num } catch { Log $_.Exception.Message 'WARN' }
        if ($have) { $re = Enable-WinRe }
        else { Log (T 'Winre.wim не найден ни в Windows, ни в разделах восстановления: включить среду восстановления нечем.' 'Winre.wim was found neither in Windows nor in the recovery partitions: there is nothing to turn the recovery environment on with.') 'ERR' }
        $winReOk = $null -ne $re
    } else {
        try { $re = Get-WinReLocation } catch { $re = $null }
        if (-not $re) { Log (T 'Среда восстановления (WinRE) выключена, она была выключена и до запуска. Включить: reagentc /enable' 'The recovery environment (WinRE) is off, as it was before the run. To turn it on: reagentc /enable') 'WARN' }
    }
    if ($re -and $plan.Scenario -eq 'B') {
        $p = Get-Partition -DiskNumber $re.Disk -PartitionNumber $re.Partition -ErrorAction SilentlyContinue
        if ($re.Disk -eq $num -and $p -and @($plan.Group | Where-Object { $_.NewOffset -eq [int64]$p.Offset }).Count) { Log (T 'Среда восстановления включена в новом разделе.' 'The recovery environment is on in the new partition.') 'OK' }
        else { Log ((T 'Среда восстановления включена в другом разделе: диск {0}, раздел {1}.' 'The recovery environment is on in another partition: disk {0}, partition {1}.') -f $re.Disk, $re.Partition) 'WARN' }
    }

    if ($resizeError) {
        Log ((T 'Том не расширен: {0}' 'The volume was not extended: {0}') -f $resizeError.Exception.Message) 'ERR'
        if ($plan.Scenario -eq 'B') { Log (T 'Разделы восстановления уже перенесены, свободное место стоит сразу за томом. Перезагрузи ПК и запусти скрипт ещё раз.' 'The recovery partitions are already moved and the free space is right after the volume. Restart the PC and run the script again.') 'WARN' }
        return 1
    }

    $now = Get-Partition -DriveLetter $DriveLetter
    Log ((T '{0}: теперь {1} (было {2}).' '{0}: is now {1} (was {2}).') -f $DriveLetter, (GB $now.Size), (GB $plan.Target.Size)) 'OK'
    if (-not $winReOk) { return 4 }
    Log (T 'Готово.' 'Done.') 'OK'
    return 0
}

if ($Pause) { Set-ConsoleFont }
$exitCode = 1
# Команды модулей (Storage, BitLocker) видят только глобальную настройку: без неё их ошибки при запуске из открытой консоли терялись бы
$oldErrorAction = $global:ErrorActionPreference
$global:ErrorActionPreference = 'Stop'
$script:WimPath = Join-Path $env:windir 'System32\Recovery\Winre.wim'
try {
    $DriveLetter = $DriveLetter.Trim().TrimEnd('\').TrimEnd(':').ToUpperInvariant()
    if ($DriveLetter -notmatch '^[A-Z]$') { throw (T 'Неверная буква диска.' 'Invalid drive letter.') }
    if ($Check) { Write-Output (Get-LayoutCheck); $exitCode = 0 }
    else { $exitCode = [int](@(Invoke-Expand) | Select-Object -Last 1) }
} catch {
    if ($Check) { [Console]::Error.WriteLine($_.Exception.Message) }
    Log ((T 'Ошибка: {0}' 'Error: {0}') -f $_.Exception.Message) 'ERR'
}
finally { $global:ErrorActionPreference = $oldErrorAction }
if ($script:LogFile -and $env:TECH_USB_JOURNAL) {
    # Запуск с флешки техника, который ведёт свой журнал: копия туда, если флешка на месте
    try { Copy-Item -LiteralPath $script:LogFile -Destination (Join-Path (Split-Path -Parent $env:TECH_USB_JOURNAL) ("ExpandDisk-$env:COMPUTERNAME-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')) } catch { }
}
if ($Pause) { Write-Host ''; Read-Host (T 'Нажми Enter, чтобы закрыть окно' 'Press Enter to close the window') | Out-Null }
exit $exitCode
