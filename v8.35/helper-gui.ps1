<#
.SYNOPSIS
    GUI для типовых задач лицензирования Windows (slmgr) и подготовки образа (sysprep).
    Bilingual: Russian / English toggle button in footer.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

Add-Type -ReferencedAssemblies 'System.Windows.Forms' -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public class HelperScreenshotHK : IMessageFilter {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    const int  WM_HOTKEY = 0x0312;
    const int  HK_ID     = 7771;
    const uint MOD_NONE  = 0;
    const uint VK_SNAP   = 0x2C;
    public event EventHandler Triggered;
    public void Register()   { Application.AddMessageFilter(this); RegisterHotKey(IntPtr.Zero, HK_ID, MOD_NONE, VK_SNAP); }
    public void Unregister() { UnregisterHotKey(IntPtr.Zero, HK_ID); Application.RemoveMessageFilter(this); }
    public bool PreFilterMessage(ref Message m) {
        if (m.Msg == WM_HOTKEY && (int)m.WParam == HK_ID) {
            if (Triggered != null) Triggered(this, EventArgs.Empty);
            return true;
        }
        return false;
    }
}
"@
[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)

# ---------- Константы ----------
$WindowsAppId  = '55c92734-d682-4d71-983e-d6ec3f16059f'
$ProGenericKey = 'VK7JG-NPHTM-C97JM-9MPGT-3V66T'
$script:ScriptVersion = 'v8.35'
$OemInfoRegPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation'

# На 64-битной ОС в 32-битном процессе System32 тихо редиректится в SysWOW64.
# Sysnative — виртуальная папка, дающая 32-битному процессу доступ к настоящей System32.
# System32 для исполняемых файлов (с обходом WoW64 для 32-битного процесса).
# Sysnative — виртуальная папка только для 32-битных процессов; 64-битные её не видят.
# Поэтому: EXE берём через Sysnative (чтобы получить 64-битный бинарник),
# а пути к .vbs и прочим СКРИПТАМ/данным — всегда через реальный System32,
# иначе 64-битный cscript.exe не найдёт файл по Sysnative-пути.
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $System32Exe = Join-Path $env:SystemRoot 'Sysnative'   # для EXE: получаем 64-битные
} else {
    $System32Exe = Join-Path $env:SystemRoot 'System32'
}
$System32Real = Join-Path $env:SystemRoot 'System32'       # для скриптов и данных: всегда реальный

$CscriptExe   = Join-Path $System32Exe  'cscript.exe'
$SlmgrVbs     = Join-Path $System32Real 'slmgr.vbs'        # передаётся аргументом в 64-bit cscript
$SppStoreDir  = Join-Path $System32Real 'spp\store\2.0'
$TokensDat    = Join-Path $SppStoreDir 'tokens.dat'
$SysprepExe   = Join-Path $System32Exe  'Sysprep\Sysprep.exe'
$ManageBdeExe = Join-Path $System32Exe  'manage-bde.exe'
$ShutdownExe  = Join-Path $System32Exe  'shutdown.exe'
$DismExe      = Join-Path $System32Exe  'DISM.exe'
$CmdExe       = Join-Path $System32Exe  'cmd.exe'
$ChangepkExe  = Join-Path $System32Exe  'changepk.exe'
$PnpUtilExe   = Join-Path $System32Exe  'pnputil.exe'

# ---------- Язык ----------
$script:Lang = 'RU'

$script:Strings = @{
    RU = @{
        # Форма
        FormTitle         = 'Activation and Sysprep Helper'
        LangBtn           = 'English'
        CopyMode          = 'Только копировать команды в буфер обмена (не выполнять)'
        ClearLog          = 'Очистить лог'
        DownloadLog       = 'Скачать лог'
        BtnScreenshot     = 'Скриншот'
        TipScreenshot     = 'Снять скриншот только окна Helper или активного диалога [PrintScreen]'
        # v7.97: окно «Клиент»
        BtnClient          = 'Клиент'
        TipClient          = 'Перенос данных клиента, очистка временных файлов'
        DlgClientTitle     = 'Клиент'
        DlgClientData      = 'Перенос данных клиента…'
        DlgClientClean     = 'Очистка временных файлов…'
        DlgClientClose     = 'Закрыть'
        DlgCdTitle         = 'Перенос данных клиента'
        DlgCdModeSave      = 'Сохранить данные с этого ПК (перед переустановкой)'
        DlgCdModeRestore   = 'Восстановить данные на этот ПК (после переустановки)'
        DlgCdProfile       = 'Профиль пользователя:'
        DlgCdWhat          = 'Что переносить:'
        DlgCdItemDesktop   = 'Рабочий стол'
        DlgCdItemDocuments = 'Документы'
        DlgCdItemDownloads = 'Загрузки'
        DlgCdItemPictures  = 'Изображения'
        DlgCdItemVideos    = 'Видео'
        DlgCdItemMusic     = 'Музыка'
        DlgCdItemFavorites = 'Избранное (Internet Explorer)'
        DlgCdItemBrowsers  = 'Браузеры: Chrome, Edge, Firefox (закладки, история, профили)'
        DlgCdNote          = 'Копирование идёт в отдельном окне, Helper можно не закрывать. Перенесённые папки (например, Загрузки на D:) и OneDrive тоже копируются. Пароли Chrome/Edge на новой Windows не расшифруются — пусть клиент включит синхронизацию браузера или экспортирует пароли.'
        DlgCdStart         = 'Начать…'
        DlgCdPickSave      = 'Куда сохранить данные клиента (внешний диск)'
        DlgCdPickRestore   = 'Папка с сохранёнными данными (ClientData_…)'
        DlgCdBrowsersOpen  = "Открыты браузеры (Chrome / Edge / Firefox) — их файлы заняты.`n`nДа — закрыть браузеры сейчас`nНет — продолжить как есть`nОтмена — отменить"
        DlgCdConfirm       = "Папок к копированию: {0}`nОбъём: {1}`nСвободно на диске назначения: {2}`n`n{3}`n`nНачать копирование?"
        DlgCdNoSpace       = 'ВНИМАНИЕ: места на диске назначения может не хватить!'
        LogCdMeasure       = 'Перенос данных: подсчёт объёма…'
        MsgCdNothing       = 'Ничего не выбрано.'
        MsgCdNoSources     = 'Нечего копировать: выбранных папок нет.'
        MsgCdRestoreIsProfile = 'Выбрана сама папка профиля, а не папка с сохранёнными данными. Выберите папку ClientData_… (обычно на внешнем диске).'
        MsgCdDestInsideSource = "Папка назначения совпадает с копируемой папкой или находится внутри неё — копирование пошло бы само в себя.`n`nОткуда: {0}`nКуда: {1}`n`nВыберите другую папку (обычно внешний диск)."
        DlgCdRestoreNoInfo = "В выбранной папке нет info.txt — возможно, это не папка с сохранёнными данными (ClientData_…).`n`n{0}`n`nВсё равно вернуть данные из неё?"
        MsgCdStarted       = 'Копирование запущено в отдельном окне. Журнал копирования — в папке:'
        MsgCdBrowserPwd    = 'Напоминание: пароли Chrome/Edge на новой Windows не расшифруются — нужна синхронизация браузера или экспорт паролей.'
        MsgCdCmdDone       = 'Готово. Журнал'
        DlgCleanTitle      = 'Очистка временных файлов'
        DlgCleanNote       = 'Отметьте, что удалить. Занятые файлы пропускаются. Размер посчитан сейчас.'
        CleanUserTemp      = 'Temp пользователей'
        CleanWinTemp       = 'Temp Windows'
        CleanWuCache       = 'Кэш Windows Update'
        CleanRecycle       = 'Корзина (все диски)'
        DlgCleanRun        = 'Удалить выбранное'
        LogCleanMeasure    = 'Очистка: подсчёт размера…'
        LogCleanRun        = 'Очистка временных файлов'
        MsgCleanFreedShort = 'освобождено'
        MsgCleanDone       = 'Очистка завершена. Освобождено: {0}'
        LogScreenshot     = 'Скриншот сохранён:'
        DlgScreenshotTitle = 'Сохранить скриншот'
        Exit              = 'Выход'
        DlgSaveLogTitle   = 'Сохранить лог'
        LogEmpty          = 'Лог пустой, сохранять нечего.'
        LogSaved          = 'Лог сохранён:'
        LogSaveFailed     = 'Не удалось сохранить лог:'
        TipDownloadLog    = 'Сохраняет текущий лог в TXT-файл с версией скрипта, именем компьютера и временем сохранения'
        # Статус плашка
        StatusUnknown     = 'СТАТУС НЕ ПРОВЕРЕН — нажмите "Показать статус" или "Обновить статус-плашку"'
        StatusOK          = '[OK] WINDOWS АКТИВИРОВАНА'
        # Группы
        # Кнопки
        BtnShowStatus     = 'Показать статус (slmgr /dlv)'
        BtnShowKey        = 'Показать ключ активации'
        BtnRefreshBadge   = 'Обновить статус-плашку'
        BtnBitLocker      = 'BitLocker статус'
        BtnCheckActivationServer = 'Проверить сервер активации'
        BtnCreateRestorePoint = 'Точка восстановления'
        BtnRebootNow      = 'Перезагрузить сейчас'
        BtnShutdownNow    = 'Выключить сейчас'
        BtnAbout          = 'Version / About'
        BtnOemInfo        = 'OEM-информация'
        BtnAppxCleanup    = 'Очистка AppX (bloatware)'
        TipAppxCleanup    = 'Показывает список всех provisioned packages. Рекомендуемый bloatware отмечен заранее. Удаление работает на уровне образа — пакеты не вернутся новым пользователям'
        DlgAppxTitle      = 'AppX Cleanup — удаление provisioned packages'
        DlgAppxHeader     = 'Выберите пакеты для удаления. Отмеченные по умолчанию — известный bloatware. Рекомендуется выполнить перед Sysprep.'
        DlgAppxSelectAll  = 'Выбрать всё'
        DlgAppxDeselectAll = 'Снять всё'
        DlgAppxDefaults   = 'Выбрать рекомендуемые'
        DlgAppxRemove     = 'Удалить выбранные'
        DlgAppxClose      = 'Закрыть'
        DlgAppxNoneSelected = 'Ничего не выбрано.'
        DlgAppxConfirm    = "Будет удалено {0} provisioned package(s).`n`nЭто действие нельзя отменить без переустановки Windows.`n`nПродолжить?"
        DlgAppxDone       = "Удалено: {0}`nОшибок: {1}`n`nПодробности в логе."
        DlgAppxTotal      = 'Всего: {0} пакетов'
        DlgAppxSelected   = 'Выбрано для удаления: {0}'
        DlgAppxBloatMark  = '[bloatware]'
        DlgAppxSafeMark   = '[рекомендуем оставить]'
        DlgAppxNoDesc     = 'Нет описания.'
        LogAppxCleanup    = 'AppX Cleanup'
        LogAppxRemoving   = 'Удаляю:'
        LogAppxDone       = 'AppX Cleanup завершён. Удалено: {0}, ошибок: {1}'
        RibBtnAppxCleanup = 'AppX Cleanup'
        BtnRenameJoin     = 'Имя ПК + домен'
        BtnAutopilotHash  = 'Хэш Autopilot'
        BtnDismHealth     = 'DISM: CheckHealth + ScanHealth'
        BtnDismRestore    = 'DISM: ремонт (RestoreHealth)'
        # v8.25: короткие подписи для строк из двух половин
        BtnDismHealthShort  = 'DISM: проверка'
        BtnDismRestoreShort = 'ремонт'
        BtnExpandDisk     = 'Расширить системный диск'
        LogExpandDisk     = 'Расширить системный диск (Expand-SystemDisk.ps1)'
        TipExpandDisk     = 'Если после переноса образа на больший диск свободное место осталось за разделом Recovery: переносит разделы восстановления в конец диска вместе с файлами и расширяет C:. Сначала показывает план и спрашивает подтверждение. Внешние USB-диски не трогает'
        LogDriverRebootNeeded = 'Для завершения установки драйверов нужна перезагрузка.'
        LogDriverNoChange = 'Драйверы добавлены в Windows, но устройства оставлены на текущих: они новее или подходят лучше.'
        LogDriverInstallFail = 'Часть драйверов не установилась, подробности выше.'
        MsgCopyModeDialog = "Включён режим «Только копировать команды», но внутри этого окна он не действует: кнопки выполняют команды по-настоящему.`n`nОткрыть окно?"
        BtnHardwareReport = 'Отчёт по железу'

        BtnDiagnostics    = 'Диагностика Windows'

        BtnCpuGpuDiag     = 'Диагностика CPU / iGPU'

        BtnBiosBeep       = 'Шпаргалка BIOS сигналов'
        TipBiosBeep       = 'Определяет проблему по звуковым сигналам BIOS. Выберите производителя и опишите сигналы — получите диагноз и рекомендации'
        DlgBiosTitle      = 'Диагностика по звуковым сигналам BIOS'
        DlgBiosMfr        = 'Производитель BIOS:'
        DlgBiosDetected   = 'Определён автоматически:'
        DlgBiosSignal     = 'Звуковые сигналы:'
        DlgBiosHint       = 'Длинный = ок. 1 сек, короткий = ок. 0.1 сек'
        DlgBiosDiagnose   = 'Диагностировать'
        DlgBiosClose      = 'Закрыть'
        DlgBiosUnknown    = 'Сигнал не найден в базе. Уточните производителя BIOS или обратитесь к документации платы.'
        LogBiosBeep       = 'Диагностика BIOS сигналов'
        BtnLaptopKeys      = 'Шпаргалка клавиш'
        TipLaptopKeys      = 'Справочник клавиш для диагностики ноутбуков: BIOS/UEFI, загрузочное меню, встроенная диагностика, Recovery и BIOS Recovery. Комбинации с Power не обходят полностью неисправную кнопку питания'
        DlgLaptopKeysTitle = 'Шпаргалка: клавиши диагностики'
        DlgLaptopKeysBrand = 'Производитель ноутбука:'
        DlgLaptopKeysCopy  = 'Копировать'
        DlgLaptopKeysClose = 'Закрыть'
        LogLaptopKeys      = 'Шпаргалка клавиш ноутбуков'
        BtnWindowsErrors    = 'Ошибки Windows'
        # v7.99: Классические окна Windows
        BtnClassicTools    = 'Классические окна'
        BtnTechnicianAgent = 'Claude'
        BtnTechnicianGpt = 'GPT'
        TipTechnicianGpt = 'Запустить агента GPT (Codex) с правами администратора после согласия клиента на отправку диагностики в облако OpenAI. Если у Claude закончились токены.'
        TipTechnicianAgent = 'Запустить AI-Agent с правами администратора после согласия клиента на отправку диагностики в Claude.'
        BtnHandy = 'Голосовой ввод (Handy)'
        TipHandy = 'Запустить Handy с правами администратора для голосового ввода в окно ИИ-агента.'
        DlgAgentCloudConsent = 'Клиент согласен, что диагностика отправляется в облачный сервис ИИ-агента (Claude или OpenAI)?'
        DlgPortableToolMissing = 'Файл {0} не найден. Проверены корень диска Helper и остальные доступные диски.'
        DlgPortableToolFailed = 'Не удалось запустить {0}: {1}'
        ErrDesktopShell = 'Недоступен рабочий стол Проводника. Запуск без повышения невозможен.'
        LogAgentNoGuard = 'На этом диске старый AI-Agent без защиты дисков: агент запущен БЕЗ прав администратора. Обновите AI-Agent.'
        TipClassicTools    = 'Старые окна Windows: панель управления, очистка диска, сетевые подключения, службы, диспетчер устройств и др.'
        DlgClassicTitle    = 'Классические окна Windows'
        LogClassic         = 'Запуск:'
        ClsMissing         = 'Нет в этой редакции Windows'
        ClsGrpSystem       = 'Система'
        ClsGrpManage       = 'Управление'
        ClsGrpNetwork      = 'Сеть'
        ClsGrpDisks        = 'Диски'
        ClsGrpHardware     = 'Оборудование'
        ClsControlPanel    = 'Панель управления'
        ClsSysdm           = 'Свойства системы'
        ClsSysAdvanced     = 'Дополнительные параметры системы'
        ClsSysProtection   = 'Защита системы / восстановление'
        ClsPower           = 'Электропитание'
        ClsMsconfig        = 'Конфигурация системы (msconfig)'
        ClsMsinfo          = 'Сведения о системе'
        ClsAppwiz          = 'Программы и компоненты'
        ClsFeatures        = 'Компоненты Windows'
        ClsTimeDate        = 'Дата и время'
        ClsRegion          = 'Региональные стандарты'
        ClsCompMgmt        = 'Управление компьютером'
        ClsDevMgmt         = 'Диспетчер устройств'
        ClsServices        = 'Службы'
        ClsEventVwr        = 'Просмотр событий'
        ClsTaskSchd        = 'Планировщик заданий'
        ClsResmon          = 'Монитор ресурсов'
        ClsNetplwiz        = 'Учётные записи (netplwiz)'
        ClsLusrmgr         = 'Локальные пользователи и группы'
        ClsCredMgr         = 'Диспетчер учётных данных'
        ClsGpedit          = 'Редактор групповой политики'
        ClsRegedit         = 'Редактор реестра'
        ClsNcpa            = 'Сетевые подключения'
        ClsNetCenter       = 'Центр управления сетями'
        ClsInetcpl         = 'Свойства браузера'
        ClsFirewall        = 'Брандмауэр Windows'
        ClsWf              = 'Брандмауэр (повыш. безопасность)'
        ClsFsmgmt          = 'Общие папки'
        ClsCleanmgr        = 'Очистка диска'
        ClsDiskMgmt        = 'Управление дисками'
        ClsDfrgui          = 'Оптимизация дисков'
        ClsPrinters        = 'Устройства и принтеры'
        ClsSound           = 'Звук'
        ClsMouse           = 'Мышь'
        TipWindowsErrors    = 'Справочник кодов ошибок Windows: активация, DISM, обновления, загрузка. Введите код в любом формате — получите расшифровку и рекомендации'
        DlgWinErrTitle      = 'Шпаргалка: коды ошибок Windows'
        DlgWinErrInputLabel = 'Введите код ошибки (0xC004C003, C004C003, -1073430525, 80070005):'
        DlgWinErrDecode     = 'Расшифровать'
        DlgWinErrCopy       = 'Копировать'
        DlgWinErrClose      = 'Закрыть'
        DlgWinErrUnknown    = 'Код не найден в базе. Проверьте формат или обратитесь к документации.'
        DlgWinErrMeaning    = 'Что это:'
        DlgWinErrCauses     = 'Причины:'
        DlgWinErrActions    = 'Действия:'
        LogWindowsErrors    = 'Шпаргалка: коды ошибок Windows'
        ChkMonitor         = 'Монитор'
        DlgMonitorCheatBrand = 'Производитель монитора:'
        LogMonitorCheat    = 'Шпаргалка диагностики мониторов'
        TipCpuGpuDiag     = 'Проверяет состояние процессора и встроенной графики (iGPU): видна ли iGPU Windows, есть ли конфликт с дискретной картой, коды ошибок в диспетчере устройств'
        LogCpuGpuDiag     = 'Диагностика CPU / iGPU'

        # Лог — CPU/iGPU диагностика
        LogCpuSection         = '  ПРОЦЕССОР'
        LogCpuNoData          = '  Не удалось получить данные CPU'
        LogGpuSection         = '  ВИДЕОАДАПТЕРЫ'
        LogGpuNoData          = '  Видеоадаптеры не найдены!'
        LogIgpuSection        = '  АНАЛИЗ iGPU'
        LogIgpuNoF            = '  Процессор без iGPU (суффикс F или AMD без G-серии) — это нормально.'
        LogIgpuFound          = '  iGPU обнаружена'
        LogIgpuGenericWarn    = '  ВНИМАНИЕ: один из адаптеров работает на базовом драйвере Microsoft.'
        LogIgpuGenericFix     = '  Установите драйвер Intel/AMD с сайта производителя.'
        LogIgpuNotVisible     = '  iGPU в Windows НЕ ВИДНА.'
        LogIgpuExpected       = '  По модели CPU должна быть:'
        LogIgpuNoDiscrete     = '  Дискретная карта тоже не найдена. Возможны проблемы с драйверами.'
        LogIgpuBiosCause      = '  ВЕРОЯТНАЯ ПРИЧИНА — iGPU отключена в BIOS:'
        LogIgpuBiosCheck      = '  Войдите в BIOS (с дискретной карты) и проверьте:'
        LogIgpuBiosLine1      = '    > Advanced -> System Agent -> Graphics Configuration'
        LogIgpuBiosLine2      = '      Primary Display      = Auto или IGFX'
        LogIgpuBiosLine3      = '      Internal Graphics     = Enabled'
        LogIgpuBiosLine4      = '      iGPU Multi-Monitor    = Enabled'
        LogIgpuCode43         = '  Если после включения в BIOS iGPU появится с ошибкой Code 43 —'
        LogIgpuCode43b        = '  это аппаратная неисправность iGPU/процессора.'
        LogIgpuCmos           = '  Если не появится вообще — проверьте батарейку CMOS (CR2032),'
        LogIgpuCmosB          = '  сбросьте BIOS через джампер на плате.'
        LogPostSection        = '  СПРАВКА: BIOS POST-сигналы (AMI)'
        LogPost1              = '  1 длинный + 2 коротких = ошибка видеокарты (dGPU)'
        LogPost2              = '  1 длинный + 3 коротких = ошибка видеопамяти / iGPU'
        LogPost3              = '  1 длинный + 8 коротких = тест видео не прошёл (Display test failure)'
        LogPost4              = '  Непрерывный сигнал     = проблема с RAM или питанием'
        LogTempUnavail        = '  Температура: недоступна через WMI (нормально для многих систем)'
        LogTempCritical       = '  ВНИМАНИЕ: критическая температура! Проверьте охлаждение.'
        LogLoadNow            = '  Загрузка сейчас:'
        LogCoresFreq          = '  Ядер физических / логических   Частота:'
        LogMhz                = 'МГц'
        # Лог — Event Log анализ
        LogEvtNoErrors        = 'Критических событий за последние 7 дней не найдено.'
        LogEvtCritical        = '  Оценка: КРИТИЧНО — много ошибок, требуется диагностика'
        LogEvtWarning         = '  Оценка: ВНИМАНИЕ — есть повторяющиеся ошибки'
        LogEvtMinor           = '  Оценка: НЕЗНАЧИТЕЛЬНО — единичные ошибки'
        LogEvtOk              = '  Оценка: OK — только предупреждения'
        LogEvtTopErrors       = '  ТОП ИСТОЧНИКОВ ОШИБОК:'
        LogEvtTopWarnings     = '  ТОП ИСТОЧНИКОВ ПРЕДУПРЕЖДЕНИЙ:'
        LogEvtDetails         = '  ДЕТАЛИ ПОСЛЕДНИХ ОШИБОК:'
        LogEvtAnalysis        = '  АНАЛИЗ СИСТЕМНЫХ СОБЫТИЙ  (последние 7 дней)'
        # Лог — Сеть
        LogDnsOk              = 'DNS-кэш сброшен.'
        LogActTroubleOk       = 'Activation Troubleshooter запущен.'
        # Лог — Battery/DxDiag
        LogBatteryNA          = 'Не удалось создать отчёт. Возможно это не ноутбук.'
        LogDxNotCreated       = 'Отчёт не создан за 30 секунд.'
        # Лог — AppX
        LogAppxNone           = 'Provisioned packages не найдены.'
        # Лог — Storage
        LogStorageRst         = 'ОБНАРУЖЕН Intel RST / VMD / RAID.'
        LogStorageRstRisk     = 'Риск появляется в Acronis / WinPE / чистой установке Windows: диск может не отображаться без storage-драйвера.'
        LogStorageAhci        = 'Обнаружен обычный AHCI/SATA storage-режим. Риск для WinPE/Windows Setup обычно низкий.'
        LogStorageNvme        = 'Обнаружены NVMe-диски без явного Intel RST/VMD-контроллера. Обычно Windows Setup/WinPE видят такие диски штатно.'
        LogStorageUnknown     = 'Явный VMD/RAID/AHCI/NVMe режим не определён. Для deploy лучше проверить видимость диска в WinPE.'
        LogStorageErrors      = 'Есть реальные ошибки storage-устройств:'
        LogStorageOk          = 'Реальных ошибок storage-контроллеров не найдено.'
        # Лог — общее
        LogProblemFound       = '  Проблема обнаружена:'
        TipDiagnostics    = 'Инструменты диагностики Windows: Event Log, SFC, chkdsk, Memory Diagnostic, Windows Update, Pending Reboot, Battery Report, DirectX, Activation Troubleshooter'
        DlgDiagTitle      = 'Диагностика Windows'
        # Группы диалога
        DlgDiagGrpSystem  = 'Системные события'
        DlgDiagGrpFiles   = 'Файлы и память'
        DlgDiagGrpUpdate  = 'Обновления и состояние'
        DlgDiagGrpHw      = 'Оборудование и отчёты'
        # Кнопки
        BtnDiagEventLog   = 'Последние ошибки (Event Log)'
        BtnDiagSfc        = 'SFC /scannow'
        BtnDiagChkdsk     = 'Проверка диска (chkdsk)'
        BtnDiagMemory     = 'Диагностика памяти (RAM)'
        BtnDiagWinUpdate  = 'Статус Windows Update'
        BtnDiagPendingReboot = 'Pending Reboot статус'
        BtnDiagBattery    = 'Battery Report (ноутбук)'
        BtnDiagDxDiag     = 'DirectX диагностика'
        BtnDiagSmart      = 'Здоровье дисков (SMART)'
        BtnDiagActTrouble = 'Устранение проблем активации'
        BtnDiagClose      = 'Закрыть'
        # Подсказки
        TipDiagEventLog   = 'Ошибки и предупреждения журнала System за 7 дней с пояснениями, без открытия Event Viewer'
        TipDiagSfc        = 'Запускает System File Checker в отдельном окне. Проверяет и восстанавливает повреждённые системные файлы (~10-30 мин)'
        TipDiagChkdsk     = 'CHKDSK /scan — онлайн-проверка диска C: без перезагрузки. Или запланировать полную проверку при следующей загрузке'
        TipDiagMemory     = 'Запускает Windows Memory Diagnostic — проверка RAM при следующей перезагрузке. Полезно при нестабильной работе'
        TipDiagWinUpdate  = 'Показывает последние 10 установленных обновлений и статус ожидающих'
        TipDiagPendingReboot = 'Проверяет реестровые ключи на наличие незавершённых операций требующих перезагрузки. Важно проверить перед Sysprep'
        TipDiagBattery    = 'Отчёт о батарее: износ, заряд, тренд ёмкости, оценка состояния. Сохраняет краткий TXT и полный HTML-отчёт рядом. Только для ноутбуков'
        TipDiagDxDiag     = 'dxdiag /x — создаёт полный XML и понятный TXT-отчёт: видеокарта, драйвер, Direct3D, предупреждения и явные проблемы'
        TipDiagActTrouble = 'Запускает встроенный мастер устранения проблем с активацией Windows (msdt.exe)'
        # Лог
        LogDiagEventLog   = 'Последние ошибки System Event Log'
        LogDiagSfc        = 'SFC /scannow — запускаю в отдельном окне...'
        LogDiagChkdsk     = 'CHKDSK диагностика'
        LogDiagMemory     = 'Windows Memory Diagnostic'
        LogDiagWinUpdate  = 'Статус Windows Update'
        LogDiagPendingReboot = 'Проверка Pending Reboot'
        LogDiagBattery    = 'Battery Report'
        LogDiagDxDiag     = 'DirectX диагностика'
        # v7.94: здоровье дисков (SMART)
        LogDiagSmart      = 'Здоровье дисков (SMART)'
        SmartNoDisks      = 'Физические диски не найдены (Get-PhysicalDisk недоступен).'
        SmartRptTitle     = 'ОТЧЁТ О ЗДОРОВЬЕ ДИСКОВ'
        SmartRptSaveTitle = 'Сохранить отчёт о дисках'
        SmartRptSaved     = 'Отчёт о дисках сохранён:'
        SmartDisk         = 'Диск'
        SmartModel        = 'Модель'
        SmartType         = 'Тип'
        SmartSize         = 'Объём'
        SmartBus          = 'Подключение'
        SmartHealth       = 'Состояние (Windows)'
        SmartPredict      = 'Прогноз отказа (SMART)'
        SmartWear         = 'Износ SSD'
        SmartTemp         = 'Температура'
        SmartHours        = 'Наработка'
        SmartCycles       = 'Включений'
        SmartReadErr      = 'Неисправл. ошибки чтения'
        SmartWriteErr     = 'Неисправл. ошибки записи'
        SmartVerdict      = 'Итог'
        SmartVerdictOk    = 'НОРМА'
        SmartVerdictWarn  = 'ВНИМАНИЕ'
        SmartVerdictBad   = 'ЗАМЕНИТЬ ДИСК'
        SmartVerdictUnknown = 'НЕДОСТАТОЧНО ДАННЫХ (состояние диска неизвестно)'
        SmartReasonPredict= 'SMART предупреждает о скором отказе'
        SmartReasonHealth = 'Windows считает диск неисправным'
        SmartReasonWarnH  = 'Windows сообщает о проблеме с диском'
        SmartReasonWear   = 'износ {0}%'
        SmartReasonErr    = 'неисправленные ошибки: {0}'
        SmartReasonTemp   = 'высокая температура: {0} °C'
        SmartNoCounters   = 'Счётчики SMART недоступны (нет прав администратора, или диск за контроллером RST/VMD/RAID или USB) - оценка только по статусу Windows.'
        SmartYes          = 'ДА'
        SmartNo           = 'нет'
        SmartNA           = 'н/д'
        SmartHoursUnit    = 'ч'
        SmartSummary      = 'Дисков проверено: {0}. Норма: {1}, внимание: {2}, заменить: {3}, недостаточно данных: {4}.'
        LogDiagActTrouble = 'Activation Troubleshooter'
        # Диалоги chkdsk
        DlgChkdskTitle    = 'Проверка диска (chkdsk)'
        DlgChkdskOnline   = 'Онлайн-проверка /scan (без перезагрузки, ~5-15 мин)'
        DlgChkdskFull     = 'Полная проверка при следующей загрузке (/f /r)'
        DlgChkdskRun      = 'Запустить'
        DlgChkdskClose    = 'Отмена'
        DlgChkdskScheduled = 'Полная проверка диска C: запланирована при следующей загрузке.'
        MsgPendingNo      = 'Отложенных операций не обнаружено. Перезагрузка не требуется.'
        MsgPendingYes     = 'Обнаружены незавершённые операции — рекомендуется перезагрузка перед Sysprep!'
        MsgMemoryScheduled = 'Диагностика памяти запланирована при следующей перезагрузке.'
        MsgDxDiagDone     = 'DirectX диагностика завершена. Краткий отчёт открыт.'
        MsgBatteryDone    = 'Battery report сохранён и открыт в Notepad.'
        BatteryRptSaveTitle = 'Сохранить отчёт о батарее'
        BatteryRptSaved     = 'Отчёт сохранён:'
        BatteryRptTitle     = 'ОТЧЁТ О БАТАРЕЕ'
        BatteryRptHdrInfo   = 'ИНФОРМАЦИЯ О БАТАРЕЕ'
        BatteryRptHdrState  = 'ТЕКУЩЕЕ СОСТОЯНИЕ'
        BatteryRptHdrTrend  = 'ТРЕНД ЁМКОСТИ'
        BatteryRptHdrLife   = 'ОЦЕНКА ВРЕМЕНИ РАБОТЫ'
        BatteryRptModel     = 'Модель'
        BatteryRptMfg       = 'Производитель'
        BatteryRptChem      = 'Химия'
        BatteryRptCycles    = 'Число циклов'
        BatteryRptDesign    = 'Дизайн-ёмкость'
        BatteryRptFull      = 'Полная ёмкость'
        BatteryRptWear      = 'Износ'
        BatteryRptCharge    = 'Текущий заряд'
        BatteryRptStatus    = 'Статус'
        BatteryRptRate      = 'Ток разряда'
        BatteryRptVoltage   = 'Напряжение'
        BatteryRptActiveEst = 'Активная нагрузка'
        BatteryRptStandby   = 'Реж. ожидания (подкл.)'
        BatteryRptStatCharging    = 'Зарядка'
        BatteryRptStatDischarging = 'Разряд'
        BatteryRptStatAC    = 'Питание от сети'
        BatteryRptStatUnknown = 'Неизвестно'
        BatteryRptNA        = 'н/д'
        BatteryRptMwhUnit   = 'мВт·ч'
        BatteryRptMwUnit    = 'мВт'
        BatteryRptMvUnit    = 'мВ'
        BatteryRptMinUnit   = 'мин'
        BatteryRptHUnit     = 'ч'
        BatteryRptHealth    = 'Здоровье батареи'
        BatteryRptHdrVerdict  = 'ОЦЕНКА'
        BatteryRptVerdictOK   = 'OK — батарея в хорошем состоянии (>=80%)'
        BatteryRptVerdictWarn = 'ВНИМАНИЕ — заметный износ (60-79%)'
        BatteryRptVerdictBad  = 'ПЛОХО — высокий износ (<60%)'
        BatteryRptNoteNoHtml  = 'Примечание: полный HTML-отчёт (powercfg /batteryreport) не сохраняется.'
        BatteryRptNoteHtmlSaved = 'HTML-отчёт (powercfg) сохранён рядом с этим файлом.'
        BatteryRptHtmlSaved   = 'HTML-отчёт:'
        MsgNoUpdates      = 'Нет данных об обновлениях.'
        MsgNoErrors       = 'Критических ошибок за последние 7 дней не найдено.'
        BtnNetworkTools   = 'Сеть / DNS'
        TipNetworkTools   = 'Инструменты диагностики и сброса сети: DNS, Winsock, IP, ping, tracert, прокси'
        RibBtnNetwork     = 'Сеть / DNS'
        RibSecNetwork     = 'Сеть'
        # Диалог сети
        DlgNetTitle       = 'Сеть / DNS — диагностика и сброс'
        DlgNetFlushDns    = 'Сброс DNS-кэша (ipconfig /flushdns)'
        DlgNetWinsock     = 'Сброс Winsock (netsh winsock reset + перезагрузка)'
        DlgNetIpReset     = 'Сброс IP-стека (netsh int ip reset + перезагрузка)'
        DlgNetRelease     = 'Release + Renew IP (ipconfig /release /renew)'
        DlgNetRunSelected = 'Выполнить выбранное'
        DlgNetStatus      = 'Сетевой статус'
        DlgNetProxy       = 'Показать прокси'
        DlgNetPingLabel   = 'Ping:'
        DlgNetTracertLabel = 'Tracert:'
        DlgNetGoBtn       = 'GO'
        DlgNetClose       = 'Закрыть'
        DlgNetNoneSelected = 'Ничего не выбрано.'
        DlgNetWinsockNote = 'Winsock и/или IP reset: после выполнения нужна перезагрузка!'
        LogNetTools       = 'Сеть / DNS'
        LogNetFlushDns    = 'Сброс DNS-кэша...'
        LogNetWinsock     = 'Сброс Winsock...'
        LogNetIpReset     = 'Сброс IP-стека...'
        LogNetRelease     = 'Release IP...'
        LogNetRenew       = 'Renew IP...'
        LogNetStatus      = 'Сетевой статус'
        LogNetProxy       = 'Настройки прокси'
        LogNetPing        = 'Ping'
        LogNetTracert     = 'Tracert'
        LogNetRebootNeeded = 'Требуется перезагрузка для применения изменений.'
        # Hosts File
        DlgHostsBtnHosts   = 'Файл hosts'
        # v7.95: Пароли Wi-Fi
        DlgWifiBtn         = 'Пароли Wi-Fi'
        DlgWifiTitle       = 'Пароли Wi-Fi'
        DlgWifiNote        = 'Сохранённые сети Wi-Fi этого ПК. Перед переустановкой — сохранить, после — восстановить.'
        DlgWifiShow        = 'Показать сети и пароли'
        DlgWifiExport      = 'Сохранить в папку…'
        DlgWifiImport      = 'Восстановить из папки…'
        DlgWifiClose       = 'Закрыть'
        DlgWifiPickExport  = 'Куда сохранить сети Wi-Fi (например, флешка)'
        DlgWifiPickImport  = 'Папка с сохранёнными сетями Wi-Fi (WiFi_ИМЯПК_дата)'
        LogWifiShow        = 'Wi-Fi: сохранённые сети и пароли'
        LogWifiExport      = 'Wi-Fi: сохранение сетей в папку'
        LogWifiImport      = 'Wi-Fi: восстановление сетей из папки'
        MsgWifiNoWlan      = 'Wi-Fi недоступен: служба WLAN не запущена, на ПК нет Wi-Fi адаптера или он отключён в диспетчере устройств.'
        MsgWifiNone        = 'Сохранённых сетей Wi-Fi нет.'
        MsgWifiNoKey       = '(без пароля / корпоративная сеть)'
        MsgWifiCount       = 'Сетей Wi-Fi: {0}'
        MsgWifiExported    = 'Сохранено сетей Wi-Fi: {0}. Папка:'
        MsgWifiPlainWarn   = 'Внимание: в этих файлах пароли открытым текстом. Не оставляйте флешку у посторонних.'
        MsgWifiNoFiles     = 'В выбранной папке нет файлов сетей Wi-Fi (*.xml).'
        MsgWifiImported    = 'Восстановлено сетей Wi-Fi: {0}, не удалось: {1}.'
        TipHostsFile       = 'Просмотр, редактирование и управление файлом hosts: добавление, удаление, вкл/выкл записей, бэкап, сброс'
        DlgHostsTitle      = 'Файл hosts — управление записями'
        DlgHostsColIP      = 'IP-адрес'
        DlgHostsColHost    = 'Hostname'
        DlgHostsColActive  = 'Статус'
        DlgHostsActive     = 'Активна'
        DlgHostsCommented  = 'Выключена'
        DlgHostsLblIP      = 'IP:'
        DlgHostsLblHost    = 'Хост:'
        DlgHostsBtnAdd     = 'Добавить'
        DlgHostsBtnRemove  = 'Удалить'
        DlgHostsBtnToggle  = 'Вкл / Выкл'
        DlgHostsBtnNotepad = 'Открыть в Notepad'
        DlgHostsBtnBackup  = 'Бэкап'
        DlgHostsBtnReset   = 'Сбросить к умолчанию'
        DlgHostsBtnReload  = 'Обновить'
        DlgHostsBtnClose   = 'Закрыть'
        DlgHostsNoSelect   = 'Выберите строку в списке.'
        DlgHostsResetQ     = "Сбросить hosts к стандартному содержимому Windows?`n`nВсе пользовательские записи будут удалены."
        DlgHostsResetTitle = 'Сброс hosts'
        DlgHostsInvalidIP  = 'Введите IP-адрес.'
        DlgHostsInvalidHost = 'Введите имя хоста.'
        DlgHostsDupEntry   = 'Такая запись уже существует в файле hosts.'
        LogHostsSection    = 'Hosts File'
        LogHostsBackup     = 'Создаю бэкап hosts...'
        LogHostsBackupOk   = 'Бэкап создан:'
        LogHostsReset      = 'Сброс hosts к умолчанию...'
        LogHostsResetOk    = 'Hosts сброшен к умолчанию Windows.'
        LogHostsAdd        = 'Добавлена запись hosts:'
        LogHostsRemove     = 'Удалена запись hosts:'
        LogHostsToggle     = 'Переключена запись hosts:'
        BtnExportDrivers  = 'Экспорт всех драйверов'
        BtnInstallDrivers = 'Установить драйверы из папки'
        BtnInstallDriversShort = 'Из папки'
        BtnDriverUpdate   = 'Драйверы: WU'
        DlgDriverUpdateTitle = 'Драйверы: Windows Update + каталог Microsoft'
        BtnStorageCheck   = 'Проверка диска / VMD'
        BtnTpmSecureBoot  = 'TPM / Secure Boot'
        BtnClearLocalLicense = 'Очистить локальную лицензию'
        BtnInstallKey     = 'Установить ключ + активировать'
        BtnTroubleshootActivation = 'Исправить активацию'
        BtnRemoveKey      = 'Удалить ключ (upk + cpky)'
        BtnUpgradeNormal  = 'Upgrade Home -> Pro обычный режим'
        BtnUpgradeAudit   = 'Upgrade Home -> Pro audit mode'
        BtnUpgradeW11     = 'Upgrade Windows 10 -> 11 (с обходом)'
        TipUpgradeW11     = 'Прописывает обход TPM/CPU в реестр, скачивает Windows 11 Installation Assistant (~4MB) и запускает тихую установку. Работает на несовместимом железе'
        BtnResetTokens    = 'Сброс tokens.dat + активация'
        BtnGetDti         = 'Получить Installation ID (dti)'
        BtnActivationPortal = 'Сайт активации Microsoft'
        BtnApplyCid       = 'Применить Confirmation ID (atp)'
        BtnRearm          = 'Rearm (? из 3)'
        TipRearm          = 'slmgr /rearm — сбрасывает grace-период (до 3 раз за всё время). Требует перезагрузки. Счётчик показывает сколько попыток осталось'
        BtnSysprepGui     = 'Sysprep (GUI)'
        BtnSysprepGen     = 'Sysprep generalize / oobe / shutdown'
        BtnShareDrive     = 'Расшаривание диска'
        BtnConnectDrive   = 'Подключение расшаренного диска'
        BtnShareInfo      = 'Данные подключения'
        # Диалоги — ввод ключа
        DlgKeyTitle       = 'Product Key'
        DlgKeyPrompt      = 'Введите ключ продукта в формате XXXXX-XXXXX-XXXXX-XXXXX-XXXXX:'
        DlgKeyInvalid     = 'Неверный формат. Ожидается 5 групп по 5 символов A-Z/0-9 через дефис.'
        # Диалоги — ключ из файла WinKeys\WinKeys Pro.txt / WinKeys Home.txt
        DlgKeySourceTitle = 'Источник ключа'
        DlgKeySourcePrompt = 'Откуда взять ключ продукта?'
        BtnKeyManual      = 'Ввести вручную'
        BtnKeyFromFile    = 'Взять из файла Pro'
        BtnKeyFromFileHome = 'Взять из файла Home'
        DlgKeyFileNotFound = 'Файл {0} не найден ни в папке Helper, ни в корне дисков. Положите его в папку WinKeys рядом с helper-gui.ps1 или укажите файл вручную.'
        DlgKeyFileConfirm = "Ключ из файла:`n`n{0}`n`nФайл: {1}`nСтрока: {2}`nДоступно ключей: {3}`n`nУстановить и активировать?"
        DlgKeysExhaustedTitle = 'Ключи закончились'
        DlgKeysExhausted  = "В файле {0} не осталось доступных ключей.`n`nВсего: {1}, использовано: {2}, неверных: {3}.`n`nДобавьте новые ключи в файл."
        LogKeyFileUsing   = 'Ключ взят из файла {0}, строка {1}'
        LogKeyFileError   = 'Не удалось прочитать файл ключей:'
        LogKeyFileMarked  = 'Ключ помечен в файле как {0}'
        LogKeyFileMarkFailed = 'Не удалось записать пометку в файл ключей:'
        LogKeysLow        = 'Внимание: в файле ключей осталось доступных ключей: {0}'
        # Диалоги — CID
        DlgCidTitle       = 'Confirmation ID'
        DlgCidPrompt      = 'Введите Confirmation ID (только цифры и дефисы, минимум 48 цифр):'
        DlgCidInvalid     = 'CID должен содержать только цифры и дефисы (минимум 48 цифр).'
        DlgCidShort       = 'CID слишком короткий (нужно минимум 48 цифр).'
        # Диалоги — подтверждения
        Confirm           = 'Подтверждение'
        Cancelled         = 'Отменено пользователем.'
        DlgRemoveKey      = 'Удалить текущий ключ продукта из системы и реестра?'
        DlgAtoFailed      = "slmgr /ato не выполнил активацию.`n`nОткрыть Параметры → Активация?`n`nWindows активирует ключ через собственный механизм. Ключ уже установлен — вводить повторно не нужно."
        DlgClearLocalLicense = "Это не удалит цифровую лицензию, привязанную к железу на серверах Microsoft.`n`nБудут очищены только локальные данные:`n• slmgr /upk — удалить установленный ключ из системы`n• slmgr /cpky — удалить ключ из реестра`n`nИспользуйте это перед master-образом только если понимаете последствия.`n`nПродолжить?"
        DlgClearLocalLicenseTitle = 'Очистка локальной лицензии'
        DlgResetTokens    = "Будет выполнено:`n`n• остановка службы sppsvc`n• создание бэкапа всей папки spp\store\2.0`n• переименование tokens.dat`n• перезапуск службы`n• slmgr /ato + /xpr`n`nПродолжить?"
        DlgBitLockerDisable = "BitLocker включён или диск зашифрован.`n`nОтключить BitLocker для системного диска?`n`nВажно: это запустит расшифровку диска, процесс может занять длительное время."
        DlgBitLockerDisableTitle = 'Отключение BitLocker'
        DlgCreateRestorePoint = "Создать точку восстановления системы сейчас?`n`nРекомендуется перед sysprep, upgrade редакции и сбросом tokens.dat."
        DlgRestorePointTitle = 'Точка восстановления'
        DlgRebootNow      = "Перезагрузить компьютер сейчас?`n`nНесохранённые данные будут потеряны."
        DlgShutdownNow    = "Выключить компьютер сейчас?`n`nНесохранённые данные будут потеряны."
        DlgRebootAfterDism = "Смена редакции завершена успешно.`n`nДля завершения операции нужно перезагрузить компьютер."
        DlgPowerTitle     = 'Питание'
        DlgAboutTitle     = 'О программе'
        DlgOemInfoTitle   = 'OEMInformation'
        DlgOemInfoHint    = "Поля OEMInformation будут записаны в HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation.`nПустые поля удаляют соответствующий параметр. Для логотипа лучше использовать BMP."
        DlgRenameJoinTitle = 'Rename / Domain Join'
        DlgRenameJoinHint = 'Введите новое имя компьютера и/или домен. Если домен указан — будет выполнен domain join через Add-Computer. После операции обычно нужна перезагрузка.'
        DlgAutopilotTitle = 'Hardware hash / Autopilot'
        DlgAutopilotMode  = "Выберите режим:`n`nYES — экспортировать hardware hash в CSV`nNO — запустить online registration через Get-WindowsAutoPilotInfo -Online`nCANCEL — отмена"
        DlgAutopilotInstall = "Get-WindowsAutoPilotInfo не найден.`n`nУстановить скрипт из PowerShell Gallery для текущего пользователя?"
        DlgHardwareReportTitle = 'Сохранить отчёт по железу'
        DlgExportDriversFolder = 'Выберите папку для экспорта драйверов'
        DlgInstallDriversFolder = 'Выберите папку с драйверами INF'
        DlgSysprepGui     = 'Запустить Sysprep GUI?'
        DlgSysprepGen     = "ВНИМАНИЕ:`n`n• Sysprep /generalize обнулит идентификаторы системы.`n• /shutdown выключит ПК сразу после завершения.`n• При следующем запуске машина войдёт в OOBE.`n• Несохранённые данные будут потеряны.`n`nТочно продолжить?"
        DlgSysprepGenTitle= 'Подтверждение Sysprep generalize'
        DlgScriptNotFound = "Скрипт не найден:`n{0}`n`nПоложите {1} в папку Helper."
        DlgSysprepFinal   = "Введите слово 'YES' (заглавными) для подтверждения generalize+shutdown:"
        DlgSysprepFinalTitle = 'Финальное подтверждение'
        DlgSysprepFinalInvalid = 'Введите ровно YES (заглавными) для подтверждения.'
        DlgUpgradeNormal  = "Запустить апгрейд редакции Home -> Pro через changepk.exe?`n`nМетод для ОБЫЧНОГО режима Windows. В Audit Mode не работает — используйте кнопку DISM.`n`nGeneric-ключ $ProGenericKey только меняет редакцию, не активирует. Потребуется перезагрузка."
        DlgUpgradeNormalTitle = 'Upgrade редакции через changepk'
        DlgUpgradeAudit   = "Запустить апгрейд редакции Home -> Pro через DISM?`n`nУниверсальный метод, работает И в Audit Mode, И в обычном режиме. Процесс 10-30 минут, выполняется в отдельном cmd-окне.`n`nGeneric-ключ $ProGenericKey только меняет редакцию, не активирует. Потребуется перезагрузка."
        DlgUpgradeAuditTitle = 'Upgrade редакции через DISM'
        # Лог — заголовки операций
        LogShowStatus     = 'Текущий статус активации'
        LogShowKey        = 'Получение ключа продукта'
        LogRefreshBadge   = 'Статус-плашка обновлена.'
        LogBitLocker      = 'Проверка BitLocker'
        LogCheckActivationServer = 'Проверка сервера активации Microsoft'
        LogCreateRestorePoint = 'Создание точки восстановления'
        LogRebootNow      = 'Перезагрузка компьютера'
        LogShutdownNow    = 'Выключение компьютера'
        LogAbout          = 'Version / About'
        LogOemInfo        = 'OEMInformation'
        LogRenameJoin     = 'Rename / Domain Join'
        LogAutopilotHash  = 'Hardware hash / Autopilot'
        LogDismHealth     = 'DISM проверка целостности образа'
        LogHardwareReport = 'Отчёт по железу'
        LogProblemDevices = 'Проверка драйверов / проблемных устройств'
        LogExportDrivers  = 'Экспорт всех драйверов'
        LogInstallDrivers = 'Установка драйверов из папки'
        LogStorageCheck   = 'Storage / RAID / VMD check'
        LogTpmSecureBoot  = 'TPM / Secure Boot'
        LogClearLocalLicense = 'Очистка локальной лицензии'
        LogInstallKey     = 'Установка ключа + активация + проверка'
        LogOpenActivationSettings = 'Открытие Параметры → Активация'
        LogTroubleshootActivation = 'Открытие Параметры → Активация (исправить активацию)'
        LogMsdtNotFound           = 'msdt.exe не найден — открываю Параметры → Активация'
        LogRemoveKey      = 'Удаление ключа продукта'
        LogUpgradeNormal  = 'Upgrade -> Pro через changepk'
        LogUpgradeAudit   = 'Upgrade -> Pro через DISM'
        LogResetTokens    = 'Сброс tokens.dat и активация'
        LogGetDti         = 'Installation ID для тел. активации'
        LogOpenActivationPortal = 'Открытие сайта активации Microsoft'
        LogPortalOpened   = 'Сайт активации Microsoft открыт:'
        LogPortalFailed   = 'Не удалось открыть сайт активации Microsoft:'
        LogActivationPortalHelp = 'Инструкция: на сайте Microsoft введи Installation ID из предыдущего шага. Сайт выдаст Confirmation ID. Вернись в этот скрипт и нажми «Применить Confirmation ID (atp)». Installation ID не вводится в окно Confirmation ID.'
        LogApplyCid       = 'Применение CID + активация + проверка'
        LogSysprepGui     = 'Sysprep GUI'
        LogSysprepGen     = 'Sysprep generalize/oobe/shutdown'
        LogShareDrive     = 'Расшаривание диска (Share-Drive.cmd)'
        LogConnectDrive   = 'Подключение расшаренного диска (Connect-Drive.cmd)'
        LogScriptStarted  = 'Скрипт запущен в отдельном окне консоли.'
        LogShareInfo      = 'Открываю папку с данными подключения:'
        # Лог — сообщения
        LogKeyResults     = 'Результаты поиска ключа продукта:'
        LogOemKey         = '  OEM-ключ (BIOS/UEFI):'
        LogOemNotFound    = '  OEM-ключ (BIOS/UEFI): не найден'
        LogRegKeyGeneric  = '  DigitalProductId:'
        LogRegKeyDigital  = '  (цифровая лицензия — реальный ключ не хранится в реестре)'
        LogRegKey         = '  DigitalProductId (реестр):'
        LogRegNotFound    = '  DigitalProductId: не удалось декодировать'
        LogPartial        = '  Последние 5 символов:'
        LogLicType        = '  Тип лицензии:'
        LogKeyCopied      = 'Ключ скопирован в буфер обмена:'
        LogNoKeyToCopy    = 'Нет подходящего ключа для копирования.'
        LogStoppingSppsvc = 'Останавливаю sppsvc...'
        LogSppsvcStopped  = 'sppsvc остановлен.'
        LogSppsvcStopFail = 'Не удалось остановить sppsvc:'
        LogBackupCreated  = 'Бэкап создан:'
        LogTokensNotFound = 'tokens.dat не найден (возможно, уже сброшен).'
        LogBackupFolderFail = 'Не удалось создать бэкап папки spp\store\2.0:'
        LogBitLockerDrive = 'Системный диск:'
        LogBitLockerProtection = 'Protection status:'
        LogBitLockerConversion = 'Conversion status:'
        LogBitLockerEncrypted = 'Зашифровано:'
        LogBitLockerLocked = 'Lock status:'
        LogBitLockerRaw = 'Вывод manage-bde -status:'
        LogBitLockerNotEnabled = 'BitLocker не включён или диск уже расшифрован. Отключение не требуется.'
        LogBitLockerUnknown = 'Не удалось надёжно определить состояние BitLocker. Автоотключение не выполнено.'
        LogBitLockerOffStarted = 'Команда отключения BitLocker запущена. Дождитесь завершения расшифровки.'
        LogManageBdeNotFound = 'manage-bde.exe не найден.'
        LogActivationServerTarget = 'Проверяю TCP-доступ:'
        LogActivationServerOk = 'Сервер активации доступен по TCP/443.'
        LogActivationServerFail = 'TCP/443 недоступен. Возможные причины: нет интернета, DNS-проблема, прокси/фаервол блокирует Microsoft activation.'
        LogActivationServerDns = 'DNS/IP:'
        LogActivationServerTcp = 'TcpTestSucceeded:'
        LogActivationServerFallback = 'Test-NetConnection недоступен или дал ошибку, пробую прямой TCP-тест.'
        LogRestorePointDescription = 'Описание:'
        LogRestorePointCreated = 'Точка восстановления создана.'
        LogRestorePointFailed = 'Не удалось создать точку восстановления:'
        LogRestorePointHint = 'Проверьте, включена ли System Protection для системного диска. Windows также может блокировать частое создание точек восстановления.'
        LogShutdownExeNotFound = 'shutdown.exe не найден.'
        LogDismExeNotFound = 'DISM.exe не найден.'
        LogCmdExeNotFound = 'cmd.exe не найден.'
        LogDismHealthStarted = 'DISM CheckHealth + ScanHealth завершены.'
        LogDismHealthWait = 'Не закрывайте окно до завершения. ScanHealth может занять заметное время.'
        LogReportSaved    = 'Отчёт сохранён:'
        LogNoProblemDevices = 'Реальных проблем драйверов не найдено. Отключённые/старые USB-устройства не считаются ошибкой драйвера.'
        LogPnputilNotFound = 'pnputil.exe не найден.'
        LogDriverExportDone = 'Экспорт драйверов завершён.'
        LogDriverInstallDone = 'Установка/добавление драйверов завершена.'
        LogNoStorageControllers = 'Storage/RAID/VMD контроллеры по ключевым словам не найдены.'
        LogSecureBootUnsupported = 'Secure Boot недоступен или система не загружена в UEFI.'
        LogDismStartedInline = 'DISM запущен внутри окна программы. Прогресс отображается внизу.'
        LogDismExitCode   = 'DISM завершился с кодом:'
        LogDismCode32     = 'Код 32: нужный DISM файл занят другим процессом (например, идёт обновление Windows или ещё работает другой DISM). Подождите несколько минут или перезагрузите ПК и повторите.'
        LogDismLogErrors  = 'Ошибки из журнала DISM (последние строки):'
        LogDismStdErr     = 'DISM stderr:'
        LogOemInfoApplied = 'OEMInformation записан.'
        LogOemInfoLogoCopied = 'Логотип скопирован:'
        LogOemInfoLogoWarning = 'Предупреждение: Windows обычно ожидает BMP-логотип. Другой формат может не отображаться.'
        LogRenameOnlyDone = 'Переименование компьютера выполнено. Требуется перезагрузка.'
        LogDomainJoinDone = 'Команда domain join выполнена. Требуется перезагрузка.'
        LogAutopilotSaved = 'Hardware hash сохранён:'
        LogAutopilotOnline = 'Online registration запущен/выполнен через Get-WindowsAutoPilotInfo -Online.'
        LogAutopilotInstalling = 'Устанавливаю Get-WindowsAutoPilotInfo из PowerShell Gallery...'
        LogAutopilotNotFound = 'Get-WindowsAutoPilotInfo не найден.'
        LogAutopilotFailed = 'Autopilot operation failed:'
        LogClearLocalLicenseLimit = 'Важно: серверную digital license / hardware entitlement Microsoft локально удалить нельзя. Эта кнопка чистит только локальный установленный ключ и ключ из реестра.'
        LogLocalLicenseCleaned = 'Локальная очистка лицензии завершена. Проверьте статус активации после перезагрузки/клонирования.'
        LogRebooting = 'Запущена перезагрузка.'
        LogShuttingDown = 'Запущено выключение.'
        LogRebootDeferred = 'Перезагрузка отложена пользователем. Перезагрузите Windows вручную позже.'
        LogDismPromptReboot = 'DISM завершил смену редакции. Требуется перезагрузка.'
        LogMoveFail       = 'Не удалось переместить tokens.dat:'
        LogStartingSppsvc = 'Запускаю sppsvc...'
        LogSppsvcStarted  = 'sppsvc запущен.'
        LogSppsvcStartFail= 'Не удалось запустить sppsvc:'
        LogChangepkNotFound = 'changepk.exe не найден.'
        LogUseDisminstead = 'Если вы в Audit Mode — используйте кнопку DISM.'
        LogFound          = 'Найден:'
        LogRunning        = 'Запускаю:'
        LogChangepkCode0  = 'changepk завершился с кодом 0 — UI делегирован системе. Проверьте Settings -> Активация.'
        LogChangepkError  = 'changepk завершился с кодом'
        LogAuditModeError = 'Если система в Audit Mode — это ожидаемая ошибка, используйте кнопку DISM.'
        LogUpgradeRunning = 'Процесс upgrade работает (PID'
        LogRebootNeeded   = 'После завершения потребуется ПЕРЕЗАГРУЗКА.'
        LogException      = 'Исключение:'
        LogImageState     = 'ImageState:'
        LogAuditMode      = 'Система в Audit Mode — DISM это правильный путь.'
        LogOobeMode       = 'Система в OOBE-состоянии.'
        LogNormalMode     = 'Система в обычном режиме (IMAGE_STATE_COMPLETE).'
        LogImageStateErr  = 'Не удалось определить ImageState из реестра.'
        LogDismCmd        = 'Команда: DISM.exe'
        LogDismNoClose    = 'DISM запускается в отдельном окне cmd. НЕ закрывайте его до завершения.'
        LogDismTime       = 'Процесс может занять 10-30 минут (или дольше на медленных дисках).'
        LogDismStarted    = 'Окно cmd запущено (PID'
        LogDismWatchIt    = 'Следите за прогрессом в нём.'
        LogDismReboot     = 'После успешного завершения (ExitCode 0 или 3010) перезагрузите систему.'
        LogDismFail       = 'Не удалось запустить DISM:'
        LogSysprepRunning = 'Sysprep GUI запущен в отдельном окне.'
        LogSysprepShutdown= 'Sysprep запущен. Машина будет выключена после завершения.'
        LogReady          = 'Готов к работе. Выберите действие.'
        LogUser           = 'Пользователь:'
        LogHost           = 'Хост:'
        LogPSVer          = 'Версия PS:'
        LogCopied         = 'Скопировано в буфер обмена:'
        # Диалог показа ключа
        MsgKeyTitle       = 'Ключ продукта Windows'
        MsgKeyOem         = 'OEM-ключ (BIOS/UEFI):'
        MsgKeyReg         = 'DigitalProductId (реестр):'
        MsgKeyRegGeneric  = 'DigitalProductId:'
        MsgKeyDigital     = '(цифровая лицензия — ключа в реестре нет)'
        MsgKeyEdition     = 'Редакция:'
        MsgKeyPartial     = 'Последние 5 символов:'
        MsgKeyLic         = 'Тип лицензии:'
        MsgKeyNotFound    = 'Ключ не найден ни одним из методов.'
        MsgKeyCopyQ       = 'Скопировать найденный ключ в буфер обмена?'
        # Статус активации
        MsgActTitle       = 'Статус активации Windows'
        MsgActProduct     = 'Продукт:'
        MsgActPartial     = 'Ключ (последние 5):'
        MsgActLicType     = 'Тип лицензии:'
        MsgActKeyBios     = '(это ключ из BIOS/UEFI этого компьютера)'
        MsgActKeyNotBios  = '(в BIOS/UEFI другой ключ, заканчивается на {0})'
        LicRetail         = 'Retail (коробочная) — можно перенести: удалить ключ здесь (slmgr /upk, /cpky) и активировать на другом ПК; при отказе — по телефону (slui 4)'
        LicOem            = 'OEM ({0}) — привязана к этому компьютеру, перенести на другой ПК нельзя'
        LicMak            = 'Корпоративная MAK — каждая активация списывает единицу лимита; удаление ключа единицу не возвращает'
        LicKms            = 'Корпоративная KMS (GVLK) — активируется KMS-сервером организации; сам ключ общий, переносить нечего'
        LicOther          = '{0}'
        MsgActGrace       = 'Осталось grace:'
        MsgActDays        = 'дней'
        # Права
        ErrNoAdmin        = "Этот инструмент требует прав администратора.`n`nЗапустите helper.bat от имени администратора или откройте PowerShell от имени администратора."
        ErrNoAdminTitle   = 'Недостаточно прав'
        # Подсказки кнопок (tooltips)
        TipShowStatus     = 'Запускает slmgr /dlv — подробный технический отчёт: редакция, канал, GUID лицензии, дата окончания grace-периода'
        TipShowKey        = 'Ищет ключ продукта: сначала в прошивке BIOS/UEFI (OEM), затем декодирует DigitalProductId из реестра. Полезно при утере наклейки'
        TipRefreshBadge   = 'Читает статус активации из WMI без запуска slmgr. Быстро. Используйте после ручных операций вне скрипта'
        TipBitLocker      = 'Показывает статус BitLocker для системного диска и предлагает отключить BitLocker, если он включён или диск зашифрован'
        TipCheckActivationServer = 'Проверяет доступность activation.sls.microsoft.com:443. Полезно, если slmgr /ato падает из-за интернета, DNS, прокси или фаервола'
        TipCreateRestorePoint = 'Создаёт системную точку восстановления перед рискованными операциями: sysprep, upgrade редакции, сброс tokens.dat'
        TipRebootNow      = 'Перезагружает компьютер после подтверждения'
        TipShutdownNow    = 'Выключает компьютер после подтверждения'
        TipAbout          = 'Показывает версию скрипта, путь файла, Windows, PowerShell и текущий хост'
        TipOemInfo        = 'Записывает OEMInformation: производитель, модель, телефон поддержки, URL и путь к логотипу для брендированных клиентских образов'
        TipRenameJoin     = 'Переименовывает компьютер и/или присоединяет его к домену через Add-Computer перед deploy/sysprep'
        TipAutopilotHash  = 'Экспортирует hardware hash в CSV или запускает Get-WindowsAutoPilotInfo -Online для Autopilot/Intune'
        TipDismHealth     = 'Запускает DISM /CheckHealth и /ScanHealth для проверки здоровья системного образа перед sysprep'
        TipDismRestore    = 'DISM /RestoreHealth — ремонт образа Windows. Кнопка включается, только когда проверка DISM нашла повреждение. Нужен интернет (Windows Update), 10–30 минут, после ремонта — перезагрузка'
        TipHardwareReport = 'Собирает отчёт: модель, серийник, BIOS, CPU, RAM, диски, сеть, TPM, Secure Boot, BitLocker, Windows и активация'
        TipExportDrivers  = 'Экспортирует все установленные драйверы через pnputil /export-driver * в выбранную папку'
        TipInstallDrivers = 'Добавляет и устанавливает драйверы из выбранной папки через pnputil /add-driver *.inf /subdirs /install'
        TipDriverUpdate   = 'Сначала пишет в журнал устройства с ошибками и причины (без интернета тоже). Потом ищет драйверы только у Microsoft: Windows Update, затем каталог Microsoft по Hardware ID. Установка выбранного с точкой восстановления, журнал и откат. В конце проверяет разметку диска и предлагает отдать C: свободное место'
        TipStorageCheck   = 'Коротко объясняет режим диска: обычный NVMe/AHCI или Intel RST/VMD, и что делать перед Acronis/WinPE/Windows Setup'
        TipTpmSecureBoot  = 'Показывает TPM, Secure Boot, UEFI/Legacy и BitLocker — preflight для Windows 11/Autopilot/BitLocker'
        TipClearLocalLicense = 'Удаляет локальный ключ Windows из системы и реестра через slmgr /upk и /cpky. Не удаляет серверную digital entitlement-привязку Microsoft'
        TipInstallKey     = 'Вводит ключ продукта (slmgr /ipk), затем активирует онлайн (slmgr /ato) и проверяет результат (slmgr /xpr)'
        TipTroubleshootActivation = 'Запускает мастер диагностики активации Windows (msdt). Помогает активировать ключ когда slmgr /ato не срабатывает — использует современный механизм SLUI/ClipSVC'
        TipRemoveKey      = 'Удаляет ключ из системы (slmgr /upk) и из реестра (slmgr /cpky). После этого Windows перейдёт в неактивированное состояние'
        TipUpgradeNormal  = 'Меняет редакцию с Home на Pro через changepk.exe. Работает только в обычном режиме Windows. В Audit Mode используйте кнопку ниже'
        TipUpgradeAudit   = 'Меняет редакцию с Home на Pro через DISM /Set-Edition. Работает в Audit Mode и в обычном режиме. Процесс 10-30 минут'
        TipResetTokens    = 'Останавливает службу лицензирования, создаёт бэкап всей папки spp\store\2.0, переименовывает tokens.dat, перезапускает службу и активирует. Помогает при повреждённой базе лицензий'
        TipGetDti         = 'Получает Installation ID для телефонной активации Microsoft (slmgr /dti). Используется когда онлайн-активация недоступна'
        TipActivationPortal = 'Открывает официальный сайт активации Microsoft. После получения Installation ID введи его на сайте, получи Confirmation ID и затем применяй его в скрипте'
        TipApplyCid       = 'Применяет Confirmation ID полученный по телефону от Microsoft (slmgr /atp), затем завершает активацию'
        TipSysprepGui     = 'Открывает стандартное окно Sysprep для выбора режима подготовки образа вручную'
        TipSysprepGen     = 'ОСТОРОЖНО: запускает Sysprep /generalize /oobe /shutdown — обнуляет идентификаторы системы и ВЫКЛЮЧАЕТ ПК. Необратимая операция'
        TipShareDrive     = 'Запускает Share-Drive.cmd: открыть общий доступ (SMB) к диску или папке этого ПК. Работает от администратора'
        TipConnectDrive   = 'Запускает Connect-Drive.cmd: подключить общий диск/папку другого ПК как букву диска. Запускается без прав администратора'
        TipShareInfo      = 'Открыть папку Helper с файлами Подключение_*.txt (данные для подключения к расшаренному диску)'
        TipLangBtn        = 'Переключить интерфейс на английский язык'
        # Переключение макета
        TipCopyMode       = 'В этом режиме команды не выполняются, а копируются в буфер обмена для ручного запуска'
        # MAS
        BtnMas            = 'Microsoft Activation Scripts (MAS)'
        TipMas            = 'Загружает и запускает MAS (get.activated.win) в отдельном окне PowerShell. Содержит инструменты активации HWID/KMS38/Online KMS и диагностики лицензий'
        DlgMasTitle       = 'Microsoft Activation Scripts'

        # Ribbon — короткие метки кнопок
        RibBtnStatus      = 'Показать статус'
        RibBtnShowKey     = 'Показать ключ'
        RibBtnRefresh     = 'Обновить плашку'
        RibBtnBitLocker   = 'BitLocker'
        RibBtnActivationServer = 'Сервер активации'
        RibBtnRestorePoint = 'Restore Point'
        RibBtnRebootNow   = 'Рестарт'
        RibBtnShutdownNow = 'Выключить'
        RibBtnAbout       = 'About'
        RibBtnOemInfo     = 'OEMInfo'
        RibBtnRenameJoin  = 'Rename/Domain'
        RibBtnAutopilotHash = 'Autopilot'
        RibBtnDismHealth  = 'DISM health'
        RibBtnHardwareReport = 'HW report'
        RibBtnExportDrivers  = 'Export drivers'
        RibBtnInstallDrivers = 'Install drivers'
        RibBtnStorageCheck   = 'Storage/VMD'
        RibBtnTpmSecureBoot  = 'TPM/SB'
        RibBtnClearLocalLicense = 'Лок. лицензия'
        RibBtnInstall     = 'Установить ключ'
        RibBtnRemove      = 'Удалить ключ'
        RibBtnUpNormal    = 'Home->Pro обычный'
        RibBtnUpAudit     = 'Home->Pro DISM'
        RibBtnUpW11       = 'Win 10 -> 11'
        RibBtnTokens      = 'Сбросить tokens.dat'
        RibBtnDti         = 'Install ID (dti)'
        RibBtnCid         = 'Confirm ID (atp)'
        RibBtnSysprepGui  = 'Sysprep GUI'
        RibBtnSysprepGen  = 'generalize / shutdown'
        RibBtnMas         = 'Microsoft (MAS)'
        BtnMasLocal       = 'Локально'
        TipMasLocal       = 'Запустить MAS 3.14 из файла MAS_AIO.cmd в папке Helper, без интернета. Та же проверка SHA256 и то же исправление проверки процессов Ohook.'
        DlgMasLocalMissing = 'Файл {0} не найден. Положи MAS_AIO.cmd (MAS 3.14) в папку Helper.'
        DlgMasLocalTitle  = 'MAS (локальный файл)'
        RibSecInfo        = 'Информация'
        RibSecKey         = 'Ключ'
        RibSecEdition     = 'Редакция'
        RibSecActivation  = 'Активация'
        RibSecSysprep     = 'Sysprep'
        RibSecTools       = 'Инструменты'
        RibSecDeploy      = 'Deploy'
        RibSecHardware    = 'Hardware / Drivers'
        RibSecSystem      = 'Система'
        DlgMas            = "Будет загружен и выполнен скрипт с сайта get.activated.win`n`nСкрипт запустится в отдельном видимом окне PowerShell.`nВы сможете видеть всё что происходит.`n`nПродолжить?"
    }
    EN = @{
        FormTitle         = 'Activation and Sysprep Helper'
        LangBtn           = 'Русский'
        CopyMode          = 'Copy commands to clipboard only (do not execute)'
        ClearLog          = 'Clear log'
        DownloadLog       = 'Download log'
        BtnScreenshot     = 'Screenshot'
        TipScreenshot     = 'Capture only the Helper window or active dialog [PrintScreen]'
        # v7.97: Client dialog
        BtnClient          = 'Client'
        TipClient          = 'Client data transfer, temporary files cleanup'
        DlgClientTitle     = 'Client'
        DlgClientData      = 'Client data transfer…'
        DlgClientClean     = 'Temporary files cleanup…'
        DlgClientClose     = 'Close'
        DlgCdTitle         = 'Client data transfer'
        DlgCdModeSave      = 'Save data from this PC (before reinstall)'
        DlgCdModeRestore   = 'Restore data to this PC (after reinstall)'
        DlgCdProfile       = 'User profile:'
        DlgCdWhat          = 'What to transfer:'
        DlgCdItemDesktop   = 'Desktop'
        DlgCdItemDocuments = 'Documents'
        DlgCdItemDownloads = 'Downloads'
        DlgCdItemPictures  = 'Pictures'
        DlgCdItemVideos    = 'Videos'
        DlgCdItemMusic     = 'Music'
        DlgCdItemFavorites = 'Favorites (Internet Explorer)'
        DlgCdItemBrowsers  = 'Browsers: Chrome, Edge, Firefox (bookmarks, history, profiles)'
        DlgCdNote          = 'Copying runs in a separate window, Helper can stay open. Relocated folders (e.g. Downloads on D:) and OneDrive are included. Chrome/Edge passwords cannot be decrypted on a new Windows install — the client should enable browser sync or export passwords.'
        DlgCdStart         = 'Start…'
        DlgCdPickSave      = 'Where to save client data (external drive)'
        DlgCdPickRestore   = 'Folder with saved client data (ClientData_…)'
        DlgCdBrowsersOpen  = "Browsers are open (Chrome / Edge / Firefox) — their files are locked.`n`nYes — close browsers now`nNo — continue anyway`nCancel — cancel"
        DlgCdConfirm       = "Folders to copy: {0}`nSize: {1}`nFree on destination drive: {2}`n`n{3}`n`nStart copying?"
        DlgCdNoSpace       = 'WARNING: the destination drive may not have enough space!'
        LogCdMeasure       = 'Data transfer: measuring size…'
        MsgCdNothing       = 'Nothing selected.'
        MsgCdNoSources     = 'Nothing to copy: the selected folders do not exist.'
        MsgCdRestoreIsProfile = 'The profile folder itself was selected, not a folder with saved data. Choose the ClientData_… folder (usually on an external drive).'
        MsgCdDestInsideSource = "The destination is the copied folder itself or is inside it — the copy would run into itself.`n`nFrom: {0}`nTo: {1}`n`nChoose another folder (usually an external drive)."
        DlgCdRestoreNoInfo = "The selected folder has no info.txt — it may not be a saved client data folder (ClientData_…).`n`n{0}`n`nRestore from it anyway?"
        MsgCdStarted       = 'Copying started in a separate window. Copy log is in the folder:'
        MsgCdBrowserPwd    = 'Reminder: Chrome/Edge passwords cannot be decrypted on a new Windows install — use browser sync or export passwords.'
        MsgCdCmdDone       = 'Done. Log'
        DlgCleanTitle      = 'Temporary files cleanup'
        DlgCleanNote       = 'Select what to delete. Files in use are skipped. Sizes were measured just now.'
        CleanUserTemp      = 'Users Temp'
        CleanWinTemp       = 'Windows Temp'
        CleanWuCache       = 'Windows Update cache'
        CleanRecycle       = 'Recycle Bin (all drives)'
        DlgCleanRun        = 'Delete selected'
        LogCleanMeasure    = 'Cleanup: measuring size…'
        LogCleanRun        = 'Temporary files cleanup'
        MsgCleanFreedShort = 'freed'
        MsgCleanDone       = 'Cleanup finished. Freed: {0}'
        LogScreenshot     = 'Screenshot saved:'
        DlgScreenshotTitle = 'Save screenshot'
        Exit              = 'Exit'
        DlgSaveLogTitle   = 'Save log'
        LogEmpty          = 'Log is empty, nothing to save.'
        LogSaved          = 'Log saved:'
        LogSaveFailed     = 'Failed to save log:'
        TipDownloadLog    = 'Saves the current log to a TXT file with script version, computer name and save time'
        StatusUnknown     = "STATUS NOT CHECKED — click 'Show Status' or 'Refresh Badge'"
        StatusOK          = '[OK] WINDOWS IS ACTIVATED'
        BtnShowStatus     = 'Show Status (slmgr /dlv)'
        BtnShowKey        = 'Show Activation Key'
        BtnRefreshBadge   = 'Refresh Status Badge'
        BtnBitLocker      = 'BitLocker: status / disable'
        BtnCheckActivationServer = 'Check activation server'
        BtnCreateRestorePoint = 'Create restore point'
        BtnRebootNow      = 'Reboot now'
        BtnShutdownNow    = 'Shut down now'
        BtnAbout          = 'Version / About'
        BtnOemInfo        = 'OEMInformation'
        BtnAppxCleanup    = 'AppX Cleanup (bloatware)'
        TipAppxCleanup    = 'Shows all provisioned packages. Recommended bloatware is pre-selected. Removal works at the image level — packages will not come back for new users'
        DlgAppxTitle      = 'AppX Cleanup — remove provisioned packages'
        DlgAppxHeader     = 'Select packages to remove. Pre-selected items are known bloatware. Recommended before Sysprep.'
        DlgAppxSelectAll  = 'Select all'
        DlgAppxDeselectAll = 'Clear all'
        DlgAppxDefaults   = 'Select recommended'
        DlgAppxRemove     = 'Remove selected'
        DlgAppxClose      = 'Close'
        DlgAppxNoneSelected = 'Nothing selected.'
        DlgAppxConfirm    = "{0} provisioned package(s) will be removed.`n`nThis cannot be undone without reinstalling Windows.`n`nContinue?"
        DlgAppxDone       = "Removed: {0}`nErrors: {1}`n`nSee the log for details."
        DlgAppxTotal      = 'Total: {0} packages'
        DlgAppxSelected   = 'Selected for removal: {0}'
        DlgAppxBloatMark  = '[bloatware]'
        DlgAppxSafeMark   = '[recommended to keep]'
        DlgAppxNoDesc     = 'No description.'
        LogAppxCleanup    = 'AppX Cleanup'
        LogAppxRemoving   = 'Removing:'
        LogAppxDone       = 'AppX Cleanup finished. Removed: {0}, errors: {1}'
        RibBtnAppxCleanup = 'AppX Cleanup'
        BtnRenameJoin     = 'Rename + Domain'
        BtnAutopilotHash  = 'Autopilot hash'
        BtnDismHealth     = 'DISM: CheckHealth + ScanHealth'
        BtnDismRestore    = 'DISM: repair (RestoreHealth)'
        # v8.25: короткие подписи для строк из двух половин
        BtnDismHealthShort  = 'DISM: check'
        BtnDismRestoreShort = 'repair'
        BtnExpandDisk     = 'Extend system disk'
        LogExpandDisk     = 'Extend system disk (Expand-SystemDisk.ps1)'
        TipExpandDisk     = 'If the free space ended up after the Recovery partition when an image was moved to a larger disk: moves the recovery partitions with their files to the end of the disk and extends C:. Shows the plan and asks for confirmation first. Does not touch external USB disks'
        LogDriverRebootNeeded = 'A restart is required to finish the driver installation.'
        LogDriverNoChange = 'The drivers were added to Windows, but the devices keep their current ones: they are newer or a better match.'
        LogDriverInstallFail = 'Some drivers were not installed, see the details above.'
        MsgCopyModeDialog = "The «Copy commands only» mode is on, but it does not apply inside this window: its buttons really run the commands.`n`nOpen the window?"
        BtnHardwareReport = 'Hardware report'

        BtnDiagnostics    = 'Windows Diagnostics'

        BtnCpuGpuDiag     = 'CPU / iGPU Diagnostics'

        BtnBiosBeep       = 'BIOS Beep Cheat Sheet'
        TipBiosBeep       = 'Identifies the problem by BIOS beep codes. Select the manufacturer and describe the beeps — get a diagnosis and recommendations'
        DlgBiosTitle      = 'BIOS Beep Code Diagnostics'
        DlgBiosMfr        = 'BIOS Manufacturer:'
        DlgBiosDetected   = 'Auto-detected:'
        DlgBiosSignal     = 'Beep pattern:'
        DlgBiosHint       = 'Long = ~1 sec, short = ~0.1 sec'
        DlgBiosDiagnose   = 'Diagnose'
        DlgBiosClose      = 'Close'
        DlgBiosUnknown    = 'Beep code not found in database. Check the BIOS manufacturer or refer to your motherboard manual.'
        LogBiosBeep       = 'BIOS Beep Diagnostics'
        BtnLaptopKeys      = 'Diag Keys Cheat Sheet'
        TipLaptopKeys      = 'Reference for laptop service keys: BIOS/UEFI, Boot Menu, built-in diagnostics, Recovery, and BIOS Recovery. Combinations containing Power do not bypass a fully failed power button'
        DlgLaptopKeysTitle = 'Cheat Sheet: Diagnostics Keys'
        DlgLaptopKeysBrand = 'Laptop brand:'
        DlgLaptopKeysCopy  = 'Copy'
        DlgLaptopKeysClose = 'Close'
        LogLaptopKeys      = 'Laptop Keys Cheat Sheet'
        BtnWindowsErrors    = 'Windows Errors'
        # v7.99: Classic Windows tools
        BtnClassicTools    = 'Classic Windows tools'
        BtnTechnicianAgent = 'Claude'
        BtnTechnicianGpt = 'GPT'
        TipTechnicianGpt = 'Start the GPT (Codex) agent with administrator rights after client consent to send diagnostics to the OpenAI cloud. Use when Claude runs out of tokens.'
        TipTechnicianAgent = 'Start AI-Agent with administrator rights after client consent to send diagnostics to Claude.'
        BtnHandy = 'Voice input (Handy)'
        TipHandy = 'Start Handy with administrator rights for voice input into the AI agent window.'
        DlgAgentCloudConsent = 'Does the client consent to diagnostics being sent to the AI agent cloud service (Claude or OpenAI)?'
        DlgPortableToolMissing = 'File {0} was not found. The Helper drive root and other available drives were checked.'
        DlgPortableToolFailed = 'Could not start {0}: {1}'
        ErrDesktopShell = 'The Explorer desktop is unavailable. Cannot launch without elevation.'
        LogAgentNoGuard = 'AI-Agent on this disk is old and has no disk guard: the agent was started WITHOUT administrator rights. Update AI-Agent.'
        TipClassicTools    = 'Classic Windows windows: Control Panel, Disk Cleanup, Network Connections, Services, Device Manager, etc.'
        DlgClassicTitle    = 'Classic Windows tools'
        LogClassic         = 'Launching:'
        ClsMissing         = 'Not available in this Windows edition'
        ClsGrpSystem       = 'System'
        ClsGrpManage       = 'Management'
        ClsGrpNetwork      = 'Network'
        ClsGrpDisks        = 'Disks'
        ClsGrpHardware     = 'Hardware'
        ClsControlPanel    = 'Control Panel'
        ClsSysdm           = 'System Properties'
        ClsSysAdvanced     = 'Advanced system settings'
        ClsSysProtection   = 'System Protection / Restore'
        ClsPower           = 'Power Options'
        ClsMsconfig        = 'System Configuration (msconfig)'
        ClsMsinfo          = 'System Information'
        ClsAppwiz          = 'Programs and Features'
        ClsFeatures        = 'Windows Features'
        ClsTimeDate        = 'Date and Time'
        ClsRegion          = 'Region'
        ClsCompMgmt        = 'Computer Management'
        ClsDevMgmt         = 'Device Manager'
        ClsServices        = 'Services'
        ClsEventVwr        = 'Event Viewer'
        ClsTaskSchd        = 'Task Scheduler'
        ClsResmon          = 'Resource Monitor'
        ClsNetplwiz        = 'User Accounts (netplwiz)'
        ClsLusrmgr         = 'Local Users and Groups'
        ClsCredMgr         = 'Credential Manager'
        ClsGpedit          = 'Group Policy Editor'
        ClsRegedit         = 'Registry Editor'
        ClsNcpa            = 'Network Connections'
        ClsNetCenter       = 'Network and Sharing Center'
        ClsInetcpl         = 'Internet Options'
        ClsFirewall        = 'Windows Firewall'
        ClsWf              = 'Firewall (Advanced Security)'
        ClsFsmgmt          = 'Shared Folders'
        ClsCleanmgr        = 'Disk Cleanup'
        ClsDiskMgmt        = 'Disk Management'
        ClsDfrgui          = 'Optimize Drives'
        ClsPrinters        = 'Devices and Printers'
        ClsSound           = 'Sound'
        ClsMouse           = 'Mouse'
        TipWindowsErrors    = 'Windows error code reference: activation, DISM, updates, boot. Enter a code in any format — get a description and recommendations'
        DlgWinErrTitle      = 'Cheat Sheet: Windows Error Codes'
        DlgWinErrInputLabel = 'Enter error code (0xC004C003, C004C003, -1073430525, 80070005):'
        DlgWinErrDecode     = 'Decode'
        DlgWinErrCopy       = 'Copy'
        DlgWinErrClose      = 'Close'
        DlgWinErrUnknown    = 'Code not found in database. Check the format or refer to documentation.'
        DlgWinErrMeaning    = 'What it means:'
        DlgWinErrCauses     = 'Causes:'
        DlgWinErrActions    = 'Actions:'
        LogWindowsErrors    = 'Cheat Sheet: Windows Error Codes'
        ChkMonitor         = 'Monitor'
        DlgMonitorCheatBrand = 'Monitor brand:'
        LogMonitorCheat    = 'Monitor Diagnostics Cheat Sheet'
        TipCpuGpuDiag     = 'Checks CPU and integrated GPU (iGPU) status: whether iGPU is visible to Windows, conflicts with discrete GPU, device manager error codes'
        LogCpuGpuDiag     = 'CPU / iGPU Diagnostics'

        # Log — CPU/iGPU diagnostics
        LogCpuSection         = '  PROCESSOR'
        LogCpuNoData          = '  Could not retrieve CPU data'
        LogGpuSection         = '  VIDEO ADAPTERS'
        LogGpuNoData          = '  No video adapters found!'
        LogIgpuSection        = '  iGPU ANALYSIS'
        LogIgpuNoF            = '  CPU has no iGPU (F-suffix or AMD without G-series) — this is normal.'
        LogIgpuFound          = '  iGPU detected'
        LogIgpuGenericWarn    = '  WARNING: one adapter is running on the Microsoft Basic Display driver.'
        LogIgpuGenericFix     = '  Install the Intel/AMD driver from the manufacturer website.'
        LogIgpuNotVisible     = '  iGPU is NOT VISIBLE to Windows.'
        LogIgpuExpected       = '  Expected by CPU model:'
        LogIgpuNoDiscrete     = '  No discrete GPU found either. Possible driver issues.'
        LogIgpuBiosCause      = '  LIKELY CAUSE — iGPU disabled in BIOS:'
        LogIgpuBiosCheck      = '  Enter BIOS (using discrete card) and check:'
        LogIgpuBiosLine1      = '    > Advanced -> System Agent -> Graphics Configuration'
        LogIgpuBiosLine2      = '      Primary Display      = Auto or IGFX'
        LogIgpuBiosLine3      = '      Internal Graphics     = Enabled'
        LogIgpuBiosLine4      = '      iGPU Multi-Monitor    = Enabled'
        LogIgpuCode43         = '  If iGPU appears with Code 43 after enabling in BIOS —'
        LogIgpuCode43b        = '  this indicates a hardware failure of the iGPU/CPU.'
        LogIgpuCmos           = '  If it does not appear at all — check the CMOS battery (CR2032),'
        LogIgpuCmosB          = '  reset BIOS using the motherboard jumper.'
        LogPostSection        = '  REFERENCE: BIOS POST beep codes (AMI)'
        LogPost1              = '  1 long + 2 short = video card error (dGPU)'
        LogPost2              = '  1 long + 3 short = video memory / iGPU error'
        LogPost3              = '  1 long + 8 short = display test failure'
        LogPost4              = '  Continuous beep = RAM or power issue'
        LogTempUnavail        = '  Temperature: unavailable via WMI (normal for many systems)'
        LogTempCritical       = '  WARNING: critical temperature! Check cooling system.'
        LogLoadNow            = '  Current load:'
        LogCoresFreq          = '  Physical / logical cores   Frequency:'
        LogMhz                = 'MHz'
        # Log — Event Log analysis
        LogEvtNoErrors        = 'No critical events found in the last 7 days.'
        LogEvtCritical        = '  Assessment: CRITICAL — many errors, diagnostics required'
        LogEvtWarning         = '  Assessment: WARNING — repeated errors detected'
        LogEvtMinor           = '  Assessment: MINOR — isolated errors'
        LogEvtOk              = '  Assessment: OK — warnings only'
        LogEvtTopErrors       = '  TOP ERROR SOURCES:'
        LogEvtTopWarnings     = '  TOP WARNING SOURCES:'
        LogEvtDetails         = '  RECENT ERROR DETAILS:'
        LogEvtAnalysis        = '  SYSTEM EVENT ANALYSIS  (last 7 days)'
        # Log — Network
        LogDnsOk              = 'DNS cache flushed.'
        LogActTroubleOk       = 'Activation Troubleshooter launched.'
        # Log — Battery/DxDiag
        LogBatteryNA          = 'Could not create report. This may not be a laptop.'
        LogDxNotCreated       = 'Report not created within 30 seconds.'
        # Log — AppX
        LogAppxNone           = 'No provisioned packages found.'
        # Log — Storage
        LogStorageRst         = 'Intel RST / VMD / RAID DETECTED.'
        LogStorageRstRisk     = 'Risk: Acronis / WinPE / clean Windows Setup may not see the disk without a storage driver.'
        LogStorageAhci        = 'Normal AHCI/SATA storage mode detected. Risk for WinPE/Windows Setup is usually low.'
        LogStorageNvme        = 'NVMe disks found without an obvious Intel RST/VMD controller. Windows Setup/WinPE usually see these natively.'
        LogStorageUnknown     = 'Could not clearly identify VMD/RAID/AHCI/NVMe mode. Verify disk visibility in WinPE before deploy.'
        LogStorageErrors      = 'Real storage device errors found:'
        LogStorageOk          = 'No real storage controller errors found.'
        # Log — general
        LogProblemFound       = '  Problem detected:'
        TipDiagnostics    = 'Windows diagnostic tools: Event Log, SFC, chkdsk, Memory Diagnostic, Windows Update, Pending Reboot, Battery Report, DirectX, Activation Troubleshooter'
        DlgDiagTitle      = 'Windows Diagnostics'
        DlgDiagGrpSystem  = 'System events'
        DlgDiagGrpFiles   = 'Files and memory'
        DlgDiagGrpUpdate  = 'Updates and status'
        DlgDiagGrpHw      = 'Hardware and reports'
        BtnDiagEventLog   = 'Recent errors (Event Log)'
        BtnDiagSfc        = 'SFC /scannow'
        BtnDiagChkdsk     = 'Disk check (chkdsk)'
        BtnDiagMemory     = 'Memory Diagnostic (RAM)'
        BtnDiagWinUpdate  = 'Windows Update status'
        BtnDiagPendingReboot = 'Pending Reboot status'
        BtnDiagBattery    = 'Battery Report (laptop)'
        BtnDiagDxDiag     = 'DirectX diagnostics'
        BtnDiagSmart      = 'Disk health (SMART)'
        BtnDiagActTrouble = 'Activation Troubleshooter'
        BtnDiagClose      = 'Close'
        TipDiagEventLog   = 'Errors and warnings from the System log for the last 7 days with explanations, without opening Event Viewer'
        TipDiagSfc        = 'Runs System File Checker in a separate window. Checks and restores corrupted system files (~10-30 min)'
        TipDiagChkdsk     = 'CHKDSK /scan — online disk check without reboot. Or schedule a full check on next boot'
        TipDiagMemory     = 'Launches Windows Memory Diagnostic — RAM check on next reboot. Useful for unstable systems'
        TipDiagWinUpdate  = 'Shows last 10 installed updates and pending update status'
        TipDiagPendingReboot = 'Checks registry keys for pending operations requiring reboot. Important to check before Sysprep'
        TipDiagBattery    = 'Battery report: wear, charge, capacity trend, health verdict. Saves readable TXT and full HTML report side by side. Laptops only'
        TipDiagDxDiag     = 'dxdiag /x — creates full XML and a readable TXT report: video adapter, driver, Direct3D, warnings and explicit problems'
        TipDiagActTrouble = 'Launches the built-in Windows activation troubleshooter (msdt.exe)'
        LogDiagEventLog   = 'Recent System Event Log errors'
        LogDiagSfc        = 'SFC /scannow — launching in separate window...'
        LogDiagChkdsk     = 'CHKDSK diagnostics'
        LogDiagMemory     = 'Windows Memory Diagnostic'
        LogDiagWinUpdate  = 'Windows Update status'
        LogDiagPendingReboot = 'Pending Reboot check'
        LogDiagBattery    = 'Battery Report'
        LogDiagDxDiag     = 'DirectX diagnostics'
        # v7.94: disk health (SMART)
        LogDiagSmart      = 'Disk health (SMART)'
        SmartNoDisks      = 'No physical disks found (Get-PhysicalDisk unavailable).'
        SmartRptTitle     = 'DISK HEALTH REPORT'
        SmartRptSaveTitle = 'Save disk health report'
        SmartRptSaved     = 'Disk health report saved:'
        SmartDisk         = 'Disk'
        SmartModel        = 'Model'
        SmartType         = 'Type'
        SmartSize         = 'Size'
        SmartBus          = 'Bus'
        SmartHealth       = 'Status (Windows)'
        SmartPredict      = 'Failure predicted (SMART)'
        SmartWear         = 'SSD wear'
        SmartTemp         = 'Temperature'
        SmartHours        = 'Power-on time'
        SmartCycles       = 'Power cycles'
        SmartReadErr      = 'Uncorrected read errors'
        SmartWriteErr     = 'Uncorrected write errors'
        SmartVerdict      = 'Verdict'
        SmartVerdictOk    = 'OK'
        SmartVerdictWarn  = 'ATTENTION'
        SmartVerdictBad   = 'REPLACE DISK'
        SmartVerdictUnknown = 'NOT ENOUGH DATA (disk state unknown)'
        SmartReasonPredict= 'SMART predicts imminent failure'
        SmartReasonHealth = 'Windows reports the disk as unhealthy'
        SmartReasonWarnH  = 'Windows reports a disk problem'
        SmartReasonWear   = 'wear {0}%'
        SmartReasonErr    = 'uncorrected errors: {0}'
        SmartReasonTemp   = 'high temperature: {0} °C'
        SmartNoCounters   = 'SMART counters unavailable (no administrator rights, or disk behind RST/VMD/RAID controller or USB) - verdict based on Windows status only.'
        SmartYes          = 'YES'
        SmartNo           = 'no'
        SmartNA           = 'n/a'
        SmartHoursUnit    = 'h'
        SmartSummary      = 'Disks checked: {0}. OK: {1}, attention: {2}, replace: {3}, not enough data: {4}.'
        LogDiagActTrouble = 'Activation Troubleshooter'
        DlgChkdskTitle    = 'Disk check (chkdsk)'
        DlgChkdskOnline   = 'Online scan /scan (no reboot, ~5-15 min)'
        DlgChkdskFull     = 'Full check on next boot (/f /r)'
        DlgChkdskRun      = 'Run'
        DlgChkdskClose    = 'Cancel'
        DlgChkdskScheduled = 'Full disk check scheduled for next boot.'
        MsgPendingNo      = 'No pending operations found. No reboot required.'
        MsgPendingYes     = 'Pending operations detected — reboot recommended before Sysprep!'
        MsgMemoryScheduled = 'Memory diagnostic scheduled for next reboot.'
        MsgDxDiagDone     = 'DirectX diagnostics completed. Summary report opened.'
        MsgBatteryDone    = 'Battery report saved and opened in Notepad.'
        BatteryRptSaveTitle = 'Save battery report'
        BatteryRptSaved     = 'Report saved:'
        BatteryRptTitle     = 'BATTERY REPORT'
        BatteryRptHdrInfo   = 'BATTERY INFORMATION'
        BatteryRptHdrState  = 'CURRENT STATE'
        BatteryRptHdrTrend  = 'CAPACITY TREND'
        BatteryRptHdrLife   = 'ESTIMATED BATTERY LIFE'
        BatteryRptModel     = 'Model'
        BatteryRptMfg       = 'Manufacturer'
        BatteryRptChem      = 'Chemistry'
        BatteryRptCycles    = 'Cycle count'
        BatteryRptDesign    = 'Design capacity'
        BatteryRptFull      = 'Full charge capacity'
        BatteryRptWear      = 'Wear'
        BatteryRptCharge    = 'Current charge'
        BatteryRptStatus    = 'Status'
        BatteryRptRate      = 'Discharge rate'
        BatteryRptVoltage   = 'Voltage'
        BatteryRptActiveEst = 'Active use'
        BatteryRptStandby   = 'Connected standby'
        BatteryRptStatCharging    = 'Charging'
        BatteryRptStatDischarging = 'Discharging'
        BatteryRptStatAC    = 'On AC power'
        BatteryRptStatUnknown = 'Unknown'
        BatteryRptNA        = 'N/A'
        BatteryRptMwhUnit   = 'mWh'
        BatteryRptMwUnit    = 'mW'
        BatteryRptMvUnit    = 'mV'
        BatteryRptMinUnit   = 'min'
        BatteryRptHUnit     = 'h'
        BatteryRptHealth    = 'Battery health'
        BatteryRptHdrVerdict  = 'VERDICT'
        BatteryRptVerdictOK   = 'OK — Battery is in good condition (>=80%)'
        BatteryRptVerdictWarn = 'WARNING — Notable wear (60-79%)'
        BatteryRptVerdictBad  = 'BAD — Heavy wear (<60%)'
        BatteryRptNoteNoHtml  = 'Note: Full HTML report (powercfg /batteryreport) is not saved.'
        BatteryRptNoteHtmlSaved = 'HTML report (powercfg) saved alongside this file.'
        BatteryRptHtmlSaved   = 'HTML report:'
        MsgNoUpdates      = 'No update data available.'
        MsgNoErrors       = 'No critical errors found in the last 7 days.'
        BtnNetworkTools   = 'Network / DNS'
        TipNetworkTools   = 'Network diagnostics and reset tools: DNS, Winsock, IP, ping, tracert, proxy'
        RibBtnNetwork     = 'Network / DNS'
        RibSecNetwork     = 'Network'
        DlgNetTitle       = 'Network / DNS — diagnostics and reset'
        DlgNetFlushDns    = 'Flush DNS cache (ipconfig /flushdns)'
        DlgNetWinsock     = 'Reset Winsock (netsh winsock reset + reboot)'
        DlgNetIpReset     = 'Reset IP stack (netsh int ip reset + reboot)'
        DlgNetRelease     = 'Release + Renew IP (ipconfig /release /renew)'
        DlgNetRunSelected = 'Run selected'
        DlgNetStatus      = 'Network status'
        DlgNetProxy       = 'Show proxy'
        DlgNetPingLabel   = 'Ping:'
        DlgNetTracertLabel = 'Tracert:'
        DlgNetGoBtn       = 'GO'
        DlgNetClose       = 'Close'
        DlgNetNoneSelected = 'Nothing selected.'
        DlgNetWinsockNote = 'Winsock and/or IP reset: reboot required after execution!'
        LogNetTools       = 'Network / DNS'
        LogNetFlushDns    = 'Flushing DNS cache...'
        LogNetWinsock     = 'Resetting Winsock...'
        LogNetIpReset     = 'Resetting IP stack...'
        LogNetRelease     = 'Releasing IP...'
        LogNetRenew       = 'Renewing IP...'
        LogNetStatus      = 'Network status'
        LogNetProxy       = 'Proxy settings'
        LogNetPing        = 'Ping'
        LogNetTracert     = 'Tracert'
        LogNetRebootNeeded = 'Reboot required to apply changes.'
        # Hosts File
        DlgHostsBtnHosts   = 'Hosts file'
        # v7.95: Wi-Fi passwords
        DlgWifiBtn         = 'Wi-Fi passwords'
        DlgWifiTitle       = 'Wi-Fi passwords'
        DlgWifiNote        = 'Saved Wi-Fi networks of this PC. Save them before reinstalling Windows, restore after.'
        DlgWifiShow        = 'Show networks and passwords'
        DlgWifiExport      = 'Save to folder…'
        DlgWifiImport      = 'Restore from folder…'
        DlgWifiClose       = 'Close'
        DlgWifiPickExport  = 'Where to save Wi-Fi networks (e.g. a USB drive)'
        DlgWifiPickImport  = 'Folder with saved Wi-Fi networks (WiFi_PCNAME_date)'
        LogWifiShow        = 'Wi-Fi: saved networks and passwords'
        LogWifiExport      = 'Wi-Fi: saving networks to folder'
        LogWifiImport      = 'Wi-Fi: restoring networks from folder'
        MsgWifiNoWlan      = 'Wi-Fi unavailable: WLAN service is not running, this PC has no Wi-Fi adapter, or it is disabled in Device Manager.'
        MsgWifiNone        = 'No saved Wi-Fi networks.'
        MsgWifiNoKey       = '(no password / enterprise network)'
        MsgWifiCount       = 'Wi-Fi networks: {0}'
        MsgWifiExported    = 'Wi-Fi networks saved: {0}. Folder:'
        MsgWifiPlainWarn   = 'Warning: passwords are stored in plain text in these files. Do not leave the USB drive with strangers.'
        MsgWifiNoFiles     = 'No Wi-Fi network files (*.xml) in the selected folder.'
        MsgWifiImported    = 'Wi-Fi networks restored: {0}, failed: {1}.'
        TipHostsFile       = 'View, edit and manage the hosts file: add, remove, enable/disable entries, backup, reset'
        DlgHostsTitle      = 'Hosts file — manage entries'
        DlgHostsColIP      = 'IP address'
        DlgHostsColHost    = 'Hostname'
        DlgHostsColActive  = 'Status'
        DlgHostsActive     = 'Active'
        DlgHostsCommented  = 'Disabled'
        DlgHostsLblIP      = 'IP:'
        DlgHostsLblHost    = 'Host:'
        DlgHostsBtnAdd     = 'Add'
        DlgHostsBtnRemove  = 'Remove'
        DlgHostsBtnToggle  = 'Enable / Disable'
        DlgHostsBtnNotepad = 'Open in Notepad'
        DlgHostsBtnBackup  = 'Backup'
        DlgHostsBtnReset   = 'Reset to default'
        DlgHostsBtnReload  = 'Reload'
        DlgHostsBtnClose   = 'Close'
        DlgHostsNoSelect   = 'Select a row in the list.'
        DlgHostsResetQ     = "Reset hosts to Windows default content?`n`nAll custom entries will be removed."
        DlgHostsResetTitle = 'Reset hosts'
        DlgHostsInvalidIP  = 'Enter an IP address.'
        DlgHostsInvalidHost = 'Enter a hostname.'
        DlgHostsDupEntry   = 'This entry already exists in the hosts file.'
        LogHostsSection    = 'Hosts File'
        LogHostsBackup     = 'Backing up hosts...'
        LogHostsBackupOk   = 'Backup created:'
        LogHostsReset      = 'Resetting hosts to default...'
        LogHostsResetOk    = 'Hosts reset to Windows default.'
        LogHostsAdd        = 'Hosts entry added:'
        LogHostsRemove     = 'Hosts entry removed:'
        LogHostsToggle     = 'Hosts entry toggled:'
        BtnExportDrivers  = 'Export all drivers'
        BtnInstallDrivers = 'Install drivers from folder'
        BtnInstallDriversShort = 'From folder'
        BtnDriverUpdate   = 'Drivers: WU'
        DlgDriverUpdateTitle = 'Drivers: Windows Update + Microsoft Catalog'
        BtnStorageCheck   = 'Storage / VMD check'
        BtnTpmSecureBoot  = 'TPM / Secure Boot'
        BtnClearLocalLicense = 'Clear local license'
        BtnInstallKey     = 'Install Key + Activate'
        BtnTroubleshootActivation = 'Troubleshoot Activation'
        BtnRemoveKey      = 'Remove Key (upk + cpky)'
        BtnUpgradeNormal  = 'Upgrade Home -> Pro normal mode'
        BtnUpgradeAudit   = 'Upgrade Home -> Pro audit mode'
        BtnUpgradeW11     = 'Upgrade Windows 10 -> 11 (bypass)'
        TipUpgradeW11     = 'Sets TPM/CPU bypass in registry, downloads Windows 11 Installation Assistant (~4MB) and runs quiet install. Works on unsupported hardware'
        BtnResetTokens    = 'Reset tokens.dat + Activate'
        BtnGetDti         = 'Get Installation ID (dti)'
        BtnActivationPortal = 'Open Microsoft activation portal'
        BtnApplyCid       = 'Apply Confirmation ID (atp)'
        BtnRearm          = 'Rearm (? of 3)'
        TipRearm          = 'slmgr /rearm — resets grace period (up to 3 times lifetime). Requires reboot. The counter shows how many attempts remain'
        BtnSysprepGui     = 'Sysprep (GUI)'
        BtnSysprepGen     = 'Sysprep generalize / oobe / shutdown'
        BtnShareDrive     = 'Share drive'
        BtnConnectDrive   = 'Connect shared drive'
        BtnShareInfo      = 'Connection info'
        DlgKeyTitle       = 'Product Key'
        DlgKeyPrompt      = 'Enter product key in format XXXXX-XXXXX-XXXXX-XXXXX-XXXXX:'
        DlgKeyInvalid     = 'Invalid format. Expected 5 groups of 5 characters A-Z/0-9 separated by dashes.'
        DlgKeySourceTitle = 'Key source'
        DlgKeySourcePrompt = 'Where should the product key come from?'
        BtnKeyManual      = 'Enter manually'
        BtnKeyFromFile    = 'Take from Pro file'
        BtnKeyFromFileHome = 'Take from Home file'
        DlgKeyFileNotFound = 'File {0} was not found in the Helper folder or in the root of any drive. Put it into the WinKeys folder next to helper-gui.ps1 or select the file manually.'
        DlgKeyFileConfirm = "Key from file:`n`n{0}`n`nFile: {1}`nLine: {2}`nAvailable keys: {3}`n`nInstall and activate?"
        DlgKeysExhaustedTitle = 'No keys left'
        DlgKeysExhausted  = "No available keys left in {0}.`n`nTotal: {1}, used: {2}, bad: {3}.`n`nAdd new keys to the file."
        LogKeyFileUsing   = 'Key taken from file {0}, line {1}'
        LogKeyFileError   = 'Failed to read the key file:'
        LogKeyFileMarked  = 'Key marked in file as {0}'
        LogKeyFileMarkFailed = 'Failed to write the mark to the key file:'
        LogKeysLow        = 'Warning: available keys left in the key file: {0}'
        DlgCidTitle      = 'Confirmation ID'
        DlgCidPrompt      = 'Enter Confirmation ID (digits and dashes only, minimum 48 digits):'
        DlgCidInvalid     = 'CID must contain only digits and dashes (minimum 48 digits).'
        DlgCidShort       = 'CID is too short (minimum 48 digits required).'
        Confirm           = 'Confirmation'
        Cancelled         = 'Cancelled by user.'
        DlgRemoveKey      = 'Remove the current product key from the system and registry?'
        DlgAtoFailed      = "slmgr /ato did not complete activation.`n`nOpen Windows Settings → Activation?`n`nWindows activates the key through its own mechanism. The key is already installed — no need to re-enter it."
        DlgClearLocalLicense = "This will not remove the digital license/hardware entitlement stored on Microsoft activation servers.`n`nOnly local data will be cleared:`n• slmgr /upk — remove installed key from the system`n• slmgr /cpky — remove key from registry`n`nUse before a master image only if you understand the consequences.`n`nContinue?"
        DlgClearLocalLicenseTitle = 'Clear local license'
        DlgResetTokens    = "The following will be performed:`n`n• stop sppsvc service`n• back up the whole spp\store\2.0 folder`n• rename tokens.dat`n• restart service`n• slmgr /ato + /xpr`n`nContinue?"
        DlgBitLockerDisable = "BitLocker is enabled or the drive is encrypted.`n`nDisable BitLocker on the system drive?`n`nImportant: this starts disk decryption and may take a long time."
        DlgBitLockerDisableTitle = 'Disable BitLocker'
        DlgCreateRestorePoint = "Create a system restore point now?`n`nRecommended before sysprep, edition upgrade and tokens.dat reset."
        DlgRestorePointTitle = 'Restore Point'
        DlgRebootNow      = "Reboot this computer now?`n`nUnsaved data will be lost."
        DlgShutdownNow    = "Shut down this computer now?`n`nUnsaved data will be lost."
        DlgRebootAfterDism = "Edition change completed successfully.`n`nRestart the computer to finish the operation."
        DlgPowerTitle     = 'Power'
        DlgAboutTitle     = 'About'
        DlgOemInfoTitle   = 'OEMInformation'
        DlgOemInfoHint    = "OEMInformation values will be written to HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation.`nEmpty fields remove the corresponding registry value. BMP logo is recommended."
        DlgRenameJoinTitle = 'Rename / Domain Join'
        DlgRenameJoinHint = 'Enter a new computer name and/or domain. If domain is specified, Add-Computer will be used for domain join. Reboot is usually required after the operation.'
        DlgAutopilotTitle = 'Hardware hash / Autopilot'
        DlgAutopilotMode  = "Choose mode:`n`nYES — export hardware hash to CSV`nNO — run online registration with Get-WindowsAutoPilotInfo -Online`nCANCEL — cancel"
        DlgAutopilotInstall = "Get-WindowsAutoPilotInfo was not found.`n`nInstall it from PowerShell Gallery for the current user?"
        DlgHardwareReportTitle = 'Save hardware report'
        DlgExportDriversFolder = 'Select destination folder for driver export'
        DlgInstallDriversFolder = 'Select folder with driver INF files'
        DlgSysprepGui     = 'Launch Sysprep GUI?'
        DlgSysprepGen     = "WARNING:`n`n• Sysprep /generalize will reset system identifiers.`n• /shutdown will power off the PC immediately after completion.`n• On next boot the machine will enter OOBE.`n• Unsaved data will be lost.`n`nAre you sure?"
        DlgSysprepGenTitle= 'Confirm Sysprep generalize'
        DlgScriptNotFound = "Script not found:`n{0}`n`nPlace {1} in the Helper folder."
        DlgSysprepFinal   = "Type the word 'YES' (uppercase) to confirm generalize+shutdown:"
        DlgSysprepFinalTitle = 'Final Confirmation'
        DlgSysprepFinalInvalid = 'Type exactly YES (uppercase) to confirm.'
        DlgUpgradeNormal  = "Start edition upgrade Home -> Pro via changepk.exe?`n`nFor NORMAL Windows mode only. Does NOT work in Audit Mode — use the DISM button instead.`n`nGeneric key $ProGenericKey only changes the edition, does not activate. Reboot required."
        DlgUpgradeNormalTitle = 'Edition Upgrade via changepk'
        DlgUpgradeAudit   = "Start edition upgrade Home -> Pro via DISM?`n`nUniversal method — works in both Audit Mode and normal mode. Process takes 10-30 minutes in a separate cmd window.`n`nGeneric key $ProGenericKey only changes the edition, does not activate. Reboot required."
        DlgUpgradeAuditTitle = 'Edition Upgrade via DISM'
        LogShowStatus     = 'Current activation status'
        LogShowKey        = 'Retrieving product key'
        LogRefreshBadge   = 'Status badge refreshed.'
        LogBitLocker      = 'Checking BitLocker'
        LogCheckActivationServer = 'Checking Microsoft activation server'
        LogCreateRestorePoint = 'Creating restore point'
        LogRebootNow      = 'Rebooting computer'
        LogShutdownNow    = 'Shutting down computer'
        LogAbout          = 'Version / About'
        LogOemInfo        = 'OEMInformation'
        LogRenameJoin     = 'Rename / Domain Join'
        LogAutopilotHash  = 'Hardware hash / Autopilot'
        LogDismHealth     = 'DISM image health check'
        LogHardwareReport = 'Hardware report'
        LogProblemDevices = 'Driver / problem device check'
        LogExportDrivers  = 'Export all drivers'
        LogInstallDrivers = 'Install drivers from folder'
        LogStorageCheck   = 'Storage / RAID / VMD check'
        LogTpmSecureBoot  = 'TPM / Secure Boot'
        LogClearLocalLicense = 'Clearing local license'
        LogInstallKey     = 'Installing key + activation + check'
        LogOpenActivationSettings = 'Opening Settings → Activation'
        LogTroubleshootActivation = 'Opening Settings → Activation (troubleshoot activation)'
        LogMsdtNotFound           = 'msdt.exe not found — opening Settings → Activation'
        LogRemoveKey      = 'Removing product key'
        LogUpgradeNormal  = 'Upgrade -> Pro via changepk'
        LogUpgradeAudit   = 'Upgrade -> Pro via DISM'
        LogResetTokens    = 'Resetting tokens.dat and activating'
        LogGetDti         = 'Installation ID for phone activation'
        LogOpenActivationPortal = 'Opening Microsoft activation site'
        LogPortalOpened   = 'Microsoft activation site opened:'
        LogPortalFailed   = 'Failed to open Microsoft activation site:'
        LogActivationPortalHelp = 'Instructions: on the Microsoft website enter the Installation ID from the previous step. The site returns a Confirmation ID. Come back to this script and click "Apply Confirmation ID (atp)". The Installation ID is not entered in the Confirmation ID box.'
        LogApplyCid       = 'Applying CID + activation + check'
        LogSysprepGui     = 'Sysprep GUI'
        LogSysprepGen     = 'Sysprep generalize/oobe/shutdown'
        LogShareDrive     = 'Share drive (Share-Drive.cmd)'
        LogConnectDrive   = 'Connect shared drive (Connect-Drive.cmd)'
        LogScriptStarted  = 'Script started in a separate console window.'
        LogShareInfo      = 'Opening the connection info folder:'
        LogKeyResults    = 'Product key search results:'
        LogOemKey         = '  OEM key (BIOS/UEFI):'
        LogOemNotFound    = '  OEM key (BIOS/UEFI): not found'
        LogRegKeyGeneric  = '  DigitalProductId:'
        LogRegKeyDigital  = '  (digital license — real key is not stored in registry)'
        LogRegKey         = '  DigitalProductId (registry):'
        LogRegNotFound    = '  DigitalProductId: could not decode'
        LogPartial        = '  Last 5 characters:'
        LogLicType        = '  License type:'
        LogKeyCopied      = 'Key copied to clipboard:'
        LogNoKeyToCopy    = 'No suitable key found to copy.'
        LogStoppingSppsvc = 'Stopping sppsvc...'
        LogSppsvcStopped  = 'sppsvc stopped.'
        LogSppsvcStopFail = 'Failed to stop sppsvc:'
        LogBackupCreated  = 'Backup created:'
        LogTokensNotFound = 'tokens.dat not found (may already be reset).'
        LogBackupFolderFail = 'Failed to back up spp\store\2.0 folder:'
        LogBitLockerDrive = 'System drive:'
        LogBitLockerProtection = 'Protection status:'
        LogBitLockerConversion = 'Conversion status:'
        LogBitLockerEncrypted = 'Encrypted:'
        LogBitLockerLocked = 'Lock status:'
        LogBitLockerRaw = 'manage-bde -status output:'
        LogBitLockerNotEnabled = 'BitLocker is not enabled or the drive is already decrypted. No disable action is required.'
        LogBitLockerUnknown = 'Could not reliably determine BitLocker state. Auto-disable was not performed.'
        LogBitLockerOffStarted = 'BitLocker disable command started. Wait for decryption to finish.'
        LogManageBdeNotFound = 'manage-bde.exe not found.'
        LogActivationServerTarget = 'Checking TCP access:'
        LogActivationServerOk = 'Activation server is reachable over TCP/443.'
        LogActivationServerFail = 'TCP/443 is unreachable. Possible causes: no internet, DNS issue, proxy/firewall blocking Microsoft activation.'
        LogActivationServerDns = 'DNS/IP:'
        LogActivationServerTcp = 'TcpTestSucceeded:'
        LogActivationServerFallback = 'Test-NetConnection is unavailable or failed, trying direct TCP test.'
        LogRestorePointDescription = 'Description:'
        LogRestorePointCreated = 'Restore point created.'
        LogRestorePointFailed = 'Failed to create restore point:'
        LogRestorePointHint = 'Check whether System Protection is enabled for the system drive. Windows may also block frequent restore point creation.'
        LogShutdownExeNotFound = 'shutdown.exe not found.'
        LogDismExeNotFound = 'DISM.exe not found.'
        LogCmdExeNotFound = 'cmd.exe not found.'
        LogDismHealthStarted = 'DISM CheckHealth + ScanHealth finished.'
        LogDismHealthWait = 'Do not close the window until it finishes. ScanHealth may take a while.'
        LogReportSaved    = 'Report saved:'
        LogNoProblemDevices = 'No real driver problems found. Old/disconnected USB devices, volumes and monitors are not counted as driver errors.'
        LogPnputilNotFound = 'pnputil.exe not found.'
        LogDriverExportDone = 'Driver export completed.'
        LogDriverInstallDone = 'Driver add/install completed.'
        LogNoStorageControllers = 'No Storage/RAID/VMD controllers found by keywords.'
        LogSecureBootUnsupported = 'Secure Boot is unavailable or the system is not booted in UEFI mode.'
        LogDismStartedInline = 'DISM is running inside this tool. Progress is shown at the bottom.'
        LogDismExitCode   = 'DISM exited with code:'
        LogDismCode32     = 'Code 32: a file DISM needs is in use by another process (e.g. Windows Update is running or another DISM is still active). Wait a few minutes or restart the PC and try again.'
        LogDismLogErrors  = 'Errors from the DISM log (last lines):'
        LogDismStdErr     = 'DISM stderr:'
        LogOemInfoApplied = 'OEMInformation has been written.'
        LogOemInfoLogoCopied = 'Logo copied:'
        LogOemInfoLogoWarning = 'Warning: Windows usually expects a BMP logo. Other formats may not be displayed.'
        LogRenameOnlyDone = 'Computer rename completed. Reboot required.'
        LogDomainJoinDone = 'Domain join command completed. Reboot required.'
        LogAutopilotSaved = 'Hardware hash saved:'
        LogAutopilotOnline = 'Online registration started/completed via Get-WindowsAutoPilotInfo -Online.'
        LogAutopilotInstalling = 'Installing Get-WindowsAutoPilotInfo from PowerShell Gallery...'
        LogAutopilotNotFound = 'Get-WindowsAutoPilotInfo was not found.'
        LogAutopilotFailed = 'Autopilot operation failed:'
        LogClearLocalLicenseLimit = 'Important: Microsoft server-side digital license / hardware entitlement cannot be removed locally. This only clears the local installed key and registry key.'
        LogLocalLicenseCleaned = 'Local license cleanup completed. Check activation status after reboot/cloning.'
        LogRebooting = 'Reboot command started.'
        LogShuttingDown = 'Shutdown command started.'
        LogRebootDeferred = 'Reboot deferred by user. Reboot Windows manually later.'
        LogDismPromptReboot = 'DISM edition change completed. Reboot is required.'
        LogMoveFail       = 'Failed to move tokens.dat:'
        LogStartingSppsvc = 'Starting sppsvc...'
        LogSppsvcStarted  = 'sppsvc started.'
        LogSppsvcStartFail= 'Failed to start sppsvc:'
        LogChangepkNotFound = 'changepk.exe not found.'
        LogUseDisminstead = 'If you are in Audit Mode — use the DISM button.'
        LogFound          = 'Found:'
        LogRunning        = 'Running:'
        LogChangepkCode0  = 'changepk exited with code 0 — UI delegated to system. Check Settings -> Activation.'
        LogChangepkError  = 'changepk exited with code'
        LogAuditModeError = 'If the system is in Audit Mode — this is expected, use the DISM button.'
        LogUpgradeRunning = 'Upgrade process running (PID'
        LogRebootNeeded   = 'REBOOT REQUIRED after completion.'
        LogException      = 'Exception:'
        LogImageState     = 'ImageState:'
        LogAuditMode      = 'System is in Audit Mode — DISM is the correct method.'
        LogOobeMode       = 'System is in OOBE state.'
        LogNormalMode     = 'System is in normal mode (IMAGE_STATE_COMPLETE).'
        LogImageStateErr  = 'Could not determine ImageState from registry.'
        LogDismCmd        = 'Command: DISM.exe'
        LogDismNoClose    = 'DISM is starting in a separate cmd window. Do NOT close it until finished.'
        LogDismTime       = 'Process may take 10-30 minutes (longer on slow drives).'
        LogDismStarted    = 'cmd window started (PID'
        LogDismWatchIt    = 'Monitor progress in that window.'
        LogDismReboot     = 'After successful completion (ExitCode 0 or 3010) reboot the system.'
        LogDismFail       = 'Failed to launch DISM:'
        LogSysprepRunning = 'Sysprep GUI launched in a separate window.'
        LogSysprepShutdown= 'Sysprep launched. Machine will shut down after completion.'
        LogReady          = 'Ready. Select an action.'
        LogUser           = 'User:'
        LogHost           = 'Host:'
        LogPSVer          = 'PS version:'
        LogCopied         = 'Copied to clipboard:'
        MsgKeyTitle       = 'Windows Product Key'
        MsgKeyOem         = 'OEM key (BIOS/UEFI):'
        MsgKeyReg         = 'DigitalProductId (registry):'
        MsgKeyRegGeneric  = 'DigitalProductId:'
        MsgKeyDigital     = '(digital license — key not in registry)'
        MsgKeyEdition     = 'Edition:'
        MsgKeyPartial     = 'Last 5 characters:'
        MsgKeyLic         = 'License type:'
        MsgKeyNotFound    = 'Key not found by any method.'
        MsgKeyCopyQ       = 'Copy the found key to clipboard?'
        MsgActTitle       = 'Windows Activation Status'
        MsgActProduct     = 'Product:'
        MsgActPartial     = 'Key (last 5):'
        MsgActLicType     = 'License type:'
        MsgActKeyBios     = '(this is the BIOS/UEFI key of this computer)'
        MsgActKeyNotBios  = '(BIOS/UEFI holds a different key, ending in {0})'
        LicRetail         = 'Retail — transferable: remove the key here (slmgr /upk, /cpky) and activate on the other PC; if refused, activate by phone (slui 4)'
        LicOem            = 'OEM ({0}) — bound to this computer, cannot be transferred to another PC'
        LicMak            = 'Volume MAK — each activation uses one count from the limit; removing the key does not return it'
        LicKms            = 'Volume KMS (GVLK) — activated by the organization''s KMS server; the key is generic, nothing to transfer'
        LicOther          = '{0}'
        MsgActGrace       = 'Grace remaining:'
        MsgActDays        = 'days'
        ErrNoAdmin        = "This tool requires administrator privileges.`n`nRun helper.bat as administrator or use an elevated PowerShell."
        ErrNoAdminTitle   = 'Insufficient privileges'
        # Button tooltips
        TipShowStatus     = 'Runs slmgr /dlv — detailed technical report: edition, channel, license GUID, grace period expiry'
        TipShowKey        = 'Searches for product key: first in BIOS/UEFI firmware (OEM), then decodes DigitalProductId from registry. Useful when the sticker is lost'
        TipRefreshBadge   = 'Reads activation status from WMI without running slmgr. Fast. Use after manual operations outside this tool'
        TipBitLocker      = 'Shows BitLocker status for the system drive and offers to disable BitLocker if it is enabled or encrypted'
        TipCheckActivationServer = 'Checks activation.sls.microsoft.com:443. Useful when slmgr /ato fails because of internet, DNS, proxy or firewall issues'
        TipCreateRestorePoint = 'Creates a system restore point before risky operations: sysprep, edition upgrade, tokens.dat reset'
        TipRebootNow      = 'Reboots the computer after confirmation'
        TipShutdownNow    = 'Shuts down the computer after confirmation'
        TipAbout          = 'Shows script version, file path, Windows, PowerShell and current host'
        TipOemInfo        = 'Writes OEMInformation: manufacturer, model, support phone, URL and logo path for branded client images'
        TipRenameJoin     = 'Renames the computer and/or joins it to a domain via Add-Computer before deploy/sysprep'
        TipAutopilotHash  = 'Exports hardware hash to CSV or runs Get-WindowsAutoPilotInfo -Online for Autopilot/Intune'
        TipDismHealth     = 'Runs DISM /CheckHealth and /ScanHealth to verify system image health before sysprep'
        TipDismRestore    = 'DISM /RestoreHealth - repairs the Windows image. Enabled only after the DISM check found corruption. Needs internet (Windows Update), 10-30 minutes, reboot afterwards'
        TipHardwareReport = 'Collects a report: model, serial, BIOS, CPU, RAM, disks, network, TPM, Secure Boot, BitLocker, Windows and activation'
        TipExportDrivers  = 'Exports all installed drivers using pnputil /export-driver * to the selected folder'
        TipInstallDrivers = 'Adds and installs drivers from the selected folder using pnputil /add-driver *.inf /subdirs /install'
        TipDriverUpdate   = 'First writes devices with errors and the reasons to the log (works offline too). Then searches Microsoft only: Windows Update, then Microsoft Catalog by Hardware ID. Installs the selected ones with a restore point, a journal and rollback. Finally checks the disk layout and offers to give free space to C:'
        TipStorageCheck   = 'Gives a short storage readiness verdict: normal NVMe/AHCI or Intel RST/VMD, and what to do before Acronis/WinPE/Windows Setup'
        TipTpmSecureBoot  = 'Shows TPM, Secure Boot, UEFI/Legacy and BitLocker preflight for Windows 11/Autopilot/BitLocker'
        TipClearLocalLicense = 'Removes the local Windows key from the system and registry via slmgr /upk and /cpky. Does not remove Microsoft server-side digital entitlement'
        TipInstallKey     = 'Enters the product key (slmgr /ipk), then activates online (slmgr /ato) and checks the result (slmgr /xpr)'
        TipTroubleshootActivation = 'Runs the Windows Activation Troubleshooter (msdt). Helps activate an installed key when slmgr /ato fails — uses the modern SLUI/ClipSVC mechanism'
        TipRemoveKey      = 'Removes the key from the system (slmgr /upk) and registry (slmgr /cpky). Windows will become deactivated'
        TipUpgradeNormal  = 'Changes edition from Home to Pro via changepk.exe. Works in normal Windows mode only. Use the button below for Audit Mode'
        TipUpgradeAudit   = 'Changes edition from Home to Pro via DISM /Set-Edition. Works in Audit Mode and normal mode. Process takes 10-30 minutes'
        TipResetTokens    = 'Stops the licensing service, backs up the whole spp\store\2.0 folder, renames tokens.dat, restarts the service and activates. Fixes corrupted license database'
        TipGetDti         = 'Gets Installation ID for phone activation with Microsoft (slmgr /dti). Use when online activation is unavailable'
        TipActivationPortal = 'Opens the official Microsoft activation site. Use it after Get Installation ID, then return and apply Confirmation ID'
        TipApplyCid       = 'Applies the Confirmation ID received from Microsoft by phone (slmgr /atp), then completes activation'
        TipSysprepGui     = 'Opens the standard Sysprep window to manually select image preparation mode'
        TipSysprepGen     = 'CAUTION: runs Sysprep /generalize /oobe /shutdown — resets system identifiers and SHUTS DOWN the PC. Irreversible'
        TipShareDrive     = 'Runs Share-Drive.cmd: share (SMB) a drive or folder of this PC. Runs as administrator'
        TipConnectDrive   = 'Runs Connect-Drive.cmd: map a shared drive/folder of another PC to a drive letter. Runs without administrator rights'
        TipShareInfo      = 'Open the Helper folder with Подключение_*.txt files (connection details for the shared drive)'
        TipLangBtn        = 'Switch interface to Russian'
        # Layout switch
        TipCopyMode       = 'In this mode commands are not executed — they are copied to clipboard for manual use'
        # MAS
        BtnMas            = 'Microsoft Activation Scripts (MAS)'
        TipMas            = 'Downloads and runs MAS (get.activated.win) in a separate PowerShell window. Includes HWID/KMS38/Online KMS activation tools and license diagnostics'
        DlgMasTitle       = 'Microsoft Activation Scripts'

        # Ribbon — short button labels
        RibBtnStatus      = 'Show Status'
        RibBtnShowKey     = 'Show Key'
        RibBtnRefresh     = 'Refresh Badge'
        RibBtnBitLocker   = 'BitLocker'
        RibBtnActivationServer = 'Activation server'
        RibBtnRestorePoint = 'Restore Point'
        RibBtnRebootNow   = 'Reboot'
        RibBtnShutdownNow = 'Shutdown'
        RibBtnAbout       = 'About'
        RibBtnOemInfo     = 'OEMInfo'
        RibBtnRenameJoin  = 'Rename/Domain'
        RibBtnAutopilotHash = 'Autopilot'
        RibBtnDismHealth  = 'DISM health'
        RibBtnHardwareReport = 'HW report'
        RibBtnExportDrivers  = 'Export drivers'
        RibBtnInstallDrivers = 'Install drivers'
        RibBtnStorageCheck   = 'Storage/VMD'
        RibBtnTpmSecureBoot  = 'TPM/SB'
        RibBtnClearLocalLicense = 'Local license'
        RibBtnInstall     = 'Install Key'
        RibBtnRemove      = 'Remove Key'
        RibBtnUpNormal    = 'Home->Pro normal'
        RibBtnUpAudit     = 'Home->Pro DISM'
        RibBtnUpW11       = 'Win 10 -> 11'
        RibBtnTokens      = 'Reset tokens.dat'
        RibBtnDti         = 'Install ID (dti)'
        RibBtnCid         = 'Confirm ID (atp)'
        RibBtnSysprepGui  = 'Sysprep GUI'
        RibBtnSysprepGen  = 'generalize / shutdown'
        RibBtnMas         = 'Microsoft (MAS)'
        BtnMasLocal       = 'Local'
        TipMasLocal       = 'Run MAS 3.14 from MAS_AIO.cmd in the Helper folder, without internet. Same SHA256 check and same Ohook process-check fix.'
        DlgMasLocalMissing = 'File {0} was not found. Put MAS_AIO.cmd (MAS 3.14) into the Helper folder.'
        DlgMasLocalTitle  = 'MAS (local file)'
        RibSecInfo        = 'Information'
        RibSecKey         = 'Key'
        RibSecEdition     = 'Edition'
        RibSecActivation  = 'Activation'
        RibSecSysprep     = 'Sysprep'
        RibSecTools       = 'Tools'
        RibSecDeploy      = 'Deploy'
        RibSecHardware    = 'Hardware / Drivers'
        RibSecSystem      = 'System'
        DlgMas            = "A script will be downloaded and executed from get.activated.win`n`nThe script will run in a separate visible PowerShell window.`nYou will be able to see everything that happens.`n`nContinue?"
    }
}
function S { param([string]$Key) return $script:Strings[$script:Lang][$Key] }
# Короткий текст на языке интерфейса без ключа в словаре (как локальная T в отчёте по железу)
function T { param([string]$RuText, [string]$EnText) if ($script:Lang -eq 'RU') { $RuText } else { $EnText } }

# ---------- Проверка прав администратора ----------
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = [Security.Principal.WindowsPrincipal]::new($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    # Показываем на обоих языках сразу
    $msg = $script:Strings.RU.ErrNoAdmin + "`n`n---`n`n" + $script:Strings.EN.ErrNoAdmin
    [void][System.Windows.Forms.MessageBox]::Show($msg,
        $script:Strings.RU.ErrNoAdminTitle,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
}

# ---------- Цвета лога ----------
$ColorDefault = [System.Drawing.Color]::FromArgb(180, 230, 180)
$ColorOK      = [System.Drawing.Color]::FromArgb(120, 230, 120)
$ColorWarn    = [System.Drawing.Color]::FromArgb(240, 200, 100)
$ColorError   = [System.Drawing.Color]::FromArgb(240, 110, 110)
$ColorStep    = [System.Drawing.Color]::FromArgb(120, 200, 240)
$ColorMuted   = [System.Drawing.Color]::FromArgb(140, 140, 140)

# ---------- Логирование ----------
function Write-Log {
    param(
        [string]$Text = '',
        [ValidateSet('Default','OK','Warn','Error','Step','Muted')]
        [string]$Level = 'Default',
        [switch]$NoTimestamp,
        [switch]$Bold
    )
    $color = switch ($Level) {
        'OK'    { $ColorOK }    'Warn'  { $ColorWarn }
        'Error' { $ColorError } 'Step'  { $ColorStep }
        'Muted' { $ColorMuted } default { $ColorDefault }
    }
    $prefix = switch ($Level) {
        'Step'  { '>>>' } 'OK'    { '[OK]' }
        'Warn'  { '[!]' } 'Error' { '[X]'  }
        default { '   ' }
    }
    if ($NoTimestamp) { $line = $Text }
    else {
        $ts = (Get-Date).ToString('HH:mm:ss')
        $line = if ($Text) { "$ts $prefix $Text" } else { '' }
    }
    $logBox.SelectionStart  = $logBox.TextLength
    $logBox.SelectionLength = 0
    $logBox.SelectionColor  = $color
    $logBox.SelectionFont   = if ($Bold) {
        New-Object System.Drawing.Font($logBox.Font, [System.Drawing.FontStyle]::Bold)
    } else { $logBox.Font }
    $logBox.AppendText($line + "`r`n")
    $logBox.SelectionColor = $ColorDefault
    $logBox.SelectionStart = $logBox.TextLength
    $logBox.ScrollToCaret()
    # Счётчик: пока журнал прокачивает окно, вопрос об обновлении ждёт — действие могло уже начаться
    $script:LogPumping++
    try { [System.Windows.Forms.Application]::DoEvents() } finally { $script:LogPumping-- }
}

# ---------- Получение ключа продукта ----------
function Get-ProductKey {
    $result = [pscustomobject]@{
        OemKey      = ''; OemEdition  = ''
        RegKey      = ''; RegEdition  = ''
        LicenseType = ''; PartialKey  = ''
    }
    try {
        # -Property: WMI вычисляет только нужные поля (полный запрос SoftwareLicensingService ~1 с, этот ~0,1–0,4 с)
        $sls = Get-CimInstance -ClassName SoftwareLicensingService -Property OA3xOriginalProductKey, OA3xOriginalProductKeyDescription -ErrorAction Stop
        if ($sls.OA3xOriginalProductKey)            { $result.OemKey     = $sls.OA3xOriginalProductKey }
        if ($sls.OA3xOriginalProductKeyDescription) { $result.OemEdition = $sls.OA3xOriginalProductKeyDescription }
    } catch { }

    $installedName = ''
    try {
        # WQL-фильтр: без него WMI вычисляет свойства всех лицензий (~15 с), с ним — только нужной (<1 с)
        $p = Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "ApplicationID='$WindowsAppId' AND PartialProductKey IS NOT NULL" -Property ApplicationID, PartialProductKey, Name, LicenseIsAddon, Description -ErrorAction Stop |
             Where-Object { $_.ApplicationID -eq $WindowsAppId -and $_.PartialProductKey } |
             Select-Object -First 1
        if ($p) {
            $result.PartialKey  = $p.PartialProductKey
            $installedName      = $p.Name
            $result.LicenseType = switch ($p.LicenseIsAddon) {
                $true { 'Addon' }
                default {
                    if ($p.Description -match 'OEM')     { 'OEM' }
                    elseif ($p.Description -match 'Retail') { 'Retail' }
                    elseif ($p.Description -match 'Volume') { 'Volume' }
                    else { ($p.Description -replace '\(.*?\)', '').Trim() }
                }
            }
        }
    } catch { }

    if ($result.OemKey -and -not $result.OemEdition) {
        $oemPartial = $result.OemKey.Substring($result.OemKey.Length - 5)
        if ($result.PartialKey -and $oemPartial -eq $result.PartialKey) {
            $result.OemEdition = if ($installedName) { $installedName } else { 'same as installed' }
        } else {
            try {
                $edId = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).EditionID
                if ($edId) { $result.OemEdition = "Windows $edId (keys differ)" }
            } catch { }
        }
    }

    try {
        $regPath  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $regProps = Get-ItemProperty -Path $regPath -ErrorAction Stop
        $dpid     = $regProps.DigitalProductId
        $result.RegEdition = if ($installedName) { $installedName }
                             elseif ($regProps.EditionID) { "Windows $($regProps.EditionID)" }
                             else { '' }
        if ($dpid -and $dpid.Length -ge 67) {
            $keyOffset  = 52
            $isWin8Plus = [int]($dpid[66] / 6) -band 1
            $dpid[66]   = ($dpid[66] -band 0xF7) -bor (($isWin8Plus -band 2) * 4)
            $chars    = 'BCDFGHJKMPQRTVWXY2346789'
            $keyBytes = [byte[]]$dpid[$keyOffset..($keyOffset + 14)]
            $key = ''
            for ($i = 24; $i -ge 0; $i--) {
                $cur = 0
                for ($j = 14; $j -ge 0; $j--) {
                    $cur = $cur * 256 -bxor $keyBytes[$j]
                    $keyBytes[$j] = [math]::Floor($cur / 24)
                    $cur = $cur % 24
                }
                $key = $chars[$cur] + $key
                if (($i % 5 -eq 0) -and ($i -ne 0)) { $key = '-' + $key }
            }
            $knownGeneric = @(
                'VK7JG-NPHTM-C97JM-9MPGT-3V66T','W269N-WFGWX-YVC9B-4J6C9-T83GX',
                'TX9XD-98N7V-6WMQ6-BX7FG-H8Q99','YTMG3-N6DKC-DKB77-7M9GH-8HVX7',
                '3KHY7-WNT83-DGQKR-F7HPR-844BM','2B87N-8KFHP-DKV6R-Y2C8J-PKCKT'
            )
            $result.RegKey = if ($key -notin $knownGeneric) { $key } else { "generic ($key)" }
        }
    } catch { }
    return $result
}

# ---------- Статус активации ----------
function Get-ActivationStatus {
    try {
        # WQL-фильтр: без него WMI вычисляет свойства всех лицензий (~15 с), с ним — только нужной (<1 с)
        $product = Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "ApplicationID='$WindowsAppId' AND PartialProductKey IS NOT NULL" -Property ApplicationID, PartialProductKey, LicenseStatus, Name, GracePeriodRemaining, ProductKeyChannel -ErrorAction Stop |
                   Where-Object { $_.ApplicationID -eq $WindowsAppId -and $_.PartialProductKey } |
                   Select-Object -First 1
        if (-not $product) {
            return [pscustomobject]@{ IsActivated=$false; StatusCode=-1
                StatusText='Key not installed'; ProductName=''; PartialKey=''; GraceRemaining=0 }
        }
        $statusText = switch ($product.LicenseStatus) {
            0 { 'Unlicensed' }    1 { 'WINDOWS IS ACTIVATED' }
            2 { 'Out-of-Box Grace Period' }   3 { 'Out-of-Tolerance Grace Period' }
            4 { 'Non-Genuine Grace Period' }  5 { 'Notification' }
            6 { 'Extended Grace Period' }
            default { "Unknown status ($($product.LicenseStatus))" }
        }
        return [pscustomobject]@{
            IsActivated    = ($product.LicenseStatus -eq 1)
            StatusCode     = [int]$product.LicenseStatus
            StatusText     = $statusText
            ProductName    = $product.Name
            PartialKey     = $product.PartialProductKey
            GraceRemaining = [int]$product.GracePeriodRemaining
            Channel        = [string]$product.ProductKeyChannel   # Retail, OEM:DM, OEM:NONSLP, Volume:MAK, Volume:GVLK ...
        }
    } catch {
        return [pscustomobject]@{ IsActivated=$false; StatusCode=-2
            StatusText='Check error'; ProductName=''; PartialKey=''; GraceRemaining=0 }
    }
}

function Update-StatusBadge {
    param($Status)
    if (-not $Status) { $Status = Get-ActivationStatus }
    if ($Status.IsActivated) {
        $statusBadge.Text     = '[OK] ' + (S 'StatusOK').TrimStart('[OK] ')
        $statusBadge.BackColor = [System.Drawing.Color]::FromArgb(40, 130, 50)
    } elseif ($Status.StatusCode -in 2,3,5,6) {
        $statusBadge.Text     = '[!] ' + $Status.StatusText.ToUpper()
        $statusBadge.BackColor = [System.Drawing.Color]::FromArgb(200, 140, 30)
    } else {
        $statusBadge.Text     = '[X] ' + $Status.StatusText.ToUpper()
        $statusBadge.BackColor = [System.Drawing.Color]::FromArgb(180, 50, 50)
    }
    $script:LastBadgeStatus = $Status
    $statusBadge.ForeColor = [System.Drawing.Color]::White
    [System.Windows.Forms.Application]::DoEvents()
}

# Канал ключа (ProductKeyChannel) -> понятная фраза: можно ли перенести лицензию на другой ПК
function Get-LicenseTypeText {
    param([string]$Channel)
    if (-not $Channel) { return '' }
    switch -Regex ($Channel) {
        '^Retail'       { return (S 'LicRetail') }
        '^OEM'          { return ((S 'LicOem') -f $Channel) }
        'MAK'           { return (S 'LicMak') }
        'GVLK|KMS'      { return (S 'LicKms') }
        default         { return ((S 'LicOther') -f $Channel) }
    }
}

function Show-ActivationResult {
    param([switch]$ShowMessageBox)
    $s = Get-ActivationStatus
    $licText = Get-LicenseTypeText $s.Channel
    # совпадает ли установленный ключ с ключом из прошивки (после slmgr /upk Windows может сама подставить ключ из BIOS)
    $keyNote = ''
    if ($s.PartialKey) {
        $biosKey = ''
        try { $biosKey = [string](Get-CimInstance -ClassName SoftwareLicensingService -Property OA3xOriginalProductKey -ErrorAction Stop).OA3xOriginalProductKey } catch { }
        if ($biosKey.Length -ge 5) {
            $biosTail = $biosKey.Substring($biosKey.Length - 5)
            $keyNote  = if ($biosTail -eq $s.PartialKey) { ' ' + (S 'MsgActKeyBios') } else { ' ' + ((S 'MsgActKeyNotBios') -f $biosTail) }
        }
    }
    Write-Log ('=' * 60) -Level Muted
    if ($s.IsActivated) {
        Write-Log $s.StatusText -Level OK -Bold    # значок [OK] ставит сам Write-Log
        Write-Log "  $(S 'MsgActProduct') $($s.ProductName)" -Level OK -NoTimestamp
        if ($s.PartialKey) { Write-Log "  $(S 'MsgActPartial') $($s.PartialKey)$keyNote" -Level OK -NoTimestamp }
        if ($licText)      { Write-Log "  $(S 'MsgActLicType') $licText" -Level OK -NoTimestamp }
    } else {
        Write-Log $s.StatusText -Level Error -Bold    # значок [X] ставит сам Write-Log
        if ($s.ProductName) { Write-Log "  $(S 'MsgActProduct') $($s.ProductName)" -Level Warn -NoTimestamp }
        if ($s.PartialKey)  { Write-Log "  $(S 'MsgActPartial') $($s.PartialKey)$keyNote"  -Level Warn -NoTimestamp }
        if ($licText)       { Write-Log "  $(S 'MsgActLicType') $licText" -Level Warn -NoTimestamp }
        if ($s.GraceRemaining -gt 0) {
            $days = [math]::Round($s.GraceRemaining / 1440, 1)
            Write-Log "  $(S 'MsgActGrace') $days $(S 'MsgActDays')" -Level Warn -NoTimestamp
        }
    }
    Write-Log ('=' * 60) -Level Muted
    Update-StatusBadge -Status $s
    if ($ShowMessageBox) {
        $icon = if ($s.IsActivated)             { [System.Windows.Forms.MessageBoxIcon]::Information }
                elseif ($s.StatusCode -in 2,3,5,6) { [System.Windows.Forms.MessageBoxIcon]::Warning }
                else                            { [System.Windows.Forms.MessageBoxIcon]::Error }
        $msg = "$($s.StatusText)`n`n$(S 'MsgActProduct') $($s.ProductName)"
        if ($s.PartialKey) { $msg += "`n$(S 'MsgActPartial') $($s.PartialKey)$keyNote" }
        if ($licText)      { $msg += "`n`n$(S 'MsgActLicType') $licText" }
        if (-not $s.IsActivated -and $s.GraceRemaining -gt 0) {
            $days = [math]::Round($s.GraceRemaining / 1440, 1)
            $msg += "`n$(S 'MsgActGrace') $days $(S 'MsgActDays')"
        }
        [void][System.Windows.Forms.MessageBox]::Show($form, $msg, (S 'MsgActTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OK, $icon)
    }
}

# ---------- BitLocker ----------
function Convert-BitLockerProtectionStatusText {
    param([int]$Status)
    switch ($Status) {
        0 { 'Off' }
        1 { 'On' }
        2 { 'Unknown' }
        default { "Unknown ($Status)" }
    }
}

function Convert-BitLockerConversionStatusText {
    param([int]$Status)
    switch ($Status) {
        0 { 'Fully Decrypted' }
        1 { 'Fully Encrypted' }
        2 { 'Encryption In Progress' }
        3 { 'Decryption In Progress' }
        4 { 'Encryption Paused' }
        5 { 'Decryption Paused' }
        default { "Unknown ($Status)" }
    }
}

function Get-SystemDriveBitLockerInfo {
    $drive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') } else { 'C:' }
    $raw = ''
    if (Test-Path -LiteralPath $ManageBdeExe) {
        try { $raw = (& $ManageBdeExe -status $drive 2>&1 | Out-String).TrimEnd() } catch { $raw = $_.Exception.Message }
    }

    try {
        $vol = Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter='$drive'" -ErrorAction Stop | Select-Object -First 1
        if ($vol) {
            $prot = Invoke-CimMethod -InputObject $vol -MethodName GetProtectionStatus -ErrorAction Stop
            $conv = Invoke-CimMethod -InputObject $vol -MethodName GetConversionStatus -ErrorAction Stop
            # Ненулевой ReturnValue или пустые поля — ответа нет; null нельзя приводить к 0 («расшифрован»)
            if ([int]$prot.ReturnValue -ne 0 -or $null -eq $prot.ProtectionStatus) { throw "GetProtectionStatus ReturnValue=$($prot.ReturnValue)" }
            if ([int]$conv.ReturnValue -ne 0 -or $null -eq $conv.ConversionStatus) { throw "GetConversionStatus ReturnValue=$($conv.ReturnValue)" }
            $protCode = [int]$prot.ProtectionStatus
            $convCode = [int]$conv.ConversionStatus
            $pct = if ($null -ne $conv.EncryptionPercentage) { [int]$conv.EncryptionPercentage } else { 0 }
            return [pscustomobject]@{
                Drive = $drive
                Source = 'WMI Win32_EncryptableVolume'
                IsKnown = $true
                IsEnabled = (($protCode -eq 1) -or ($convCode -in 1,2,4))
                ProtectionStatus = Convert-BitLockerProtectionStatusText $protCode
                ConversionStatus = Convert-BitLockerConversionStatusText $convCode
                EncryptionPercentage = $pct
                LockStatus = ''
                RawStatus = $raw
            }
        }
    } catch { }

    try {
        $cmd = Get-Command Get-BitLockerVolume -ErrorAction Stop
        if ($cmd) {
            $v = Get-BitLockerVolume -MountPoint $drive -ErrorAction Stop
            $volStatus = [string]$v.VolumeStatus
            $protStatus = [string]$v.ProtectionStatus
            if (-not $volStatus -or -not $protStatus) { throw 'Get-BitLockerVolume returned no status' }
            return [pscustomobject]@{
                Drive = $drive
                Source = 'Get-BitLockerVolume'
                IsKnown = $true
                IsEnabled = (($protStatus -eq 'On') -or ($volStatus -in @('FullyEncrypted','EncryptionInProgress','EncryptionPaused')))
                ProtectionStatus = $protStatus
                ConversionStatus = $volStatus
                EncryptionPercentage = [int]$v.EncryptionPercentage
                LockStatus = [string]$v.LockStatus
                RawStatus = $raw
            }
        }
    } catch { }

    return [pscustomobject]@{
        Drive = $drive
        Source = 'manage-bde only'
        IsKnown = $false
        IsEnabled = $false
        ProtectionStatus = 'Unknown'
        ConversionStatus = 'Unknown'
        EncryptionPercentage = 0
        LockStatus = ''
        RawStatus = $raw
    }
}

function Invoke-ManageBde {
    param([Parameter(Mandatory)][string[]]$Arguments)
    if (-not (Test-Path -LiteralPath $ManageBdeExe)) {
        return [pscustomobject]@{ Output = (S 'LogManageBdeNotFound'); ExitCode = 1 }
    }
    $output = & $ManageBdeExe @Arguments 2>&1 | Out-String
    return [pscustomobject]@{ Output = $output.TrimEnd(); ExitCode = $LASTEXITCODE }
}


# ---------- Rearm ----------
function Get-RearmCount {
    try {
        # -Property: WMI вычисляет только нужные поля (полный запрос SoftwareLicensingService ~1 с, этот ~0,1–0,4 с)
        $sls = Get-CimInstance -ClassName SoftwareLicensingService -Property RemainingWindowsReArmCount -ErrorAction Stop
        return [int]$sls.RemainingWindowsReArmCount
    } catch { return -1 }
}

function Update-RearmBtnText {
    $n = Get-RearmCount
    if ($n -gt 3) { $n = 3 }  # WMI иногда возвращает некорректное значение
    $label = if ($n -lt 0) { '?' } else { "$n" }
    if ($script:Lang -eq 'RU') {
        $text = "Rearm ($label из 3)"
    } else {
        $text = "Rearm ($label of 3)"
    }
    if ($script:ribBtnRearm) { $script:ribBtnRearm.Text = $text }
}



# ---------- Декодирование кодов ошибок slmgr ----------
function Get-SlmgrErrorDescription {
    param([int]$Code)
    $hex = '0x{0:X8}' -f ($Code -band 0xFFFFFFFF)
    $known = @{
        '0xC004C003' = @{
            RU = @(
                'Ключ заблокирован сервером активации Microsoft.'
                'Причины: ключ отозван, превышен лимит активаций, ключ из слитой базы.'
                'Действия:'
                '  1. Проверьте редакцию Windows — ключ должен совпадать с редакцией.'
                '  2. Не повторяйте активацию этим же ключом.'
                '  3. Используйте другой действительный ключ или цифровую лицензию.'
                '  4. Если ключ куплен легально — обратитесь к продавцу или в Microsoft.'
            )
            EN = @(
                'Key blocked by Microsoft activation server.'
                'Causes: key revoked, activation limit exceeded, key from a leaked database.'
                'Actions:'
                '  1. Verify your Windows edition — the key must match.'
                '  2. Do not retry activation with the same key.'
                '  3. Use a different valid key or a digital license.'
                '  4. If the key was purchased legitimately — contact your vendor or Microsoft.'
            )
        }
        '0xC004C008' = @{ RU = @('Ключ превысил лимит активаций'); EN = @('The key exceeded its activation limit') }
        '0xC004C020' = @{ RU = @('MAK-ключ исчерпал лимит активаций'); EN = @('The MAK key ran out of activations') }
        '0xC004C060' = @{ RU = @('Ключ заблокирован для данного региона'); EN = @('The key is blocked for this region') }
        '0xC004B100' = @{ RU = @('Сервер не смог активировать продукт (Non-genuine)'); EN = @('The server could not activate the product (non-genuine)') }
        '0xC004F012' = @{ RU = @('Ключ не подходит к этой редакции или уже использован'); EN = @('The key does not fit this edition or is already used') }
        '0xC004F014' = @{ RU = @('Ключ продукта недоступен'); EN = @('The product key is not available') }
        '0xC004F025' = @{ RU = @('Отказано в доступе к ресурсам лицензирования'); EN = @('Access to the licensing resources is denied') }
        '0xC004F038' = @{ RU = @('KMS: недостаточно клиентов (нужно минимум 25)'); EN = @('KMS: not enough clients (at least 25 are needed)') }
        '0xC004F039' = @{ RU = @('KMS-служба не включена'); EN = @('The KMS service is not enabled') }
        '0xC004F041' = @{ RU = @('KMS-сервер не активирован'); EN = @('The KMS server is not activated') }
        '0xC004F050' = @{ RU = @('Неверный ключ продукта'); EN = @('Invalid product key') }
        '0xC004F051' = @{ RU = @('Ключ продукта заблокирован'); EN = @('The product key is blocked') }
        '0xC004F064' = @{ RU = @('Период Non-Genuine Grace истёк'); EN = @('The Non-Genuine Grace period has expired') }
        '0xC004F065' = @{ RU = @('Система в периоде Non-Genuine Grace'); EN = @('The system is in the Non-Genuine Grace period') }
        '0xC004F069' = @{ RU = @('Редакция не найдена — ключ не совпадает с редакцией Windows'); EN = @('Edition not found: the key does not match the Windows edition') }
        '0xC004F074' = @{ RU = @('KMS-хост недоступен'); EN = @('The KMS host is unavailable') }
        '0x8007000D' = @{ RU = @('Некорректные данные — проверьте формат ключа'); EN = @('Invalid data: check the key format') }
        '0x80070005' = @{ RU = @('Отказано в доступе — нужны права администратора'); EN = @('Access denied: administrator rights are required') }
        '0x8007007B' = @{ RU = @('Ошибка DNS при подключении к KMS'); EN = @('DNS error while connecting to KMS') }
        '0x80004005' = @{ RU = @('Неопределённая ошибка'); EN = @('Unspecified error') }
        '0x8007232B' = @{ RU = @('DNS-имя KMS не существует'); EN = @('The KMS DNS name does not exist') }
        '0x80070490' = @{ RU = @('Элемент не найден — ключ не установлен'); EN = @('Element not found: no key is installed') }
        '0x8004FE94' = @{
            RU = @(
                'Онлайн-активация не завершена (slmgr /ato).'
                'Ключ может быть рабочим: Microsoft отклонил запрос через legacy-механизм slmgr.'
                'Действия:'
                '  1. Нажмите «Исправить активацию» — мастер Windows использует современный механизм SLUI.'
                '  2. Или откройте Параметры → Активация. Ключ уже установлен — вводить повторно не нужно.'
            )
            EN = @(
                'Online activation did not complete (slmgr /ato).'
                'The key may be valid: Microsoft rejected the request via the legacy slmgr mechanism.'
                'Actions:'
                '  1. Click «Troubleshoot Activation» — uses the modern SLUI mechanism.'
                '  2. Or open Settings → Activation. The key is already installed — no need to re-enter it.'
            )
        }
        '0x80072EFE' = @{
            RU = @(
                'Сетевой обрыв при подключении к серверу активации Microsoft.'
                'Причины: нестабильное интернет-соединение, прокси, брандмауэр.'
                'Действия:'
                '  1. Проверьте подключение к интернету.'
                '  2. Нажмите «Проверить сервер активации» и повторите /ato.'
                '  3. Если проблема повторяется — попробуйте «Исправить активацию».'
            )
            EN = @(
                'Network connection dropped while connecting to Microsoft activation server.'
                'Causes: unstable internet connection, proxy, firewall.'
                'Actions:'
                '  1. Check your internet connection.'
                '  2. Click «Check Activation Server» and retry /ato.'
                '  3. If the problem persists — try «Troubleshoot Activation».'
            )
        }
    }
    if ($known.ContainsKey($hex)) {
        $entry = $known[$hex]
        if ($entry -is [hashtable]) {
            $raw = if ($script:Lang -eq 'EN') { $entry.EN } else { $entry.RU }
            $out = @("$hex — $($raw[0])")
            for ($i = 1; $i -lt $raw.Count; $i++) { $out += $raw[$i] }
            return [string[]]$out
        }
        return [string[]]"$hex — $entry"
    }
    try {
        $ex = [System.Runtime.InteropServices.Marshal]::GetExceptionForHR($Code)
        if ($ex -and $ex.Message) { return [string[]]"$hex — $($ex.Message)" }
    } catch { }
    return [string[]]"Exit code $hex ($(T 'неизвестная ошибка' 'unknown error'))"
}

# ---------- slmgr ----------
function Invoke-Slmgr {
    param([Parameter(Mandatory)][string[]]$Arguments)

    # Собираем аргументы явно, чтобы cscript.exe не получал пустые элементы
    # и чтобы путь к slmgr.vbs всегда передавался отдельным аргументом.
    $slmgrArgs = @('//Nologo', $SlmgrVbs)
    if ($Arguments) {
        $slmgrArgs += @($Arguments | Where-Object { $null -ne $_ -and [string]$_ -ne '' })
    }

    $output = & $CscriptExe @slmgrArgs 2>&1 | Out-String
    return [pscustomobject]@{ Output = $output.TrimEnd(); ExitCode = $LASTEXITCODE }
}

function Invoke-SlmgrStep {
    param([string[]]$Arguments)
    Write-Log ("$(S 'LogRunning') slmgr.vbs " + ($Arguments -join ' ')) -Level Step
    $r = Invoke-Slmgr -Arguments $Arguments
    $script:LastSlmgrExitCode = $r.ExitCode
    if ($r.Output) {
        foreach ($line in ($r.Output -split "`r?`n")) {
            if ($line.Trim()) { Write-Log "  $line" -NoTimestamp }
        }
    } else { Write-Log '  (no output)' -Level Muted -NoTimestamp }
    if ($r.ExitCode -and $r.ExitCode -ne 0) {
        $lines = @(Get-SlmgrErrorDescription -Code $r.ExitCode)
        Write-Log "[X] $($lines[0])" -Level Error
        for ($i = 1; $i -lt $lines.Count; $i++) { Write-Log "    $($lines[$i])" -Level Error -NoTimestamp }
        return $false
    }
    return $true
}

# ---------- Диалог ввода ----------
function Show-InputDialog {
    param(
        [string]$Title, [string]$Prompt,
        [string]$Pattern = '.*',
        [string]$ValidationMessage = 'Invalid value.',
        [switch]$Uppercase,
        [switch]$ProductKeyFormat
    )
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $Title
    $dlg.Size = New-Object System.Drawing.Size(480, 180)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $Prompt
    $lbl.Location = New-Object System.Drawing.Point(12, 12)
    $lbl.Size = New-Object System.Drawing.Size(450, 30)
    $dlg.Controls.Add($lbl)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Location = New-Object System.Drawing.Point(12, 50)
    $tb.Size = New-Object System.Drawing.Size(450, 22)
    $tb.Font = New-Object System.Drawing.Font('Consolas', 10)
    if ($Uppercase) { $tb.CharacterCasing = 'Upper' }
    $dlg.Controls.Add($tb)

    if ($ProductKeyFormat) {
        $tb.add_TextChanged({
            $curPos = $tb.SelectionStart
            $raw    = ($tb.Text -replace '[^A-Za-z0-9]', '').ToUpper()
            if ($raw.Length -gt 25) { $raw = $raw.Substring(0, 25) }
            $parts     = for ($i = 0; $i -lt $raw.Length; $i += 5) {
                $raw.Substring($i, [Math]::Min(5, $raw.Length - $i))
            }
            $formatted = $parts -join '-'
            if ($tb.Text -ne $formatted) {
                $alphaBeforeCursor = ($tb.Text.Substring(0, [Math]::Min($curPos, $tb.Text.Length)) -replace '[^A-Za-z0-9]', '').Length
                $tb.Text = $formatted
                $newPos  = 0; $ac = 0
                while ($newPos -lt $formatted.Length -and $ac -lt $alphaBeforeCursor) {
                    if ($formatted[$newPos] -match '[A-Za-z0-9]') { $ac++ }
                    $newPos++
                }
                $tb.SelectionStart = $newPos
            }
        }.GetNewClosure())
    }

    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = 'OK'; $okBtn.Location = New-Object System.Drawing.Point(295, 95)
    $okBtn.Size = New-Object System.Drawing.Size(80, 30); $okBtn.DialogResult = 'OK'
    $dlg.Controls.Add($okBtn); $dlg.AcceptButton = $okBtn

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = S 'Exit'  # "Выход" / "Exit" — в отмена контексте подходит
    $cancelBtn.Location = New-Object System.Drawing.Point(382, 95)
    $cancelBtn.Size = New-Object System.Drawing.Size(80, 30); $cancelBtn.DialogResult = 'Cancel'
    $dlg.Controls.Add($cancelBtn); $dlg.CancelButton = $cancelBtn

    while ($true) {
        if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
            $dlg.Dispose(); return $null
        }
        $val = $tb.Text.Trim()
        if ($val -and ($val -match $Pattern)) { $dlg.Dispose(); return $val }
        [void][System.Windows.Forms.MessageBox]::Show($dlg, $ValidationMessage, 'Error',
            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
    }
}

# ---------- Дополнительные диалоги и операции deploy ----------
function Get-WindowTitle {
    return "$(S 'FormTitle') $script:ScriptVersion"
}

function Show-AboutDialog {
    $win = ''
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $win = "$($os.Caption) $($os.Version) build $($os.BuildNumber)"
    } catch { $win = 'Unknown Windows' }

    $path = try { $PSCommandPath } catch { $MyInvocation.MyCommand.Path }
    $msg = @(
        'Activation and Sysprep Helper'
        "Version: $script:ScriptVersion"
        "File: $path"
        "Host: $env:COMPUTERNAME"
        "User: $env:USERNAME"
        "Windows: $win"
        "PowerShell: $($PSVersionTable.PSVersion)"
        ''
        'Hotkeys:'
        'F5 = refresh activation badge'
        'Ctrl+L = clear log'
    ) -join "`n"

    [void][System.Windows.Forms.MessageBox]::Show(
        $form, $msg, (S 'DlgAboutTitle'),
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

function Show-OemInfoDialog {
    $cur = $null
    try { $cur = Get-ItemProperty -Path $OemInfoRegPath -ErrorAction Stop } catch { }

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgOemInfoTitle'
    $dlg.Size = New-Object System.Drawing.Size(620, 350)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = S 'DlgOemInfoHint'
    $hint.Location = New-Object System.Drawing.Point(12, 10)
    $hint.Size = New-Object System.Drawing.Size(585, 54)
    $dlg.Controls.Add($hint)

    function Add-OemRow {
        param([string]$Label, [int]$Top, [string]$Value = '')
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = $Label
        $lbl.Location = New-Object System.Drawing.Point(12, $Top)
        $lbl.Size = New-Object System.Drawing.Size(125, 22)
        $dlg.Controls.Add($lbl)

        $tb = New-Object System.Windows.Forms.TextBox
        $tb.Location = New-Object System.Drawing.Point -ArgumentList 145, ($Top - 2)
        $tb.Size = New-Object System.Drawing.Size(445, 24)
        $tb.Text = $Value
        $dlg.Controls.Add($tb)
        return $tb
    }

    $tbManufacturer = Add-OemRow (T 'Производитель:' 'Manufacturer:') 78  $(if ($cur) { [string]$cur.Manufacturer } else { '' })
    $tbModel        = Add-OemRow (T 'Модель:' 'Model:')        112 $(if ($cur) { [string]$cur.Model } else { '' })
    $tbPhone        = Add-OemRow (T 'Телефон поддержки:' 'Support phone:') 146 $(if ($cur) { [string]$cur.SupportPhone } else { '' })
    $tbUrl          = Add-OemRow (T 'Сайт поддержки:' 'Support URL:')  180 $(if ($cur) { [string]$cur.SupportURL } else { '' })

    $lblLogo = New-Object System.Windows.Forms.Label
    $lblLogo.Text = T 'Путь к логотипу:' 'Logo path:'
    $lblLogo.Location = New-Object System.Drawing.Point(12, 214)
    $lblLogo.Size = New-Object System.Drawing.Size(125, 22)
    $dlg.Controls.Add($lblLogo)

    $tbLogo = New-Object System.Windows.Forms.TextBox
    $tbLogo.Location = New-Object System.Drawing.Point(145, 212)
    $tbLogo.Size = New-Object System.Drawing.Size(360, 24)
    $tbLogo.Text = if ($cur) { [string]$cur.Logo } else { '' }
    $dlg.Controls.Add($tbLogo)

    $browse = New-Object System.Windows.Forms.Button
    $browse.Text = '...'
    $browse.Location = New-Object System.Drawing.Point(512, 210)
    $browse.Size = New-Object System.Drawing.Size(78, 28)
    $browse.Add_Click({
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = 'Bitmap logo (*.bmp)|*.bmp|All files (*.*)|*.*'
        $ofd.Title = T 'Выберите логотип OEM' 'Select OEM logo'
        if ($ofd.ShowDialog($dlg) -eq [System.Windows.Forms.DialogResult]::OK) {
            $tbLogo.Text = $ofd.FileName
        }
        $ofd.Dispose()
    })
    $dlg.Controls.Add($browse)

    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = 'OK'
    $okBtn.Location = New-Object System.Drawing.Point(420, 265)
    $okBtn.Size = New-Object System.Drawing.Size(80, 30)
    $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dlg.Controls.Add($okBtn)
    $dlg.AcceptButton = $okBtn

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = 'Cancel'
    $cancelBtn.Location = New-Object System.Drawing.Point(510, 265)
    $cancelBtn.Size = New-Object System.Drawing.Size(80, 30)
    $cancelBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancelBtn)
    $dlg.CancelButton = $cancelBtn

    if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
        $dlg.Dispose(); return $null
    }

    $result = [pscustomobject]@{
        Manufacturer = $tbManufacturer.Text.Trim()
        Model        = $tbModel.Text.Trim()
        SupportPhone = $tbPhone.Text.Trim()
        SupportURL   = $tbUrl.Text.Trim()
        Logo         = $tbLogo.Text.Trim()
    }
    $dlg.Dispose()
    return $result
}

function Show-RenameJoinDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgRenameJoinTitle'
    $dlg.Size = New-Object System.Drawing.Size(560, 260)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = S 'DlgRenameJoinHint'
    $hint.Location = New-Object System.Drawing.Point(12, 10)
    $hint.Size = New-Object System.Drawing.Size(525, 54)
    $dlg.Controls.Add($hint)

    $lblName = New-Object System.Windows.Forms.Label
    $lblName.Text = T 'Новое имя компьютера:' 'New computer name:'
    $lblName.Location = New-Object System.Drawing.Point(12, 82)
    $lblName.Size = New-Object System.Drawing.Size(145, 22)
    $dlg.Controls.Add($lblName)

    $tbName = New-Object System.Windows.Forms.TextBox
    $tbName.Location = New-Object System.Drawing.Point(170, 80)
    $tbName.Size = New-Object System.Drawing.Size(350, 24)
    $tbName.Text = $env:COMPUTERNAME
    $dlg.Controls.Add($tbName)

    $lblDomain = New-Object System.Windows.Forms.Label
    $lblDomain.Text = T 'Домен (необязательно):' 'Domain (optional):'
    $lblDomain.Location = New-Object System.Drawing.Point(12, 122)
    $lblDomain.Size = New-Object System.Drawing.Size(145, 22)
    $dlg.Controls.Add($lblDomain)

    $tbDomain = New-Object System.Windows.Forms.TextBox
    $tbDomain.Location = New-Object System.Drawing.Point(170, 120)
    $tbDomain.Size = New-Object System.Drawing.Size(350, 24)
    $dlg.Controls.Add($tbDomain)

    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = 'OK'
    $okBtn.Location = New-Object System.Drawing.Point(350, 172)
    $okBtn.Size = New-Object System.Drawing.Size(80, 30)
    $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dlg.Controls.Add($okBtn)
    $dlg.AcceptButton = $okBtn

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = 'Cancel'
    $cancelBtn.Location = New-Object System.Drawing.Point(440, 172)
    $cancelBtn.Size = New-Object System.Drawing.Size(80, 30)
    $cancelBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancelBtn)
    $dlg.CancelButton = $cancelBtn

    while ($true) {
        if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
            $dlg.Dispose(); return $null
        }

        $newName = $tbName.Text.Trim().ToUpperInvariant()
        $domain  = $tbDomain.Text.Trim()

        if (-not $newName -and -not $domain) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'Введите имя компьютера и/или домен.' 'Enter a computer name and/or domain.'), (T 'Проверка' 'Validation'),
                [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            continue
        }

        if ($newName -and (($newName.Length -gt 15) -or ($newName -notmatch '^[A-Z0-9](?:[A-Z0-9-]{0,13}[A-Z0-9])?$') -or ($newName -match '--'))) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (T 'Имя компьютера: 1-15 символов A-Z, 0-9, дефис; не начинается и не заканчивается дефисом.' 'Computer name must be 1-15 chars: A-Z, 0-9, hyphen; not starting/ending with hyphen.'), (T 'Проверка' 'Validation'),
                [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            continue
        }

        $result = [pscustomobject]@{ NewName = $newName; Domain = $domain }
        $dlg.Dispose()
        return $result
    }
}

function Set-OperationProgress {
    param([int]$Value, [string]$Text = '', [switch]$Hide)
    if (-not $script:progressBar -or -not $script:progressPanel -or -not $script:progressLabel) { return }

    if ($Hide) {
        $script:progressPanel.Visible = $false
        $script:progressBar.Value = 0
        $script:progressLabel.Text = ''
        [System.Windows.Forms.Application]::DoEvents()
        return
    }

    $v = [Math]::Max(0, [Math]::Min(100, $Value))
    $script:progressPanel.Visible = $true
    $script:progressBar.Value = $v
    $script:progressLabel.Text = if ($Text) { $Text } else { "$v%" }
    [System.Windows.Forms.Application]::DoEvents()
}

function ConvertTo-CmdArg {
    param([string]$Arg)
    if ($null -eq $Arg) { return '""' }
    if ($Arg -match '[\s"]') { return '"' + ($Arg -replace '"','\"') + '"' }
    return $Arg
}

function Write-DismProgressLine {
    param(
        # Пустые строки в выводе DISM есть всегда; без AllowEmptyString PowerShell бросал исключение
        # на первой же пустой строке, и весь остальной вывод DISM (включая текст ошибки) терялся
        [Parameter(Mandatory)][AllowEmptyString()][string]$Line,
        [Parameter(Mandatory)][string]$Title,
        [switch]$ErrorLine
    )

    if (-not $Line -or -not $Line.Trim()) { return }

    # Полоска прогресса DISM «[=====   45.9%   ]» — только в полосу прогресса внизу окна, не в журнал
    # (иначе на ScanHealth в журнале ~170 одинаковых строк)
    if ($Line -match '^\s*\[[=\s]*(\d{1,3}(?:[\.,]\d+)?)\s*%[=\s]*\]\s*$') {
        $num = [double](($Matches[1]) -replace ',', '.')
        $pct = [int][Math]::Floor([Math]::Min(100, $num))
        Set-OperationProgress -Value $pct -Text "$Title $pct%"
        return
    }

    if ($ErrorLine) { Write-Log "  $Line" -Level Warn -NoTimestamp }
    else { Write-Log "  $Line" -NoTimestamp }

    if ($Line -match '(\d{1,3}(?:[\.,]\d+)?)\s*%') {
        $num = [double](($Matches[1]) -replace ',', '.')
        $pct = [int][Math]::Floor([Math]::Min(100, $num))
        Set-OperationProgress -Value $pct -Text "$Title $pct%"
    }
}

function Invoke-DismWithProgress {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    if (-not (Test-Path -LiteralPath $DismExe)) {
        Write-Log (S 'LogDismExeNotFound') -Level Error
        return [pscustomobject]@{ ExitCode = 1; StdErr = 'DISM.exe not found' }
    }

    $argLine = ($Arguments | ForEach-Object { ConvertTo-CmdArg $_ }) -join ' '
    Write-Log "$(S 'LogDismCmd') $argLine" -Level Step
    Write-Log (S 'LogDismStartedInline') -Level Warn
    Set-OperationProgress -Value 0 -Text "$Title 0%"

    # С миллисекундами: CheckHealth и ScanHealth запускаются в одну секунду и раньше писали в один файл
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $tempLog = Join-Path $env:TEMP "ActivationHelper_DISM_$stamp.log"
    $tempCmd = Join-Path $env:TEMP "ActivationHelper_DISM_$stamp.cmd"

    try {
        $cmdLines = @(
            '@echo off',
            'chcp 65001 >nul',
            'echo === DISM started: %date% %time% ===',
            ('"%SystemRoot%\System32\DISM.exe" {0}' -f $argLine),
            'set RC=%ERRORLEVEL%',
            'echo.',
            'echo === DISM finished. ExitCode: %RC% ===',
            'exit /b %RC%'
        )
        Set-Content -LiteralPath $tempCmd -Value $cmdLines -Encoding ASCII -Force
        Write-Log "DISM log file: $tempLog" -Level Muted

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $CmdExe
        $psi.Arguments = ('/d /c ""{0}" > "{1}" 2>&1"' -f $tempCmd, $tempLog)
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true

        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        [void]$proc.Start()

        $shown = 0
        while (-not $proc.HasExited) {
            if (Test-Path -LiteralPath $tempLog) {
                try {
                    $lines = @(Get-Content -LiteralPath $tempLog -ErrorAction SilentlyContinue)
                    for ($i = $shown; $i -lt $lines.Count; $i++) {
                        $line = [string]$lines[$i]
                        Write-DismProgressLine -Line $line -Title $Title
                    }
                    $shown = $lines.Count
                } catch { }
            }
            Start-Sleep -Milliseconds 250
            [System.Windows.Forms.Application]::DoEvents()
        }

        $proc.WaitForExit()

        if (Test-Path -LiteralPath $tempLog) {
            try {
                $lines = @(Get-Content -LiteralPath $tempLog -ErrorAction SilentlyContinue)
                for ($i = $shown; $i -lt $lines.Count; $i++) {
                    $line = [string]$lines[$i]
                    Write-DismProgressLine -Line $line -Title $Title
                }
            } catch { }
        }

        $code = $proc.ExitCode
        if ($code -in 0,3010) { Set-OperationProgress -Value 100 -Text "$Title 100%" }

        $level = if ($code -in 0,3010) { 'OK' } else { 'Error' }
        Write-Log "$(S 'LogDismExitCode') $code" -Level $level

        if ($code -notin 0,3010) {
            if ($code -eq 32) { Write-Log (S 'LogDismCode32') -Level Warn }
            # Последние ошибки из системного журнала DISM — причина видна сразу, без поиска файла
            $dismLog = Join-Path $env:SystemRoot 'Logs\DISM\dism.log'
            try {
                $errLines = @(Get-Content -LiteralPath $dismLog -Tail 400 -ErrorAction Stop | Where-Object { $_ -match ',\s*Error\s' } | Select-Object -Last 8)
                if ($errLines.Count -gt 0) {
                    Write-Log "$(S 'LogDismLogErrors') $dismLog" -Level Warn
                    foreach ($l in $errLines) { Write-Log "  $l" -Level Muted -NoTimestamp }
                }
            } catch { }
        }

        return [pscustomobject]@{ ExitCode = $code; StdErr = ''; LogFile = $tempLog }
    }
    catch {
        Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        return [pscustomobject]@{ ExitCode = 1; StdErr = $_.Exception.Message; LogFile = $tempLog }
    }
}

function Prompt-RebootAfterDism {
    Write-Log (S 'LogDismPromptReboot') -Level Warn
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgRebootAfterDism'),(S 'DlgPowerTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button1)
    if ($r -eq [System.Windows.Forms.DialogResult]::Yes) {
        if (-not (Test-Path -LiteralPath $ShutdownExe)) { Write-Log (S 'LogShutdownExeNotFound') -Level Error; return }
        Write-Log (S 'LogRebooting') -Level Warn
        Start-Process -FilePath $ShutdownExe -ArgumentList '/r','/t','0' -ErrorAction Stop
    } else {
        Write-Log (S 'LogRebootDeferred') -Level Warn
    }
}

function Get-AutopilotScriptPath {
    $cmd = Get-Command Get-WindowsAutoPilotInfo.ps1 -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source)) { return $cmd.Source }

    $cmd = Get-Command Get-WindowsAutoPilotInfo -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source)) { return $cmd.Source }

    $candidates = @(
        (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Scripts\Get-WindowsAutoPilotInfo.ps1'),
        (Join-Path $env:ProgramFiles 'WindowsPowerShell\Scripts\Get-WindowsAutoPilotInfo.ps1')
    )

    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }

    return $null
}

function Ensure-AutopilotScript {
    $scriptPath = Get-AutopilotScriptPath
    if ($scriptPath) { return $scriptPath }

    Write-Log (S 'LogAutopilotNotFound') -Level Warn
    $r = [System.Windows.Forms.MessageBox]::Show(
        $form, (S 'DlgAutopilotInstall'), (S 'DlgAutopilotTitle'),
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    )
    if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return $null }

    try {
        Write-Log (S 'LogAutopilotInstalling') -Level Step
        if (Get-Command Install-PackageProvider -ErrorAction SilentlyContinue) {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction SilentlyContinue | Out-Null
        }
        if (-not (Get-Command Install-Script -ErrorAction SilentlyContinue)) {
            throw 'Install-Script is not available. Install PowerShellGet first.'
        }
        Install-Script -Name Get-WindowsAutoPilotInfo -Scope CurrentUser -Force -ErrorAction Stop
        return (Get-AutopilotScriptPath)
    } catch {
        Write-Log "$(S 'LogAutopilotFailed') $($_.Exception.Message)" -Level Error
        return $null
    }
}



# ---------- Hardware / Drivers ----------
function Convert-BytesToGBText {
    param([object]$Bytes)
    try {
        if ($null -eq $Bytes -or [double]$Bytes -le 0) { return '' }
        return ('{0:N1} GB' -f ([double]$Bytes / 1GB))
    } catch { return '' }
}

function Show-FolderPicker {
    param([string]$Description)
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = $Description
    $dlg.ShowNewFolderButton = $true
    try {
        $desktop = [Environment]::GetFolderPath('Desktop')
        if ($desktop) { $dlg.SelectedPath = $desktop }
        if ($dlg.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
            $result = $dlg.SelectedPath
            $dlg.Dispose()
            return $result
        }
    } finally {
        if ($dlg) { $dlg.Dispose() }
    }
    return $null
}

function Invoke-NativeCommandLogged {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    if (-not (Test-Path -LiteralPath $FilePath)) {
        Write-Log "File not found: $FilePath" -Level Error
        return [pscustomobject]@{ ExitCode = 1; Output = '' }
    }

    $argLine = ($Arguments | ForEach-Object { ConvertTo-CmdArg $_ }) -join ' '
    Write-Log "$(S 'LogRunning') $FilePath $argLine" -Level Step

    $out = ''
    try {
        $output = & $FilePath @Arguments 2>&1
        $code = $LASTEXITCODE
        if ($output) {
            $out = ($output | Out-String).TrimEnd()
            foreach ($line in ($out -split "`r?`n")) {
                if ($line.Trim()) { Write-Log "  $line" -NoTimestamp }
            }
        }
        if ($null -eq $code) { $code = 0 }
        $level = if ($code -eq 0) { 'OK' } else { 'Warn' }
        Write-Log "ExitCode: $code" -Level $level
        return [pscustomobject]@{ ExitCode = [int]$code; Output = $out }
    } catch {
        Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        return [pscustomobject]@{ ExitCode = 1; Output = $_.Exception.Message }
    }
}

function Write-SectionLines {
    param([System.Collections.Generic.List[string]]$Lines, [string]$Title)
    [void]$Lines.Add('')
    [void]$Lines.Add(('=' * 72))
    [void]$Lines.Add($Title)
    [void]$Lines.Add(('=' * 72))
}

function Get-SafeCim {
    param([Parameter(Mandatory)][string]$ClassName)
    try { return Get-CimInstance -ClassName $ClassName -ErrorAction Stop }
    catch { return @() }
}

function Get-StorageControllerInfo {
    # v7.97: только контроллеры дисков. Раньше в шаблон входило общее слово 'Controller',
    # и в отчёт попадали контроллеры прерываний, GPIO, HID, SPI-флеш, USB и т.п.
    $pattern = 'RAID|VMD|AHCI|NVMe|NVM Express|Intel\s*RST|Rapid Storage|SATA|Storage Controller|Mass Storage'
    $skipClass = @('DiskDrive', 'System', 'HIDClass', 'USB', 'Firmware', 'SoftwareDevice', 'Net', 'Bluetooth')
    try {
        return @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
            Where-Object {
                ($_.PNPClass -in @('SCSIAdapter', 'HDC')) -or
                (($_.Name -match $pattern) -and ($skipClass -notcontains [string]$_.PNPClass))
            } |
            Select-Object Name, PNPClass, Status, ConfigManagerErrorCode, DeviceID)
    } catch {
        return @()
    }
}

# Производитель памяти по коду JEDEC (Win32_PhysicalMemory часто отдаёт код вместо имени)
function Convert-MemoryVendorText {
    param([string]$Vendor)
    $v = ([string]$Vendor).Trim()
    if (-not $v) { return '' }
    $map = [ordered]@{
        '802C' = 'Micron'; '2C00' = 'Micron'; '859B' = 'Crucial'; '80CE' = 'Samsung'; 'CE00' = 'Samsung'
        '80AD' = 'SK hynix'; 'AD00' = 'SK hynix'; '0198' = 'Kingston'; '9801' = 'Kingston'; '04CD' = 'G.Skill'
        '029E' = 'Corsair'; '9E02' = 'Corsair'; '04F1' = 'Toshiba'; '8551' = 'Qimonda'; '0443' = 'Ramaxel'
        '051A' = 'Smart Modular'; '8A45' = 'ADATA'; '04CB' = 'ADATA'; '0B4C' = 'Kingmax'; '8C80' = 'Teamgroup'
    }
    if ($v -match '^[0-9A-Fa-f]{4,}$') {
        $code = $v.Substring(0, 4).ToUpper()
        if ($map.Contains($code)) { return "$($map[$code]) ($v)" }
    }
    return $v
}

function Get-GpuMemoryText {
    # AdapterRAM 32-битный и не показывает больше 4 ГБ; настоящий объём драйвер пишет в реестр (qwMemorySize)
    param([Parameter(Mandatory)]$Gpu)
    $bytes = [double]0
    try {
        $class = (Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Enum\' + [string]$Gpu.PNPDeviceID) -Name Driver -ErrorAction Stop).Driver
        $bytes = [double](Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Control\Class\' + $class) -Name 'HardwareInformation.qwMemorySize' -ErrorAction Stop).'HardwareInformation.qwMemorySize'
    } catch { }
    if ($bytes -le 0) { $bytes = [double]$Gpu.AdapterRAM }
    if ($bytes -le 0) { return (T 'н/д' 'n/a') }
    $text = "$([math]::Round($bytes / 1GB, 1)) GB"
    # У встроенной графики это доля обычной памяти, а не отдельные микросхемы
    $name = [string]$Gpu.Name
    $discrete = $name -match 'GeForce|Quadro|NVIDIA|RTX|GTX|Radeon RX|Radeon.*Pro|\bArc(\(TM\))?\s+(Pro\s+)?[AB]\d{2,3}'
    if (-not $discrete -and $name -match 'Intel|Radeon.*Graphics|Radeon.*Vega') { $text += " ($(T 'общая с ОЗУ' 'shared with RAM'))" }
    return $text
}

function Get-HardwareReportText {
    # v7.97: отчёт на языке интерфейса; SMART по дискам; понятная сеть, память и контроллеры
    # Внимание: имена переменных в PowerShell не различают регистр — флаг и параметры названы по-разному
    $isRuLang = ($script:Lang -eq 'RU')
    function T { param([string]$RuText, [string]$EnText) if ($isRuLang) { $RuText } else { $EnText } }
    $NA = T 'н/д' 'n/a'
    $fmtDate = { param($d) if ($d -is [datetime]) { $d.ToString('yyyy-MM-dd') } elseif ($d) { [string]$d } else { $NA } }

    $lines = New-Object 'System.Collections.Generic.List[string]'
    [void]$lines.Add((T 'Отчёт по железу — Activation Helper' 'Activation Helper Hardware Report'))
    [void]$lines.Add("$(T 'Версия скрипта' 'Script version'): $script:ScriptVersion")
    [void]$lines.Add("$(T 'Создан' 'Created'): $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    [void]$lines.Add("$(T 'Компьютер' 'Computer'): $env:COMPUTERNAME")
    [void]$lines.Add("$(T 'Пользователь' 'User'): $env:USERDOMAIN\$env:USERNAME")

    Write-SectionLines $lines (T 'Система' 'System')
    $cs = Get-SafeCim Win32_ComputerSystem | Select-Object -First 1
    if ($cs) {
        [void]$lines.Add("$(T 'Производитель' 'Manufacturer'): $($cs.Manufacturer)")
        [void]$lines.Add("$(T 'Модель' 'Model'): $($cs.Model)")
        [void]$lines.Add("$(T 'Домен / рабочая группа' 'Domain/Workgroup'): $($cs.Domain)")
        [void]$lines.Add("$(T 'Всего памяти' 'Total RAM'): $(Convert-BytesToGBText $cs.TotalPhysicalMemory)")
    }
    $os = Get-SafeCim Win32_OperatingSystem | Select-Object -First 1
    $cv = $null
    try { $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop } catch { }
    if ($os) {
        # ProductName из реестра на Windows 11 по-прежнему пишет «Windows 10» — не выводим, берём Caption
        $win = [string]$os.Caption
        if ($cv -and $cv.DisplayVersion) { $win += " $($cv.DisplayVersion)" }
        [void]$lines.Add("Windows: $win")
        [void]$lines.Add("$(T 'Версия / сборка' 'Version/build'): $($os.Version) / $($os.BuildNumber)$(if ($cv -and $null -ne $cv.UBR) { '.' + $cv.UBR })")
        if ($cv -and $cv.EditionID) { [void]$lines.Add("EditionID: $($cv.EditionID)") }
        [void]$lines.Add("$(T 'Дата установки' 'Install date'): $(& $fmtDate $os.InstallDate)")
    }

    Write-SectionLines $lines 'BIOS'
    $bios = Get-SafeCim Win32_BIOS | Select-Object -First 1
    if ($bios) {
        [void]$lines.Add("$(T 'Производитель' 'Vendor'): $($bios.Manufacturer)")
        [void]$lines.Add("$(T 'Версия' 'Version'): $($bios.SMBIOSBIOSVersion)")
        [void]$lines.Add("$(T 'Серийный номер' 'Serial'): $($bios.SerialNumber)")
        [void]$lines.Add("$(T 'Дата выпуска' 'Release date'): $(& $fmtDate $bios.ReleaseDate)")
    }

    Write-SectionLines $lines (T 'Процессор' 'CPU')
    foreach ($cpu in (Get-SafeCim Win32_Processor)) {
        [void]$lines.Add("$(([string]$cpu.Name).Trim()) | $(T 'Ядер' 'Cores'): $($cpu.NumberOfCores) | $(T 'Потоков' 'Logical'): $($cpu.NumberOfLogicalProcessors)")
    }

    Write-SectionLines $lines (T 'Модули памяти' 'RAM modules')
    foreach ($m in (Get-SafeCim Win32_PhysicalMemory)) {
        $slot = @(@([string]$m.BankLabel, [string]$m.DeviceLocator) | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ' / '
        $speed = if ($m.Speed) { "$($m.Speed) MHz" } else { $NA }
        if ($m.ConfiguredClockSpeed -and $m.Speed -and [int]$m.ConfiguredClockSpeed -lt [int]$m.Speed) {
            $speed += " ($(T 'работает на' 'running at') $($m.ConfiguredClockSpeed) MHz)"
        }
        $parts = @()
        if ($slot) { $parts += "$(T 'Слот' 'Slot'): $slot" }
        $parts += "$(T 'Объём' 'Size'): $(Convert-BytesToGBText $m.Capacity)"
        $parts += "$(T 'Частота' 'Speed'): $speed"
        $vend = Convert-MemoryVendorText $m.Manufacturer
        if ($vend) { $parts += "$(T 'Производитель' 'Vendor'): $vend" }
        $pn = ([string]$m.PartNumber).Trim()
        if ($pn) { $parts += "$(T 'Модель' 'Part'): $pn" }
        [void]$lines.Add($parts -join ' | ')
    }

    Write-SectionLines $lines (T 'Диски' 'Disks')
    $health = @()
    try { $health = Get-DiskHealthInfo } catch { $health = @() }   # не оборачивать в @(): функция уже возвращает список
    foreach ($d in (Get-SafeCim Win32_DiskDrive | Sort-Object Index)) {
        $h = $health | Where-Object { [string]$_.Id -eq [string]$d.Index } | Select-Object -First 1
        # Подключение — из Get-PhysicalDisk (NVMe/SATA/USB); Win32_DiskDrive за VMD пишет «SCSI»
        $bus = if ($h -and $h.Bus) { $h.Bus } else { [string]$d.InterfaceType }
        $type = if ($h -and $h.Type) { [string]$h.Type } else { '' }
        $busText = if ($type -and $type.StartsWith($bus)) { $type } elseif ($type) { "$bus $type" } else { $bus }
        [void]$lines.Add("$($d.Model) | $(T 'Подключение' 'Bus'): $busText | $(T 'Объём' 'Size'): $(Convert-BytesToGBText $d.Size) | $(T 'Серийный' 'Serial'): $(([string]$d.SerialNumber).Trim())")
        if ($h) {
            $sm = @("$(T 'Состояние' 'Status'): $($h.Health)")
            if ($null -ne $h.Wear)  { $sm += "$(T 'износ' 'wear') $($h.Wear)%" }
            if ($null -ne $h.Temp)  { $sm += "$($h.Temp) °C" }
            if ($null -ne $h.Hours) { $sm += "$(T 'наработка' 'power-on') $($h.Hours) $(T 'ч' 'h')" }
            $sm += "$(T 'Итог' 'Verdict'): $(Get-DiskVerdictText $h)"
            [void]$lines.Add("    SMART: " + ($sm -join ' | '))
        }
    }

    Write-SectionLines $lines (T 'Разделы' 'Volumes')
    foreach ($ld in (Get-SafeCim Win32_LogicalDisk | Where-Object { $_.DriveType -eq 3 })) {
        [void]$lines.Add("$($ld.DeviceID) $($ld.VolumeName) | FS: $($ld.FileSystem) | $(T 'Объём' 'Size'): $(Convert-BytesToGBText $ld.Size) | $(T 'Свободно' 'Free'): $(Convert-BytesToGBText $ld.FreeSpace)")
    }

    Write-SectionLines $lines (T 'Видео' 'Video')
    foreach ($v in (Get-SafeCim Win32_VideoController)) {
        [void]$lines.Add("$($v.Name) | $(T 'Драйвер' 'Driver'): $($v.DriverVersion) | $(T 'Память' 'RAM'): $(Get-GpuMemoryText $v)")
    }

    Write-SectionLines $lines (T 'Сетевые адаптеры' 'Network adapters')
    # Все физические адаптеры, включая отключённые (например, Wi-Fi, выключенный в диспетчере устройств)
    foreach ($n in (Get-SafeCim Win32_NetworkAdapter | Where-Object { $_.PhysicalAdapter -eq $true })) {
        $state = if ([int]$n.ConfigManagerErrorCode -eq 22 -or [int]$n.NetConnectionStatus -eq 5) { T 'ОТКЛЮЧЁН в диспетчере устройств' 'DISABLED in Device Manager' }
                 elseif ([int]$n.NetConnectionStatus -eq 2) { T 'подключён' 'connected' }
                 elseif ([int]$n.NetConnectionStatus -eq 7) { T 'кабель / сеть не подключены' 'media disconnected' }
                 else { T 'не подключён' 'not connected' }
        $sp = [double]$n.Speed
        $speed = if ($n.NetEnabled -and $sp -ge 1e9) { '{0:0.#} {1}' -f ($sp / 1e9), (T 'Гбит/с' 'Gbit/s') }
                 elseif ($n.NetEnabled -and $sp -gt 0) { '{0:0} {1}' -f ($sp / 1e6), (T 'Мбит/с' 'Mbit/s') }
                 else { '' }
        $parts = @([string]$n.Name, $state)
        if ($n.MACAddress) { $parts += "MAC: $($n.MACAddress)" }
        if ($speed) { $parts += "$(T 'Скорость' 'Speed'): $speed" }
        [void]$lines.Add($parts -join ' | ')
    }

    Write-SectionLines $lines 'TPM / Secure Boot / BitLocker'
    $yn = { param($b) if ($b -eq $true) { T 'да' 'yes' } elseif ($b -eq $false) { T 'нет' 'no' } else { $NA } }
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        [void]$lines.Add("TPM: $(T 'есть' 'present') $(& $yn $tpm.TpmPresent) | $(T 'готов' 'ready') $(& $yn $tpm.TpmReady) | $(T 'включён' 'enabled') $(& $yn $tpm.TpmEnabled) | $(T 'активирован' 'activated') $(& $yn $tpm.TpmActivated)")
    } catch { [void]$lines.Add("TPM: $($_.Exception.Message)") }
    try { [void]$lines.Add("Secure Boot: $(& $yn (Confirm-SecureBootUEFI -ErrorAction Stop))") }
    catch { [void]$lines.Add("Secure Boot: $(T 'недоступен / не UEFI' 'unavailable / not UEFI')") }
    try {
        $bl = Get-SystemDriveBitLockerInfo
        if (-not $bl.IsKnown) { [void]$lines.Add("BitLocker $($bl.Drive) - $(T 'состояние неизвестно (WMI/Get-BitLockerVolume не ответили)' 'state unknown (WMI/Get-BitLockerVolume did not answer)')") }
        else { [void]$lines.Add("BitLocker $($bl.Drive) - $(T 'защита' 'protection') $($bl.ProtectionStatus); $(T 'шифрование' 'conversion') $($bl.ConversionStatus); $(T 'зашифровано' 'encrypted') $($bl.EncryptionPercentage)%") }
    } catch { }

    Write-SectionLines $lines (T 'Активация' 'Activation')
    try {
        $act = Get-ActivationStatus
        $st = if ($act.IsActivated) { T 'Windows активирована' 'Windows is activated' } else { "$(T 'НЕ активирована' 'NOT activated') ($($act.StatusText))" }
        [void]$lines.Add("$(T 'Состояние' 'Status'): $st")
        [void]$lines.Add("$(T 'Редакция' 'Product'): $($act.ProductName)")
        [void]$lines.Add("$(T 'Ключ (последние символы)' 'Partial key'): $($act.PartialKey)")
    } catch { [void]$lines.Add("$(T 'Статус активации недоступен' 'Activation status unavailable'): $($_.Exception.Message)") }

    Write-SectionLines $lines (T 'Контроллеры дисков / RAID / VMD' 'Storage controllers / RAID / VMD')
    $controllers = Get-StorageControllerInfo
    if ($controllers -and $controllers.Count -gt 0) {
        foreach ($c in $controllers) {
            $tag = if ([int]$c.ConfigManagerErrorCode -eq 0) { 'OK' } else { "!! $(Convert-CmProblemCodeToText $c.ConfigManagerErrorCode)" }
            [void]$lines.Add("[$tag] $(([string]$c.Name).Trim()) | $($c.PNPClass) | $($c.DeviceID)")
        }
    } else {
        [void]$lines.Add((T 'Контроллеры дисков не найдены.' 'No storage controllers found.'))
    }

    return ($lines -join "`r`n")
}

function Convert-CmProblemCodeToText {
    param([Parameter(Mandatory)][object]$Code)

    $n = 0
    if (-not [int]::TryParse([string]$Code, [ref]$n)) { return [string]$Code }

    switch ($n) {
        0  { 'OK'; break }
        1  { T 'Устройство настроено неправильно' 'Device is not configured correctly'; break }
        3  { T 'Возможна повреждённая версия драйвера или нехватка ресурсов' 'Driver may be corrupted, or the system is low on resources'; break }
        10 { T 'Устройство не запускается' 'Device cannot start'; break }
        12 { T 'Недостаточно свободных ресурсов для устройства (конфликт ресурсов)' 'Not enough free resources for the device (resource conflict)'; break }
        14 { T 'Для работы устройства нужна перезагрузка' 'Device needs a restart to work'; break }
        18 { T 'Нужно переустановить драйвер устройства' 'Reinstall the device driver'; break }
        19 { T 'Повреждены сведения о конфигурации устройства в реестре' 'Device configuration in the registry is corrupted'; break }
        21 { T 'Windows удаляет это устройство' 'Windows is removing this device'; break }
        22 { T 'Устройство отключено' 'Device is disabled'; break }
        24 { T 'Старое/отключённое устройство, сейчас не подключено' 'Old/disconnected device, not present now'; break }
        28 { T 'Драйверы не установлены' 'Drivers are not installed'; break }
        29 { T 'Устройство отключено в прошивке (BIOS/UEFI)' 'Device is disabled in firmware (BIOS/UEFI)'; break }
        31 { T 'Устройство работает неправильно' 'Device is not working properly'; break }
        32 { T 'Драйвер или служба устройства отключены' 'Device driver or service is disabled'; break }
        33 { T 'Не удалось определить нужные устройству ресурсы' 'Cannot determine required resources'; break }
        34 { T 'Ресурсы устройства нужно настроить вручную' 'Device resources must be configured manually'; break }
        35 { T 'В прошивке нет данных о ресурсах устройства' 'Firmware lacks resource information for the device'; break }
        37 { T 'Драйвер не смог инициализироваться' 'Driver failed to initialize'; break }
        38 { T 'Предыдущий экземпляр драйвера ещё в памяти' 'A previous instance of the driver is still in memory'; break }
        39 { T 'Драйвер отсутствует или повреждён' 'Driver is missing or corrupted'; break }
        40 { T 'Повреждена запись службы драйвера в реестре' 'Driver service registry entry is corrupted'; break }
        41 { T 'Драйвер загружен, но устройство не найдено' 'Driver loaded but the device was not found'; break }
        42 { T 'В системе уже есть такое же устройство (дубликат)' 'A duplicate device is already running'; break }
        43 { T 'Windows остановила устройство, потому что оно сообщило о проблеме' 'Windows stopped the device because it reported problems'; break }
        44 { T 'Устройство остановлено приложением или службой' 'An application or service shut down the device'; break }
        45 { T 'Устройство не подключено' 'Device is not connected'; break }
        46 { T 'Устройство недоступно: Windows завершает работу' 'Device unavailable: Windows is shutting down'; break }
        47 { T 'Устройство подготовлено к безопасному извлечению' 'Device was prepared for safe removal'; break }
        48 { T 'Драйвер заблокирован Windows' 'Driver is blocked by Windows'; break }
        49 { T 'Куст реестра SYSTEM превысил допустимый размер' 'The SYSTEM registry hive is too large'; break }
        50 { T 'Не удалось применить все свойства устройства' 'Windows cannot apply all device properties'; break }
        51 { T 'Устройство ждёт запуска другого устройства' 'Device is waiting on another device to start'; break }
        52 { T 'Проблема с цифровой подписью драйвера' 'Driver digital signature problem'; break }
        53 { T 'Устройство зарезервировано отладчиком ядра' 'Device is reserved by the kernel debugger'; break }
        54 { T 'Устройство сбоит и перезапускается' 'Device failed and is being reset'; break }
        default { "CM_PROB_$n"; break }
    }
}

function Get-DriverSignedInfoMap {
    $map = @{}
    try {
        Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop | ForEach-Object {
            if ($_.DeviceID -and -not $map.ContainsKey($_.DeviceID)) {
                $map[$_.DeviceID] = $_
            }
        }
    } catch { }
    return $map
}

function New-DriverHealthItem {
    param(
        [string]$Name,
        [string]$Class,
        [string]$Status,
        [object]$Code,
        [string]$ProblemText,
        [string]$DeviceID,
        [object]$DriverInfo,
        [string]$Severity = 'Warn'
    )

    [pscustomobject]@{
        Name                   = $Name
        Class                  = $Class
        Status                 = $Status
        ConfigManagerErrorCode = $Code
        ProblemText            = $ProblemText
        DriverProvider         = if ($DriverInfo) { $DriverInfo.DriverProviderName } else { '' }
        DriverVersion          = if ($DriverInfo) { $DriverInfo.DriverVersion } else { '' }
        DriverDate             = if ($DriverInfo) { $DriverInfo.DriverDate } else { '' }
        DeviceID               = $DeviceID
        Severity               = $Severity
    }
}

function Get-DriverHealthInfo {
    # Цель этой проверки — показать реальные проблемы драйверов, как жёлтый значок в Device Manager.
    # Намеренно НЕ показываем CM_PROB_PHANTOM/24/45: это старые или отключённые USB/мониторы/тома,
    # а не отсутствующий или поломанный драйвер.
    $items = New-Object 'System.Collections.Generic.List[object]'
    $seen = @{}
    $drivers = Get-DriverSignedInfoMap
    # Исключаем только осознанно выбранные непроблемные коды; любой другой код (например, 12) показываем
    $ignoredCodes = @(0, 24, 45)
    # Ошибка чтения списка устройств — не то же самое, что «проблем нет»: вызывающий код проверяет этот флаг
    $script:DriverHealthCheckError = $null

    try {
        $devices = @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
            Where-Object { $null -ne $_.ConfigManagerErrorCode })

        foreach ($d in $devices) {
            $code = [int]$d.ConfigManagerErrorCode
            if ($ignoredCodes -contains $code) { continue }

            $id = [string]$d.PNPDeviceID
            if ($id -and $seen.ContainsKey($id)) { continue }
            if ($id) { $seen[$id] = $true }

            $drv = $null
            if ($id -and $drivers.ContainsKey($id)) { $drv = $drivers[$id] }
            $severity = if ($code -in @(10,28,31,37,39,43,48,52)) { 'Error' } else { 'Warn' }

            [void]$items.Add((New-DriverHealthItem `
                -Name ([string]$d.Name) `
                -Class ([string]$d.PNPClass) `
                -Status ([string]$d.Status) `
                -Code $code `
                -ProblemText (Convert-CmProblemCodeToText $code) `
                -DeviceID $id `
                -DriverInfo $drv `
                -Severity $severity))
        }
    } catch { $script:DriverHealthCheckError = $_.Exception.Message }

    # Отдельная практичная проверка: видеоадаптер на базовом драйвере Microsoft.
    # Это часто именно то, что пользователь имеет в виду под "драйвер видеокарты отсутствует".
    try {
        Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object {
            $name = [string]$_.Name
            if ($name -match 'Microsoft Basic Display|Standard VGA|Базов.*видео|Базовый видеоадаптер') {
                $id = [string]$_.PNPDeviceID
                if ([string]::IsNullOrWhiteSpace($id)) { $id = "SYNTHETIC_DISPLAY::$name" }
                if (-not $seen.ContainsKey($id)) {
                    $seen[$id] = $true
                    [void]$items.Add((New-DriverHealthItem `
                        -Name $name `
                        -Class 'Display' `
                        -Status 'Generic driver' `
                        -Code 'GENERIC_DISPLAY' `
                        -ProblemText (T 'Используется базовый видеодрайвер Microsoft; установите драйвер производителя компьютера или видеокарты' 'Microsoft Basic Display driver is in use; install the driver from the PC or graphics card vendor') `
                        -DeviceID $id `
                        -DriverInfo $_ `
                        -Severity 'Warn'))
                }
            }
        }
    } catch { }

    return @($items | Sort-Object Severity, Class, Name)
}


function Get-ComputerSearchContext {
    $cs = $null; $bios = $null; $os = $null
    try { $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop } catch { }
    try { $bios = Get-CimInstance Win32_BIOS -ErrorAction Stop } catch { }
    try { $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { }

    [pscustomobject]@{
        Manufacturer = if ($cs) { [string]$cs.Manufacturer } else { '' }
        Model        = if ($cs) { [string]$cs.Model } else { '' }
        Serial       = if ($bios) { [string]$bios.SerialNumber } else { '' }
        OS           = if ($os) { [string]$os.Caption } else { '' }
        Build        = if ($os) { [string]$os.BuildNumber } else { '' }
        Arch         = if ($os) { [string]$os.OSArchitecture } else { '' }
    }
}

function Get-SubsystemVendorName {
    param([string]$Subsys)

    if (-not $Subsys -or $Subsys.Length -lt 4) { return '' }
    $vendor = $Subsys.Substring($Subsys.Length - 4).ToUpperInvariant()

    switch ($vendor) {
        '1028' { 'Dell'; break }
        '103C' { 'HP'; break }
        '17AA' { 'Lenovo'; break }
        '1043' { 'ASUS'; break }
        '1458' { 'Gigabyte'; break }
        '1462' { 'MSI'; break }
        '8086' { 'Intel'; break }
        '144D' { 'Samsung'; break }
        '1025' { 'Acer'; break }
        '106B' { 'Apple'; break }
        default { '' }
    }
}

function Get-PnpStringProperty {
    param(
        [Parameter(Mandatory)][string]$InstanceId,
        [Parameter(Mandatory)][string]$KeyName
    )

    try {
        $prop = Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName $KeyName -ErrorAction Stop
        if ($null -eq $prop -or $null -eq $prop.Data) { return @() }
        if ($prop.Data -is [array]) { return @($prop.Data | ForEach-Object { [string]$_ } | Where-Object { $_ }) }
        return @([string]$prop.Data)
    } catch {
        return @()
    }
}

function Get-DriverSearchInfo {
    param(
        [Parameter(Mandatory)]$Item,
        [Parameter(Mandatory)]$Context
    )

    $deviceId = [string]$Item.DeviceID
    $hardwareIds = @()
    $compatibleIds = @()

    if ($deviceId -and $deviceId -notmatch '^SYNTHETIC_DISPLAY::') {
        $hardwareIds = @(Get-PnpStringProperty -InstanceId $deviceId -KeyName 'DEVPKEY_Device_HardwareIds')
        $compatibleIds = @(Get-PnpStringProperty -InstanceId $deviceId -KeyName 'DEVPKEY_Device_CompatibleIds')
    }

    if (-not $hardwareIds -or $hardwareIds.Count -eq 0) {
        if ($deviceId -match '^(PCI\\VEN_[0-9A-Fa-f]{4}&DEV_[0-9A-Fa-f]{4}&SUBSYS_[0-9A-Fa-f]{8}&REV_[0-9A-Fa-f]{2})') { $hardwareIds += $Matches[1].ToUpperInvariant() }
        if ($deviceId -match '^(PCI\\VEN_[0-9A-Fa-f]{4}&DEV_[0-9A-Fa-f]{4}&SUBSYS_[0-9A-Fa-f]{8})') { $hardwareIds += $Matches[1].ToUpperInvariant() }
        if ($deviceId -match '^(PCI\\VEN_[0-9A-Fa-f]{4}&DEV_[0-9A-Fa-f]{4})') { $hardwareIds += $Matches[1].ToUpperInvariant() }
        if ($hardwareIds.Count -eq 0 -and $deviceId) { $hardwareIds += $deviceId }
    }

    $hardwareIds = @($hardwareIds | Where-Object { $_ } | Select-Object -Unique)
    $compatibleIds = @($compatibleIds | Where-Object { $_ } | Select-Object -Unique)

    $exactNoRev = ''
    $baseHwid = ''
    $subsys = ''
    $subsysVendor = ''

    foreach ($id in $hardwareIds) {
        if (-not $exactNoRev -and $id -match '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}&SUBSYS_([0-9A-F]{8}))') {
            $exactNoRev = $Matches[1]
            $subsys = $Matches[2]
            $subsysVendor = Get-SubsystemVendorName $subsys
        }
        if (-not $baseHwid -and $id -match '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})') {
            $baseHwid = $Matches[1]
        }
    }

    $osText = (($Context.OS, $Context.Build, $Context.Arch) -join ' ').Trim()
    $modelText = (($Context.Manufacturer, $Context.Model) -join ' ').Trim()
    $nameText = [string]$Item.Name
    $classText = if ($Item.Class) { [string]$Item.Class } else { '' }

    $queries = New-Object 'System.Collections.Generic.List[string]'
    if ($exactNoRev) { [void]$queries.Add(('"{0}" "{1}" driver' -f $exactNoRev, $osText).Trim()) }
    if ($baseHwid) { [void]$queries.Add(('"{0}" "{1}" driver' -f $baseHwid, $nameText).Trim()) }
    if ($modelText) { [void]$queries.Add(('"{0}" "{1}" driver "{2}"' -f $modelText, $nameText, $osText).Trim()) }
    if ($subsysVendor) { [void]$queries.Add(('"{0}" "{1}" support drivers' -f $subsysVendor, $exactNoRev).Trim()) }
    if ($nameText -match 'Multimedia|Audio|Sound' -and $baseHwid -match 'VEN_8086') {
        [void]$queries.Add(('"{0}" "Intel Smart Sound Technology" driver' -f $baseHwid).Trim())
    }

    [pscustomobject]@{
        HardwareIds       = $hardwareIds
        CompatibleIds     = $compatibleIds
        ExactHardwareId   = $exactNoRev
        BaseHardwareId    = $baseHwid
        SubsystemId       = $subsys
        SubsystemVendor   = $subsysVendor
        ComputerMakeModel = $modelText
        OS                = $osText
        SearchQueries     = @($queries | Select-Object -Unique)
    }
}

function Get-PhantomDeviceCount {
    try {
        return @((Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
            Where-Object { $null -ne $_.ConfigManagerErrorCode -and [int]$_.ConfigManagerErrorCode -in @(24,45) })).Count
    } catch {
        return 0
    }
}

function Write-DeviceListToLog {
    param([object[]]$Items)

    $ctx = Get-ComputerSearchContext
    if ($ctx.Manufacturer -or $ctx.Model -or $ctx.Serial -or $ctx.OS) {
        Write-Log (T 'Контекст для поиска драйвера:' 'Context for driver search:') -Level Muted
        if ($ctx.Manufacturer -or $ctx.Model) { Write-Log "  $(T 'Компьютер' 'Computer'): $($ctx.Manufacturer) $($ctx.Model)" -Level Muted -NoTimestamp }
        if ($ctx.Serial) { Write-Log "  $(T 'Серийный номер' 'Serial number') / Service Tag: $($ctx.Serial)" -Level Muted -NoTimestamp }
        if ($ctx.OS) { Write-Log "  $(T 'ОС' 'OS'): $($ctx.OS) build $($ctx.Build) $($ctx.Arch)" -Level Muted -NoTimestamp }
    }

    foreach ($item in $Items) {
        $code = if ($null -ne $item.ConfigManagerErrorCode) { $item.ConfigManagerErrorCode } else { '' }
        $class = if ($item.PNPClass) { $item.PNPClass } elseif ($item.Class) { $item.Class } else { '' }
        $level = if ($item.Severity) { $item.Severity } elseif ($code -and [string]$code -ne '0') { 'Warn' } else { 'Muted' }
        Write-Log "[$code] $($item.Name)" -Level $level
        if ($item.ProblemText) { Write-Log "  $(T 'Проблема' 'Problem'): $($item.ProblemText)" -NoTimestamp }
        if ($class) { Write-Log "  $(T 'Класс' 'Class'): $class" -NoTimestamp }
        if ($item.Status) { Write-Log "  $(T 'Статус' 'Status'): $($item.Status)" -NoTimestamp }
        if ($item.DriverProvider -or $item.DriverVersion -or $item.DriverDate) {
            Write-Log "  $(T 'Установленный драйвер' 'Installed driver'): $($item.DriverProvider) | $($item.DriverVersion) | $($item.DriverDate)" -Level Muted -NoTimestamp
        }
        if ($item.DeviceID) { Write-Log "  DeviceID / Hardware ID: $($item.DeviceID)" -Level Muted -NoTimestamp }

        $si = Get-DriverSearchInfo -Item $item -Context $ctx
        if ($si.ExactHardwareId -or $si.BaseHardwareId -or $si.HardwareIds.Count -gt 0) {
            Write-Log "  --- $(T 'Данные для поиска драйвера' 'Driver search data') ---" -Level Warn -NoTimestamp
            if ($si.ExactHardwareId) { Write-Log "  $(T 'Точный Hardware ID' 'Exact Hardware ID'): $($si.ExactHardwareId)" -Level Warn -NoTimestamp }
            if ($si.BaseHardwareId) { Write-Log "  $(T 'Базовый Hardware ID' 'Base Hardware ID'): $($si.BaseHardwareId)" -Level Warn -NoTimestamp }
            if ($si.SubsystemId) {
                $subText = "  SUBSYS / OEM ID: $($si.SubsystemId)"
                if ($si.SubsystemVendor) { $subText += "  ($(T 'подсказка по производителю' 'vendor hint'): $($si.SubsystemVendor))" }
                Write-Log $subText -Level Warn -NoTimestamp
            }
            if ($si.HardwareIds.Count -gt 0) {
                Write-Log "  $(T 'Hardware ID для вставки в Microsoft Update Catalog / Google' 'Hardware IDs to paste into Microsoft Update Catalog / Google'):" -Level Muted -NoTimestamp
                foreach ($hid in ($si.HardwareIds | Select-Object -First 6)) { Write-Log "    $hid" -Level Muted -NoTimestamp }
            }
            if ($si.CompatibleIds.Count -gt 0) {
                Write-Log "  $(T 'Совместимые ID' 'Compatible IDs'):" -Level Muted -NoTimestamp
                foreach ($cid in ($si.CompatibleIds | Select-Object -First 6)) { Write-Log "    $cid" -Level Muted -NoTimestamp }
            }
            if ($si.SearchQueries.Count -gt 0) {
                Write-Log "  $(T 'Готовые поисковые запросы, копируй целиком' 'Ready search queries, copy as a whole'):" -Level OK -NoTimestamp
                foreach ($q in ($si.SearchQueries | Select-Object -First 6)) { Write-Log "    $q" -Level OK -NoTimestamp }
            }
            Write-Log "  $(T 'Инструкция: сначала ищи драйвер на официальном сайте производителя по серийному номеру/модели; затем проверь Windows Update -> Optional updates; затем Microsoft Update Catalog по точному Hardware ID; затем официальный сайт Intel/AMD/NVIDIA/Realtek. Не используй случайные driver-pack установщики.' 'How to: first look for the driver on the PC vendor site by serial number/model; then check Windows Update -> Optional updates; then Microsoft Update Catalog by the exact Hardware ID; then the official Intel/AMD/NVIDIA/Realtek site. Do not use random driver-pack installers.')" -Level Warn -NoTimestamp
        }
    }
}





# ---------- База знаний по EventID ----------
$script:EventKnowledge = @{
    # Windows Update
    '20'    = @{ Src='WindowsUpdateClient'; Title='Ошибка установки обновления';       Sev='Warn';  Desc='Windows не смог установить одно из обновлений. Обычно временная проблема.';                         Fix='Запустите Windows Update повторно. Если повторяется — попробуйте DISM /RestoreHealth.' }
    '19'    = @{ Src='WindowsUpdateClient'; Title='Обновление успешно установлено';    Sev='OK';    Desc='Информационное событие об успешной установке обновления.';                                           Fix='' }
    # HAL / ACPI
    '21'    = @{ Src='HAL';                 Title='Аппаратные часы не установлены';    Sev='Warn';  Desc='ACPI-метод чтения/записи часов реального времени завершился ошибкой. На виртуальных машинах это норма.'; Fix='На физических ПК проверьте батарейку CMOS и настройки BIOS. На ВМ — можно игнорировать.' }
    '12'    = @{ Src='HAL';                 Title='Аппаратные часы не прочитаны';      Sev='Warn';  Desc='Та же проблема с ACPI-часами. Часто встречается на ВМ или после смены железа.';                     Fix='Проверьте батарейку CMOS. Убедитесь что BIOS обновлён.' }
    # DCOM
    '10010' = @{ Src='DCOM';               Title='DCOM-сервер не зарегистрирован';    Sev='Info';  Desc='Компонент пытался обратиться к COM-объекту который не зарегистрирован или не запущен. Часто безвреден.'; Fix='Если повторяется часто — запустите "dcomcnfg" и проверьте COM-компоненты. Можно игнорировать.' }
    '10016' = @{ Src='DCOM';               Title='DCOM: нет прав запуска';            Sev='Info';  Desc='Приложение не имеет прав на запуск COM-объекта. Распространённое и обычно безвредное событие.';      Fix='Можно игнорировать. При проблемах — исправить права через dcomcnfg.' }
    # NETLOGON
    '5719'  = @{ Src='NETLOGON';           Title='Нет связи с контроллером домена';   Sev='Error'; Desc='Компьютер не смог установить защищённый канал с DC при загрузке. Часто при быстрой загрузке до готовности сети.'; Fix='Проверьте связь с DC: nltest /sc_query:domain. Если разовое — игнорировать.' }
    '5722'  = @{ Src='NETLOGON';           Title='Сессия с DC сброшена';              Sev='Error'; Desc='Защищённый канал с контроллером домена был прерван.';                                                Fix='Пересоздайте защищённый канал: netdom resetpwd или выведите из домена и введите снова.' }
    # Group Policy
    '1030'  = @{ Src='GroupPolicy';        Title='Групповые политики не применены';   Sev='Error'; Desc='Windows не смог получить GPO от контроллера домена. Обычно проблема сети или DNS при загрузке.';    Fix='Проверьте gpresult /h report.html. Убедитесь что DNS указывает на DC.' }
    '1058'  = @{ Src='GroupPolicy';        Title='Нет доступа к файлу GPO';           Sev='Error'; Desc='Файл политики недоступен по сети. Проблема Sysvol или репликации AD.';                              Fix='Проверьте доступность \\domain\sysvol. Проверьте репликацию: repadmin /replsummary.' }
    # Disk / volsnap
    '36'    = @{ Src='volsnap';            Title='Теневые копии удалены';             Sev='Warn';  Desc='Теневые копии тома были удалены из-за нехватки места под хранилище VSS.';                           Fix='Увеличьте место на диске или измените размер хранилища VSS: vssadmin resize shadowstorage.' }
    '11'    = @{ Src='disk';               Title='Ошибка контроллера диска';          Sev='Error'; Desc='Ошибка при чтении/записи на диск. Может указывать на аппаратную проблему с диском или кабелем.';   Fix='Немедленно выполните резервное копирование! Запустите chkdsk и проверьте SMART диска.' }
    '7'     = @{ Src='disk';               Title='Ошибка чтения сектора диска';       Sev='Error'; Desc='Диск не ответил на запрос чтения. Признак возможного отказа накопителя.';                          Fix='Срочно сделайте резервную копию. Проверьте SMART через crystaldiskinfo.' }
    '51'    = @{ Src='disk';               Title='Ошибка страничного файла';          Sev='Warn';  Desc='Ошибка при обращении к устройству — часто USB или внешний диск при отключении.';                    Fix='Если на системном диске — проверьте SMART. На USB — нормально при извлечении.' }
    # Ntfs
    '55'    = @{ Src='Ntfs';               Title='Повреждение структуры NTFS';        Sev='Error'; Desc='Файловая система обнаружила повреждение своих структур данных.';                                     Fix='Запустите chkdsk C: /f /r при следующей загрузке. Срочно!' }
    '137'   = @{ Src='Ntfs';               Title='Неожиданное завершение тома';       Sev='Warn';  Desc='Том не был размонтирован корректно — возможно из-за внезапного отключения питания.';               Fix='Запустите chkdsk. Проверьте источник питания.' }
    # DNS Client
    '1014'  = @{ Src='DNS-Client';         Title='Таймаут разрешения DNS';            Sev='Warn';  Desc='DNS-запрос не получил ответа вовремя. Проблема с DNS-сервером или сетью.';                         Fix='Проверьте DNS-серверы в настройках сети. Попробуйте сменить на 8.8.8.8 для диагностики.' }
    # Service Control Manager
    '7000'  = @{ Src='SCM';               Title='Служба не запустилась';             Sev='Error'; Desc='Системная служба завершилась с ошибкой при запуске.';                                               Fix='Проверьте имя службы в деталях события. Запустите вручную через services.msc.' }
    '7034'  = @{ Src='SCM';               Title='Служба аварийно завершилась';       Sev='Error'; Desc='Служба неожиданно остановилась. Возможно повреждены файлы или конфликт.';                           Fix='Проверьте журнал службы. Переустановите связанное приложение если проблема повторяется.' }
    '7023'  = @{ Src='SCM';               Title='Служба завершилась с ошибкой';      Sev='Error'; Desc='Служба остановилась с кодом ошибки.';                                                              Fix='Смотрите код ошибки в деталях события для точной диагностики.' }
    # Windows Error Reporting
    '1001'  = @{ Src='WER';               Title='Отчёт об ошибке приложения';        Sev='Info';  Desc='Произошёл сбой приложения, Windows отправил отчёт в Microsoft.';                                    Fix='Если повторяется — переустановите приложение или обновите его.' }
    # Kernel Power
    '41'    = @{ Src='KernelPower';        Title='Некорректное завершение работы';    Sev='Error'; Desc='Система была перезагружена без корректного завершения — обычно синий экран, зависание или отключение питания.'; Fix='Проверьте SMART диска, RAM (Memory Diagnostic), температуры процессора и блок питания.' }
    '6008'  = @{ Src='EventLog';           Title='Предыдущее завершение было неожиданным'; Sev='Error'; Desc='Система не была корректно выключена в прошлый раз.';                                          Fix='Аналогично EventID 41 — проверьте железо и питание.' }
    # UASPStor
    '129'   = @{ Src='UASPStor';           Title='Команда USB-накопителю сброшена';   Sev='Warn';  Desc='USB UASP-устройство (обычно внешний SSD или быстрый USB) не ответило на команду.';               Fix='Попробуйте другой USB-порт или кабель. Отключите режим UASP в диспетчере устройств если мешает.' }
}

# Те же пояснения для английского интерфейса
$script:EventKnowledgeEn = @{
    '20'    = @{ Title='Update installation failed'; Desc='Windows could not install one of the updates. Usually temporary.'; Fix='Run Windows Update again. If it repeats, try DISM /RestoreHealth.' }
    '19'    = @{ Title='Update installed successfully'; Desc='Informational event about a successful update.'; Fix='' }
    '21'    = @{ Title='Hardware clock was not set'; Desc='The ACPI method for the real-time clock failed. Normal on virtual machines.'; Fix='On physical PCs check the CMOS battery and BIOS settings. On a VM it can be ignored.' }
    '12'    = @{ Title='Hardware clock was not read'; Desc='The same ACPI clock problem. Common on VMs or after a hardware change.'; Fix='Check the CMOS battery. Make sure the BIOS is up to date.' }
    '10010' = @{ Title='DCOM server did not register'; Desc='A component called a COM object that is not registered or not running. Often harmless.'; Fix='If it repeats often, run "dcomcnfg" and check the COM components. Can be ignored.' }
    '10016' = @{ Title='DCOM: no launch permission'; Desc='An application has no permission to launch a COM object. Common and usually harmless.'; Fix='Can be ignored. If there are problems, fix the permissions in dcomcnfg.' }
    '5719'  = @{ Title='No connection to the domain controller'; Desc='The computer could not set up a secure channel with the DC at startup. Common when the network is not ready yet.'; Fix='Check the DC connection: nltest /sc_query:domain. If it happened once, ignore it.' }
    '5722'  = @{ Title='Session with the DC was dropped'; Desc='The secure channel with the domain controller was broken.'; Fix='Recreate the secure channel: netdom resetpwd, or leave and rejoin the domain.' }
    '1030'  = @{ Title='Group Policy was not applied'; Desc='Windows could not get the GPO from the domain controller. Usually a network or DNS problem at startup.'; Fix='Check gpresult /h report.html. Make sure DNS points to the DC.' }
    '1058'  = @{ Title='GPO file is not accessible'; Desc='The policy file is not available over the network. Sysvol or AD replication problem.'; Fix='Check access to \\domain\sysvol. Check replication: repadmin /replsummary.' }
    '36'    = @{ Title='Shadow copies were deleted'; Desc='Volume shadow copies were deleted because the VSS storage ran out of space.'; Fix='Free up disk space or change the VSS storage size: vssadmin resize shadowstorage.' }
    '11'    = @{ Title='Disk controller error'; Desc='Read/write error on the disk. May mean a hardware problem with the disk or cable.'; Fix='Back up immediately! Run chkdsk and check the disk SMART data.' }
    '7'     = @{ Title='Disk sector read error'; Desc='The disk did not answer a read request. A sign of a possible drive failure.'; Fix='Back up urgently. Check SMART with CrystalDiskInfo.' }
    '51'    = @{ Title='Paging error'; Desc='Error while accessing the device, often a USB or external disk being unplugged.'; Fix='If it is the system disk, check SMART. On USB it is normal when unplugging.' }
    '55'    = @{ Title='NTFS structure is corrupted'; Desc='The file system found damage in its data structures.'; Fix='Run chkdsk C: /f /r on the next boot. Urgent!' }
    '137'   = @{ Title='Volume was closed unexpectedly'; Desc='The volume was not dismounted correctly, possibly because of a power loss.'; Fix='Run chkdsk. Check the power supply.' }
    '1014'  = @{ Title='DNS resolution timeout'; Desc='A DNS request got no answer in time. DNS server or network problem.'; Fix='Check the DNS servers in the network settings. Try 8.8.8.8 for diagnostics.' }
    '7000'  = @{ Title='Service did not start'; Desc='A system service failed at startup.'; Fix='See the service name in the event details. Start it manually in services.msc.' }
    '7034'  = @{ Title='Service crashed'; Desc='A service stopped unexpectedly. Files may be damaged or there is a conflict.'; Fix='Check the service log. Reinstall the related application if it repeats.' }
    '7023'  = @{ Title='Service stopped with an error'; Desc='The service stopped with an error code.'; Fix='See the error code in the event details.' }
    '1001'  = @{ Title='Application error report'; Desc='An application crashed and Windows sent a report to Microsoft.'; Fix='If it repeats, reinstall or update the application.' }
    '41'    = @{ Title='Improper shutdown'; Desc='The system restarted without a clean shutdown: usually a blue screen, a freeze or a power loss.'; Fix='Check disk SMART, RAM (Memory Diagnostic), CPU temperature and the power supply.' }
    '6008'  = @{ Title='The previous shutdown was unexpected'; Desc='The system was not shut down correctly last time.'; Fix='Same as EventID 41: check the hardware and power.' }
    '129'   = @{ Title='USB storage command was reset'; Desc='A USB UASP device (usually an external SSD or fast USB stick) did not answer a command.'; Fix='Try another USB port or cable. Disable UASP in Device Manager if it gets in the way.' }
}

# Какие имена источника (Get-EventLog Source / провайдер) соответствуют полю Src в базе
$script:EventSourcePatterns = @{
    'WindowsUpdateClient' = '^(Microsoft-Windows-)?WindowsUpdateClient$'
    'HAL'                 = '^(Microsoft-Windows-)?HAL$'
    'DCOM'                = '^(DCOM|Microsoft-Windows-DistributedCOM)$'
    'NETLOGON'            = '^NETLOGON$'
    'GroupPolicy'         = '^(Microsoft-Windows-)?GroupPolicy$'
    'volsnap'             = '^volsnap$'
    'disk'                = '^disk$'
    'Ntfs'                = '^(Microsoft-Windows-)?Ntfs$'
    'DNS-Client'          = '^(Microsoft-Windows-)?DNS-Client$'
    'SCM'                 = '^(Service Control Manager|Microsoft-Windows-Service Control Manager)$'
    'WER'                 = '^(Windows Error Reporting|Microsoft-Windows-Windows Error Reporting)$'
    'KernelPower'         = '^(Microsoft-Windows-)?Kernel-Power$'
    'EventLog'            = '^(EventLog|Microsoft-Windows-EventLog)$'
    'UASPStor'            = '^UASPStor$'
}

function Get-EventExplanation {
    param([string]$EventID, [string]$Source)
    # Пояснение — только при совпадении И номера, И источника: у разных источников одинаковые ID означают разное
    # (например, ID 1001 в журнале System — это BugCheck, а не отчёт WER). Неизвестная пара — без трактовки.
    $key = $EventID.ToString()
    if ($script:EventKnowledge.ContainsKey($key)) {
        $info = $script:EventKnowledge[$key]
        $pattern = $script:EventSourcePatterns[[string]$info.Src]
        if ($pattern -and $Source -and ($Source.Trim() -match $pattern)) {
            if ($script:Lang -ne 'RU' -and $script:EventKnowledgeEn.ContainsKey($key)) { return $script:EventKnowledgeEn[$key] }
            return $info
        }
    }
    return $null
}



# ---------- BIOS Beep Cheat Sheet ----------
# База данных: производитель -> код -> [диагноз, действия]
$script:BiosBeepDB = @{

    'AMI' = [ordered]@{
        '1 короткий'              = @('Ошибка обновления памяти (DRAM Refresh Failure)', 'Проверьте модули RAM — переставьте, попробуйте по одному. Очистите контакты ластиком.')
        '2 коротких'             = @('Ошибка паритета памяти', 'Проверьте RAM. Возможно неисправен конкретный модуль.')
        '3 коротких'             = @('Ошибка первых 64 KB RAM', 'Замените или переставьте первый модуль RAM.')
        '4 коротких'             = @('Таймер системы неисправен', 'Аппаратная проблема материнской платы. Замена платы.')
        '5 коротких'             = @('Ошибка процессора', 'Проверьте установку CPU, пины сокета, термопасту. Возможна замена CPU.')
        '6 коротких'             = @('Ошибка контроллера клавиатуры / Gate A20', 'Проверьте клавиатуру. Возможна неисправность материнской платы.')
        '7 коротких'             = @('Исключение виртуального режима процессора', 'Неисправность CPU или материнской платы.')
        '8 коротких'             = @('Ошибка чтения/записи видеопамяти', 'Переставьте видеокарту. Проверьте контакты. Попробуйте другой слот PCIe.')
        '9 коротких'             = @('Ошибка контрольной суммы BIOS ROM (BIOS Checksum Error)', 'Выполните сброс BIOS через джампер CMOS. Возможна перепрошивка BIOS.')
        '10 коротких'            = @('Ошибка записи в CMOS', 'Замените батарейку CMOS (CR2032). Возможна неисправность микросхемы CMOS.')
        '11 коротких'            = @('Ошибка кэша Level 2 (L2 Cache)', 'Неисправность кэша CPU или материнской платы.')
        '1 длинный'              = @('Нет ошибок POST — система загружается нормально', 'Всё в порядке. Один длинный сигнал = успешный POST.')
        '1 длинный + 2 коротких' = @('Ошибка видеокарты (Video Card Failure)', 'Переставьте видеокарту. Проверьте питание PCIe (6/8 pin). Попробуйте другой слот или другую карту.')
        '1 длинный + 3 коротких' = @('Ошибка видеопамяти или iGPU', 'Если есть дискретная карта — переставьте. Если только iGPU — проверьте настройки BIOS (Internal Graphics = Enabled). Возможна неисправность iGPU процессора.')
        '1 длинный + 8 коротких' = @('Дисплей не инициализирован (Display Test Failure)', 'Проверьте кабель монитора. Переставьте видеокарту. Попробуйте другой монитор.')
        '2 длинных + 1 короткий' = @('Ошибка графического адаптера (ASUS-специфичный)', 'Переставьте видеокарту. Проверьте совместимость карты с платой.')
        '2 длинных + 2 коротких' = @('Ошибка видеокарты / VGA Error (ASUS-специфичный)', 'Переставьте видеокарту. Попробуйте сбросить BIOS.')
        'Непрерывный'            = @('Проблема с питанием, перегрев или серьёзная аппаратная ошибка', 'Проверьте: 1) питание (блок питания, коннекторы 24-pin и 8-pin CPU), 2) температуру CPU (чистка от пыли, термопаста), 3) плотность установки RAM и CPU.')
        'Нет сигналов'           = @('Нет питания, нет POST, CPU не запускается', 'Проверьте: кнопку питания, блок питания (24-pin + 8-pin CPU), индикатор питания на плате. Попробуйте запустить вне корпуса с минимальной конфигурацией.')
    }

    'Award' = [ordered]@{
        '1 короткий'              = @('POST успешен — система в норме', 'Всё в порядке.')
        '2 коротких'             = @('Некритичная ошибка POST — проблема с настройками', 'Войдите в BIOS и проверьте настройки. Сбросьте BIOS на дефолт (Load Optimized Defaults).')
        '1 длинный + 1 короткий' = @('Ошибка материнской платы или RAM', 'Проверьте RAM — переставьте, попробуйте по одному модулю. Проверьте плату визуально на вздутые конденсаторы.')
        '1 длинный + 2 коротких' = @('Ошибка видеокарты', 'Переставьте видеокарту. Проверьте питание PCIe. Попробуйте другой слот.')
        '1 длинный + 3 коротких' = @('Ошибка клавиатуры или видео', 'Проверьте подключение клавиатуры. Переставьте видеокарту.')
        '1 длинный + 9 коротких' = @('Ошибка Flash ROM / BIOS', 'Выполните сброс BIOS через джампер CMOS. Возможна перепрошивка.')
        'Непрерывный высокий'    = @('Перегрев CPU или отсутствует кулер', 'Немедленно выключите ПК. Проверьте кулер CPU, нанесите термопасту, очистите от пыли.')
        'Непрерывный низкий'     = @('Проблема с питанием', 'Проверьте блок питания и все коннекторы.')
        'Повторяющийся короткий' = @('Проблема с питанием', 'Проверьте блок питания, коннекторы 24-pin и 8-pin CPU.')
    }

    'Phoenix' = [ordered]@{
        '1-1-3' = @('Ошибка чтения/записи CMOS', 'Замените батарейку CMOS. Сбросьте BIOS через джампер.')
        '1-1-4' = @('Ошибка контрольной суммы BIOS ROM', 'Перепрошейте BIOS или замените микросхему.')
        '1-2-1' = @('Ошибка таймера', 'Неисправность материнской платы.')
        '1-2-2' = @('Ошибка DMA-контроллера', 'Неисправность материнской платы.')
        '1-3-1' = @('Ошибка инициализации RAM', 'Переставьте модули RAM. Попробуйте по одному.')
        '1-3-3' = @('Ошибка первых 64 KB RAM', 'Замените или переставьте первый модуль RAM.')
        '1-4-1' = @('Ошибка адресной шины RAM', 'Проверьте RAM — возможно неисправен модуль.')
        '2-1-1' = @('Ошибка первого бита первого банка RAM', 'Замените модуль RAM в первом слоте.')
        '3-1-1' = @('Ошибка slave-канала DMA', 'Неисправность материнской платы.')
        '3-3-4' = @('Ошибка видеопамяти', 'Переставьте видеокарту. Проверьте контакты.')
        '3-4-1' = @('Ошибка инициализации видео', 'Переставьте видеокарту. Попробуйте другой слот или карту.')
        '4-2-1' = @('Ошибка таймера', 'Неисправность материнской платы.')
        '4-2-4' = @('Ошибка защищённого режима CPU', 'Неисправность CPU или материнской платы.')
        '4-3-4' = @('Ошибка часов реального времени (RTC)', 'Замените батарейку CMOS. Сбросьте BIOS.')
        '1-1-1-1' = @('Ошибка POST — общая', 'Сбросьте BIOS. Проверьте RAM и видеокарту.')
    }

    'Dell' = [ordered]@{
        '1 мигание'  = @('Неисправность материнской платы (BIOS ROM Failure)', 'Перепрошейте или замените BIOS. Возможна замена материнской платы.')
        '2 мигания'  = @('RAM не обнаружена или не распознана', 'Переставьте модули RAM. Попробуйте по одному. Проверьте совместимость типа памяти.')
        '3 мигания'  = @('Ошибка чипсета или материнской платы', 'Неисправность материнской платы. Обратитесь в сервис Dell.')
        '4 мигания'  = @('Ошибка оперативной памяти (RAM Read/Write Failure)', 'Замените модуль RAM. Попробуйте другие слоты.')
        '5 мигания'  = @('Ошибка питания CMOS или аккумулятора', 'Замените батарейку CMOS. Проверьте источник питания.')
        '6 мигания'  = @('Ошибка видеокарты или видеопамяти', 'Переставьте видеокарту. Попробуйте другую карту или другой слот.')
        '7 мигания'  = @('Ошибка CPU (Processor Failure)', 'Проверьте установку CPU. Проверьте пины сокета. Возможна замена процессора.')
        '1-3 мигания' = @('Ошибка чипсета', 'Неисправность материнской платы Dell.')
        '2-1 мигания' = @('Ошибка MXM видеокарты', 'Замените дискретную видеокарту (MXM модуль).')
    }

    'HP' = [ordered]@{
        '1 длинный + 1 короткий' = @('Ошибка материнской платы', 'Проверьте RAM. Неисправность платы.')
        '1 длинный + 2 коротких' = @('Ошибка ROM', 'Перепрошейте BIOS.')
        '2 коротких'             = @('Общая ошибка POST', 'Сбросьте BIOS. Проверьте RAM и видеокарту.')
        '1 короткий'             = @('POST успешен', 'Всё в порядке.')
        'Красный LED 1 раз'      = @('Критическая ошибка — POST не выполнен', 'Проверьте RAM, видеокарту и питание. Сбросьте BIOS.')
        'Красный LED 2 раза'     = @('Ошибка BIOS', 'Перепрошейте BIOS через HP System Restore.')
        'Красный LED 3 раза'     = @('Ошибка видеокарты', 'Переставьте или замените видеокарту.')
        'Красный LED 4 раза'     = @('Сбой питания', 'Проверьте блок питания и все коннекторы.')
        'Красный LED 5 раз'      = @('Ошибка памяти', 'Переставьте модули RAM. Попробуйте по одному.')
    }
}

# ---------- BIOS Beep / POST Helper ----------
# Логика диагностики портирована из bios-post-helper-gui.ps1
# UI адаптирован под стиль Activation Helper

function Format-BiosBeepPart {
    param([int]$KindIndex, [int]$Count)
    if ($Count -le 0 -or $KindIndex -le 0) { return $null }
    $isEn = ($script:Lang -eq 'EN')
    if ($KindIndex -eq 1) {
        $word = if ($isEn) { 'long' } else { if ($Count -eq 1) {'длинный'} else {'длинных'} }
    } else {
        $word = if ($isEn) { 'short' } else { if ($Count -eq 1) {'короткий'} else {'коротких'} }
    }
    return "$Count $word"
}

function Convert-BiosBeepRowsToSignal {
    param([object[]]$Rows)
    $parts = @()
    foreach ($row in $Rows) {
        $ki = [int]$row.TypeIdx; $cnt = [int]$row.Cnt
        $part = Format-BiosBeepPart -KindIndex $ki -Count $cnt
        if ($part) { $parts += $part }
    }
    return ($parts -join ' + ')
}

function Get-BiosBeepDiagnosisText {
    param([string]$Vendor, [string]$Signal)
    $isEn = ($script:Lang -eq 'EN')
    $vendorText = $Vendor.Trim(); $signalText = $Signal.Trim()
    $v = $vendorText.ToLowerInvariant()
    $s = $signalText.ToLowerInvariant()
    $s = $s -replace 'ё','е'
    $s = $s -replace '[\+\.,;:]+',' '
    $s = $s -replace '\s+',' '
    $vendorKey = 'GENERIC'
    if ($v -match 'ami|american|megatrends|asus|asrock|gigabyte|msi') { $vendorKey = 'AMI' }
    elseif ($v -match 'award')   { $vendorKey = 'AWARD' }
    elseif ($v -match 'phoenix') { $vendorKey = 'PHOENIX' }
    elseif ($v -match 'dell')    { $vendorKey = 'DELL' }
    elseif ($v -match 'hp|hewlett|compaq') { $vendorKey = 'HP' }
    elseif ($v -match 'lenovo|ibm') { $vendorKey = 'LENOVO' }

    if ($isEn) {
        $title='Code was not identified exactly'
        $problem='BIOS/POST beep codes depend on the BIOS vendor and the exact motherboard or PC model.'
        $actions=@('1. Write down the exact sequence: long/short beeps and repeat count.','2. Check the motherboard/PC model and BIOS version.','3. Compare the code with the vendor manual.','4. Start with the safe minimum: power off, reseat RAM, check GPU/cable/monitor, reset CMOS.')
        $videoActions=@('1. Shut down the PC completely and disconnect power.','2. Check that the monitor is connected to the correct video output.','3. If a discrete GPU is used, reseat it, check PCIe power and try another cable.','4. If motherboard video output is used, check whether the CPU has iGPU, then reset CMOS.','5. In BIOS check Primary Display / Initiate Graphic Adapter / Internal Graphics / iGPU Multi-Monitor.','6. For testing, leave one RAM module and minimum devices.','7. If the code remains after CMOS reset and RAM check, suspect GPU, motherboard video output, motherboard, or iGPU/CPU.')
        $ramActions=@('1. Shut down the PC completely and disconnect power.','2. Remove and reseat RAM until it clicks.','3. Boot with one RAM module, testing slots and modules one by one.','4. Clean RAM contacts dry, without liquid.','5. Reset CMOS.','6. If error remains on all modules/slots, suspect RAM slot, motherboard, or CPU memory controller.')
        $cpuActions=@('1. Shut down the PC completely and disconnect power.','2. Check the CPU 4/8-pin power connector.','3. Check cooler installation and possible overheating.','4. Reset CMOS.','5. If CPU was removed recently, inspect socket for bent pins and reinstall correctly.','6. If code remains, suspect CPU, socket, or motherboard VRM.')
        $cmosActions=@('1. Reset CMOS.','2. Replace the CR2032 battery if PC is old or loses time.','3. After reset, set date/time and basic BIOS settings.','4. If error returns, the BIOS/CMOS chip or motherboard may be faulty.')
    } else {
        $title='Код не распознан точно'
        $problem='Звуковые сигналы BIOS/POST зависят от производителя BIOS и конкретной модели платы. Для точной проверки нужен manual к материнской плате или ПК.'
        $actions=@('1. Запишите точную последовательность: длинные/короткие сигналы и количество повторов.','2. Проверьте модель материнской платы/ПК и версию BIOS.','3. Сверьте код с manual производителя.','4. Начните с безопасного минимума: питание отключено, переустановить RAM, проверить видеокарту/кабель/монитор, сбросить CMOS.')
        $videoActions=@('1. Полностью выключите ПК и отключите питание.','2. Проверьте, что монитор подключён к правильному видеовыходу.','3. Если используется внешняя видеокарта — выньте и заново установите её, проверьте питание PCIe.','4. Если используется выход материнской платы — проверьте iGPU в процессоре, затем сбросьте CMOS.','5. В BIOS проверьте Primary Display / Initiate Graphic Adapter / Internal Graphics / iGPU Multi-Monitor.','6. Для проверки оставьте один модуль RAM и минимальный набор устройств.','7. Если после сброса CMOS и проверки RAM код остаётся — подозревать видеокарту, выход платы, материнскую плату или iGPU/CPU.')
        $ramActions=@('1. Полностью выключите ПК и отключите питание.','2. Выньте RAM и установите заново до щелчка.','3. Запустите ПК с одним модулем RAM, по очереди меняя слот и модуль.','4. Очистите контакты RAM сухим способом, без жидкости.','5. Сбросьте CMOS.','6. Если ошибка остаётся на всех модулях/слотах — подозревать слот RAM, материнскую плату или контроллер памяти CPU.')
        $cpuActions=@('1. Полностью выключите ПК и отключите питание.','2. Проверьте 4/8-pin питание CPU на плате.','3. Проверьте установку кулера и возможный перегрев.','4. Сбросьте CMOS.','5. Если CPU недавно снимался — осмотрите сокет на гнутые пины.','6. Если код остаётся — подозревать CPU, сокет или VRM материнской платы.')
        $cmosActions=@('1. Сбросьте CMOS.','2. Замените батарейку CR2032 если ПК старый или теряет время.','3. После сброса установите дату/время и базовые настройки BIOS.','4. Если ошибка возвращается — подозревать микросхему BIOS/CMOS или материнскую плату.')
    }

    $matched = $false
    switch -Regex ($s) {
        '(1|один|one)\s*(длин|long).*?(2|два|two)\s*(корот|short)' {
            $title = if ($isEn){'Video subsystem error'}else{'Ошибка видеоподсистемы'}
            $problem = if ($vendorKey -eq 'PHOENIX') {
                if ($isEn){'Phoenix usually uses three-part codes like 1-2-2. 1 long+2 short still commonly points to video.'}else{'Для Phoenix чаще трёхчастные коды. 1 длинный+2 коротких чаще всего видеоподсистема.'}
            } else { if ($isEn){'Most often: video card, video memory, video output, or integrated graphics.'}else{'Чаще всего: ошибка видеокарты, видеопамяти, видеовыхода или встроенной графики.'} }
            $actions = $videoActions; $matched = $true; break
        }
        '(1|один|one)\s*(длин|long).*?(3|три|three)\s*(корот|short)' {
            $title = if ($isEn){'Video subsystem / VGA / iGPU error'}else{'Ошибка видеоподсистемы / VGA / iGPU'}
            $problem = switch ($vendorKey) {
                'AMI'   { if ($isEn){'For AMI/ASUS-like boards, this code usually points to video initialization: discrete GPU, video memory, integrated iGPU, or motherboard video output.'}else{'Для AMI/ASUS-подобных плат такой код обычно указывает на проблему инициализации видео: внешняя видеокарта, видеопамять, iGPU или видеовыход платы.'} }
                'AWARD' { if ($isEn){'For Award, this code is often related to the video adapter or video memory.'}else{'Для Award код часто связан с видеоадаптером/видеопамятью.'} }
                default { if ($isEn){'On many boards, 1 long+3 short is related to video/VGA failure.'}else{'На многих платах 1 длинный+3 коротких связан с ошибкой видео/VGA.'} }
            }
            $actions = $videoActions; $matched = $true; break
        }
        '(8|восемь|eight)\s*(корот|short)|(1|один|one)\s*(длин|long).*?(8|восемь|eight)\s*(корот|short)' {
            $title = if ($isEn){'Video / display test failed'}else{'Ошибка видео / тест дисплея не прошёл'}
            $problem = if ($isEn){'The code often relates to video memory, GPU, or failure to pass the display test.'}else{'Код часто относится к видеопамяти, видеокарте или невозможности пройти тест дисплея.'}
            $actions = $videoActions; $matched = $true; break
        }
        # Одиночный сигнал — только если это вся последовательность («1 long + 1 short» не должен совпасть по хвосту)
        '^(1|один|one)\s*(длин|long)\w*\s*$' {
            $title = if ($isEn){'POST completed normally (1 long)'}else{'POST завершён нормально (1 длинный)'}
            $problem = if ($isEn){'One long beep on many boards means POST completed successfully.'}else{'Один длинный сигнал на многих платах означает успешное прохождение POST.'}
            $actions = if ($isEn){@('1. Check monitor and cable.','2. Check video output selection in BIOS.')}else{@('1. Проверьте монитор и кабель.','2. Проверьте настройки видеовыхода в BIOS.')}
            $matched = $true; break
        }
        '^(1|один|one)\s*(корот|short)\w*\s*$' {
            $title = if ($isEn){'POST completed normally'}else{'POST завершён нормально'}
            $problem = if ($isEn){'One short beep on many boards means POST completed successfully. If no image, check monitor/cable/video output.'}else{'Один короткий сигнал на многих платах означает успешный POST. Если нет картинки — монитор, кабель, выбранный видеовыход.'}
            $actions = if ($isEn){@('1. Check monitor and cable.','2. Check where monitor is connected: motherboard or GPU.','3. Enter BIOS and check Primary Display.')}else{@('1. Проверьте монитор и кабель.','2. Проверьте к какому выходу подключён монитор.','3. Зайдите в BIOS и проверьте Primary Display.')}
            $matched = $true; break
        }
        '(1|один|one)\s*(длин|long).*?(1|один|one)\s*(корот|short)|(award)' {
            if ($vendorKey -eq 'AWARD' -or $s -match 'award') {
                $title = if ($isEn){'Award: motherboard or RAM error'}else{'Award: ошибка материнской платы или RAM'}
                $problem = if ($isEn){'Award 1 long+1 short often indicates a motherboard or RAM failure.'}else{'Award 1 длинный+1 короткий часто указывает на ошибку материнской платы или RAM.'}
                $actions = $ramActions; $matched = $true; break
            }
        }
        '^(1|один|one)\s*(корот|short).*?(1|один|one)\s*(длин|long)|(1|один|one)\s*(длин|long).*?(1|один|one)\s*(длин|long)' {
            if ($vendorKey -eq 'PHOENIX' -or $s -match '1.*1.*3|1.*3.*1|3.*1.*1') {
                $title = if ($isEn){'Phoenix: CMOS/RAM error (1-x-x group)'}else{'Phoenix: ошибка CMOS/RAM (группа 1-x-x)'}
                $problem = if ($isEn){'Phoenix 1-x-x codes often point to CMOS read/write or early RAM initialization.'}else{'Phoenix-коды группы 1-x-x часто указывают на ошибку чтения CMOS или ранней инициализации RAM.'}
                $actions = $cmosActions; $matched = $true; break
            }
        }
        '(1|один|one)\s*(корот|short).*?(1|один|one)\s*(корот|short).*?(3|три|three)\s*(корот|short)|(1)\s*(1)\s*(3)' {
            $title = if ($isEn){'Phoenix 1-1-3: CMOS'}else{'Phoenix 1-1-3: CMOS'}
            $problem = if ($isEn){'Phoenix 1-1-3 often points to CMOS read/write error.'}else{'Phoenix 1-1-3 часто относится к ошибке чтения/записи CMOS.'}
            $actions = $cmosActions; $matched = $true; break
        }
        '(1|один|one)\s*(корот|short).*?(3|три|three)\s*(корот|short)|(группа|group).*?1.*?3' {
            $title = if ($isEn){'Phoenix: RAM error (1-3-x group)'}else{'Phoenix: ошибка RAM (группа 1-3-x)'}
            $problem = if ($isEn){'Phoenix codes from the 1-3-x group often point to DRAM or first memory area errors.'}else{'Phoenix-код из группы 1-3-x часто относится к ошибкам DRAM/первой области памяти.'}
            $actions = $ramActions; $matched = $true; break
        }
        '(3|три|three)\s*(корот|short).*?(3|три|three)\s*(корот|short).*?(4|четыре|four)\s*(корот|short)' {
            $title = if ($isEn){'Phoenix 3-3-4: video'}else{'Phoenix 3-3-4: видео'}
            $problem = if ($isEn){'Phoenix 3-3-4 often relates to video memory or the video subsystem.'}else{'Phoenix 3-3-4 часто относится к видеопамяти/видеоподсистеме.'}
            $actions = $videoActions; $matched = $true; break
        }
        '^(2|два|two)\s*(корот|short)' {
            $title = if ($isEn){'RAM / parity / POST warning'}else{'Проблема RAM / parity / POST warning'}
            $problem = if ($isEn){'On AMI often a parity/RAM error. On some OEM PCs, two beeps may mean something else.'}else{'На AMI часто ошибка parity/RAM. На некоторых OEM-ПК два сигнала могут иметь другую трактовку.'}
            $actions = $ramActions; $matched = $true; break
        }
        '^(3|три|three)\s*(корот|short)' {
            $title = if ($isEn){'RAM problem'}else{'Проблема RAM'}
            $problem = if ($isEn){'On AMI, three short beeps often indicate base memory failure.'}else{'На AMI три коротких часто указывают на ошибку базовой памяти.'}
            $actions = $ramActions; $matched = $true; break
        }
        '^(4|четыре|four)\s*(корот|short)' {
            $title = if ($isEn){'System timer / board / RAM'}else{'System timer / плата / RAM'}
            $problem = if ($isEn){'On AMI, four short beeps often relate to the system timer. Check RAM, CMOS, and motherboard.'}else{'На AMI четыре коротких часто относятся к системному таймеру. Проверьте RAM, CMOS и материнскую плату.'}
            $actions = @($ramActions + $cmosActions); $matched = $true; break
        }
        '^(5|пять|five)\s*(корот|short)' {
            if ($vendorKey -eq 'DELL') {
                $title = if ($isEn){'Dell: CMOS / RTC battery'}else{'Dell: CMOS / батарейка RTC'}
                $problem = if ($isEn){'On many Dell PCs, five beeps often relate to CMOS battery/RTC.'}else{'На многих Dell пять сигналов часто связаны с CMOS-батарейкой/RTC.'}
                $actions = $cmosActions
            } else {
                $title = if ($isEn){'CPU error or CMOS/OEM code'}else{'Ошибка CPU или CMOS/OEM-код'}
                $problem = if ($isEn){'On AMI, five short beeps often indicate a processor error.'}else{'На AMI пять коротких часто указывают на ошибку процессора.'}
                $actions = $cpuActions
            }
            $matched = $true; break
        }
        '^(6|шесть|six)\s*(корот|short)' {
            $title = if ($isEn){'Keyboard controller / Gate A20'}else{'Keyboard controller / Gate A20'}
            $problem = if ($isEn){'On AMI, six short beeps often relate to the keyboard controller/Gate A20.'}else{'На AMI шесть коротких часто относятся к контроллеру клавиатуры/Gate A20.'}
            $actions = if ($isEn){@('1. Disconnect USB devices except keyboard/mouse.','2. Try another keyboard and USB port.','3. Reset CMOS.','4. If code remains, suspect motherboard.')}else{@('1. Отключите USB-устройства кроме клавиатуры/мыши.','2. Попробуйте другую клавиатуру.','3. Сбросьте CMOS.','4. Если код остаётся — подозревать материнскую плату.')}
            $matched = $true; break
        }
        '^(7|семь|seven)\s*(корот|short)' {
            $title = if ($isEn){'CPU / processor exception'}else{'Ошибка CPU / исключение процессора'}
            $problem = if ($isEn){'On AMI, seven short beeps often relate to a processor exception.'}else{'На AMI семь коротких часто связаны с исключением процессора.'}
            $actions = $cpuActions; $matched = $true; break
        }
        '^(9|девять|nine)\s*(корот|short)' {
            $title = if ($isEn){'BIOS ROM checksum error'}else{'Ошибка контрольной суммы BIOS ROM'}
            $problem = if ($isEn){'The code often points to BIOS ROM/checksum error or corrupted firmware.'}else{'Код часто указывает на ошибку BIOS ROM/checksum или повреждённую прошивку.'}
            $actions = if ($isEn){@('1. Reset CMOS.','2. If board supports BIOS Flashback/Recovery, reflash BIOS.','3. Check power stability.','4. If recovery fails, suspect BIOS chip or motherboard.')}else{@('1. Сбросьте CMOS.','2. Если плата поддерживает BIOS Flashback/Recovery — перепрошейте BIOS.','3. Проверьте стабильность питания.','4. Если не помогает — подозревать микросхему BIOS или материнскую плату.')}
            $matched = $true; break
        }
        '^(10|десять|ten)\s*(корот|short)' {
            $title = if ($isEn){'CMOS / shutdown register'}else{'CMOS / shutdown register'}
            $problem = if ($isEn){'The code is often related to CMOS/RTC or a motherboard error.'}else{'Код часто связан с CMOS/RTC или ошибкой материнской платы.'}
            $actions = $cmosActions; $matched = $true; break
        }
        '^(11|одиннадцать|eleven)\s*(корот|short)' {
            $title = if ($isEn){'Cache memory / CPU / motherboard'}else{'Кэш-память / CPU / материнская плата'}
            $problem = if ($isEn){'The code is often related to CPU cache or the motherboard.'}else{'Код часто связан с кэшем CPU или материнской платой.'}
            $actions = $cpuActions; $matched = $true; break
        }
        'непрерыв|continuous|beep.*cont|cont.*beep' {
            $title = if ($isEn){'Continuous beep: power / overheating / critical failure'}else{'Непрерывный сигнал: питание / перегрев / критическая ошибка'}
            $problem = if ($isEn){'A continuous beep often indicates power problems, overheating, or a critical hardware error.'}else{'Непрерывный сигнал часто указывает на проблемы с питанием, перегрев или критическую аппаратную ошибку.'}
            $actions = if ($isEn){@('1. Check PSU and all connectors (24-pin + 8-pin CPU).','2. Check CPU cooler, clean dust, reapply thermal paste.','3. Check RAM and GPU seating.','4. Test with minimum hardware configuration.')}else{@('1. Проверьте блок питания и все разъёмы (24-pin + 8-pin CPU).','2. Проверьте кулер CPU, очистите от пыли, замените термопасту.','3. Проверьте правильность установки RAM и видеокарты.','4. Протестируйте в минимальной конфигурации.')}
            $matched = $true; break
        }
    }

    $lines = @()
    if ($isEn) {
        $lines += "BIOS/PC vendor: $vendorText"
        $lines += "Signal: $signalText"
        $lines += ''
        $lines += "Likely result: $title"
        $lines += "Problem: $problem"
        $lines += ''
        $lines += 'What to do:'
        $lines += $actions
        $lines += ''
        $lines += 'Important: POST beep codes are not a universal standard. ASUS/Dell/HP/Lenovo/Gigabyte/MSI may use different meanings for the same sequence. Final verification must be done in the manual for the exact board or PC.'
        if (-not $matched) { $lines += ''; $lines += 'This code was not found in the built-in cheat sheet. Check the vendor manual or provide the motherboard model and exact beep sequence.' }
    } else {
        $lines += "Производитель BIOS/ПК: $vendorText"
        $lines += "Сигнал: $signalText"
        $lines += ''
        $lines += "Вероятный вывод: $title"
        $lines += "Проблема: $problem"
        $lines += ''
        $lines += 'Что сделать:'
        $lines += $actions
        $lines += ''
        $lines += 'Важно: POST-сигналы не являются универсальным стандартом. У ASUS/Dell/HP/Lenovo/Gigabyte/MSI одна и та же последовательность может отличаться по смыслу. Окончательная проверка — manual конкретной платы или ПК.'
        if (-not $matched) { $lines += ''; $lines += 'Этот код не найден во встроенной шпаргалке. Проверьте manual производителя или пришлите модель платы и точную последовательность сигналов.' }
    }
    return ($lines -join "`r`n")
}

function Invoke-BiosBeepBarUpdate {
    if (-not $script:_bbd_barPanel -or $script:_bbd_barPanel.IsDisposed) { return }
    $script:_bbd_barPanel.Controls.Clear()
    $xPos = 6; $firstAdded = $true
    $parts = [System.Collections.ArrayList]::new()
    for ($gi = 0; $gi -lt 3; $gi++) {
        $cnt = $script:_bbd_cnt[$gi]; $typ = $script:_bbd_typ[$gi]
        if ($cnt -le 0 -or -not $typ) { continue }
        $kindIdx = if ($typ -eq 'long') {1} else {2}
        $part = Format-BiosBeepPart -KindIndex $kindIdx -Count $cnt
        if ($part) { [void]$parts.Add($part) }
        if (-not $firstAdded -and $xPos -lt 620) {
            $pL = New-Object System.Windows.Forms.Label
            $pL.Text = '+'; $pL.Size = New-Object System.Drawing.Size(14,34)
            $pL.Location = New-Object System.Drawing.Point($xPos,0)
            $pL.ForeColor = [System.Drawing.Color]::FromArgb(100,100,120)
            $pL.TextAlign = 'MiddleCenter'
            $script:_bbd_barPanel.Controls.Add($pL); $xPos += 16
        }
        $firstAdded = $false
        for ($ci = 0; $ci -lt $cnt; $ci++) {
            if ($xPos -gt 628) { break }
            $w = if ($typ -eq 'long'){30} elseif ($typ -eq 'short'){10} else {52}
            $p = New-Object System.Windows.Forms.Panel
            $p.Size = New-Object System.Drawing.Size($w,18)
            $p.Location = New-Object System.Drawing.Point($xPos,8)
            $p.BackColor = if ($typ -eq 'long'){[System.Drawing.Color]::FromArgb(24,95,165)}
                           elseif ($typ -eq 'short'){[System.Drawing.Color]::FromArgb(186,117,23)}
                           else {[System.Drawing.Color]::FromArgb(99,153,34)}
            $script:_bbd_barPanel.Controls.Add($p); $xPos += $w + 4
        }
    }
    $script:_bbd_sigLbl.Text = if ($parts.Count -gt 0){$parts -join ' + '}else{''}
}

function Show-BiosBeepDialog {
    Write-Log (S 'LogBiosBeep') -Level Step
    $detectedRaw = ''
    try { $detectedRaw = [string](Get-CimInstance Win32_BIOS -ErrorAction Stop).Manufacturer }
    catch { try { $detectedRaw = [string](Get-WmiObject Win32_BIOS -ErrorAction Stop).Manufacturer } catch {} }

    $script:_bbd_cnt     = New-Object int[] 3
    $script:_bbd_typ     = New-Object string[] 3
    $script:_bbd_cnt[0]=0; $script:_bbd_cnt[1]=0; $script:_bbd_cnt[2]=0
    $script:_bbd_typ[0]=''; $script:_bbd_typ[1]=''; $script:_bbd_typ[2]=''
    $script:_bbd_barPanel = $null; $script:_bbd_sigLbl = $null; $script:_bbd_resultBox = $null
    $script:_bbd_cntLbls = New-Object 'System.Collections.ArrayList'
    $script:_bbd_segBtns = New-Object 'System.Collections.ArrayList'

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgBiosTitle'
    $dlg.Size = New-Object System.Drawing.Size(680,620)
    $dlg.MinimumSize = New-Object System.Drawing.Size(640,580)
    $dlg.StartPosition = 'CenterParent'; $dlg.Font = $form.Font

    # Производитель — DropDown (можно вводить вручную, как в оригинале)
    $lbl1 = New-Object System.Windows.Forms.Label
    $lbl1.Text = S 'DlgBiosMfr'
    $lbl1.Location = New-Object System.Drawing.Point(12,12)
    $lbl1.Size = New-Object System.Drawing.Size(200,20); $dlg.Controls.Add($lbl1)

    $mfrBox = New-Object System.Windows.Forms.ComboBox
    $mfrBox.Location = New-Object System.Drawing.Point(12,32)
    $mfrBox.Size = New-Object System.Drawing.Size(644,24)
    $mfrBox.DropDownStyle = 'DropDown'  # DropDown = можно вводить вручную
    $vendors = @()
    if ($detectedRaw) { $vendors += "$(S 'DlgBiosDetected') $detectedRaw" }
    $vendorOther = if ($script:Lang -eq 'RU') {'Другой / неизвестно'} else {'Other / unknown'}
    $vendors += @('AMI / American Megatrends / ASUS / ASRock / Gigabyte / MSI','Award BIOS','Phoenix BIOS','Dell','HP / Compaq','Lenovo / IBM',$vendorOther)
    $vendors | ForEach-Object { [void]$mfrBox.Items.Add($_) }
    $mfrBox.SelectedIndex = 0; $dlg.Controls.Add($mfrBox)

    $sep0 = New-Object System.Windows.Forms.Label
    $sep0.BorderStyle = 'Fixed3D'; $sep0.Location = New-Object System.Drawing.Point(12,68)
    $sep0.Size = New-Object System.Drawing.Size(644,2); $dlg.Controls.Add($sep0)

    $typeKeys = @('long','short','cont')
    $minusClick = {
        $gi = [int]$this.Tag
        if ($script:_bbd_cnt[$gi] -gt 0) {
            $script:_bbd_cnt[$gi]--
            $script:_bbd_cntLbls[$gi].Text = $script:_bbd_cnt[$gi].ToString()
            Invoke-BiosBeepBarUpdate
        }
    }
    $plusClick = {
        $gi = [int]$this.Tag
        if ($script:_bbd_cnt[$gi] -lt 11) {
            $script:_bbd_cnt[$gi]++
            $script:_bbd_cntLbls[$gi].Text = $script:_bbd_cnt[$gi].ToString()
            Invoke-BiosBeepBarUpdate
        }
    }
    $segClick = {
        $parts = ($this.Tag -as [string]) -split '\|'
        $gi = [int]$parts[0]; $ti = [int]$parts[1]
        $script:_bbd_typ[$gi] = $typeKeys[$ti]
        for ($k = 0; $k -lt 3; $k++) {
            if ($k -eq $ti) {
                $script:_bbd_segBtns[$gi][$k].BackColor = [System.Drawing.Color]::FromArgb(24,95,165)
                $script:_bbd_segBtns[$gi][$k].ForeColor = [System.Drawing.Color]::FromArgb(230,241,251)
            } else {
                $script:_bbd_segBtns[$gi][$k].BackColor = [System.Drawing.SystemColors]::Control
                $script:_bbd_segBtns[$gi][$k].ForeColor = [System.Drawing.SystemColors]::ControlText
            }
        }
        Invoke-BiosBeepBarUpdate
    }

    for ($gi = 0; $gi -lt 3; $gi++) {
        $y = 80 + $gi * 46
        $lblT = if ($script:Lang -eq 'RU'){@('Длинный','Короткий','Непр.')}else{@('Long','Short','Cont.')}
        $lN = New-Object System.Windows.Forms.Label
        $lN.Text = ($gi+1).ToString()
        $lN.Location = New-Object System.Drawing.Point(12,($y+4))
        $lN.Size = New-Object System.Drawing.Size(20,22)
        $lN.Font = New-Object System.Drawing.Font($form.Font.FontFamily,9,[System.Drawing.FontStyle]::Bold)
        $dlg.Controls.Add($lN)
        $bM = New-Object System.Windows.Forms.Button
        $bM.Text = '-'; $bM.Tag = $gi
        $bM.Location = New-Object System.Drawing.Point(36,$y)
        $bM.Size = New-Object System.Drawing.Size(28,28); $bM.FlatStyle = 'Flat'
        $bM.Add_Click($minusClick); $dlg.Controls.Add($bM)
        $cL = New-Object System.Windows.Forms.Label
        $cL.Text = '0'
        $cL.Location = New-Object System.Drawing.Point(68,($y+4))
        $cL.Size = New-Object System.Drawing.Size(26,22); $cL.TextAlign = 'MiddleCenter'
        $cL.Font = New-Object System.Drawing.Font('Consolas',10,[System.Drawing.FontStyle]::Bold)
        $dlg.Controls.Add($cL); [void]$script:_bbd_cntLbls.Add($cL)
        $bP = New-Object System.Windows.Forms.Button
        $bP.Text = '+'; $bP.Tag = $gi
        $bP.Location = New-Object System.Drawing.Point(98,$y)
        $bP.Size = New-Object System.Drawing.Size(28,28); $bP.FlatStyle = 'Flat'
        $bP.Add_Click($plusClick); $dlg.Controls.Add($bP)
        $rowB = New-Object 'System.Collections.ArrayList'
        $xS = 136
        for ($ti = 0; $ti -lt 3; $ti++) {
            $sb = New-Object System.Windows.Forms.Button
            $sb.Text = $lblT[$ti]; $sb.Tag = "$gi|$ti"
            $sb.Location = New-Object System.Drawing.Point($xS,$y)
            $sb.Size = New-Object System.Drawing.Size(82,28); $sb.FlatStyle = 'Flat'
            $sb.Add_Click($segClick); $dlg.Controls.Add($sb)
            [void]$rowB.Add($sb); $xS += 84
        }
        [void]$script:_bbd_segBtns.Add($rowB)
    }

    $sep1 = New-Object System.Windows.Forms.Label
    $sep1.BorderStyle = 'Fixed3D'; $sep1.Location = New-Object System.Drawing.Point(12,222)
    $sep1.Size = New-Object System.Drawing.Size(644,2); $dlg.Controls.Add($sep1)

    $script:_bbd_barPanel = New-Object System.Windows.Forms.Panel
    $script:_bbd_barPanel.Location = New-Object System.Drawing.Point(12,230)
    $script:_bbd_barPanel.Size = New-Object System.Drawing.Size(644,34)
    $script:_bbd_barPanel.BackColor = [System.Drawing.Color]::FromArgb(22,22,35)
    $dlg.Controls.Add($script:_bbd_barPanel)

    $script:_bbd_sigLbl = New-Object System.Windows.Forms.Label
    $script:_bbd_sigLbl.Text = ''
    $script:_bbd_sigLbl.Location = New-Object System.Drawing.Point(12,268)
    $script:_bbd_sigLbl.Size = New-Object System.Drawing.Size(644,20)
    $script:_bbd_sigLbl.ForeColor = [System.Drawing.Color]::White
    $script:_bbd_sigLbl.Font = New-Object System.Drawing.Font('Consolas',9)
    $dlg.Controls.Add($script:_bbd_sigLbl)

    $sep2 = New-Object System.Windows.Forms.Label
    $sep2.BorderStyle = 'Fixed3D'; $sep2.Location = New-Object System.Drawing.Point(12,294)
    $sep2.Size = New-Object System.Drawing.Size(644,2); $dlg.Controls.Add($sep2)

    $script:_bbd_resultBox = New-Object System.Windows.Forms.RichTextBox
    $script:_bbd_resultBox.Location = New-Object System.Drawing.Point(12,300)
    $script:_bbd_resultBox.Size = New-Object System.Drawing.Size(644,188)
    $script:_bbd_resultBox.ReadOnly = $true
    $script:_bbd_resultBox.BackColor = [System.Drawing.Color]::FromArgb(18,18,28)
    $script:_bbd_resultBox.ForeColor = [System.Drawing.Color]::FromArgb(200,200,220)
    $script:_bbd_resultBox.Font = New-Object System.Drawing.Font('Consolas',9)
    $script:_bbd_resultBox.BorderStyle = 'FixedSingle'; $script:_bbd_resultBox.WordWrap = $true
    $script:_bbd_resultBox.Anchor = 'Top,Bottom,Left,Right'
    $dlg.Controls.Add($script:_bbd_resultBox)

    # Дисклеймер
    $disclaimerLbl = New-Object System.Windows.Forms.Label
    $disclaimerLbl.Text = if ($script:Lang -eq 'RU') {'POST-сигналы не являются универсальным стандартом. Окончательная проверка — manual конкретной материнской платы или ПК.'} else {'POST beep codes are not universal. Final verification must be done in the manual for the exact motherboard or PC.'}
    $disclaimerLbl.Location = New-Object System.Drawing.Point(12,494)
    $disclaimerLbl.Size = New-Object System.Drawing.Size(644,32)
    $disclaimerLbl.ForeColor = [System.Drawing.Color]::FromArgb(100,100,120)
    $disclaimerLbl.Font = New-Object System.Drawing.Font($form.Font.FontFamily,8)
    $dlg.Controls.Add($disclaimerLbl)

    # Кнопки
    $btnShow = New-Object System.Windows.Forms.Button
    $btnShow.Text = S 'DlgBiosDiagnose'
    $btnShow.Location = New-Object System.Drawing.Point(12,530)
    $btnShow.Size = New-Object System.Drawing.Size(210,32)
    $btnShow.Anchor = 'Bottom,Left'
    $btnShow.BackColor = [System.Drawing.Color]::FromArgb(40,100,60)
    $btnShow.ForeColor = [System.Drawing.Color]::White
    $btnShow.FlatStyle = 'Flat'; $btnShow.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($btnShow)

    $btnCopy = New-Object System.Windows.Forms.Button
    $btnCopy.Text = if ($script:Lang -eq 'RU') {'Копировать'} else {'Copy'}
    $btnCopy.Location = New-Object System.Drawing.Point(228,530)
    $btnCopy.Size = New-Object System.Drawing.Size(130,32)
    $btnCopy.Anchor = 'Bottom,Left'
    $btnCopy.FlatStyle = 'Flat'
    $dlg.Controls.Add($btnCopy)

    $btnClear = New-Object System.Windows.Forms.Button
    $btnClear.Text = if ($script:Lang -eq 'RU') {'Очистить'} else {'Clear'}
    $btnClear.Location = New-Object System.Drawing.Point(364,530)
    $btnClear.Size = New-Object System.Drawing.Size(130,32)
    $btnClear.Anchor = 'Bottom,Left'
    $btnClear.FlatStyle = 'Flat'
    $dlg.Controls.Add($btnClear)

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgBiosClose'
    $btnClose.Location = New-Object System.Drawing.Point(500,530)
    $btnClose.Size = New-Object System.Drawing.Size(156,32)
    $btnClose.Anchor = 'Bottom,Right'
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose); $dlg.CancelButton = $btnClose

    $btnShow.Add_Click({
        $sig = $script:_bbd_sigLbl.Text.Trim()
        $vendor = [string]$mfrBox.Text
        if (-not $sig) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg,
                $(if ($script:Lang -eq 'RU'){'Выберите хотя бы один блок сигнала.'}else{'Select at least one beep block.'}),
                (S 'DlgBiosTitle'), [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            return
        }
        $diagText = Get-BiosBeepDiagnosisText -Vendor $vendor -Signal $sig
        $script:_bbd_resultBox.Clear()
        # Раскрашиваем вывод
        foreach ($line in $diagText -split "`r`n") {
            $script:_bbd_resultBox.SelectionStart = $script:_bbd_resultBox.TextLength
            $script:_bbd_resultBox.SelectionLength = 0
            $col = if ($line -match '^Вероятный вывод:|^Likely result:')      { [System.Drawing.Color]::FromArgb(240,200,100) }
                   elseif ($line -match '^Проблема:|^Problem:')                { [System.Drawing.Color]::FromArgb(220,140,140) }
                   elseif ($line -match '^Что сделать:|^What to do:')          { [System.Drawing.Color]::FromArgb(120,230,120) }
                   elseif ($line -match '^\d+\.')                              { [System.Drawing.Color]::FromArgb(180,230,180) }
                   elseif ($line -match '^Важно:|^Important:')                 { [System.Drawing.Color]::FromArgb(100,100,120) }
                   else { [System.Drawing.Color]::FromArgb(200,200,220) }
            $isBold = $line -match '^Вероятный вывод:|^Likely result:|^Что сделать:|^What to do:'
            $script:_bbd_resultBox.SelectionFont = if ($isBold) { New-Object System.Drawing.Font($script:_bbd_resultBox.Font,[System.Drawing.FontStyle]::Bold) } else { $script:_bbd_resultBox.Font }
            $script:_bbd_resultBox.SelectionColor = $col
            $script:_bbd_resultBox.AppendText("$line`n")
        }
        Write-Log "BIOS: $vendor | $sig" -Level OK
    })

    $btnCopy.Add_Click({
        if ($script:_bbd_resultBox.Text.Trim()) {
            [System.Windows.Forms.Clipboard]::SetText($script:_bbd_resultBox.Text)
            Write-Log $(if ($script:Lang -eq 'RU'){'Результат скопирован в буфер.'}else{'Result copied to clipboard.'}) -Level OK
        }
    })

    $btnClear.Add_Click({
        for ($gi = 0; $gi -lt 3; $gi++) {
            $script:_bbd_cnt[$gi] = 0
            $script:_bbd_typ[$gi] = ''
            $script:_bbd_cntLbls[$gi].Text = '0'
            for ($k = 0; $k -lt 3; $k++) {
                $script:_bbd_segBtns[$gi][$k].BackColor = [System.Drawing.SystemColors]::Control
                $script:_bbd_segBtns[$gi][$k].ForeColor = [System.Drawing.SystemColors]::ControlText
            }
        }
        $script:_bbd_resultBox.Clear()
        $script:_bbd_sigLbl.Text = ''
        $script:_bbd_barPanel.Controls.Clear()
    })

    [void]$dlg.ShowDialog($form)
}


# ---------- Laptop Keys Cheat Sheet ----------

$script:LaptopKeysDB = [ordered]@{

    'Dell' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Вход в BIOS Setup'; EN = 'Enter BIOS Setup' }
        @{ K = 'F9  [in BIOS Setup]';        RU = 'Загрузить настройки по умолчанию (Load Defaults) — работает внутри BIOS Setup'; EN = 'Load Setup Defaults — works inside BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [at POST]';             RU = 'Загрузочное меню (разовый выбор устройства)'; EN = 'One-time Boot Menu (device selection)' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'F12 → Diagnostics';          RU = 'Dell ePSA / SupportAssist — предзагрузочная диагностика железа'; EN = 'Dell ePSA / SupportAssist pre-boot hardware diagnostics' }
        @{ K = 'Esc  [in Diagnostics]';      RU = 'Переход к расширенным тестам (Advanced Tests) во время диагностики SupportAssist'; EN = 'Switch to Advanced Tests during SupportAssist diagnostics' }
        @{ K = 'D + Power  [hold]';          RU = 'LCD Built-in Self-Test (BIST) — проверка матрицы без ОС'; EN = 'LCD Built-in Self-Test (BIST) — tests display without OS' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F12 → OS Recovery';          RU = 'Dell SupportAssist OS Recovery — восстановление системы'; EN = 'Dell SupportAssist OS Recovery — system restore' }
        @{ K = 'F12 → Repair Your Computer'; RU = 'Windows Recovery Environment (RE) — среда восстановления Windows (WinRE)'; EN = 'Windows Recovery Environment (RE) — WinRE repair environment' }
        @{ K = 'Ctrl+Esc + Power  [hold]';   RU = 'Аварийное восстановление прошивки при повреждённом BIOS. На моделях 2024–2026 — наиболее универсальная комбинация'; EN = 'Emergency BIOS firmware recovery (corrupted BIOS). On 2024–2026 models — the most universal recovery combination' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Fn + Power  [hold]';         RU = 'Latitude/XPS: сервисная комбинация EC на части моделей. Не является гарантированным обходом физически неисправной кнопки питания'; EN = 'Latitude/XPS: EC service combination on some models. Not a guaranteed bypass for a physically failed power button' }
        @{ K = 'Fn + Esc';                   RU = 'Latitude (новые модели 2022+): альтернативный вход в режим Recovery. Работает не на всех моделях'; EN = 'Latitude (new models 2022+): alternative entry into Recovery mode. Not available on all models' }
        @{ K = 'Alt + F10';                  RU = 'Часть Inspiron (старые/средние модели): прямой запуск заводского восстановления. На новых моделях не работает'; EN = 'Some Inspiron (older/mid models): direct factory recovery launch. Does not work on newer models' }
        @{ K = 'D + Power  [hold]';          RU = 'LCD BIST: проверка матрицы. Требует рабочий сигнал Power, поэтому не является полноценным обходом кнопки питания'; EN = 'LCD BIST: display panel test. Requires a working Power signal, so it is not a full power-button bypass' }
    )

    'HP' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'Esc  [repeatedly at POST]';  RU = 'HP Startup Menu — родительское меню, открывает доступ к F1–F12 (BIOS, Boot, Diag, Recovery)'; EN = 'HP Startup Menu — parent menu giving access to F1–F12 (BIOS, Boot, Diag, Recovery)' }
        @{ K = 'Esc → F10  [at POST]';       RU = 'HP BIOS Setup (через Startup Menu — наиболее надёжный способ)'; EN = 'HP BIOS Setup (via Startup Menu — most reliable method)' }
        @{ K = 'F10  [at POST]';             RU = 'Прямой вход в BIOS (часть моделей)'; EN = 'Direct BIOS access (some models)' }
        @{ K = 'F1  [at POST]';              RU = 'System Information — прямой вход (часть моделей)'; EN = 'System Information — direct access (some models)' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'Esc → F9  [at POST]';        RU = 'Boot Device Options (разовый выбор устройства) — через Startup Menu'; EN = 'Boot Device Options (one-time selection) — via Startup Menu' }
        @{ K = 'F9  [at POST]';              RU = 'Прямой Boot Menu (часть моделей)'; EN = 'Direct Boot Menu (some models)' }
        @{ K = 'F12  [at POST]';             RU = 'Boot Menu на части серий (особенно старые модели)'; EN = 'Boot Menu on some series (especially older models)' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'Esc → F2  [at POST]';        RU = 'HP PC Hardware Diagnostics UEFI (основная диагностика)'; EN = 'HP PC Hardware Diagnostics UEFI (primary diagnostics)' }
        @{ K = 'F2  [at POST]';              RU = 'Прямая диагностика HP (часть моделей)'; EN = 'Direct HP diagnostics (some models)' }
        @{ K = 'Esc → F1  [at POST]';        RU = 'Системная информация (System Information)'; EN = 'System Information screen' }
        @{ K = 'Esc → F3  [at POST]';        RU = 'Boot Diagnostics — ускоренная диагностика загрузки (часть моделей)'; EN = 'Boot Diagnostics — quick boot diagnostics (some models)' }
        @{ K = 'F12  [in Diagnostics]';      RU = 'Расширенные тесты (Extended / Advanced Tests) во время HP Hardware Diagnostics'; EN = 'Extended / Advanced Tests during HP Hardware Diagnostics' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Esc → F11  [at POST]';       RU = 'HP Recovery (раздел восстановления)'; EN = 'HP Recovery (recovery partition)' }
        @{ K = 'F11  [at POST]';             RU = 'Прямой HP Recovery (часть моделей)'; EN = 'Direct HP Recovery (some models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Win+B + Power  [hold Win+B]'; RU = 'HP BIOS Recovery — основная комбинация (2015+). Требует рабочую кнопку питания/EC и поддержку конкретной модели'; EN = 'HP BIOS Recovery — primary combination (2015+). Requires a working power button/EC signal and support by the exact model' }
        @{ K = 'Win+V + Power  [hold Win+V]'; RU = 'HP BIOS Recovery — альтернативная комбинация для части старых моделей'; EN = 'HP BIOS Recovery — alternative combination for some older models' }
        @{ K = 'Win+M + Power  [hold Win+M]'; RU = 'HP BIOS Recovery — ещё один вариант, работает на части серий'; EN = 'HP BIOS Recovery — another variant, works on some series' }
        @{ K = 'Esc + Power  [hold]';        RU = 'Вход в Startup Menu / Recovery на части моделей. Удерживать несколько секунд при включении'; EN = 'Startup Menu / Recovery entry on some models. Hold for several seconds at power-on' }
        @{ K = 'Power + Vol Up  [hold]';     RU = 'Альтернативный вход в Recovery на части Pavilion / Envy / Spectre с сенсорным экраном'; EN = 'Alternative Recovery entry on some Pavilion / Envy / Spectre touchscreen models' }
    )

    'Lenovo ThinkPad' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F1  [at POST]';              RU = 'Прямой вход в BIOS Setup (большинство моделей)'; EN = 'Direct BIOS Setup entry (most models)' }
        @{ K = 'Enter [hold at POST] → F1';  RU = 'BIOS Setup: прервать POST нажатием Enter, затем F1 — надёжный способ'; EN = 'BIOS Setup: interrupt POST with Enter, then press F1 — reliable method' }
        @{ K = 'F2  [at POST]';              RU = 'Альтернативный вход в BIOS (часть новых моделей, особенно с Windows 11)'; EN = 'Alternative BIOS entry (some newer models, especially with Windows 11)' }
        @{ K = 'F3  [in BIOS Setup]';        RU = 'Системная информация (System Information) — работает внутри BIOS Setup'; EN = 'System Information — works inside BIOS Setup' }
        @{ K = 'F9  [in BIOS Setup]';        RU = 'Загрузить настройки по умолчанию (Load Default Settings) — работает внутри BIOS Setup'; EN = 'Load Default Settings — works inside BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [at POST]';             RU = 'Boot Menu (One Time Boot)'; EN = 'Boot Menu (One Time Boot)' }
        @{ K = 'Enter [hold at POST] → F12'; RU = 'Boot Menu через прерывание POST — надёжный способ'; EN = 'Boot Menu via POST interrupt — reliable method' }
        @{ K = 'F9  [at POST]';              RU = 'Boot Manager — расширенное меню загрузки (новые модели)'; EN = 'Boot Manager — extended boot menu (newer models)' }
        @{ K = 'F8  [at POST]';              RU = 'Temporary Boot Menu (часть старых моделей)'; EN = 'Temporary Boot Menu (some older models)' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'Enter → F12 → Lenovo Diag'; RU = 'Lenovo PC Diagnostics — полный тест железа без ОС'; EN = 'Lenovo PC Diagnostics — full hardware test without OS' }
        @{ K = 'F10  [at POST]';             RU = 'Прямой запуск Lenovo Diagnostics (часть моделей)'; EN = 'Direct Lenovo Diagnostics launch (some models)' }
        @{ K = 'Novo Button → System Diag'; RU = 'Диагностика через меню Novo Button → System Diagnostics'; EN = 'Diagnostics via Novo Button menu → System Diagnostics' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Novo Button  [hold 3–5 sec]'; RU = 'Novo Button Menu: BIOS Setup, Boot Menu, Recovery, Diagnostics — кнопка-отверстие рядом с портом питания. Наиболее удобный способ на современных ThinkPad'; EN = 'Novo Button Menu: BIOS Setup, Boot Menu, Recovery, Diagnostics — pinhole near power port. Most convenient method on modern ThinkPad' }
        @{ K = 'Enter → F11';                RU = 'Lenovo Rescue and Recovery / OneKey Recovery'; EN = 'Lenovo Rescue and Recovery / OneKey Recovery' }
        @{ K = 'F11  [at POST]';             RU = 'Прямой запуск Recovery (часть моделей)'; EN = 'Direct Recovery launch (some models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Novo Button  [pinhole]';     RU = 'Удержать 3–5 сек — открывает меню даже при недоступном загрузчике. Может включить ноутбук без основной кнопки питания на поддерживаемых моделях'; EN = 'Hold 3–5 sec — opens menu even when bootloader is unavailable. May power on laptop without the main power button on supported models' }
        @{ K = 'Enter [hold] + Power';       RU = 'Альтернатива на моделях без Novo Button или когда Novo не реагирует'; EN = 'Alternative on models without Novo Button or when Novo does not respond' }
        @{ K = 'Fn + Power  [hold]';         RU = 'Сервисная комбинация EC на части серий (T/L/X). Работает не на всех моделях'; EN = 'EC service combination on some series (T/L/X). Does not work on all models' }
        @{ K = 'BIOS: Wake on Keyboard';     RU = 'Включить в BIOS — ноутбук будет запускаться от любой клавиши внешней клавиатуры'; EN = 'Enable in BIOS — laptop will power on from any external keyboard key' }
    )

    'Lenovo IdeaPad' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  или Fn+F2  [at POST]';   RU = 'Вход в BIOS Setup (основной способ). Fn+F2 рекомендуется — Fn часто активна по умолчанию'; EN = 'Enter BIOS Setup (primary method). Fn+F2 recommended — Fn lock is often on by default' }
        @{ K = 'Novo Button → BIOS Setup';   RU = 'Вход в BIOS через Novo Button Menu — наиболее надёжный способ'; EN = 'Enter BIOS via Novo Button Menu — most reliable method' }
        @{ K = 'F9  [in BIOS Setup]';        RU = 'Загрузить настройки по умолчанию (Load Default Settings) — работает внутри BIOS Setup'; EN = 'Load Default Settings — works inside BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  или Fn+F12  [at POST]'; RU = 'Boot Menu (разовый выбор устройства)'; EN = 'Boot Menu (one-time device selection)' }
        @{ K = 'Novo Button → Boot Menu';    RU = 'Boot Menu через Novo Button Menu'; EN = 'Boot Menu via Novo Button Menu' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'Novo Button → System Diag'; RU = 'Lenovo PC Diagnostics (полный тест железа) через Novo Button → System Diagnostics'; EN = 'Lenovo PC Diagnostics (full hardware test) via Novo Button → System Diagnostics' }
        @{ K = 'F10  или Fn+F10  [at POST]'; RU = 'Прямой запуск диагностики (часть моделей)'; EN = 'Direct diagnostics launch (some models)' }
        @{ K = 'Enter [hold] → F10';         RU = 'Альтернативный запуск диагностики через прерывание POST'; EN = 'Alternative diagnostics launch via POST interrupt' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Novo Button  [hold 3–5 sec]'; RU = 'Novo Button Menu: BIOS Setup, Boot Menu, System Recovery, Diagnostics — кнопка-отверстие рядом с портом питания. На бюджетных моделях 2024–2026 физическая кнопка может отсутствовать'; EN = 'Novo Button Menu: BIOS Setup, Boot Menu, System Recovery, Diagnostics — pinhole near power port. On budget 2024–2026 models the physical button may be absent' }
        @{ K = 'Novo Button → System Recovery'; RU = 'Восстановление системы через Novo Button → System Recovery'; EN = 'System recovery via Novo Button → System Recovery' }
        @{ K = 'F11  или Fn+F11  [at POST]'; RU = 'Lenovo OneKey Recovery / Rescue and Recovery — прямой запуск (часть моделей)'; EN = 'Lenovo OneKey Recovery / Rescue and Recovery — direct launch (some models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Novo Button  [pinhole]';     RU = 'Удержать 3–5 сек — открывает сервисное меню даже при недоступном загрузчике. Может включить ноутбук без основной кнопки питания на поддерживаемых моделях'; EN = 'Hold 3–5 sec — opens service menu even when bootloader is unavailable. May power on laptop without the main power button on supported models' }
        @{ K = 'Fn + Power  [hold]';         RU = 'Сервисная комбинация EC на части моделей. EC на IdeaPad менее стабилен, чем на ThinkPad — работает не всегда'; EN = 'EC service combination on some models. IdeaPad EC is less stable than ThinkPad — does not always work' }
        @{ K = 'Power + Vol Up  [hold]';     RU = 'Альтернативный Recovery на части IdeaPad с сенсорным экраном и трансформерах (Flex / Duet)'; EN = 'Alternative Recovery on some touchscreen IdeaPad and convertibles (Flex / Duet)' }
    )

    'ASUS' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Вход в ASUS BIOS Setup (UEFI) — основной способ на большинстве моделей'; EN = 'Enter ASUS BIOS Setup (UEFI) — primary method on most models' }
        @{ K = 'Del  [at POST]';             RU = 'Вход в ASUS BIOS — чаще встречается на игровых сериях (ROG, TUF)'; EN = 'Enter ASUS BIOS — more common on gaming series (ROG, TUF)' }
        @{ K = 'Esc  [at POST]';             RU = 'ASUS Startup Menu — родительское меню с доступом к BIOS, Boot, Recovery, Diagnostics'; EN = 'ASUS Startup Menu — parent menu with access to BIOS, Boot, Recovery, Diagnostics' }
        @{ K = 'F7  [in BIOS Setup]';        RU = 'Load Optimized Defaults — загрузить оптимальные настройки по умолчанию'; EN = 'Load Optimized Defaults — inside BIOS Setup' }
        @{ K = 'F8  [in BIOS Setup]';        RU = 'Включить / отключить Secure Boot — работает внутри BIOS Setup'; EN = 'Enable / Disable Secure Boot — works inside BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F8  [at POST]';              RU = 'Boot Device Selection (One Time Boot Menu)'; EN = 'Boot Device Selection (One Time Boot Menu)' }
        @{ K = 'Esc → F8  [at POST]';        RU = 'Boot Menu через Startup Menu — наиболее надёжный способ'; EN = 'Boot Menu via Startup Menu — most reliable method' }
        @{ K = 'F12  [at POST]';             RU = 'Прямой Boot Menu (часть новых моделей 2023–2026)'; EN = 'Direct Boot Menu (some newer models 2023–2026)' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'F9  [at POST]';              RU = 'ASUS PC Hardware Diagnostics (на поддерживаемых моделях)'; EN = 'ASUS PC Hardware Diagnostics (on supported models)' }
        @{ K = 'Esc → F9  [at POST]';        RU = 'Diagnostics через Startup Menu'; EN = 'Diagnostics via Startup Menu' }
        @{ K = 'F5  или Fn+F5  [at POST]';   RU = 'Запуск тестов на части серий'; EN = 'Launch tests on some series' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F9  [at POST]';              RU = 'ASUS System Recovery (из скрытого раздела)'; EN = 'ASUS System Recovery (from hidden partition)' }
        @{ K = 'Esc → F9  [at POST]';        RU = 'Recovery через Startup Menu'; EN = 'Recovery via Startup Menu' }
        @{ K = 'F11  [at POST]';             RU = 'Прямой запуск Recovery (часть старых моделей)'; EN = 'Direct Recovery launch (some older models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Ctrl+Home + Power  [hold]';  RU = 'ASUS CrashFree BIOS Recovery — удержать Ctrl+Home, затем нажать Power. Нужна USB-флешка с переименованным файлом BIOS'; EN = 'ASUS CrashFree BIOS Recovery — hold Ctrl+Home then press Power. Requires USB drive with renamed BIOS file' }
        @{ K = 'Ctrl+Shift+F2 + Power';      RU = 'Альтернативная комбинация BIOS Recovery (часть моделей)'; EN = 'Alternative BIOS Recovery combination (some models)' }
        @{ K = 'Win+B + Power  [hold Win+B]'; RU = 'BIOS Recovery — работает на части новых моделей (2022+)'; EN = 'BIOS Recovery — works on some newer models (2022+)' }
        @{ K = 'Power + Vol Up  [hold]';     RU = 'Альтернативный Recovery на моделях с сенсорным экраном'; EN = 'Alternative Recovery on touchscreen models' }
    )

    'Acer' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Вход в BIOS Setup — основной способ (Aspire, Swift, Nitro, TravelMate, ConceptD)'; EN = 'Enter BIOS Setup — primary method (Aspire, Swift, Nitro, TravelMate, ConceptD)' }
        @{ K = 'Del  [at POST]';             RU = 'Вход в BIOS — в основном игровые серии (Predator, Nitro) и часть других моделей'; EN = 'Enter BIOS — mainly gaming series (Predator, Nitro) and some other models' }
        @{ K = 'F9  [in BIOS Setup]';        RU = 'Load Default Settings — сброс настроек по умолчанию (InsydeH2O BIOS, стандарт для всех Acer)'; EN = 'Load Default Settings — reset to defaults (InsydeH2O BIOS, standard on all Acer)' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [at POST]';             RU = 'Acer Boot Menu (разовый выбор устройства)'; EN = 'Acer Boot Menu (one-time device selection)' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = '—';                          RU = 'Большинство Acer не имеют предзагрузочной диагностики железа. Используйте Acer Care Center в Windows для проверки системы'; EN = 'Most Acer models have no pre-boot hardware diagnostics. Use Acer Care Center in Windows for system checks' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Alt+F10  [at POST]';         RU = 'Acer Recovery Management — восстановление из скрытого раздела. Работает только если раздел не удалён'; EN = 'Acer Recovery Management — restore from hidden partition. Works only if the partition is intact' }
        @{ K = 'Fn+Alt+F10  [at POST]';      RU = 'Acer Recovery при активной Fn-блокировке'; EN = 'Acer Recovery when Fn lock is active' }
        @{ K = 'F12 → Acer eRecovery';       RU = 'Часть старых Aspire (до ~2018): Recovery через Boot Menu'; EN = 'Some older Aspire (pre ~2018): Recovery via Boot Menu' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Power  [hold 10–15 sec]';    RU = 'Принудительное выключение зависшего ноутбука'; EN = 'Force shutdown a frozen laptop' }
        @{ K = '—  [нет фирменного Recovery]'; RU = 'Acer не имеет фирменной комбинации BIOS Recovery (в отличие от Dell Ctrl+Esc или HP Win+B). При повреждённом BIOS — только сервис или аппаратный программатор'; EN = 'Acer has no proprietary BIOS Recovery key combination (unlike Dell Ctrl+Esc or HP Win+B). For corrupted BIOS — service centre or hardware programmer only' }
    )

    'MSI' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'Del  [at POST]';             RU = 'Основной вход в MSI Click BIOS 5 / 6'; EN = 'Primary entry to MSI Click BIOS 5 / 6' }
        @{ K = 'F2  [at POST]';              RU = 'Альтернативный вход в BIOS (часть моделей MSI)'; EN = 'Alternative BIOS entry (some MSI models)' }
        @{ K = 'F1  [in BIOS Setup]';        RU = 'System Information — информация о системе внутри BIOS Setup'; EN = 'System Information — inside BIOS Setup' }
        @{ K = 'F4  [in BIOS Setup]';        RU = 'Boot Override — разовая загрузка с выбранного устройства'; EN = 'Boot Override — one-time boot from selected device' }
        @{ K = 'F7  [in BIOS Setup]';        RU = 'Load Optimized Defaults — загрузить оптимальные настройки по умолчанию'; EN = 'Load Optimized Defaults — inside BIOS Setup' }
        @{ K = 'F8  [in BIOS Setup]';        RU = 'Включить / отключить Secure Boot — работает внутри BIOS Setup'; EN = 'Enable / Disable Secure Boot — works inside BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F11  [at POST]';             RU = 'MSI Boot Menu — One Time Boot, выбор USB / HDD / NVMe'; EN = 'MSI Boot Menu — One Time Boot, select USB / HDD / NVMe' }
        @{ K = 'F10  [at POST]';             RU = 'Boot Menu на части новых моделей (2024–2026)'; EN = 'Boot Menu on some newer models (2024–2026)' }
        @{ K = 'Esc  [at POST]';             RU = 'MSI Startup Menu — может открыть Boot Menu на части моделей'; EN = 'MSI Startup Menu — may open Boot Menu on some models' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'F11 → MSI Diagnostics';      RU = 'Диагностика системы (на поддерживаемых моделях)'; EN = 'System diagnostics (on supported models)' }
        @{ K = 'F3 → Hardware Diagnostics';  RU = 'Hardware Diagnostics (если доступно)'; EN = 'Hardware Diagnostics (if available)' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F3  [at POST]';              RU = 'MSI System Recovery (из скрытого раздела восстановления)'; EN = 'MSI System Recovery (from hidden recovery partition)' }
        @{ K = 'F11 → Recovery';             RU = 'Recovery через Boot Menu (часть моделей)'; EN = 'Recovery via Boot Menu (some models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = 'Del + Power  [hold Del]';    RU = 'Принудительный вход в BIOS — удержать Del при нажатии Power'; EN = 'Forced BIOS entry — hold Del while pressing Power' }
        @{ K = 'F11 + Power';                RU = 'Попытка загрузки с USB при проблемах с основной загрузкой'; EN = 'Attempt USB boot when main boot is unavailable' }
        @{ K = 'Ctrl + F11';                 RU = 'Альтернативный Recovery (часть моделей)'; EN = 'Alternative Recovery (some models)' }
        @{ K = 'Win+B + Power  [hold Win+B]'; RU = 'BIOS Flashback / Recovery — поддерживается на части моделей (Raider, Titan, 2024+)'; EN = 'BIOS Flashback / Recovery — supported on some models (Raider, Titan, 2024+)' }
    )

    'Samsung' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Samsung BIOS Setup'; EN = 'Samsung BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'Esc  или F10';               RU = 'Samsung Boot Selection'; EN = 'Samsung Boot Selection' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F4  [at POST]';              RU = 'Samsung Recovery Solution (старые модели)'; EN = 'Samsung Recovery Solution (older models)' }
        @{ K = 'F8  (Windows startup)';      RU = 'Windows Recovery Environment (Vista/7)'; EN = 'Windows Recovery Environment (Vista/7 era)' }
    )

    'Toshiba / Dynabook' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Toshiba BIOS Setup'; EN = 'Toshiba BIOS Setup' }
        @{ K = 'Esc → F1  [at POST]';        RU = 'BIOS Setup на старых Toshiba'; EN = 'BIOS Setup on older Toshiba models' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [at POST]';             RU = 'Toshiba Boot Menu'; EN = 'Toshiba Boot Menu' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = '0 (zero) + Power  [hold]';   RU = 'Toshiba HDD Recovery — включение с зажатым нулём запускает восстановление'; EN = 'Toshiba HDD Recovery — power on with 0 held starts recovery mode' }
        @{ K = 'F8  (Windows startup)';      RU = 'Windows Recovery Environment (старые модели)'; EN = 'Windows Recovery Environment (older models)' }
        @{ Sec = @{ RU='Аварийный запуск / BIOS Recovery / альтернативный запуск'; EN='Emergency Start / BIOS Recovery / Alternate Start' } }
        @{ K = '0 (zero) + Power  [hold]';   RU = 'Удержание 0 при включении запускает Recovery на части моделей. Если Power физически не работает, способ может не помочь'; EN = 'Holding 0 during power-on starts Recovery on some models. If Power is physically failed, this may not help' }
    )

    'Fujitsu' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [at POST]';              RU = 'Fujitsu BIOS Setup'; EN = 'Fujitsu BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [at POST]';             RU = 'Boot Menu / загрузка с USB'; EN = 'Boot Menu / boot from USB' }
        @{ K = 'Fn+F12  [at POST]';          RU = 'Boot Menu при активной Fn-блокировке'; EN = 'Boot Menu when Fn lock is active' }
        @{ Sec = @{ RU='Встроенная диагностика / Восстановление'; EN='Diagnostics / Recovery' } }
        @{ K = 'F4  [at POST]';              RU = 'Fujitsu Recovery Wizard (LIFEBOOK, часть моделей)'; EN = 'Fujitsu Recovery Wizard (LIFEBOOK, some models)' }
        @{ K = 'F8  (Windows startup)';      RU = 'Windows Recovery Environment (эпоха Windows 7)'; EN = 'Windows Recovery Environment (Windows 7 era)' }
    )

    'Общее / кнопка питания' = @(
        @{ Sec = @{ RU='Если кнопка питания не работает'; EN='If the power button does not work' } }
        @{ K = 'AC Recovery / Power on AC'; RU = 'Опция BIOS: включать ноутбук при подключении зарядки. Работает только если модель и BIOS это поддерживают'; EN = 'BIOS option: power on when AC adapter is connected. Works only if supported by the model and BIOS' }
        @{ K = 'Dock power button'; RU = 'Бизнес-ноутбуки Dell/HP/Lenovo часто можно включить кнопкой питания на совместимой док-станции'; EN = 'Business Dell/HP/Lenovo laptops can often be powered on from a compatible dock power button' }
        @{ K = 'Novo / pinhole / service button'; RU = 'Отдельная сервисная кнопка может включить ноутбук и открыть меню BIOS/Boot/Recovery'; EN = 'A dedicated service button may power on the laptop and open BIOS/Boot/Recovery menu' }
        @{ K = 'BIOS Recovery keys + AC'; RU = 'Комбинации восстановления BIOS обычно требуют подключённую зарядку и рабочий EC'; EN = 'BIOS Recovery combinations usually require AC adapter and a working EC controller' }
        @{ K = 'No reaction'; RU = 'Если нет реакции на зарядку, индикаторы и сервисные клавиши — вероятны кнопка, шлейф, DC-jack, EC или материнская плата'; EN = 'If there is no reaction to charger, LEDs or service keys, suspect power button, ribbon cable, DC jack, EC or motherboard' }
    )

    'Microsoft Surface' = @(
        @{ Sec = @{ RU='UEFI / BIOS'; EN='UEFI / BIOS' } }
        @{ K = 'Volume Up + Power  [hold]';          RU = 'Вход в Surface UEFI. Настройки: Boot Order, Secure Boot, TPM, USB Boot'; EN = 'Enter Surface UEFI. Settings: Boot Order, Secure Boot, TPM, USB Boot' }
        @{ K = 'Ctrl + Esc + Power';                 RU = 'Альтернативный вход в UEFI на моделях с клавиатурой (Surface Pro с Type Cover)'; EN = 'Alternative UEFI entry on models with keyboard (Surface Pro with Type Cover)' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'Volume Down + Power  [hold]';        RU = 'Прямая загрузка с USB (Recovery Drive или Windows Installer). Нужна загрузочная флешка'; EN = 'Direct boot from USB (Recovery Drive or Windows Installer). Requires bootable USB drive' }
        @{ K = 'Volume Up + Power → Boot Config';    RU = 'Изменение порядка загрузки через UEFI → Boot Configuration'; EN = 'Change boot order via UEFI → Boot Configuration' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Volume Down + Power + USB (Win)';    RU = 'Загрузка с USB-флешки с Windows 10/11 или официального Recovery Image для восстановления системы'; EN = 'Boot from USB with Windows 10/11 or official Recovery Image to restore the system' }
        @{ K = 'WinRE → Troubleshoot → Reset this PC'; RU = 'Сброс Windows с сохранением или удалением файлов (через Windows Recovery Environment)'; EN = 'Reset Windows keeping or removing files (via Windows Recovery Environment)' }
        @{ K = 'WinRE → Recover from a drive';      RU = 'Восстановление из созданного Recovery-образа Surface'; EN = 'Restore from a created Surface Recovery image' }
        @{ Sec = @{ RU='Аварийный запуск / Сброс питания'; EN='Emergency / Power reset' } }
        @{ K = 'Power  [hold 20–30 sec]';            RU = 'Принудительное выключение / сброс зависшего Surface'; EN = 'Forced shutdown / reset for a frozen Surface' }
        @{ K = 'Volume Up + Power  [hold 15 sec]';   RU = 'Полный аппаратный сброс (hard reset) на большинстве моделей'; EN = 'Full hardware reset (hard reset) on most models' }
        @{ K = 'Volume Down + Power  [hold 15 sec]'; RU = 'Альтернативный аппаратный сброс (Surface Pro 7/8/9, Laptop 3/4/5)'; EN = 'Alternative hardware reset (Surface Pro 7/8/9, Laptop 3/4/5)' }
        @{ K = 'Power + Volume Up  [during charging]'; RU = 'Помогает при полном "кирпиче" — Surface не включается даже от зарядки'; EN = 'Helps with a complete "brick" — Surface does not power on even from charger' }
    )

    'Gigabyte / AORUS' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2 или Del  [при POST]'; RU = 'Вход в BIOS/UEFI'; EN = 'Enter BIOS/UEFI' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [при POST]'; RU = 'Boot Menu / загрузка с USB'; EN = 'Boot Menu / boot from USB' }
        @{ Sec = @{ RU='Восстановление BIOS'; EN='BIOS Recovery' } }
        @{ K = 'Q-Flash / BIOS Recovery'; RU = 'Использовать встроенное Q-Flash/Recovery, если модель поддерживает'; EN = 'Use built-in Q-Flash/Recovery if supported by the model' }
    )

    'LG Gram' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [при POST]'; RU = 'LG BIOS Setup'; EN = 'LG BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F10  [при POST]'; RU = 'Boot Menu / загрузка с USB'; EN = 'Boot Menu / boot from USB' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F11  [при POST]'; RU = 'LG Recovery, если раздел восстановления существует'; EN = 'LG Recovery if recovery partition exists' }
    )

    'Huawei MateBook' = @(
        @{ Sec = @{ RU='BIOS / UEFI'; EN='BIOS / UEFI' } }
        @{ K = 'F2  [при POST]'; RU = 'Huawei BIOS Setup'; EN = 'Huawei BIOS Setup' }
        @{ Sec = @{ RU='Загрузочное меню'; EN='Boot Menu' } }
        @{ K = 'F12  [при POST]'; RU = 'Boot Menu на поддерживаемых моделях'; EN = 'Boot Menu on supported models' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'F10  [при POST]'; RU = 'Huawei Recovery / Factory Restore на части моделей'; EN = 'Huawei Recovery / Factory Restore on some models' }
    )

    'Apple MacBook / Apple silicon' = @(
        @{ Sec = @{ RU='Startup Options'; EN='Startup Options' } }
        @{ K = 'Power / Touch ID  [hold]';           RU = 'Удерживать до надписи «Loading startup options» и экрана с дисками + иконкой Options. Открывает: выбор диска, Options (Recovery), Diagnostics, Safe Mode'; EN = 'Hold until "Loading startup options" text and disk + Options icon appear. Opens: disk selection, Options (Recovery), Diagnostics, Safe Mode' }
        @{ K = 'Startup Options → Options → Continue'; RU = 'macOS Recovery'; EN = 'macOS Recovery' }
        @{ Sec = @{ RU='Загрузочное меню / Выбор диска'; EN='Boot Menu / Disk Selection' } }
        @{ K = 'Power [hold] → disk → Continue';     RU = 'Обычная загрузка с выбранного диска'; EN = 'Normal boot from selected disk' }
        @{ K = 'Power [hold] → disk → Shift + Continue'; RU = 'Safe Mode (Безопасный режим) для выбранного диска'; EN = 'Safe Mode for the selected disk' }
        @{ K = 'Power [hold] → external disk / USB'; RU = 'Загрузка с внешнего накопителя или USB-флешки'; EN = 'Boot from external drive or USB flash drive' }
        @{ Sec = @{ RU='Встроенная диагностика'; EN='Built-in Diagnostics' } }
        @{ K = 'Power [hold] → Command+D';           RU = 'Apple Diagnostics — проверка памяти, SSD, SoC, дисплея и других компонентов'; EN = 'Apple Diagnostics — checks memory, SSD, SoC, display and other components' }
        @{ K = 'Power [hold] → Command+Option+D';    RU = 'Apple Diagnostics через интернет (если встроенная диагностика недоступна)'; EN = 'Apple Diagnostics over the internet (if built-in diagnostics is unavailable)' }
        @{ Sec = @{ RU='Восстановление'; EN='Recovery' } }
        @{ K = 'Power [hold] → Options → Continue';  RU = 'macOS Recovery — основной способ'; EN = 'macOS Recovery — primary method' }
        @{ K = 'Command+R  [after Startup Options]'; RU = 'Прямой вход в macOS Recovery (дополнительный способ)'; EN = 'Direct macOS Recovery entry (additional method)' }
        @{ K = '→ Disk Utility';                     RU = 'В Recovery: работа с дисками, проверка, First Aid'; EN = 'In Recovery: disk management, check, First Aid' }
        @{ K = '→ Reinstall macOS';                  RU = 'В Recovery: переустановка системы'; EN = 'In Recovery: reinstall the operating system' }
        @{ K = '→ Restore from Time Machine';        RU = 'В Recovery: восстановление из резервной копии Time Machine'; EN = 'In Recovery: restore from Time Machine backup' }
        @{ K = '→ Startup Security Utility';         RU = 'В Recovery: настройка уровня безопасности загрузки и разрешения внешних дисков (важно для Apple Silicon)'; EN = 'In Recovery: configure boot security level and allow external boot (important for Apple Silicon)' }
        @{ Sec = @{ RU='Аварийный запуск / принудительное выключение'; EN='Emergency / Forced shutdown' } }
        @{ K = 'Power / Touch ID  [hold 10 sec]';    RU = 'Принудительное выключение (Force Shutdown) зависшего Mac'; EN = 'Force shutdown a frozen Mac' }
        @{ K = 'Command+Option+P+R  [Intel only]';   RU = 'Сброс NVRAM/PRAM — НЕ работает на Apple Silicon. Только для Intel Mac'; EN = 'NVRAM/PRAM reset — does NOT work on Apple Silicon. Intel Mac only' }
    )

    'Apple MacBook / Intel' = @(
        @{ Sec = @{ RU='Recovery / Boot'; EN='Recovery / Boot' } }
        @{ K = 'Command+R  [при старте]';            RU = 'macOS Recovery со встроенного раздела'; EN = 'macOS Recovery from built-in recovery partition' }
        @{ K = 'Option+Command+R  [при старте]';     RU = 'Internet Recovery: установка совместимой/актуальной версии macOS'; EN = 'Internet Recovery: install compatible/latest macOS version' }
        @{ K = 'Shift+Option+Command+R  [при старте]'; RU = 'Internet Recovery: версия macOS, близкая к заводской'; EN = 'Internet Recovery: macOS version close to the factory-installed version' }
        @{ K = 'Option / Alt  [удерживать при старте]'; RU = 'Startup Manager: выбор загрузочного диска, USB, внешнего SSD'; EN = 'Startup Manager: choose boot disk, USB, external SSD' }
        @{ K = 'N  [при старте]';                    RU = 'NetBoot: загрузка по сети (если настроен NetBoot-сервер)'; EN = 'NetBoot: network boot (if a NetBoot server is configured)' }
        @{ Sec = @{ RU='Диагностика'; EN='Diagnostics' } }
        @{ K = 'D  [удерживать при старте]';         RU = 'Apple Diagnostics (встроенная проверка железа)'; EN = 'Apple Diagnostics (built-in hardware check)' }
        @{ K = 'Option+D  [при старте]';             RU = 'Apple Diagnostics через интернет'; EN = 'Apple Diagnostics over the internet' }
        @{ K = 'Command+D  [при старте]';            RU = 'Apple Diagnostics — альтернативный вариант (часть моделей)'; EN = 'Apple Diagnostics — alternative method (some models)' }
        @{ Sec = @{ RU='Сервисные режимы'; EN='Service modes' } }
        @{ K = 'Shift  [удерживать при старте]';     RU = 'Safe Mode (Безопасный режим)'; EN = 'Safe Mode' }
        @{ K = 'Command+V  [при старте]';            RU = 'Verbose Mode — подробный вывод процесса загрузки'; EN = 'Verbose Mode — detailed boot process output' }
        @{ K = 'Command+S  [при старте]';            RU = 'Single User Mode — однопользовательский режим (только старые macOS)'; EN = 'Single User Mode — single-user terminal mode (older macOS only)' }
        @{ K = 'T  [удерживать при старте]';         RU = 'Target Disk Mode — Mac становится внешним накопителем для другого Mac'; EN = 'Target Disk Mode — Mac acts as an external drive for another Mac' }
        @{ K = 'Option+Command+P+R  [при старте]';   RU = 'Сброс NVRAM / PRAM — удерживать до второго сигнала загрузки'; EN = 'Reset NVRAM / PRAM — hold until the second startup chime' }
        @{ K = 'Command+Option+E+F  [при старте]';   RU = 'Firmware Recovery (редко, часть моделей)'; EN = 'Firmware Recovery (rare, some models)' }
        @{ Sec = @{ RU='Принудительное выключение / перезагрузка'; EN='Forced shutdown / restart' } }
        @{ K = 'Power  [hold 10 sec]';               RU = 'Принудительное выключение зависшего Mac'; EN = 'Force shutdown a frozen Mac' }
        @{ K = 'Control+Command+Power';              RU = 'Принудительная перезагрузка'; EN = 'Force restart' }
        @{ K = 'Control+Option+Command+Power';       RU = 'SMC-сброс + принудительная перезагрузка (старые Intel-модели)'; EN = 'SMC reset + force restart (older Intel models)' }
        @{ Sec = @{ RU='Сброс SMC'; EN='SMC Reset' } }
        @{ K = 'Right Shift + Left Ctrl + Left Option + Power  [hold 10 sec]'; RU = 'MacBook с T2 чипом (Air 2018–2020, Pro 2018–2020). Стороны клавиш важны. Отпустить всё, подождать 5 сек, включить'; EN = 'MacBook with T2 chip (Air 2018–2020, Pro 2018–2020). Key sides matter. Release all, wait 5 sec, press Power' }
        @{ K = 'Shift + Control + Option + Power  [hold 7 sec]'; RU = 'MacBook без T2, несъёмная батарея (~2009–2017). Отпустить всё, подождать 5 сек, включить'; EN = 'MacBook without T2, non-removable battery (~2009–2017). Release all, wait 5 sec, press Power' }
        @{ K = 'Батарея: вынуть → Power 5 сек → вставить'; RU = 'MacBook со съёмной батареей (до ~2009): выключить, вынуть батарею, удержать Power 5 сек, вставить батарею, включить'; EN = 'MacBook with removable battery (pre ~2009): shut down, remove battery, hold Power 5 sec, reattach battery, press Power' }
        @{ Sec = @{ RU='Примечания'; EN='Notes' } }
        @{ K = 'Firmware password';                  RU = 'Если установлен пароль прошивки — большинство startup-комбинаций не работают (кроме Option для Startup Manager)'; EN = 'If firmware password is set — most startup combinations do not work (except Option for Startup Manager)' }
    )
}

# ---------- Monitor Diagnostics Cheat Sheet ----------

$script:MonitorCheatDB = [ordered]@{

    'Dell' = @(
        @{ Sec = @{ RU='BIST — встроенный тест матрицы (без ПК)'; EN='BIST — Built-In Matrix Test (no PC)' } }
        @{ K = 'Кнопка 1 + Power  [hold]';              RU = 'Классический запуск BIST: выключить монитор → удержать кнопку 1 (крайняя левая/Menu) → включить Power. Показывает тестовые экраны: RGB, чёрный, белый, сетка и др.'; EN = 'Classic BIST: power off → hold Button 1 (leftmost/Menu) → power on. Displays test screens: RGB, black, white, grid, etc.' }
        @{ K = 'Навигация в BIST';                       RU = 'Нажимать кнопку 1 для переключения между тестовыми экранами. Нажать ещё раз или выключить монитор для выхода'; EN = 'Press Button 1 to cycle through test screens. Press again or power off the monitor to exit' }
        @{ K = 'Результат BIST';                          RU = 'Чистый BIST → проблема на стороне ПК / кабеля / видеокарты. Грязный BIST (артефакты, полосы, неравномерность) → проблема в мониторе (матрица, подсветка, T-CON)'; EN = 'Clean BIST → problem on PC / cable / GPU side. Dirty BIST (artefacts, bands, unevenness) → problem in the monitor (panel, backlight, T-CON)' }
        @{ Sec = @{ RU='Вход в OSD (экранное меню)'; EN='OSD entry (On-Screen Display)' } }
        @{ K = 'Любая кнопка рамки';                     RU = 'Нажать любую кнопку на рамке — активирует быстрые ярлыки (Input Source, Brightness и др.)'; EN = 'Press any bezel button — activates shortcut labels (Input Source, Brightness, etc.)' }
        @{ K = 'Кнопка Menu / нажать джойстик';          RU = 'Обычно кнопка 2 или 3 по ярлыку (или нажать джойстик на современных моделях) — полный вход в главное OSD-меню'; EN = 'Usually Button 2 or 3 by shortcut label (or press joystick on modern models) — full access to main OSD menu' }
        @{ K = 'Джойстик (современные модели)';           RU = 'Нажатие джойстика = вход в Menu. Наклоны джойстика = навигация по пунктам меню'; EN = 'Joystick press = open Menu. Tilt joystick to navigate menu items' }
        @{ Sec = @{ RU='Быстрые функции и комбинации'; EN='Quick functions and combinations' } }
        @{ K = 'Кнопка 2 или 3  [без OSD]';             RU = 'При закрытом OSD: быстрый выбор Input Source (HDMI 1 / HDMI 2 / DP / USB-C) — зависит от назначенного ярлыка'; EN = 'With OSD closed: quick Input Source selection (HDMI 1 / HDMI 2 / DP / USB-C) — depends on assigned shortcut' }
        @{ K = 'Menu / Джойстик  [hold 10–15 с]';        RU = 'Удержать кнопку Menu или джойстик 10–15 секунд — снятие Button Lock (блокировка кнопок OSD)'; EN = 'Hold Menu button or joystick for 10–15 seconds — releases Button Lock (OSD button lock)' }
        @{ K = 'Power + Кнопка 4  [некоторые модели]';   RU = 'На части моделей: Power + правая кнопка (кнопка 4) — быстрый Factory Reset. Зависит от прошивки'; EN = 'On some models: Power + rightmost button (Button 4) — quick Factory Reset. Firmware-dependent' }
        @{ K = 'Кнопка 1 + Кнопка 4  [при включении]';  RU = 'Альтернативный вход в сервисное меню. Только для продвинутых пользователей — без документации не использовать'; EN = 'Alternative service menu entry. Advanced users only — do not use without documentation' }
        @{ Sec = @{ RU='Сброс настроек'; EN='Factory reset' } }
        @{ K = 'OSD → Others → Factory Reset';           RU = 'Главное меню OSD → Others (или Personalize) → Factory Reset — полный сброс к заводским параметрам'; EN = 'OSD main menu → Others (or Personalize) → Factory Reset — full reset to factory defaults' }
        @{ K = 'OSD → Others → Reset';                   RU = 'Частичный сброс — возвращает настройки изображения, не затрагивает персонализацию кнопок'; EN = 'Partial reset — restores image settings without affecting button personalisation' }
        @{ Sec = @{ RU='Диагностика и тесты'; EN='Diagnostics and tests' } }
        @{ K = 'BIST (см. выше)';                         RU = 'Лучший способ диагностики матрицы и подсветки без ПК'; EN = 'Best way to diagnose the panel and backlight without a PC' }
        @{ K = 'OSD → Others → Self-Diagnostics';        RU = 'UltraSharp, P-series, U-series: встроенные тестовые паттерны непосредственно из меню OSD'; EN = 'UltraSharp, P-series, U-series: built-in test patterns directly from the OSD menu' }
        @{ K = 'OSD → Display → Uniformity Compensation'; RU = 'Профессиональные модели: компенсация неравномерности подсветки по полю экрана'; EN = 'Professional models: backlight uniformity compensation across the screen area' }
        @{ K = 'OSD → Information';                       RU = 'Показывает текущий вход (Input), разрешение, версию прошивки (Firmware)'; EN = 'Shows current input, resolution and firmware version' }
        @{ Sec = @{ RU='Полезные настройки OSD'; EN='Useful OSD settings' } }
        @{ K = 'Input Source';                             RU = 'Быстрое переключение между HDMI / DisplayPort / USB-C'; EN = 'Quick switching between HDMI / DisplayPort / USB-C' }
        @{ K = 'Display → Aspect Ratio / Sharpness / Response Time'; RU = 'Управление соотношением сторон, чёткостью изображения и временем отклика матрицы'; EN = 'Control aspect ratio, image sharpness and panel response time' }
        @{ K = 'Color → Preset Modes';                    RU = 'Цветовые пресеты: Standard, Movie, Game, Color Space (sRGB, DCI-P3, Adobe RGB)'; EN = 'Colour presets: Standard, Movie, Game, Color Space (sRGB, DCI-P3, Adobe RGB)' }
        @{ K = 'Others → DDC/CI';                         RU = 'Включить для управления настройками монитора из Windows через Dell Display Manager (DDM)'; EN = 'Enable to control monitor settings from Windows via Dell Display Manager (DDM)' }
        @{ K = 'Personalize';                              RU = 'Назначение функций на физические кнопки или джойстик (Input, Brightness, Preset Mode и др.)'; EN = 'Assign functions to physical buttons or joystick (Input, Brightness, Preset Mode, etc.)' }
        @{ Sec = @{ RU='Серии Dell — особенности'; EN='Dell series — specifics' } }
        @{ K = 'UltraSharp (U / UP-series)';              RU = 'Продвинутый OSD, Self-Diagnostics, USB-C с зарядкой и DP Alt Mode, Uniformity Compensation, заводская калибровка цвета'; EN = 'Advanced OSD, Self-Diagnostics, USB-C with charging and DP Alt Mode, Uniformity Compensation, factory colour calibration' }
        @{ K = 'P-series (P2422H, P2723D и др.)';         RU = 'Бизнес-серия: классический BIST (кнопка 1 + Power), хороший баланс функций. Button Lock снимается удержанием Menu'; EN = 'Business series: classic BIST (Button 1 + Power), good feature balance. Button Lock released by holding Menu' }
        @{ K = 'S-series / SE-series (бюджетные)';        RU = 'Упрощённое OSD-меню, BIST может запускаться иначе (иногда Power + любая кнопка). Меньше функций диагностики'; EN = 'Simplified OSD, BIST may start differently (sometimes Power + any button). Fewer diagnostic options' }
        @{ K = 'Gaming (Alienware / G-series / AW)';      RU = 'Быстрый доступ к Game Mode, Dark Stabilizer, Overdrive. BIST работает стандартно. Refresh Rate отображается в OSD'; EN = 'Quick access to Game Mode, Dark Stabilizer, Overdrive. BIST works normally. Refresh Rate shown in OSD' }
        @{ K = 'OLED (UltraSharp OLED / Alienware)';      RU = 'Не запускайте BIST надолго. Используйте Pixel Refresh / Panel Refresh из OSD. Избегайте сервисного меню без документации'; EN = 'Do not run BIST for extended periods. Use Pixel Refresh / Panel Refresh from OSD. Avoid service menu without documentation' }
    )

    'HP' = @(
        @{ Sec = @{ RU='BIST — встроенный тест без ПК'; EN='BIST — Built-In Self-Test (no PC)' } }
        @{ K = 'Menu + Power  [hold]';      RU = 'Выключить → удержать кнопку Menu → включить питание. Показывает тестовый паттерн без ПК. Работает не на всех моделях HP'; EN = 'Power off → hold Menu button → power on. Displays a test pattern with no PC. Not available on all HP models' }
        @{ K = 'OSD → Management → Built-In Self Test'; RU = 'Часть моделей HP: войти в OSD → Management → Built-In Self Test — запускает встроенную диагностику панели'; EN = 'Some HP models: OSD → Management → Built-In Self Test — runs built-in panel diagnostics' }
        @{ Sec = @{ RU='OSD (экранное меню)'; EN='OSD (On-Screen Display)' } }
        @{ K = 'Кнопка Menu';              RU = 'Нажать кнопку Menu для входа в главное меню OSD'; EN = 'Press Menu button to enter main OSD menu' }
        @{ K = 'Джойстик (новые модели)';  RU = 'На новых моделях HP: нажать джойстик (кнопка снизу/сзади) для открытия OSD'; EN = 'On newer HP models: press the joystick (bottom/rear button) to open OSD' }
        @{ Sec = @{ RU='Тест пикселей / паттерны'; EN='Pixel test / patterns' } }
        @{ K = 'OSD → Image → Display Patterns'; RU = 'Ряд моделей HP: OSD → Image или Management → Display Patterns. Выбрать белый, чёрный, серый или цветной паттерн для проверки'; EN = 'Some HP models: OSD → Image or Management → Display Patterns. Select white, black, grey or colour pattern to inspect' }
        @{ K = 'HP Display Diagnostics (Windows)'; RU = 'Утилита HP Display Diagnostics для Windows: скачать с hp.com/support. Тестирует яркость, цвет, геометрию, мёртвые пиксели'; EN = 'HP Display Diagnostics utility for Windows: download from hp.com/support. Tests brightness, colour, geometry, dead pixels' }
        @{ Sec = @{ RU='Сброс к заводским настройкам'; EN='Factory reset' } }
        @{ K = 'OSD → Management → Factory Reset'; RU = 'Главное меню → Management (или Control, Setup — зависит от модели) → Factory Reset'; EN = 'Main menu → Management (or Control, Setup — depends on model) → Factory Reset' }
        @{ Sec = @{ RU='Авто-настройка (только VGA)'; EN='Auto-Adjust (VGA only)' } }
        @{ K = 'OSD → Image → Auto Adjustment'; RU = 'Только для VGA. Для цифровых входов (HDMI/DP) недоступно'; EN = 'VGA only. Not available for digital inputs (HDMI/DP)' }
    )

    'Lenovo' = @(
        @{ Sec = @{ RU='BIST — встроенный тест без ПК'; EN='BIST — Built-In Self-Test (no PC)' } }
        @{ K = 'Кнопка 1 + Power  [hold]'; RU = 'Выключить → удержать кнопку 1 (крайняя левая) → включить. Поддерживается на ThinkVision P/T/E-серии — показывает тестовые экраны без ПК'; EN = 'Power off → hold Button 1 (leftmost) → power on. Supported on ThinkVision P/T/E-series — shows test screens without PC' }
        @{ K = 'Джойстик влево/вниз + Power'; RU = 'ThinkVision с джойстиком: удержать джойстик влево или вниз при включении — вход в режим BIST (зависит от модели)'; EN = 'ThinkVision with joystick: hold joystick left or down while powering on — enters BIST mode (model-dependent)' }
        @{ Sec = @{ RU='OSD (экранное меню)'; EN='OSD (On-Screen Display)' } }
        @{ K = 'Кнопка Menu / нажать джойстик'; RU = 'Нажать кнопку Menu (на старых ThinkVision) или нажать джойстик (на новых) для входа в OSD'; EN = 'Press Menu button (older ThinkVision) or press joystick (newer models) to enter OSD' }
        @{ Sec = @{ RU='Тест пикселей / паттерны'; EN='Pixel test / patterns' } }
        @{ K = 'OSD → Image Properties → Screen Test'; RU = 'ThinkVision: OSD → Image Properties (или Advanced Settings) → Screen Test для встроенных тестовых паттернов'; EN = 'ThinkVision: OSD → Image Properties (or Advanced Settings) → Screen Test for built-in test patterns' }
        @{ Sec = @{ RU='Сброс к заводским настройкам'; EN='Factory reset' } }
        @{ K = 'OSD → System → Reset to factory default'; RU = 'Главное меню OSD → System (или Basic Settings) → Reset All Settings / Factory Default'; EN = 'OSD main menu → System (or Basic Settings) → Reset All Settings / Factory Default' }
        @{ Sec = @{ RU='Авто-настройка (только VGA)'; EN='Auto-Adjust (VGA only)' } }
        @{ K = 'OSD → Image → Auto Adjust'; RU = 'Только для VGA-подключения. HDMI/DisplayPort — недоступно'; EN = 'VGA connections only. Not available for HDMI/DisplayPort' }
        @{ Sec = @{ RU='Примечания'; EN='Notes' } }
        @{ K = 'ThinkVision Manager (Windows)'; RU = 'Приложение ThinkVision Manager: управление настройками монитора и диагностика прямо из Windows (для поддерживаемых моделей)'; EN = 'ThinkVision Manager app: control monitor settings and run diagnostics from Windows (supported models only)' }
        @{ K = 'Серии мониторов Lenovo';   RU = 'ThinkVision P = Performance (high-end), T = Thinline (бизнес), E = Essential (базовый). Кнопки OSD и меню зависят от серии и года выпуска'; EN = 'ThinkVision P = Performance (high-end), T = Thinline (business), E = Essential (entry). OSD buttons and menus depend on series and production year' }
    )

    'LG' = @(
        @{ Sec = @{ RU='BIST — встроенный тест без ПК'; EN='BIST — Built-In Self-Test (no PC)' } }
        @{ K = 'Menu + Power  [hold]';      RU = 'Выключить → удержать кнопку Menu → включить. Показывает тестовые паттерны на поддерживаемых моделях (зависит от серии)'; EN = 'Power off → hold Menu button → power on. Displays test patterns on supported models (series-dependent)' }
        @{ K = 'OSD → Support → Self-Diagnosis → Picture Test'; RU = 'LG Smart Monitor и ряд IPS-моделей: OSD → Support → Self-Diagnosis → Picture Test. Если на тест-изображении нет дефектов — проблема не в панели'; EN = 'LG Smart Monitor and some IPS models: OSD → Support → Self-Diagnosis → Picture Test. If no defects on test image — panel is not the cause' }
        @{ Sec = @{ RU='OSD (экранное меню)'; EN='OSD (On-Screen Display)' } }
        @{ K = 'Нажать джойстик (новые модели)'; RU = 'Большинство современных LG: джойстик снизу по центру или снизу справа. Нажать — открыть OSD. Долгое нажатие — включить/выключить монитор'; EN = 'Most modern LG monitors: joystick bottom-center or bottom-right. Short press — open OSD. Long press — power on/off' }
        @{ K = 'Кнопка Menu (старые модели)'; RU = 'Старые модели с отдельными кнопками на рамке: нажать Menu для входа в OSD'; EN = 'Older models with separate bezel buttons: press Menu to enter OSD' }
        @{ Sec = @{ RU='Тест пикселей / паттерны'; EN='Pixel test / patterns' } }
        @{ K = 'OSD → Support → Self-Diagnosis → Picture Test'; RU = 'Запуск встроенного тестового изображения. Если дефекты видны на тест-картинке — проблема в панели; если нет — в источнике сигнала или кабеле'; EN = 'Runs built-in test image. If defects visible on test image — panel issue; if clean — check signal source or cable' }
        @{ Sec = @{ RU='Сброс к заводским настройкам'; EN='Factory reset' } }
        @{ K = 'OSD → General → Reset to Initial Settings'; RU = 'Главное меню OSD → General → Reset to Initial Settings (или просто Reset). Сбрасывает все настройки изображения и OSD'; EN = 'OSD main menu → General → Reset to Initial Settings (or Reset). Resets all image and OSD settings' }
        @{ Sec = @{ RU='Авто-настройка (только VGA)'; EN='Auto-Adjust (VGA only)' } }
        @{ K = 'OSD → Image → Auto Config'; RU = 'Только для VGA (D-Sub). Для HDMI/DisplayPort авто-настройка не нужна'; EN = 'VGA (D-Sub) only. Not needed for HDMI/DisplayPort connections' }
        @{ Sec = @{ RU='Примечания'; EN='Notes' } }
        @{ K = 'LG On Screen Control (Windows)'; RU = 'LG On Screen Control — приложение для управления настройками и раскладкой окон из Windows. Не заменяет физическую диагностику панели'; EN = 'LG On Screen Control — Windows app for settings and window layout. Does not replace physical panel diagnostics' }
    )

    'Alienware' = @(
        @{ Sec = @{ RU='BIST — встроенный тест без ПК'; EN='BIST — Built-In Self-Test (no PC)' } }
        @{ K = 'Джойстик [hold] + Power';     RU = 'Выключить монитор → удержать джойстик (нажатие) → включить питание. Современные AW-модели с 5-позиционным джойстиком показывают тестовые паттерны без ПК'; EN = 'Power off → hold joystick (press) → power on. Modern AW models with 5-way joystick display test patterns with no PC connected' }
        @{ K = 'Кнопка 1 + Power  [hold]';    RU = 'Старые модели Alienware с кнопками на рамке: удержать кнопку 1 (крайняя левая) → включить питание. Поведение совпадает с Dell'; EN = 'Older Alienware models with bezel buttons: hold Button 1 (leftmost) → power on. Behaviour matches Dell' }
        @{ K = 'Навигация в BIST';             RU = 'Нажимать джойстик (или кнопку 1 на старых моделях) для переключения между тестовыми экранами. Повторное нажатие — выход'; EN = 'Press joystick (or Button 1 on older models) to cycle test screens. Press again to exit' }
        @{ Sec = @{ RU='OSD (экранное меню)'; EN='OSD (On-Screen Display)' } }
        @{ K = 'Нажать джойстик';              RU = 'Большинство современных AW-моделей: нажать 5-позиционный джойстик (снизу справа корпуса) для входа в OSD. Наклон — навигация по меню'; EN = 'Most modern AW models: press the 5-way joystick (bottom-right of chassis) to open OSD. Tilt to navigate' }
        @{ K = 'Любая кнопка рамки';           RU = 'Модели с кнопками на рамке: нажать любую кнопку — появятся ярлыки. Нажать кнопку Menu для входа в главное меню'; EN = 'Models with bezel buttons: press any button to show shortcut labels. Press Menu to enter main OSD menu' }
        @{ Sec = @{ RU='Тест пикселей / паттерны'; EN='Pixel test / patterns' } }
        @{ K = 'BIST (см. выше)';              RU = 'BIST — основной способ проверить пиксели и равномерность подсветки без ПК'; EN = 'BIST (see above) — primary way to check pixels and backlight uniformity without a PC' }
        @{ K = 'OSD → Others → Self-Diagnostics'; RU = 'Ряд AW-моделей: OSD → Others → Self-Diagnostics запускает встроенные тестовые паттерны (совпадает с Dell UltraSharp)'; EN = 'Some AW models: OSD → Others → Self-Diagnostics runs built-in test patterns (same as Dell UltraSharp)' }
        @{ Sec = @{ RU='Сброс к заводским настройкам'; EN='Factory reset' } }
        @{ K = 'OSD → Others → Factory Reset'; RU = 'Главное меню OSD → Others → Factory Reset — сбрасывает все параметры изображения и OSD (совпадает с Dell)'; EN = 'OSD main menu → Others → Factory Reset — resets all display and OSD settings (same as Dell)' }
        @{ Sec = @{ RU='Авто-настройка (только VGA)'; EN='Auto-Adjust (VGA only)' } }
        @{ K = 'OSD → Display → Auto Adjust';  RU = 'Только для VGA (D-Sub). Современные AW-мониторы поставляются без VGA — этот пункт отсутствует'; EN = 'VGA (D-Sub) only. Modern AW monitors ship without VGA — this option is not present' }
        @{ Sec = @{ RU='Примечания'; EN='Notes' } }
        @{ K = 'Суббренд Dell';                RU = 'Alienware — игровой суббренд Dell. OSD-структура и BIST идентичны Dell; различается оформление меню и наличие AlienFX (подсветка)'; EN = 'Alienware is a Dell gaming sub-brand. OSD structure and BIST are identical to Dell; differs in menu styling and AlienFX lighting options' }
        @{ K = 'AlienFX (подсветка)';          RU = 'Управление подсветкой AlienFX доступно через OSD → AlienFX Lighting или через Alienware Command Center в Windows. Не влияет на диагностику изображения'; EN = 'AlienFX lighting is controlled via OSD → AlienFX Lighting or Alienware Command Center in Windows. Does not affect image diagnostics' }
    )

    'Acer' = @(
        @{ K = 'Примечание';                         RU = 'Расположение кнопок и возможности OSD сильно зависят от модели и года выпуска. Всегда проверяйте инструкцию к вашей модели'; EN = 'Button layout and OSD features vary greatly by model and production year. Always check the manual for your specific model' }
        @{ Sec = @{ RU='Логика диагностики'; EN='Diagnostics logic' } }
        @{ K = 'Индикатор не горит';                 RU = 'Индикатор питания не горит → кабель питания, розетка, кнопка Power, плата питания'; EN = 'Power LED off → power cable, outlet, Power button, power board' }
        @{ K = 'OSD есть, изображения нет';          RU = 'Есть OSD / No Signal, но нет изображения → вход, кабель, GPU, разрешение, частота, HDR'; EN = 'OSD / No Signal present but no image → input, cable, GPU, resolution, refresh rate, HDR' }
        @{ K = 'BIST с дефектами';                   RU = 'BIST показывает дефекты → проблема в мониторе (матрица, подсветка, шлейф)'; EN = 'BIST shows defects → problem in the monitor (panel, backlight, ribbon cable)' }
        @{ K = 'BIST чистый';                        RU = 'BIST чистый, проблема только с ПК → кабель, порт, настройки видеокарты'; EN = 'BIST clean, problem only with PC → cable, port, GPU settings' }
        @{ K = 'Кнопки не реагируют';                RU = 'Кнопки не реагируют → Button Lock (снимается удержанием Menu 10–15 сек)'; EN = 'Buttons not responding → Button Lock (release by holding Menu for 10–15 seconds)' }
        @{ Sec = @{ RU='BIST — встроенный тест матрицы (без ПК)'; EN='BIST — Built-In Matrix Test (no PC)' } }
        @{ K = 'Кнопка 1 + Power  [hold]';           RU = 'Классический запуск BIST: кнопка 1 (Menu, крайняя левая/нижняя) + Power — показывает цветные полосы, RGB, сетку, белый/чёрный экран без ПК'; EN = 'Classic BIST: Button 1 (Menu, leftmost/bottom) + Power — displays colour bars, RGB, grid, white/black screen without PC' }
        @{ K = 'Кнопка Auto + Power  [hold]';        RU = 'Альтернативный способ на многих моделях: удержать кнопку Auto при включении питания'; EN = 'Alternative method on many models: hold the Auto button while powering on' }
        @{ K = 'Power выкл → Menu [hold] → Power';   RU = 'Самый надёжный вариант: выключить монитор → удержать Menu → включить Power'; EN = 'Most reliable method: power off → hold Menu → power on' }
        @{ K = 'Навигация в BIST';                   RU = 'Нажимать любую кнопку для переключения тестовых экранов. Выключить монитор кнопкой Power для выхода'; EN = 'Press any button to cycle through test screens. Power off the monitor to exit' }
        @{ Sec = @{ RU='Вход в OSD (экранное меню)'; EN='OSD entry (On-Screen Display)' } }
        @{ K = 'Кнопка Menu';                        RU = 'Основной вход в полное OSD-меню'; EN = 'Main entry to the full OSD menu' }
        @{ K = 'Джойстик (Predator / Nitro / новые)'; RU = 'Нажать джойстик для входа в OSD, наклоны — навигация. Используется на Predator, Nitro и части других современных моделей'; EN = 'Press joystick to open OSD, tilt to navigate. Used on Predator, Nitro and some other modern models' }
        @{ K = 'Кнопка Input';                       RU = 'Быстрое переключение источников сигнала (HDMI 1 / HDMI 2 / DP / USB-C) без входа в полное меню'; EN = 'Quick switching of signal sources (HDMI 1 / HDMI 2 / DP / USB-C) without entering the full menu' }
        @{ Sec = @{ RU='Быстрые функции и комбинации'; EN='Quick functions and combinations' } }
        @{ K = 'Menu / Джойстик  [hold 10–15 с]';    RU = 'Удержать кнопку Menu или джойстик 10–15 секунд — снятие Button Lock (блокировка кнопок OSD)'; EN = 'Hold Menu button or joystick for 10–15 seconds — releases Button Lock (OSD button lock)' }
        @{ K = 'Кнопка Auto';                        RU = 'Автоматическая настройка изображения. Только для VGA (D-Sub)'; EN = 'Automatic image adjustment. VGA (D-Sub) only' }
        @{ K = 'Input + Power  [некоторые модели]';  RU = 'На отдельных моделях — быстрый доступ к сервисным функциям. Зависит от прошивки'; EN = 'On some models — quick access to service functions. Firmware-dependent' }
        @{ Sec = @{ RU='Тест пикселей и диагностика'; EN='Pixel test and diagnostics' } }
        @{ K = 'BIST (см. выше)';                    RU = 'Лучший способ проверки матрицы и подсветки без ПК'; EN = 'Best way to check the panel and backlight without a PC' }
        @{ K = 'OSD → System → Diagnostic';          RU = 'Бизнес-модели B, P, CB: OSD → System → Diagnostic или Self Test — запускает встроенные тестовые паттерны'; EN = 'Business models B, P, CB: OSD → System → Diagnostic or Self Test — runs built-in test patterns' }
        @{ K = 'OSD → Picture → Auto Image Adjust';  RU = 'Только VGA: автоматическая настройка положения и синхронизации изображения'; EN = 'VGA only: automatic image position and sync adjustment' }
        @{ Sec = @{ RU='Сброс к заводским настройкам'; EN='Factory reset' } }
        @{ K = 'OSD → System → Factory Reset';       RU = 'Главное меню OSD → System → Factory Reset (или Reset All Settings)'; EN = 'OSD main menu → System → Factory Reset (or Reset All Settings)' }
        @{ K = 'OSD → Information → Factory Reset';  RU = 'На некоторых сериях сброс доступен через OSD → Information → Factory Reset'; EN = 'On some series, reset is available via OSD → Information → Factory Reset' }
        @{ K = 'Menu + Input  [при включении]';      RU = 'Удерживать Menu + Input при включении — альтернативный сброс на отдельных моделях'; EN = 'Hold Menu + Input while powering on — alternative reset on some models' }
        @{ Sec = @{ RU='Полезные разделы OSD'; EN='Useful OSD sections' } }
        @{ K = 'Picture';                             RU = 'Яркость, контраст, Overdrive, Black Boost, Blue Light Filter'; EN = 'Brightness, contrast, Overdrive, Black Boost, Blue Light Filter' }
        @{ K = 'Color';                               RU = 'Color Temp, цветовые режимы sRGB / Adobe RGB / DCI-P3'; EN = 'Color Temp, colour modes sRGB / Adobe RGB / DCI-P3' }
        @{ K = 'Gaming (Predator / Nitro)';           RU = 'Adaptive Sync, Refresh Rate, Crosshair, Dark Boost — только на игровых сериях'; EN = 'Adaptive Sync, Refresh Rate, Crosshair, Dark Boost — gaming series only' }
        @{ K = 'System';                              RU = 'Input Source, OSD Timeout, Language, Button Lock'; EN = 'Input Source, OSD Timeout, Language, Button Lock' }
        @{ K = 'Information';                         RU = 'Текущая версия firmware, разрешение, частота обновления'; EN = 'Current firmware version, resolution, refresh rate' }
        @{ Sec = @{ RU='Серии Acer — особенности'; EN='Acer series — specifics' } }
        @{ K = 'Predator (игровые топовые)';          RU = 'Джойстик + богатое игровое меню. Отличная поддержка Adaptive Sync и Overdrive. BIST работает стабильно'; EN = 'Joystick + rich gaming menu. Excellent Adaptive Sync and Overdrive support. BIST works reliably' }
        @{ K = 'Nitro (игровые средние)';             RU = 'Джойстик или кнопки. Много игровых настроек. Factory Reset через System'; EN = 'Joystick or buttons. Many gaming settings. Factory Reset via System' }
        @{ K = 'ProDesigner / ConceptD';              RU = 'Профессиональные цвета, хорошая реализация Self-Diagnostics, точные цветовые режимы'; EN = 'Professional colours, good Self-Diagnostics implementation, accurate colour modes' }
        @{ K = 'B / P / CB серии (бизнес)';          RU = 'Классические кнопки (Menu + Auto + Input). Самая стабильная работа BIST. Простое и надёжное OSD'; EN = 'Classic buttons (Menu + Auto + Input). Most reliable BIST. Simple and dependable OSD' }
        @{ K = 'V / SA / KA (бюджетные)';            RU = 'Упрощённое меню. BIST может отсутствовать. Часто только кнопки Menu + Auto'; EN = 'Simplified menu. BIST may be absent. Often only Menu + Auto buttons' }
        @{ Sec = @{ RU='Примечания'; EN='Notes' } }
        @{ K = 'Джойстик (современные модели)';      RU = 'На большинстве современных Acer вместо физических кнопок используется 5-позиционный джойстик'; EN = 'Most modern Acer monitors use a 5-way joystick instead of physical buttons' }
        @{ K = 'Acer Display Widget (Windows)';       RU = 'Для управления из Windows рекомендуется устанавливать Acer Display Widget (яркость, контраст, Color Temp, Blue Light)'; EN = 'For Windows control, install Acer Display Widget (brightness, contrast, Color Temp, Blue Light)' }
        @{ K = 'USB-C';                               RU = 'При проблемах с USB-C — проверяйте поддержку DisplayPort Alt Mode на стороне ноутбука/ПК'; EN = 'For USB-C issues — check DisplayPort Alt Mode support on the laptop/PC side' }
        @{ K = 'OLED (будущие модели)';               RU = 'OLED-модели: используйте только встроенные Pixel Refresh / Panel Refresh из OSD. Не запускайте BIST надолго'; EN = 'OLED models: use only the built-in Pixel Refresh / Panel Refresh from OSD. Do not run BIST for extended periods' }
    )
}

function Invoke-LaptopKeysDisplay {
    $isEn = ($script:Lang -eq 'EN')
    $brand = [string]$script:_lk_brand.SelectedItem
    $script:_lk_rtb.Clear()

    $monitorMode = ($script:_lk_monchk -and $script:_lk_monchk.Checked)

    if ($monitorMode) {
        $entries = $script:MonitorCheatDB[$brand]
        if (-not $entries) { return }
        $warning = if ($isEn) {
            (@(
                'Note: OSD menus and button layouts vary by exact model. Verify with the service manual or on-screen guide.',
                'Diagnosis logic:',
                '1. No power LED at all: check AC cable, outlet, external PSU if used, power button, and power board.',
                '2. OSD / No Signal appears but PC image is absent: suspect input source, cable, GPU, resolution, refresh rate, HDR/VRR, or adapter.',
                '3. BIST / Self-Test shows lines, stains, flicker, or dead pixels: suspect monitor panel, backlight, or electronics, not Windows.',
                '4. BIST / Self-Test is clean but the defect appears only from PC: check cable, port, GPU driver/settings, refresh rate, HDR, DP/HDMI/USB-C mode.',
                '5. USB-C has no image: verify that the computer port supports DisplayPort Alt Mode and the cable supports video.',
                '6. Buttons do not respond: check OSD/Button Lock. Many models unlock by holding Menu or joystick for 10-15 seconds.',
                '7. OLED: use only built-in Pixel Refresh / Panel Refresh. Do not open service menu without documentation.'
            ) -join "`n  ")
        } else {
            (@(
                'Примечание: меню OSD и кнопки зависят от конкретной модели. Проверяйте manual или экранную подсказку монитора.',
                'Логика диагностики:',
                '1. Индикатор питания не горит вообще: проверить кабель питания, розетку, внешний БП если есть, кнопку Power и плату питания.',
                '2. OSD / No Signal есть, но изображения с ПК нет: вероятнее вход, кабель, видеокарта, разрешение, частота, HDR/VRR или переходник.',
                '3. BIST / Self-Test показывает полосы, пятна, мерцание или битые пиксели: подозревать матрицу, подсветку или электронику монитора, не Windows.',
                '4. BIST / Self-Test чистый, а дефект есть только с ПК: проверить кабель, порт, драйвер/настройки GPU, частоту, HDR и режим DP/HDMI/USB-C.',
                '5. Через USB-C нет изображения: проверить поддержку DisplayPort Alt Mode на порту компьютера и видеопередачу по кабелю.',
                '6. Кнопки не реагируют: проверить OSD/Button Lock. Часто снимается удержанием Menu или джойстика 10-15 секунд.',
                '7. OLED: использовать только штатный Pixel Refresh / Panel Refresh. В сервисное меню не входить без документации.'
            ) -join "`n  ")
        }
    } else {
        $entries = $script:LaptopKeysDB[$brand]
        if (-not $entries) { return }
        $warning = if ($isEn) {
            'Important: model generations differ. A combination containing Power still requires a working power button or EC signal; it is not a true bypass of a physically failed power button. Verify with the exact service manual.'
        } else {
            'Важно: у разных поколений модели отличаются. Комбинация с Power всё равно требует рабочую кнопку питания или сигнал EC; это не полный обход физически неисправной кнопки. Проверяйте manual конкретной модели.'
        }
    }

    $script:_lk_rtb.SelectionStart  = $script:_lk_rtb.TextLength
    $script:_lk_rtb.SelectionLength = 0
    $script:_lk_rtb.SelectionColor  = [System.Drawing.Color]::FromArgb(240,200,100)
    $script:_lk_rtb.SelectionFont   = New-Object System.Drawing.Font($script:_lk_rtb.Font, [System.Drawing.FontStyle]::Bold)
    $script:_lk_rtb.AppendText(("  {0}`n`n" -f $warning))

    foreach ($e in $entries) {
        $script:_lk_rtb.SelectionStart  = $script:_lk_rtb.TextLength
        $script:_lk_rtb.SelectionLength = 0

        if ($e.ContainsKey('Sec')) {
            $secText = if ($isEn) { $e.Sec.EN } else { $e.Sec.RU }
            $script:_lk_rtb.SelectionColor = [System.Drawing.Color]::FromArgb(100,185,255)
            $script:_lk_rtb.SelectionFont  = New-Object System.Drawing.Font($script:_lk_rtb.Font, [System.Drawing.FontStyle]::Bold)
            $script:_lk_rtb.AppendText("`n  === $secText ===`n")
        } else {
            $script:_lk_rtb.SelectionColor = [System.Drawing.Color]::FromArgb(255,215,80)
            $script:_lk_rtb.SelectionFont  = New-Object System.Drawing.Font('Consolas', 9, [System.Drawing.FontStyle]::Bold)
            $script:_lk_rtb.AppendText("  $($e.K)`n")

            $script:_lk_rtb.SelectionStart  = $script:_lk_rtb.TextLength
            $script:_lk_rtb.SelectionLength = 0
            $script:_lk_rtb.SelectionColor  = [System.Drawing.Color]::FromArgb(180,205,225)
            $script:_lk_rtb.SelectionFont   = New-Object System.Drawing.Font('Consolas', 9)

            $desc = if ($isEn) { $e.EN } else { $e.RU }
            $script:_lk_rtb.AppendText("      $desc`n")
        }
    }

    $script:_lk_rtb.SelectionStart = 0
}

function Show-LaptopKeysDialog {
    Write-Log (S 'LogLaptopKeys') -Level Step
    $script:_lk_rtb = $null; $script:_lk_brand = $null; $script:_lk_monchk = $null

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgLaptopKeysTitle'
    $dlg.Size = New-Object System.Drawing.Size(740,660)
    $dlg.MinimumSize = New-Object System.Drawing.Size(660,560)
    $dlg.StartPosition = 'CenterParent'; $dlg.Font = $form.Font

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = S 'DlgLaptopKeysBrand'
    $lbl.Location = New-Object System.Drawing.Point(12,14)
    $lbl.Size = New-Object System.Drawing.Size(400,20)
    $lbl.Anchor = 'Top,Left'
    $dlg.Controls.Add($lbl)

    $chkMonitor = New-Object System.Windows.Forms.CheckBox
    $chkMonitor.Text = S 'ChkMonitor'
    $chkMonitor.Location = New-Object System.Drawing.Point(556,39)
    $chkMonitor.Size = New-Object System.Drawing.Size(156,22)
    $chkMonitor.Anchor = 'Top,Right'
    $chkMonitor.Checked = $false
    $dlg.Controls.Add($chkMonitor)

    $brandBox = New-Object System.Windows.Forms.ComboBox
    $brandBox.Location = New-Object System.Drawing.Point(12,38)
    $brandBox.Size = New-Object System.Drawing.Size(520,24)
    $brandBox.DropDownStyle = 'DropDownList'
    $brandBox.Anchor = 'Top,Left'
    $script:LaptopKeysDB.Keys | ForEach-Object { [void]$brandBox.Items.Add($_) }
    $brandBox.SelectedIndex = 0
    $dlg.Controls.Add($brandBox)

    $sep = New-Object System.Windows.Forms.Label
    $sep.BorderStyle = 'Fixed3D'
    $sep.Location = New-Object System.Drawing.Point(12,70)
    $sep.Size = New-Object System.Drawing.Size(700,2)
    $dlg.Controls.Add($sep)

    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.Location = New-Object System.Drawing.Point(12,78)
    $rtb.Size = New-Object System.Drawing.Size(700,474)
    $rtb.ReadOnly = $true
    $rtb.BackColor = [System.Drawing.Color]::FromArgb(18,18,28)
    $rtb.ForeColor = [System.Drawing.Color]::FromArgb(200,200,220)
    $rtb.Font = New-Object System.Drawing.Font('Consolas',9)
    $rtb.BorderStyle = 'FixedSingle'
    $rtb.WordWrap = $true
    $rtb.ScrollBars = 'Vertical'
    $rtb.Anchor = 'Top,Bottom,Left,Right'
    $dlg.Controls.Add($rtb)

    $script:_lk_rtb    = $rtb
    $script:_lk_brand  = $brandBox
    $script:_lk_monchk = $chkMonitor
    Invoke-LaptopKeysDisplay

    $brandBox.Add_SelectedIndexChanged({ Invoke-LaptopKeysDisplay })

    $chkMonitor.Add_CheckedChanged({
        $script:_lk_brand.Items.Clear()
        if ($script:_lk_monchk.Checked) {
            Write-Log (S 'LogMonitorCheat') -Level Step
            $lbl.Text = S 'DlgMonitorCheatBrand'
            $script:MonitorCheatDB.Keys | ForEach-Object { [void]$script:_lk_brand.Items.Add($_) }
        } else {
            $lbl.Text = S 'DlgLaptopKeysBrand'
            $script:LaptopKeysDB.Keys | ForEach-Object { [void]$script:_lk_brand.Items.Add($_) }
        }
        $script:_lk_brand.SelectedIndex = 0
        Invoke-LaptopKeysDisplay
    })

    $btnCopy = New-Object System.Windows.Forms.Button
    $btnCopy.Text = S 'DlgLaptopKeysCopy'
    $btnCopy.Location = New-Object System.Drawing.Point(12,562)
    $btnCopy.Size = New-Object System.Drawing.Size(150,32)
    $btnCopy.Anchor = 'Bottom,Left'
    $btnCopy.FlatStyle = 'Flat'
    $dlg.Controls.Add($btnCopy)

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgLaptopKeysClose'
    $btnClose.Location = New-Object System.Drawing.Point(562,562)
    $btnClose.Size = New-Object System.Drawing.Size(150,32)
    $btnClose.Anchor = 'Bottom,Right'
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose)
    $dlg.CancelButton = $btnClose

    $btnCopy.Add_Click({
        if ($script:_lk_rtb.Text.Trim()) {
            [System.Windows.Forms.Clipboard]::SetText($script:_lk_rtb.Text)
            $msg = if ($script:Lang -eq 'RU') {'Шпаргалка скопирована в буфер.'} else {'Cheat sheet copied to clipboard.'}
            Write-Log $msg -Level OK
        }
    })

    [void]$dlg.ShowDialog($form)
}


# ---------- CPU / iGPU Diagnostics ----------
# Таблица: подстрока имени CPU -> ожидаемый iGPU
$script:CpuIgpuMap = [ordered]@{
    # Intel Ultra (Meteor Lake / Arrow Lake — 15th gen+)
    'Ultra 9 2'  = 'Intel Arc Graphics'
    'Ultra 7 2'  = 'Intel Arc Graphics'
    'Ultra 5 2'  = 'Intel Arc Graphics'
    'Ultra 9 1'  = 'Intel Arc Graphics'
    'Ultra 7 1'  = 'Intel Arc Graphics'
    'Ultra 5 1'  = 'Intel Arc Graphics'
    # Intel 14th gen
    'i9-14'  = 'Intel UHD Graphics 770'
    'i7-14'  = 'Intel UHD Graphics 770'
    'i5-14'  = 'Intel UHD Graphics 730'
    'i3-14'  = 'Intel UHD Graphics 730'
    # Intel 13th gen
    'i9-13'  = 'Intel UHD Graphics 770'
    'i7-13'  = 'Intel UHD Graphics 770'
    'i5-13'  = 'Intel UHD Graphics 730'
    'i3-13'  = 'Intel UHD Graphics 730'
    # Intel 12th gen
    'i9-12'  = 'Intel UHD Graphics 770'
    'i7-12'  = 'Intel UHD Graphics 770'
    'i5-12'  = 'Intel UHD Graphics 730'
    'i3-12'  = 'Intel UHD Graphics 730'
    # Intel 11th gen
    'i9-11'  = 'Intel Iris Xe Graphics'
    'i7-11'  = 'Intel Iris Xe Graphics'
    'i5-11'  = 'Intel Iris Xe Graphics'
    'i3-11'  = 'Intel UHD Graphics 750'
    # Intel 10th gen (Comet Lake — desktop)
    'i9-10'  = 'Intel UHD Graphics 630'
    'i7-10'  = 'Intel UHD Graphics 630'
    'i5-10'  = 'Intel UHD Graphics 630'
    'i3-10'  = 'Intel UHD Graphics 630'
    # Intel 9th gen
    'i9-9'   = 'Intel UHD Graphics 630'
    'i7-9'   = 'Intel UHD Graphics 630'
    'i5-9'   = 'Intel UHD Graphics 630'
    'i3-9'   = 'Intel UHD Graphics 630'
    # Intel 8th gen
    'i7-8'   = 'Intel UHD Graphics 630'
    'i5-8'   = 'Intel UHD Graphics 630'
    'i3-8'   = 'Intel UHD Graphics 630'
    # Intel 7th gen
    'i7-7'   = 'Intel HD Graphics 630'
    'i5-7'   = 'Intel HD Graphics 630'
    'i3-7'   = 'Intel HD Graphics 630'
    # Pentium / Celeron (обычно iGPU есть)
    'Pentium Gold G6' = 'Intel UHD Graphics 610'
    'Celeron G5'      = 'Intel UHD Graphics 610'
    # AMD Ryzen (встроенная графика только у G-серии)
    'Ryzen 9 7'  = 'нет iGPU (без суффикса G)'
    'Ryzen 7 7'  = 'нет iGPU (без суффикса G)'
    'Ryzen 5 7'  = 'нет iGPU (без суффикса G)'
    'Ryzen 3 7'  = 'нет iGPU (без суффикса G)'
    'Ryzen 9 5'  = 'нет iGPU (без суффикса G)'
    'Ryzen 7 5'  = 'нет iGPU (без суффикса G)'
    'Ryzen 5 5'  = 'нет iGPU (без суффикса G)'
    'Ryzen 3 5'  = 'нет iGPU (без суффикса G)'
    '5700G'  = 'AMD Radeon Graphics (Vega 8)'
    '5600G'  = 'AMD Radeon Graphics (Vega 7)'
    '5500G'  = 'AMD Radeon Graphics (Vega 6)'
    '5300G'  = 'AMD Radeon Graphics (Vega 6)'
    '3400G'  = 'AMD Radeon RX Vega 11'
    '3200G'  = 'AMD Radeon RX Vega 8'
    '3000G'  = 'AMD Radeon RX Vega 4'
}

function Get-ExpectedIgpu {
    param([string]$CpuName)
    # Суффикс F = без iGPU (Intel)
    if ($CpuName -match '\bF\b' -or $CpuName -match '-\d+F\b') {
        return $null  # нет iGPU
    }
    foreach ($key in $script:CpuIgpuMap.Keys) {
        if ($CpuName -match [regex]::Escape($key)) {
            $val = $script:CpuIgpuMap[$key]
            if ($val -match 'нет iGPU|no iGPU') { return $null }
            return $val
        }
    }
    return '?'  # неизвестно
}

function Resolve-WindowsErrorCode {
    param([string]$Code)

    if ($null -eq $Code) { return $null }

    $s = $Code.Trim()
    if ([string]::IsNullOrWhiteSpace($s)) { return $null }

    if ($s -match '^0[xX]([0-9A-Fa-f]{1,8})$') {
        $n = [System.Convert]::ToUInt32($Matches[1], 16)
        return '0x{0:X8}' -f $n
    }

    if ($s -match '^[0-9A-Fa-f]{8}$') {
        $n = [System.Convert]::ToUInt32($s, 16)
        return '0x{0:X8}' -f $n
    }

    if ($s -match '^[0-9A-Fa-f]{1,7}$' -and $s -match '[A-Fa-f]') {
        $n = [System.Convert]::ToUInt32($s, 16)
        return '0x{0:X8}' -f $n
    }

    if ($s -match '^-?\d+$') {
        $n = [int64]$s

        if ($n -lt 0) {
            $n = $n + 4294967296
        }

        if ($n -ge 0 -and $n -le 4294967295) {
            return '0x{0:X8}' -f ([uint32]$n)
        }

        return $null
    }

    return $null
}

$script:WindowsErrorsDB = @{
    '0xC004C003' = @{
        Category = 'Activation'
        RU = @{
            Title   = 'Ключ заблокирован сервером активации Microsoft'
            Meaning = 'Microsoft отклонила ключ — он в чёрном списке активации.'
            Causes  = "• Ключ отозван или слит в общий доступ`n• Превышен лимит активаций`n• Ключ не подходит к редакции Windows"
            Actions = "1. Не повторяйте активацию этим же ключом`n2. Проверьте редакцию — ключ и Windows должны совпадать`n3. Используйте другой ключ или цифровую лицензию`n4. При легальной покупке — обратитесь к продавцу или Microsoft"
        }
        EN = @{
            Title   = 'Key blocked by Microsoft activation server'
            Meaning = 'Microsoft rejected the key — it is blacklisted.'
            Causes  = "• Key revoked or leaked publicly`n• Activation limit exceeded`n• Key does not match Windows edition"
            Actions = "1. Do not retry activation with the same key`n2. Check edition — key and Windows must match`n3. Use a different key or digital license`n4. If purchased legitimately — contact your vendor or Microsoft"
        }
    }
    '0xC004C008' = @{
        Category = 'Activation'
        RU = @{
            Title   = 'Превышен лимит активаций ключа'
            Meaning = 'Ключ уже использован слишком много раз.'
            Causes  = "• Лимит активаций исчерпан`n• Ключ использован на других ПК`n• Ключ не предназначен для этого устройства"
            Actions = "1. Используйте другой ключ`n2. Проверьте тип лицензии OEM/Retail/Volume`n3. Если ключ куплен легально — обратитесь к продавцу или Microsoft"
        }
        EN = @{
            Title   = 'Product key activation limit exceeded'
            Meaning = 'The key has been used too many times.'
            Causes  = "• Activation limit exhausted`n• Key used on other PCs`n• Key is not intended for this device"
            Actions = "1. Use a different key`n2. Check license type OEM/Retail/Volume`n3. If purchased legitimately — contact your vendor or Microsoft"
        }
    }
    '0xC004C020' = @{
        Category = 'Activation / MAK'
        RU = @{
            Title   = 'Лимит MAK-ключа исчерпан'
            Meaning = 'MAK-ключ достиг предельного числа активаций.'
            Causes  = "• Ключ активирован на максимальном числе устройств`n• Корпоративный лимит исчерпан"
            Actions = "1. Обратитесь в Microsoft Volume Licensing`n2. Запросите увеличение лимита`n3. Используйте другой MAK или KMS"
        }
        EN = @{
            Title   = 'MAK activation limit exhausted'
            Meaning = 'The MAK key has reached its activation limit.'
            Causes  = "• Key activated on the maximum number of devices`n• Volume activation limit exhausted"
            Actions = "1. Contact Microsoft Volume Licensing`n2. Request a limit increase`n3. Use another MAK or KMS"
        }
    }
    '0xC004F074' = @{
        Category = 'Activation / KMS'
        RU = @{
            Title   = 'KMS-хост недоступен'
            Meaning = 'Клиент не смог подключиться к KMS-серверу за отведённое время.'
            Causes  = "• KMS-сервер выключен или недоступен`n• Неверный адрес или порт KMS`n• Брандмауэр блокирует порт 1688"
            Actions = "1. Проверьте доступность KMS-сервера по сети`n2. Убедитесь, что порт 1688 открыт`n3. Проверьте: slmgr /skms <адрес>, затем slmgr /ato`n4. На изолированных машинах — используйте MAK-ключ"
        }
        EN = @{
            Title   = 'KMS host unavailable'
            Meaning = 'The client could not reach the KMS server within the timeout.'
            Causes  = "• KMS server is off or unreachable`n• Wrong KMS address or port`n• Firewall blocks port 1688"
            Actions = "1. Verify KMS server network reachability`n2. Ensure port 1688 is open`n3. Check: slmgr /skms <address>, then slmgr /ato`n4. On isolated machines — use a MAK key"
        }
    }
    '0x80070005' = @{
        Category = 'System / Access'
        RU = @{
            Title   = 'Отказано в доступе'
            Meaning = 'Операции отказано из-за недостаточных прав.'
            Causes  = "• Утилита запущена без прав администратора`n• Политика безопасности блокирует операцию`n• Ресурс заблокирован другим процессом"
            Actions = "1. Запустите Helper от имени администратора`n2. Проверьте политики (GPO, UAC)`n3. Перезагрузитесь и повторите операцию"
        }
        EN = @{
            Title   = 'Access denied'
            Meaning = 'The operation was denied due to insufficient permissions.'
            Causes  = "• Tool not run as administrator`n• Security policy blocks the operation`n• Resource locked by another process"
            Actions = "1. Run the Helper as administrator`n2. Check policies (GPO, UAC)`n3. Reboot and retry the operation"
        }
    }
    '0x8004FE94' = @{
        Category = 'Activation / Online'
        RU = @{
            Title   = 'Онлайн-активация отклонена (slmgr)'
            Meaning = 'Microsoft отклонил запрос slmgr /ato через legacy SOAP API. Ключ может быть рабочим — тот же ключ может активироваться через современный механизм SLUI (Settings → Activation).'
            Causes  = "• Ключ несовместим с legacy-эндпоинтом активации`n• Retail-ключ, требующий современного пути активации`n• Временная серверная блокировка на стороне Microsoft"
            Actions = "1. Нажмите «Исправить активацию» — запустит мастер диагностики Windows (msdt)`n2. Или: Параметры → Активация — ключ уже установлен, вводить повторно не нужно`n3. Ключ рабочий: проблема в механизме slmgr, не в ключе"
        }
        EN = @{
            Title   = 'Online activation rejected (slmgr)'
            Meaning = 'Microsoft rejected the slmgr /ato request via the legacy SOAP API. The key may be valid — the same key may activate via the modern SLUI mechanism (Settings → Activation).'
            Causes  = "• Key incompatible with the legacy activation endpoint`n• Retail key requiring the modern activation path`n• Temporary server-side block by Microsoft"
            Actions = "1. Click «Troubleshoot Activation» — runs the Windows Activation Troubleshooter (msdt)`n2. Or: Settings → Activation — key is already installed, no need to re-enter`n3. The key is likely valid: the issue is with slmgr, not the key itself"
        }
    }
    '0x80072EFE' = @{
        Category = 'Activation / Network'
        RU = @{
            Title   = 'Разрыв соединения с сервером активации'
            Meaning = 'TCP-соединение с сервером активации Microsoft было прервано во время запроса.'
            Causes  = "• Нестабильное интернет-соединение`n• Прокси-сервер или брандмауэр разрывает соединение`n• Временная недоступность серверов Microsoft`n• VPN или антивирус блокирует трафик"
            Actions = "1. Проверьте подключение к интернету`n2. Нажмите «Проверить сервер активации» в Helper`n3. Временно отключите VPN или прокси и повторите`n4. Подождите 1-2 минуты и попробуйте снова"
        }
        EN = @{
            Title   = 'Connection to activation server dropped'
            Meaning = 'The TCP connection to Microsoft activation server was dropped during the request.'
            Causes  = "• Unstable internet connection`n• Proxy or firewall interrupts the connection`n• Temporary Microsoft server unavailability`n• VPN or antivirus blocking the traffic"
            Actions = "1. Check your internet connection`n2. Click «Check Activation Server» in Helper`n3. Temporarily disable VPN or proxy and retry`n4. Wait 1-2 minutes and try again"
        }
    }
    '0x80070002' = @{
        Category = 'System / File'
        RU = @{
            Title   = 'Файл не найден'
            Meaning = 'Система не нашла указанный файл или компонент.'
            Causes  = "• Системный файл удалён или повреждён`n• Отсутствует компонент Windows`n• Повреждённый образ системы"
            Actions = "1. Запустите SFC /scannow`n2. Запустите DISM /Online /Cleanup-Image /RestoreHealth`n3. Если не помогает — переустановите Windows"
        }
        EN = @{
            Title   = 'File not found'
            Meaning = 'The system cannot find the specified file or component.'
            Causes  = "• System file deleted or corrupted`n• Missing Windows component`n• Corrupted system image"
            Actions = "1. Run SFC /scannow`n2. Run DISM /Online /Cleanup-Image /RestoreHealth`n3. If unresolved — reinstall Windows"
        }
    }
    '0x800F081F' = @{
        Category = 'DISM / SFC'
        RU = @{
            Title   = 'Источник файлов не найден'
            Meaning = 'DISM не смог найти исходные файлы для восстановления компонентов.'
            Causes  = "• Нет подключения к Windows Update`n• Не указан локальный источник (WIM/ISO)`n• Повреждена локальная база компонентов"
            Actions = "1. Подключитесь к интернету и повторите`n2. Укажите источник: DISM /Source:D:\sources\install.wim`n3. Или: DISM /Online /Cleanup-Image /RestoreHealth /LimitAccess"
        }
        EN = @{
            Title   = 'Source files not found'
            Meaning = 'DISM could not find source files to restore components.'
            Causes  = "• No connection to Windows Update`n• No local source specified (WIM/ISO)`n• Local component store corrupted"
            Actions = "1. Connect to internet and retry`n2. Specify source: DISM /Source:D:\sources\install.wim`n3. Or: DISM /Online /Cleanup-Image /RestoreHealth /LimitAccess"
        }
    }
    '0x8024402C' = @{
        Category = 'Windows Update'
        RU = @{
            Title   = 'Windows Update: сеть или прокси недоступны'
            Meaning = 'Служба обновлений не смогла подключиться к серверам Microsoft.'
            Causes  = "• Неверные настройки прокси`n• Брандмауэр или антивирус блокирует WU`n• DNS-проблема или нет интернета"
            Actions = "1. Сбросьте прокси: netsh winhttp reset proxy`n2. Проверьте DNS и интернет`n3. Временно отключите сторонний антивирус`n4. Сбросьте WU: net stop wuauserv, удалите C:\Windows\SoftwareDistribution"
        }
        EN = @{
            Title   = 'Windows Update: network or proxy unavailable'
            Meaning = 'Windows Update service could not reach Microsoft servers.'
            Causes  = "• Incorrect proxy settings`n• Firewall or antivirus blocking WU`n• DNS issue or no internet"
            Actions = "1. Reset proxy: netsh winhttp reset proxy`n2. Check DNS and internet`n3. Temporarily disable third-party antivirus`n4. Reset WU: net stop wuauserv, delete C:\Windows\SoftwareDistribution"
        }
    }
    '0xC0000225' = @{
        Category = 'Boot / BCD'
        RU = @{
            Title   = 'Объект не найден (BCD / загрузка)'
            Meaning = 'Windows не нашла запись BCD при загрузке — система не может стартовать.'
            Causes  = "• BCD повреждён или отсутствует`n• Изменён раздел EFI или MBR`n• Изменение RAID/VMD конфигурации`n• Клонирование на другой диск"
            Actions = "1. Загрузитесь с установочного носителя Windows`n2. Восстановление → Командная строка`n3. bootrec /fixmbr, bootrec /fixboot, bootrec /rebuildbcd`n4. Для EFI: bcdboot C:\Windows /s S: /f UEFI"
        }
        EN = @{
            Title   = 'Object not found (BCD / boot)'
            Meaning = 'Windows could not find a BCD entry at boot — system cannot start.'
            Causes  = "• BCD missing or corrupted`n• EFI partition or MBR modified`n• RAID/VMD configuration change`n• Cloned to a different disk"
            Actions = "1. Boot from Windows installation media`n2. Recovery → Command Prompt`n3. bootrec /fixmbr, bootrec /fixboot, bootrec /rebuildbcd`n4. For EFI: bcdboot C:\Windows /s S: /f UEFI"
        }
    }
    '0xC004F050' = @{
        Category = 'Activation'
        RU = @{
            Title   = 'Ключ продукта недействителен'
            Meaning = 'Служба лицензирования не признала ключ.'
            Causes  = "• Опечатка при вводе`n• Ключ скомпрометирован или нелегальный`n• Ключ не подходит к сборке Windows"
            Actions = "1. Перепроверьте ключ посимвольно`n2. Используйте ключ из официального источника`n3. Введите ключ через: slmgr /ipk <ключ>"
        }
        EN = @{
            Title   = 'Product key is invalid'
            Meaning = 'The Software Licensing Service does not recognise the key.'
            Causes  = "• Typo when entering the key`n• Key is compromised or illegal`n• Key does not match the Windows build"
            Actions = "1. Re-check the key character by character`n2. Use a key from an official source`n3. Enter the key via: slmgr /ipk <key>"
        }
    }
    '0xC004F025' = @{
        Category = 'Activation / Access'
        RU = @{
            Title   = 'Отказано в доступе к службе лицензирования'
            Meaning = 'Операция лицензирования отклонена — требуется запуск от имени администратора.'
            Causes  = "• Нет прав администратора`n• UAC, GPO или политика безопасности блокирует доступ`n• Служба лицензирования Software Protection недоступна"
            Actions = "1. Запустите Helper от имени администратора`n2. Повторите: slmgr /ipk <ключ> или slmgr /ato`n3. Проверьте UAC и групповые политики (gpedit.msc)`n4. SFC /scannow, затем DISM /Online /Cleanup-Image /RestoreHealth"
        }
        EN = @{
            Title   = 'Access denied to licensing service'
            Meaning = 'The licensing operation was rejected — administrator rights are required.'
            Causes  = "• No administrator rights`n• UAC, GPO or security policy blocks access`n• Software Protection licensing service is unavailable"
            Actions = "1. Run the Helper as administrator`n2. Retry: slmgr /ipk <key> or slmgr /ato`n3. Check UAC and Group Policy (gpedit.msc)`n4. SFC /scannow, then DISM /Online /Cleanup-Image /RestoreHealth"
        }
    }
    '0xC004C060' = @{
        Category = 'Activation'
        RU = @{
            Title   = 'Ключ заблокирован или отклонён Microsoft'
            Meaning = 'Сервер активации отклонил ключ — он заблокирован или не подходит.'
            Causes  = "• Ключ отозван или заблокирован Microsoft`n• Несоответствие редакции ключа и Windows`n• Несовпадение типа OEM/Retail/Volume`n• Серый, перепроданный или скомпрометированный ключ"
            Actions = "1. Проверьте редакцию: winver`n2. Проверьте тип ключа: OEM/Retail/Volume/MAK`n3. Используйте другой действительный ключ`n4. При легальной покупке — обратитесь к продавцу или Microsoft"
        }
        EN = @{
            Title   = 'Key blocked or rejected by Microsoft'
            Meaning = 'The activation server rejected the key — it is blocked or not applicable.'
            Causes  = "• Key revoked or blocked by Microsoft`n• Edition mismatch between key and Windows`n• OEM/Retail/Volume type mismatch`n• Grey-market, resold or compromised key"
            Actions = "1. Check edition: winver`n2. Check key type: OEM/Retail/Volume/MAK`n3. Use a different valid key`n4. If purchased legitimately — contact your vendor or Microsoft"
        }
    }
    '0xC004F012' = @{
        Category = 'Activation'
        RU = @{
            Title   = 'Данные лицензирования не найдены или повреждены'
            Meaning = 'Служба лицензирования не нашла или не смогла прочитать данные лицензии.'
            Causes  = "• Повреждён licensing store или tokens.dat`n• Некорректный clone/sysprep-образ`n• Ключ не установлен или запись лицензии повреждена`n• Ошибка после смены редакции Windows"
            Actions = "1. Проверьте статус: slmgr /dlv`n2. Установите ключ заново: slmgr /ipk <ключ>`n3. Активируйте: slmgr /ato`n4. SFC /scannow`n5. DISM /Online /Cleanup-Image /RestoreHealth`n6. Проверьте корректность подготовки образа (sysprep)"
        }
        EN = @{
            Title   = 'Licensing data not found or corrupted'
            Meaning = 'The licensing service could not find or read the license data.'
            Causes  = "• Licensing store or tokens.dat corrupted`n• Incorrect clone/sysprep image`n• Key not installed or license entry corrupted`n• Error after Windows edition change"
            Actions = "1. Check status: slmgr /dlv`n2. Re-enter the key: slmgr /ipk <key>`n3. Activate: slmgr /ato`n4. SFC /scannow`n5. DISM /Online /Cleanup-Image /RestoreHealth`n6. Verify image preparation (sysprep) is correct"
        }
    }
    '0x80073712' = @{
        Category = 'DISM / System'
        RU = @{
            Title   = 'Хранилище компонентов повреждено'
            Meaning = 'Файлы компонентов Windows повреждены или отсутствуют.'
            Causes  = "• Обновление или восстановление прервано`n• Ошибки диска или файловой системы`n• Стороннее ПО повредило системные файлы"
            Actions = "1. DISM /Online /Cleanup-Image /CheckHealth`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. После DISM: SFC /scannow`n4. Проверьте диск: chkdsk C: /f /r"
        }
        EN = @{
            Title   = 'Component store corrupted'
            Meaning = 'Windows component files are corrupted or missing.'
            Causes  = "• Update or recovery was interrupted`n• Disk or file system errors`n• Third-party software damaged system files"
            Actions = "1. DISM /Online /Cleanup-Image /CheckHealth`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. After DISM: SFC /scannow`n4. Check disk: chkdsk C: /f /r"
        }
    }
    '0x800F0922' = @{
        Category = 'Windows Update / Setup'
        RU = @{
            Title   = 'Установка обновления не завершена'
            Meaning = 'Windows не смогла завершить установку обновления или компонента.'
            Causes  = "• VPN или прокси блокирует соединение`n• Недостаточно места на диске (нужно ≥ 20 ГБ)`n• Повреждено хранилище компонентов`n• Раздел EFI или System Reserved слишком мал или повреждён"
            Actions = "1. Отключите VPN и прокси на время обновления`n2. Освободите ≥ 20 ГБ на диске C:`n3. DISM /Online /Cleanup-Image /RestoreHealth`n4. Проверьте раздел EFI/System Reserved (diskpart → list partition)`n5. Перезагрузитесь и повторите"
        }
        EN = @{
            Title   = 'Update installation not completed'
            Meaning = 'Windows could not complete the update or component installation.'
            Causes  = "• VPN or proxy blocking the connection`n• Insufficient disk space (need ≥ 20 GB)`n• Component store corrupted`n• EFI or System Reserved partition is too small or corrupted"
            Actions = "1. Disconnect VPN and proxy during update`n2. Free ≥ 20 GB on drive C:`n3. DISM /Online /Cleanup-Image /RestoreHealth`n4. Check EFI/System Reserved partition (diskpart → list partition)`n5. Reboot and retry"
        }
    }
    '0x800F0906' = @{
        Category = 'DISM / Windows Update'
        RU = @{
            Title   = 'Исходные файлы не удалось загрузить'
            Meaning = 'DISM не смог скачать файлы восстановления с серверов Windows Update.'
            Causes  = "• Нет доступа к интернету или WU заблокирован`n• Прокси или брандмауэр блокирует DISM`n• Повреждён кэш CBS"
            Actions = "1. Проверьте интернет-соединение`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. С локальным ISO: DISM /Source:D:\sources\install.wim /LimitAccess`n4. net stop wuauserv, удалите C:\Windows\SoftwareDistribution"
        }
        EN = @{
            Title   = 'Source files could not be downloaded'
            Meaning = 'DISM could not download repair files from Windows Update servers.'
            Causes  = "• No internet or Windows Update is blocked`n• Proxy or firewall blocking DISM`n• CBS cache corrupted"
            Actions = "1. Check internet connection`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. With local ISO: DISM /Source:D:\sources\install.wim /LimitAccess`n4. net stop wuauserv, delete C:\Windows\SoftwareDistribution"
        }
    }
    '0x8007000D' = @{
        Category = 'DISM / System'
        RU = @{
            Title   = 'Недопустимые данные'
            Meaning = 'Операция завершилась из-за повреждённых данных в компоненте системы.'
            Causes  = "• Повреждён журнал CBS или хранилище компонентов`n• Некорректные параметры команды DISM`n• Ошибка диска или ОЗУ"
            Actions = "1. chkdsk C: /f /r`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. Проверьте ОЗУ: mdsched.exe`n4. При повторении — переустановите Windows"
        }
        EN = @{
            Title   = 'Invalid data'
            Meaning = 'The operation failed due to corrupted data in a system component.'
            Causes  = "• CBS log or component store corrupted`n• Incorrect DISM parameters`n• Disk or RAM error"
            Actions = "1. chkdsk C: /f /r`n2. DISM /Online /Cleanup-Image /RestoreHealth`n3. Check RAM: mdsched.exe`n4. If repeated — reinstall Windows"
        }
    }
    '0x80070003' = @{
        Category = 'System / File'
        RU = @{
            Title   = 'Путь не найден'
            Meaning = 'Система не нашла указанный путь к файлу или папке.'
            Causes  = "• Папка удалена или переименована`n• Повреждена структура системных директорий`n• Ошибка пути при обновлении или восстановлении"
            Actions = "1. SFC /scannow`n2. Проверьте права на C:\Windows`n3. DISM /Online /Cleanup-Image /RestoreHealth`n4. Освободите место на диске и повторите"
        }
        EN = @{
            Title   = 'Path not found'
            Meaning = 'The system could not find the specified path.'
            Causes  = "• Folder deleted or renamed`n• System directory structure corrupted`n• Incorrect path during update or recovery"
            Actions = "1. SFC /scannow`n2. Check permissions on C:\Windows`n3. DISM /Online /Cleanup-Image /RestoreHealth`n4. Free disk space and retry"
        }
    }
    '0x80240034' = @{
        Category = 'Windows Update'
        RU = @{
            Title   = 'Ошибка загрузки обновления'
            Meaning = 'Windows Update не смог скачать обновление.'
            Causes  = "• Нестабильное интернет-соединение`n• Серверы WU временно недоступны`n• Брандмауэр или антивирус блокирует загрузку`n• Повреждён кэш Windows Update"
            Actions = "1. Проверьте интернет-соединение`n2. net stop wuauserv → удалите C:\Windows\SoftwareDistribution → net start wuauserv`n3. Временно отключите сторонний антивирус`n4. Повторите через некоторое время"
        }
        EN = @{
            Title   = 'Update download failed'
            Meaning = 'Windows Update failed to download the update.'
            Causes  = "• Unstable internet connection`n• WU servers temporarily unavailable`n• Firewall or antivirus blocking download`n• Windows Update cache corrupted"
            Actions = "1. Check internet connection`n2. net stop wuauserv → delete C:\Windows\SoftwareDistribution → net start wuauserv`n3. Temporarily disable third-party antivirus`n4. Retry after some time"
        }
    }
    '0x8007007B' = @{
        Category = 'Activation / KMS'
        RU = @{
            Title   = 'Ошибка DNS/KMS или недопустимый путь'
            Meaning = 'KMS-сервер задан неверно, DNS не находит KMS, или указан недопустимый путь (DISM/Update).'
            Causes  = "• KMS-сервер задан неверно (slmgr /skms указывает несуществующий хост)`n• DNS не находит KMS-хост`n• KMS-ключ активируется без доступного KMS-хоста`n• Неверный или содержащий спецсимволы путь к источнику DISM/Update"
            Actions = "1. Проверьте статус: slmgr /dlv`n2. Проверьте KMS-сервер: slmgr /skms <сервер>`n3. Проверьте DNS: nslookup _vlmcs._tcp`n4. Если KMS не нужен — сбросьте: slmgr /ckms`n5. Для DISM/Update — проверьте путь к источнику на спецсимволы"
        }
        EN = @{
            Title   = 'DNS/KMS error or invalid path'
            Meaning = 'KMS server is misconfigured, DNS cannot resolve KMS, or an invalid path was specified (DISM/Update).'
            Causes  = "• KMS server misconfigured (slmgr /skms points to non-existent host)`n• DNS cannot resolve the KMS host`n• KMS key activated without an available KMS host`n• Invalid or special-character path for DISM/Update source"
            Actions = "1. Check status: slmgr /dlv`n2. Set KMS server: slmgr /skms <server>`n3. Check DNS: nslookup _vlmcs._tcp`n4. If KMS not needed — reset: slmgr /ckms`n5. For DISM/Update — verify source path has no special characters"
        }
    }
    '0xC000000F' = @{
        Category = 'Boot / BCD'
        RU = @{
            Title   = 'Файл загрузки не найден'
            Meaning = 'Windows не нашла файл, необходимый для загрузки системы.'
            Causes  = "• winload.exe удалён или повреждён`n• Запись BCD указывает на несуществующий раздел`n• Изменение разметки диска или клонирование`n• Смена режима Secure Boot"
            Actions = "1. Загрузитесь с установочного носителя Windows`n2. Восстановление → Командная строка`n3. bootrec /fixmbr && bootrec /fixboot && bootrec /rebuildbcd`n4. Для EFI: bcdboot C:\Windows /s S: /f UEFI"
        }
        EN = @{
            Title   = 'Boot file not found'
            Meaning = 'Windows could not find a file needed to boot the system.'
            Causes  = "• winload.exe deleted or corrupted`n• BCD entry points to a non-existent partition`n• Disk repartitioning or cloning`n• Secure Boot mode changed"
            Actions = "1. Boot from Windows installation media`n2. Recovery → Command Prompt`n3. bootrec /fixmbr && bootrec /fixboot && bootrec /rebuildbcd`n4. For EFI: bcdboot C:\Windows /s S: /f UEFI"
        }
    }
    '0x80070103' = @{
        Category = 'Drivers / Update'
        RU = @{
            Title   = 'Драйвер уже установлен'
            Meaning = 'Windows Update предлагает драйвер, который уже установлен или не применим.'
            Causes  = "• Данная версия драйвера уже в системе`n• Устройство не требует обновления`n• WU повторно предлагает совместимый драйвер"
            Actions = "1. Информационное сообщение — обычно можно игнорировать`n2. Если устройство не работает — установите драйвер вручную с сайта производителя`n3. Скройте обновление в Windows Update"
        }
        EN = @{
            Title   = 'Driver already installed'
            Meaning = 'Windows Update offered a driver already installed or not applicable.'
            Causes  = "• This driver version is already on the system`n• Device does not need an update`n• WU is re-offering a compatible driver"
            Actions = "1. Informational — usually safe to ignore`n2. If device not working — install driver manually from manufacturer's site`n3. Hide this update in Windows Update"
        }
    }
    '0x80004005' = @{
        Category = 'System'
        RU = @{
            Title   = 'Неопознанная ошибка'
            Meaning = 'Общая неспецифическая ошибка — причина определяется по контексту.'
            Causes  = "• Проблема с правами доступа к файлу или реестру`n• Повреждение системного компонента`n• Конфликт ПО или антивируса`n• Сетевая ошибка при обновлении или активации"
            Actions = "1. Запустите операцию от имени администратора`n2. Проверьте журнал событий: eventvwr.msc`n3. SFC /scannow и DISM /Online /Cleanup-Image /RestoreHealth`n4. Временно отключите сторонний антивирус"
        }
        EN = @{
            Title   = 'Unspecified error'
            Meaning = 'A generic non-specific error — cause determined from context.'
            Causes  = "• Permission issue with a file or registry key`n• System component corrupted`n• Software or antivirus conflict`n• Network error during update or activation"
            Actions = "1. Run the operation as administrator`n2. Check Event Log: eventvwr.msc`n3. SFC /scannow and DISM /Online /Cleanup-Image /RestoreHealth`n4. Temporarily disable third-party antivirus"
        }
    }
}

function Show-WindowsErrorsDialog {
    Write-Log (S 'LogWindowsErrors') -Level Step

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgWinErrTitle'
    $dlg.Size = New-Object System.Drawing.Size(580, 460)
    $dlg.MinimumSize = New-Object System.Drawing.Size(500, 400)
    $dlg.StartPosition = 'CenterParent'; $dlg.Font = $form.Font

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = S 'DlgWinErrInputLabel'
    $lbl.Location = New-Object System.Drawing.Point(12, 14)
    $lbl.Size = New-Object System.Drawing.Size(548, 20); $lbl.Anchor = 'Top,Left,Right'
    $dlg.Controls.Add($lbl)

    $tbInput = New-Object System.Windows.Forms.TextBox
    $tbInput.Location = New-Object System.Drawing.Point(12, 36)
    $tbInput.Size = New-Object System.Drawing.Size(430, 22); $tbInput.Anchor = 'Top,Left,Right'
    $tbInput.Font = New-Object System.Drawing.Font('Consolas', 10)
    $dlg.Controls.Add($tbInput)

    $btnDecode = New-Object System.Windows.Forms.Button
    $btnDecode.Text = S 'DlgWinErrDecode'
    $btnDecode.Location = New-Object System.Drawing.Point(450, 34)
    $btnDecode.Size = New-Object System.Drawing.Size(110, 26); $btnDecode.Anchor = 'Top,Right'
    $dlg.Controls.Add($btnDecode)

    $rtbResult = New-Object System.Windows.Forms.RichTextBox
    $rtbResult.Location = New-Object System.Drawing.Point(12, 68)
    $rtbResult.Size = New-Object System.Drawing.Size(548, 300); $rtbResult.Anchor = 'Top,Bottom,Left,Right'
    $rtbResult.ReadOnly = $true
    $rtbResult.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 46)
    $rtbResult.ForeColor = [System.Drawing.Color]::FromArgb(210, 210, 235)
    $rtbResult.Font = New-Object System.Drawing.Font('Consolas', 9)
    $rtbResult.BorderStyle = 'FixedSingle'
    $dlg.Controls.Add($rtbResult)

    $btnCopy = New-Object System.Windows.Forms.Button
    $btnCopy.Text = S 'DlgWinErrCopy'
    $btnCopy.Location = New-Object System.Drawing.Point(12, 378)
    $btnCopy.Size = New-Object System.Drawing.Size(110, 26); $btnCopy.Anchor = 'Bottom,Left'
    $dlg.Controls.Add($btnCopy)

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgWinErrClose'
    $btnClose.Location = New-Object System.Drawing.Point(450, 378)
    $btnClose.Size = New-Object System.Drawing.Size(110, 26); $btnClose.Anchor = 'Bottom,Right'
    $dlg.Controls.Add($btnClose)

    $btnDecode.Add_Click({
        $hex = Resolve-WindowsErrorCode -Code $tbInput.Text
        $rtbResult.Clear()
        if (-not $hex) { $rtbResult.AppendText((S 'DlgWinErrUnknown')); return }
        if (-not $script:WindowsErrorsDB.ContainsKey($hex)) {
            $rtbResult.AppendText("$hex`r`n$(S 'DlgWinErrUnknown')")
            return
        }
        $rec  = $script:WindowsErrorsDB[$hex]
        $lang = if ($script:Lang -eq 'EN') { $rec.EN } else { $rec.RU }
        $rtbResult.AppendText("$hex — $($lang.Title)`r`n[$($rec.Category)]`r`n`r`n")
        $rtbResult.AppendText("$(S 'DlgWinErrMeaning')`r`n$($lang.Meaning)`r`n`r`n")
        $rtbResult.AppendText("$(S 'DlgWinErrCauses')`r`n$($lang.Causes)`r`n`r`n")
        $rtbResult.AppendText("$(S 'DlgWinErrActions')`r`n$($lang.Actions)")
        $rtbResult.SelectionStart = 0; $rtbResult.ScrollToCaret()
    })

    $btnCopy.Add_Click({
        if ($rtbResult.Text) { [System.Windows.Forms.Clipboard]::SetText($rtbResult.Text) }
    })

    $btnClose.Add_Click({ $dlg.Close() })
    $dlg.AcceptButton = $btnDecode
    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
}

function Invoke-CpuGpuDiag {
    Write-Log (S 'LogCpuGpuDiag') -Level Step
    Write-Log ('=' * 60) -Level Muted -NoTimestamp

    # ── CPU ───────────────────────────────────────────────────────────────
    $cpuName = ''; $cpuCores = 0; $cpuThreads = 0; $cpuFreq = 0
    $cpuTemp = $null; $cpuLoad = $null
    try {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        $cpuName    = [string]$cpu.Name
        $cpuCores   = [int]$cpu.NumberOfCores
        $cpuThreads = [int]$cpu.NumberOfLogicalProcessors
        $cpuFreq    = [int]$cpu.MaxClockSpeed
        # Загрузка
        $cpuLoad = [int]$cpu.LoadPercentage
    } catch { }

    Write-Log (S 'LogCpuSection') -Level Step -NoTimestamp
    if ($cpuName) {
        Write-Log "  $(T 'Модель' 'Model'): $cpuName" -Level OK -NoTimestamp
        Write-Log "  $(T 'Ядра' 'Cores'): $cpuCores $(T 'физических' 'physical') / $cpuThreads $(T 'логических' 'logical')   $(T 'Частота' 'Clock'): $cpuFreq $(T 'МГц' 'MHz')" -Level OK -NoTimestamp
        if ($null -ne $cpuLoad) {
            $loadLvl = if ($cpuLoad -gt 85) { 'Error' } elseif ($cpuLoad -gt 60) { 'Warn' } else { 'OK' }
            Write-Log "  $(T 'Загрузка сейчас' 'Current load'): $cpuLoad%" -Level $loadLvl -NoTimestamp
        }
    } else { Write-Log (S 'LogCpuNoData') -Level Warn -NoTimestamp }

    # Температура через ACPI ThermalZone
    try {
        $zones = Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop
        if ($zones) {
            $tempK = ($zones | Measure-Object -Property CurrentTemperature -Maximum).Maximum
            $tempC = [math]::Round(($tempK / 10) - 273.15, 0)
            $tLvl  = if ($tempC -gt 90) { 'Error' } elseif ($tempC -gt 75) { 'Warn' } else { 'OK' }
            Write-Log "  $(T 'Температура' 'Temperature') (ACPI): $tempC °C" -Level $tLvl -NoTimestamp
            if ($tempC -gt 90) { Write-Log (S 'LogTempCritical') -Level Error -NoTimestamp }
        }
    } catch {
        Write-Log (S 'LogTempUnavail') -Level Muted -NoTimestamp
    }

    Write-Log '' -NoTimestamp

    # ── GPU / iGPU ────────────────────────────────────────────────────────
    Write-Log (S 'LogGpuSection') -Level Step -NoTimestamp
    $gpus = @()
    try {
        $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction Stop)
    } catch { Write-Log (T '  Не удалось получить список GPU' '  Could not get the GPU list') -Level Error -NoTimestamp }

    $iGpuFound = $false; $dGpuFound = $false; $iGpuObj = $null
    $genericFound = $false

    foreach ($g in $gpus) {
        $gName   = [string]$g.Name
        $gDriver = [string]$g.DriverVersion
        $gRamStr = Get-GpuMemoryText $g
        $gStatus = [string]$g.Status
        $gPnp    = [string]$g.PNPDeviceID

        # Определяем тип адаптера
        # Intel Arc бывает и встроенной (Core Ultra: «Intel(R) Arc(TM) Graphics», «Arc 140V/130V/140T»),
        # и дискретной (A380/A770/B580, Pro A40 и т.п.); прочие Arc — тип не определён
        $isIntelArc  = $gName -match 'Intel.*Arc'
        $isArcDisc   = $isIntelArc -and ($gName -match '\bArc(\(TM\))?\s+(Pro\s+)?[AB]\d{2,3}[A-Z]?\b')
        $isArcIgpu   = $isIntelArc -and -not $isArcDisc -and ($gName -match 'Arc(\(TM\))?\s+Graphics\s*$|\bArc(\(TM\))?\s+1\d{2}[VTH]\b')
        $isIntel   = ($gName -match 'Intel.*UHD|Intel.*HD|Intel.*Iris|Intel\(R\) Graphics' -and -not $isIntelArc) -or $isArcIgpu
        $isAmdIgpu = $gName -match 'Radeon.*Vega|AMD.*Radeon.*Graphics' -and $gName -notmatch 'RX \d{3,4}'
        $isNvidia  = $gName -match 'GeForce|Quadro|NVIDIA|RTX|GTX'
        $isAmdDisc = $gName -match 'Radeon RX|Radeon.*Pro'
        if ($isArcDisc) { $isNvidia = $false; $isAmdDisc = $false }
        $isGeneric = $gName -match 'Basic Display|Standard VGA|Базов'

        if ($isIntel -or $isAmdIgpu)  { $iGpuFound = $true; $iGpuObj = $g }
        if ($isNvidia -or $isAmdDisc -or $isArcDisc) { $dGpuFound = $true }
        if ($isGeneric)                { $genericFound = $true }

        # Уровень серьёзности
        $lvl = if ($isGeneric) { 'Warn' } elseif ($gStatus -ne 'OK' -and $gStatus) { 'Error' } else { 'OK' }
        $marker = if ($isIntel -or $isAmdIgpu) { '[iGPU]' } elseif ($isNvidia -or $isAmdDisc -or $isArcDisc) { '[dGPU]' } elseif ($isGeneric) { '[!!! ]' } else { '[GPU ]' }

        Write-Log "  $marker $gName" -Level $lvl -NoTimestamp
        Write-Log "         $(T 'Драйвер' 'Driver'): $gDriver   VRAM: $gRamStr   $(T 'Статус' 'Status'): $($gStatus)" -Level Muted -NoTimestamp

        # Проверяем наличие ошибок через PnP
        if ($gPnp) {
            try {
                $dev = Get-PnpDevice -InstanceId $gPnp -ErrorAction Stop
                if ($dev.Status -ne 'OK') {
                    Write-Log "         $(T 'Диспетчер устройств' 'Device Manager'): $($dev.Status) — $($dev.FriendlyName)" -Level Error -NoTimestamp
                }
                # Код проблемы
                $prob = (Get-PnpDeviceProperty -InstanceId $gPnp -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction Stop).Data
                if ($prob -and $prob -ne 0) {
                    Write-Log "         $(T 'Код проблемы' 'Problem code'): $prob — $(Convert-CmProblemCodeToText $prob)" -Level Error -NoTimestamp
                }
            } catch { }
        }
    }

    if ($gpus.Count -eq 0) {
        Write-Log (S 'LogGpuNoData') -Level Error -NoTimestamp
    }

    Write-Log '' -NoTimestamp

    # ── Анализ iGPU ───────────────────────────────────────────────────────
    Write-Log (S 'LogIgpuSection') -Level Step -NoTimestamp

    $expectedIgpu = if ($cpuName) { Get-ExpectedIgpu $cpuName } else { '?' }

    if ($expectedIgpu -eq $null) {
        Write-Log (S 'LogIgpuNoF') -Level OK -NoTimestamp
    } elseif ($iGpuFound) {
        Write-Log "  $(S 'LogIgpuFound') — $($iGpuObj.Name)" -Level OK -NoTimestamp
        if ($expectedIgpu -ne '?' -and $iGpuObj.Name -notmatch 'Intel|AMD|Radeon') {
            Write-Log "  $(T 'Ожидалось' 'Expected'): $expectedIgpu" -Level Muted -NoTimestamp
        }
        if ($genericFound) {
            Write-Log (S 'LogIgpuGenericWarn') -Level Warn -NoTimestamp
            Write-Log (S 'LogIgpuGenericFix') -Level Warn -NoTimestamp
        }
    } else {
        # iGPU НЕ найдена — это ключевой сценарий
        Write-Log (S 'LogIgpuNotVisible') -Level Error -NoTimestamp
        if ($expectedIgpu -ne '?') {
            Write-Log "  $(S 'LogIgpuExpected') $expectedIgpu" -Level Warn -NoTimestamp
        }

        if ($dGpuFound) {
            Write-Log '' -NoTimestamp
            Write-Log (S 'LogIgpuBiosCause') -Level Warn -NoTimestamp
            Write-Log (S 'LogIgpuBiosCheck') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuBiosLine1') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuBiosLine2') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuBiosLine3') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuBiosLine4') -Level Muted -NoTimestamp
            Write-Log '' -NoTimestamp
            Write-Log (S 'LogIgpuCode43') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuCode43b') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuCmos') -Level Muted -NoTimestamp
            Write-Log (S 'LogIgpuCmosB') -Level Muted -NoTimestamp
        } else {
            Write-Log (S 'LogIgpuNoDiscrete') -Level Error -NoTimestamp
        }
    }

    # ── POST-сигналы справка ─────────────────────────────────────────────
    Write-Log '' -NoTimestamp
    Write-Log (S 'LogPostSection') -Level Muted -NoTimestamp
    Write-Log (S 'LogPost1') -Level Muted -NoTimestamp
    Write-Log (S 'LogPost2') -Level Muted -NoTimestamp
    Write-Log (S 'LogPost3') -Level Muted -NoTimestamp
    Write-Log (S 'LogPost4') -Level Muted -NoTimestamp
    Write-Log ('=' * 60) -Level Muted -NoTimestamp
}

# ---------- Windows Diagnostics Dialog ----------
function Show-DiagnosticsDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text            = S 'DlgDiagTitle'
    # v7.26: the old diagnostic dialog used 80 px group boxes while the
    # second row of 30 px buttons ended at y=86 inside the group. On systems
    # with DPI/font scaling this clipped the lower buttons. Make the layout
    # explicitly taller and disable unnecessary scrolling.
    $dlg.Size            = New-Object System.Drawing.Size(700, 390)
    $dlg.MinimumSize     = New-Object System.Drawing.Size(700, 390)
    $dlg.StartPosition   = 'CenterParent'
    $dlg.Font            = $form.Font
    $dlg.AutoScroll      = $false

    function New-DiagGroup {
        param([string]$LabelKey, [int]$Top, [int]$Height)
        $gb = New-Object System.Windows.Forms.GroupBox
        $gb.Text     = S $LabelKey
        $gb.Location = New-Object System.Drawing.Point(12, $Top)
        $gb.Size     = New-Object System.Drawing.Size(660, $Height)
        $gb.Font     = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
        $dlg.Controls.Add($gb)
        return $gb
    }

    function New-DiagBtn {
        param([System.Windows.Forms.GroupBox]$Grp, [string]$LabelKey, [int]$Left, [int]$Top, [scriptblock]$Click)
        $btn = New-Object System.Windows.Forms.Button
        $btn.Text     = S $LabelKey
        $btn.Location = New-Object System.Drawing.Point($Left, $Top)
        $btn.Size     = New-Object System.Drawing.Size(310, 30)
        $btn.Font     = New-Object System.Drawing.Font('Segoe UI', 9)
        $btn.Add_Click($Click)
        $tip = S ($LabelKey -replace '^Btn', 'Tip')
        if ($tip) { $tooltip.SetToolTip($btn, $tip) }
        $Grp.Controls.Add($btn)
        return $btn
    }

    # ── Группа 1: Системные события ──────────────────────────────────────
    $g1 = New-DiagGroup 'DlgDiagGrpSystem' 8 92

    New-DiagBtn $g1 'BtnDiagEventLog' 10 22 {
        Write-Log (S 'LogDiagEventLog') -Level Step
        try {
            # Берём и ошибки и предупреждения за 7 дней
            $since   = (Get-Date).AddDays(-7)
            $entries = @(Get-EventLog -LogName System -EntryType Error,Warning -Newest 100 `
                         -After $since -ErrorAction Stop)

            if (-not $entries) {
                Write-Log (S 'LogEvtNoErrors') -Level OK
                return
            }

            $errors   = @($entries | Where-Object { $_.EntryType -eq 'Error' })
            $warnings = @($entries | Where-Object { $_.EntryType -eq 'Warning' })

            # ── Сводка ───────────────────────────────────────────────────
            Write-Log ('=' * 60) -Level Muted -NoTimestamp
            Write-Log (S 'LogEvtAnalysis') -Level Step -NoTimestamp
            Write-Log "  $(T 'Ошибок' 'Errors'): $($errors.Count)   $(T 'Предупреждений' 'Warnings'): $($warnings.Count)" -Level Warn -NoTimestamp

            # Определяем общую серьёзность
            if ($errors.Count -ge 10) {
                Write-Log (S 'LogEvtCritical') -Level Error -NoTimestamp
            } elseif ($errors.Count -ge 3) {
                Write-Log (S 'LogEvtWarning') -Level Warn -NoTimestamp
            } elseif ($errors.Count -ge 1) {
                Write-Log (S 'LogEvtMinor') -Level Muted -NoTimestamp
            } else {
                Write-Log (S 'LogEvtOk') -Level OK -NoTimestamp
            }
            Write-Log ('=' * 60) -Level Muted -NoTimestamp
            Write-Log '' -NoTimestamp

            # ── ТОП источников ошибок ────────────────────────────────────
            if ($errors.Count -gt 0) {
                Write-Log (S 'LogEvtTopErrors') -Level Error -NoTimestamp
                $grouped = $errors | Group-Object Source | Sort-Object Count -Descending | Select-Object -First 8
                foreach ($g in $grouped) {
                    $last = ($g.Group | Sort-Object TimeGenerated -Descending | Select-Object -First 1).TimeGenerated.ToString('dd.MM HH:mm')
                    $bar     = '#' * [math]::Min($g.Count, 20)
                    $cnt     = "$($g.Count)x".PadLeft(4)
                    $topEvId = ($g.Group | Select-Object -First 1).EventID
                    Write-Log "  $cnt  $bar  $($g.Name)" -Level Error -NoTimestamp
                    Write-Log "        $(T 'Последняя' 'Last'): $last   EventID: $topEvId" -Level Muted -NoTimestamp
                    $expl = Get-EventExplanation -EventID $topEvId -Source $g.Name
                    if ($expl) { Write-Log "        $($expl.Title) — $($expl.Desc)" -Level Step -NoTimestamp }
                }
                Write-Log '' -NoTimestamp
            }

            # ── ТОП источников предупреждений ────────────────────────────
            if ($warnings.Count -gt 0) {
                Write-Log (S 'LogEvtTopWarnings') -Level Warn -NoTimestamp
                $grpW = $warnings | Group-Object Source | Sort-Object Count -Descending | Select-Object -First 5
                foreach ($g in $grpW) {
                    $last = ($g.Group | Sort-Object TimeGenerated -Descending | Select-Object -First 1).TimeGenerated.ToString('dd.MM HH:mm')
                    $cnt  = "$($g.Count)x".PadLeft(4)
                    Write-Log "  $cnt  $($g.Name)   ($(T 'последняя' 'last'): $last)" -Level Warn -NoTimestamp
                }
                Write-Log '' -NoTimestamp
            }

            # ── Детали последних 10 ошибок ───────────────────────────────
            Write-Log (S 'LogEvtDetails') -Level Step -NoTimestamp
            $recent = $errors | Sort-Object TimeGenerated -Descending | Select-Object -First 10
            foreach ($e in $recent) {
                $date  = $e.TimeGenerated.ToString('dd.MM.yyyy HH:mm')
                $msgFull = ($e.Message -replace '\r?\n', ' ').Trim()
                # Первые 200 символов — этого достаточно для понимания
                $msgShort = if ($msgFull.Length -gt 200) { $msgFull.Substring(0, 200) + '...' } else { $msgFull }
                # Цвет по типу
                $lvl = if ($e.EntryType -eq 'Error') { 'Error' } else { 'Warn' }
                $marker = if ($e.EntryType -eq 'Error') { '[ERR]' } else { '[WRN]' }
                Write-Log "  $marker $date  ID:$($e.EventID)  [$($e.Source)]" -Level $lvl -NoTimestamp
                Write-Log "         $msgShort" -Level Muted -NoTimestamp
                # Объяснение из базы знаний
                $explain = Get-EventExplanation -EventID $e.EventID -Source $e.Source
                if ($explain) {
                    Write-Log "         $($explain.Title)" -Level Step -NoTimestamp
                    Write-Log "         $($explain.Desc)" -Level OK -NoTimestamp
                    if ($explain.Fix) {
                        Write-Log "         $(T 'Что делать' 'What to do'): $($explain.Fix)" -Level Warn -NoTimestamp
                    }
                }
                Write-Log '' -NoTimestamp
            }

            Write-Log ('=' * 60) -Level Muted -NoTimestamp

        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    } | Out-Null

    New-DiagBtn $g1 'BtnDiagActTrouble' 330 22 {
        Write-Log (S 'LogDiagActTrouble') -Level Step
        try {
            $msdt = Join-Path $System32Exe 'msdt.exe'
            Start-Process $msdt -ArgumentList '-id','WindowsActivationDiagnostic' -ErrorAction Stop
            Write-Log (S 'LogActTroubleOk') -Level OK
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    } | Out-Null

    # ── Группа 2: Файлы и память ─────────────────────────────────────────
    $g2 = New-DiagGroup 'DlgDiagGrpFiles' 108 92

    New-DiagBtn $g2 'BtnDiagSfc' 10 22 {
        Write-Log (S 'LogDiagSfc') -Level Step
        try {
            # Важно: не передавать C:\Windows\Sysnative\sfc.exe внутрь уже запущенного 64-bit cmd.
            # Sysnative виден только 32-битному процессу; из 64-bit cmd этот путь не существует.
            # Поэтому внутри cmd используем обычный %windir%\System32\sfc.exe.
            $cmdExe = Join-Path $System32Exe 'cmd.exe'
            $cmd = '%windir%\System32\sfc.exe /scannow & echo. & echo === SFC finished === & pause'
            Start-Process $cmdExe -ArgumentList @('/K', $cmd) -Verb RunAs -ErrorAction Stop
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    } | Out-Null

    New-DiagBtn $g2 'BtnDiagChkdsk' 330 22 {
        # Мини-диалог выбора: онлайн или при следующей загрузке
        $cd = New-Object System.Windows.Forms.Form
        $cd.Text = S 'DlgChkdskTitle'
        $cd.Size = New-Object System.Drawing.Size(420, 160)
        $cd.StartPosition = 'CenterParent'
        $cd.FormBorderStyle = 'FixedDialog'
        $cd.MaximizeBox = $false; $cd.MinimizeBox = $false
        $cd.Font = $form.Font

        $rbOnline = New-Object System.Windows.Forms.RadioButton
        $rbOnline.Text = S 'DlgChkdskOnline'
        $rbOnline.Location = New-Object System.Drawing.Point(12, 12)
        $rbOnline.Size = New-Object System.Drawing.Size(390, 22)
        $rbOnline.Checked = $true
        $cd.Controls.Add($rbOnline)

        $rbFull = New-Object System.Windows.Forms.RadioButton
        $rbFull.Text = S 'DlgChkdskFull'
        $rbFull.Location = New-Object System.Drawing.Point(12, 38)
        $rbFull.Size = New-Object System.Drawing.Size(390, 22)
        $cd.Controls.Add($rbFull)

        $btnRun = New-Object System.Windows.Forms.Button
        $btnRun.Text = S 'DlgChkdskRun'
        $btnRun.Location = New-Object System.Drawing.Point(12, 72)
        $btnRun.Size = New-Object System.Drawing.Size(190, 30)
        $btnRun.DialogResult = 'OK'
        $cd.Controls.Add($btnRun); $cd.AcceptButton = $btnRun

        $btnCancel = New-Object System.Windows.Forms.Button
        $btnCancel.Text = S 'DlgChkdskClose'
        $btnCancel.Location = New-Object System.Drawing.Point(212, 72)
        $btnCancel.Size = New-Object System.Drawing.Size(190, 30)
        $btnCancel.DialogResult = 'Cancel'
        $cd.Controls.Add($btnCancel); $cd.CancelButton = $btnCancel

        if ($cd.ShowDialog($dlg) -eq 'OK') {
            Write-Log (S 'LogDiagChkdsk') -Level Step
            $chkExe = Join-Path $System32Exe 'chkdsk.exe'
            # Фактический системный том (Windows не всегда на C:)
            $sysVol = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') } else { ([System.IO.Path]::GetPathRoot($env:SystemRoot)).TrimEnd('\') }
            if ($rbOnline.Checked) {
                # См. комментарий в SFC: внутри cmd нельзя использовать Sysnative-путь.
                $cmdExe = Join-Path $System32Exe 'cmd.exe'
                $cmd = "%windir%\System32\chkdsk.exe $sysVol /scan & echo. & echo === chkdsk finished === & pause"
                Start-Process $cmdExe -ArgumentList @('/K', $cmd) -ErrorAction Stop
            } else {
                # Запланировать chkdsk на системном диске:
                # 1. fsutil dirty set <том> — помечает диск как «грязный», Windows запустит chkdsk при загрузке
                # 2. Если пометка не подтверждена — chkntfs /c и запись в BootExecute
                # Каждый способ проверяется; перезагрузка предлагается только при подтверждённом результате.
                try {
                    $scheduled = $false
                    # Метод 0: сам chkdsk /r — системный том занят, поэтому chkdsk только записывает проверку на загрузку.
                    # Засчитываем, лишь если запись с /r появилась в BootExecute (ответ Y понимают не все языки Windows).
                    $smKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
                    Write-Log "  $(T 'Запускаю' 'Running'): chkdsk $sysVol /r" -Level Muted
                    & (Join-Path $System32Exe 'cmd.exe') /d /c "echo Y| %windir%\System32\chkdsk.exe $sysVol /r" 2>&1 | Out-Null
                    $bootR = @((Get-ItemProperty $smKey -ErrorAction Stop).BootExecute | Where-Object { $_ -match '(?i)autochk\b.*\s/r\b' })
                    if ($bootR.Count -gt 0) {
                        $scheduled = $true
                        Write-Log (S 'DlgChkdskScheduled') -Level OK
                        Write-Log "  $(T 'Полная проверка с поиском плохих секторов записана:' 'Full check with bad sector search is scheduled:') $($bootR -join '; ')" -Level OK -NoTimestamp
                    } else {
                    Write-Log "  $(T 'chkdsk /r не записался, ставлю обычную проверку: ошибки файловой системы исправит, плохие сектора не ищет.' 'chkdsk /r was not scheduled, using the regular check: it fixes file system errors but does not look for bad sectors.')" -Level Warn
                    # Метод 1: fsutil dirty set
                    $fsutil = Join-Path $System32Exe 'fsutil.exe'
                    Write-Log "  $(T 'Запускаю' 'Running'): fsutil dirty set $sysVol" -Level Muted
                    $r1 = & $fsutil dirty set $sysVol 2>&1
                    $ok1 = $LASTEXITCODE -eq 0

                    # Проверяем что диск помечен: «Volume - C: is Dirty» / «… is NOT Dirty»
                    $q = (& $fsutil dirty query $sysVol 2>&1 | Out-String)
                    $isDirty = ($q -match '(?i)\bis\s+dirty\b') -and ($q -notmatch '(?i)\bnot\s+dirty\b')
                    $isClean = ($q -match '(?i)\bnot\s+dirty\b')

                    if ($ok1 -and $isDirty) {
                        $scheduled = $true
                        Write-Log (S 'DlgChkdskScheduled') -Level OK
                        Write-Log "  $(T "Диск $sysVol помечен как требующий проверки (dirty bit), подтверждено fsutil dirty query." "Volume $sysVol is marked for check (dirty bit), confirmed by fsutil dirty query.")" -Level OK -NoTimestamp
                    } elseif ($ok1 -and -not $isClean) {
                        # Вывод fsutil не распознан (например, локализован) — пометка не подтверждена, но и не опровергнута
                        $scheduled = $true
                        Write-Log (S 'DlgChkdskScheduled') -Level OK
                        Write-Log "  $(T 'fsutil dirty set завершился успешно, но результат проверки не распознан:' 'fsutil dirty set succeeded, but the query result was not recognized:') $($q.Trim())" -Level Warn -NoTimestamp
                    } else {
                        if ($q.Trim()) { Write-Log "  fsutil: $($q.Trim())" -Level Muted -NoTimestamp }
                        # Метод 2: chkntfs /c как fallback
                        $chkntfs = Join-Path $System32Exe 'chkntfs.exe'
                        Write-Log "  $(T 'fsutil не сработал, пробую' 'fsutil did not work, trying') chkntfs /c $sysVol" -Level Warn
                        & $chkntfs /c $sysVol 2>&1 | Out-Null
                        $okNtfs = $LASTEXITCODE -eq 0

                        # Метод 3: напрямую в реестр BootExecute
                        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
                        $current = @((Get-ItemProperty $regPath -ErrorAction Stop).BootExecute)
                        $entry   = "autocheck autochk /r \??\$sysVol"
                        if ($current -notcontains $entry) {
                            Set-ItemProperty $regPath -Name BootExecute `
                                -Value (@($current) + $entry) -Type MultiString -Force -ErrorAction Stop
                        }
                        # Проверяем, что запись действительно есть
                        $after = @((Get-ItemProperty $regPath -ErrorAction Stop).BootExecute)
                        if ($after -contains $entry) {
                            $scheduled = $true
                            Write-Log (S 'DlgChkdskScheduled') -Level OK
                            Write-Log "  $(T 'Запись в BootExecute подтверждена:' 'BootExecute entry confirmed:') $entry" -Level OK -NoTimestamp
                        } elseif ($okNtfs) {
                            Write-Log "  $(T 'chkntfs /c завершился без ошибки, но запись в BootExecute не подтверждена.' 'chkntfs /c returned no error, but the BootExecute entry is not confirmed.')" -Level Warn -NoTimestamp
                        }
                    }
                    }

                    if (-not $scheduled) {
                        Write-Log "$(T 'Проверку диска запланировать не удалось.' 'Disk check could not be scheduled.') ($sysVol)" -Level Error
                    } else {
                        Write-Log "  $(T 'Перезагрузите компьютер — chkdsk запустится до загрузки Windows.' 'Restart the PC — chkdsk will run before Windows starts.')" -Level Warn
                        # Предлагаем перезагрузку
                        $reboot = [System.Windows.Forms.MessageBox]::Show(
                            $form,
                            (T "Проверка диска запланирована.`n`nПерезагрузить компьютер сейчас?" "Disk check is scheduled.`n`nRestart the computer now?"),
                            'chkdsk',
                            [System.Windows.Forms.MessageBoxButtons]::YesNo,
                            [System.Windows.Forms.MessageBoxIcon]::Question,
                            [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
                        if ($reboot -eq 'Yes') {
                            $shutExe = Join-Path $System32Exe 'shutdown.exe'
                            Start-Process $shutExe -ArgumentList '/r', '/t', '10' -ErrorAction Stop
                        }
                    }
                } catch {
                    Write-Log "$(T 'Ошибка планирования chkdsk:' 'chkdsk scheduling error:') $($_.Exception.Message)" -Level Error
                }
            }
        }
    } | Out-Null

    New-DiagBtn $g2 'BtnDiagMemory' 10 56 {
        Write-Log (S 'LogDiagMemory') -Level Step
        try {
            $mdExe = Join-Path $System32Exe 'mdsched.exe'
            Start-Process $mdExe -ErrorAction Stop
            Write-Log (S 'MsgMemoryScheduled') -Level OK
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    } | Out-Null

    # v7.94: Здоровье дисков (SMART) — только встроенные средства Windows
    # v7.97: данные — из общей функции Get-DiskHealthInfo (её же использует отчёт для клиента)
    New-DiagBtn $g2 'BtnDiagSmart' 330 56 {
        Write-Log (S 'LogDiagSmart') -Level Step
        try {
            $NA = [string](S 'SmartNA')
            $disks = Get-DiskHealthInfo
            if ($disks.Count -eq 0) {
                Write-Log (S 'SmartNoDisks') -Level Warn
                return
            }

            $lines = New-Object System.Collections.ArrayList
            $sep = '  ' + ('-' * 60)
            [void]$lines.Add("  $(S 'SmartRptTitle')")
            [void]$lines.Add("  $env:COMPUTERNAME  |  $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
            [void]$lines.Add('')

            $cntOk = 0; $cntWarn = 0; $cntBad = 0; $cntUnknown = 0
            foreach ($d in $disks) {
                switch ($d.Level) {
                    2       { $logLevel = 'Error'; $cntBad++ }
                    1       { $logLevel = 'Warn';  $cntWarn++ }
                    -1      { $logLevel = 'Warn';  $cntUnknown++ }
                    default { $logLevel = 'OK';    $cntOk++ }
                }
                $sizeStr = Convert-BytesToGBText $d.Size
                if (-not $sizeStr) { $sizeStr = $NA }
                $typeStr = if ($d.Type) { $d.Type } else { $NA }
                $predStr = if ($d.Predicted -eq $true) { [string](S 'SmartYes') } elseif ($d.Predicted -eq $false) { [string](S 'SmartNo') } else { $NA }
                $wearStr = if ($null -ne $d.Wear) { "$($d.Wear) %" } else { $NA }
                $tempStr = if ($null -ne $d.Temp) { "$($d.Temp) °C" } else { $NA }
                $hoursStr = if ($null -ne $d.Hours) { "$($d.Hours) $(S 'SmartHoursUnit')" } else { $NA }
                $cyclesStr = if ($null -ne $d.Cycles) { [string]$d.Cycles } else { $NA }
                $rErrStr = if ($null -ne $d.ReadErr) { [string]$d.ReadErr } else { $NA }
                $wErrStr = if ($null -ne $d.WriteErr) { [string]$d.WriteErr } else { $NA }

                $rows = @(
                    @((S 'SmartModel'),    $d.Model),
                    @((S 'SmartType'),     $typeStr),
                    @((S 'SmartSize'),     $sizeStr),
                    @((S 'SmartBus'),      $d.Bus),
                    @((S 'SmartHealth'),   $d.Health),
                    @((S 'SmartPredict'),  $predStr),
                    @((S 'SmartWear'),     $wearStr),
                    @((S 'SmartTemp'),     $tempStr),
                    @((S 'SmartHours'),    $hoursStr),
                    @((S 'SmartCycles'),   $cyclesStr),
                    @((S 'SmartReadErr'),  $rErrStr),
                    @((S 'SmartWriteErr'), $wErrStr)
                )

                $head = "$(S 'SmartDisk') $($d.Id): $($d.Model)"
                Write-Log $head -Level Step
                [void]$lines.Add($sep)
                [void]$lines.Add("  $head")
                [void]$lines.Add($sep)
                foreach ($r in $rows) {
                    $row = '  ' + ([string]$r[0]).PadRight(28) + ' ' + [string]$r[1]
                    Write-Log $row -NoTimestamp
                    [void]$lines.Add($row)
                }
                if (-not $d.HaveCounters) {
                    Write-Log "  $(S 'SmartNoCounters')" -Level Warn -NoTimestamp
                    [void]$lines.Add("  $(S 'SmartNoCounters')")
                }
                $vRow = "  $(S 'SmartVerdict'): $(Get-DiskVerdictText $d)"
                Write-Log $vRow -Level $logLevel -NoTimestamp
                [void]$lines.Add($vRow)
                [void]$lines.Add('')
            }

            $summary = ([string](S 'SmartSummary')).Replace('{0}', [string]$disks.Count).Replace('{1}', [string]$cntOk).Replace('{2}', [string]$cntWarn).Replace('{3}', [string]$cntBad).Replace('{4}', [string]$cntUnknown)
            $sumLevel = if ($cntBad -gt 0) { 'Error' } elseif ($cntWarn -gt 0 -or $cntUnknown -gt 0) { 'Warn' } else { 'OK' }
            Write-Log $summary -Level $sumLevel
            [void]$lines.Add($sep)
            [void]$lines.Add("  $summary")

            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = S 'SmartRptSaveTitle'
            $sfd.Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
            $sfd.FileName = "disk-health_$($env:COMPUTERNAME)_$(Get-Date -Format 'yyyy-MM-dd').txt"
            $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')
            if ($sfd.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                [System.IO.File]::WriteAllLines($sfd.FileName, $lines.ToArray(), (New-Object System.Text.UTF8Encoding $true))
                Write-Log (S 'SmartRptSaved') -Level OK
                Write-Log "  $($sfd.FileName)" -NoTimestamp
                Start-Process (Join-Path $System32Exe 'notepad.exe') -ArgumentList "`"$($sfd.FileName)`""
            }
            $sfd.Dispose()
        } catch { Write-Log "$(S 'LogException') [smart] $($_.Exception.Message)" -Level Error }
    } | Out-Null

    # ── Группа 3: Обновления и состояние ─────────────────────────────────
    $g3 = New-DiagGroup 'DlgDiagGrpUpdate' 208 92

    New-DiagBtn $g3 'BtnDiagWinUpdate' 10 22 {
        Write-Log (S 'LogDiagWinUpdate') -Level Step
        try {
            $hf = Get-HotFix -ErrorAction Stop | Sort-Object InstalledOn -Descending |
                  Select-Object -First 10
            if ($hf) {
                Write-Log (T 'Последние 10 обновлений:' 'Last 10 updates:') -Level OK
                foreach ($h in $hf) {
                    $date = if ($h.InstalledOn) { $h.InstalledOn.ToString('dd.MM.yyyy') } else { '???' }
                    Write-Log "  $date  $($h.HotFixID)  $($h.Description)" -Level Muted -NoTimestamp
                }
            } else { Write-Log (S 'MsgNoUpdates') -Level Warn }
            # Pending updates через WMI
            try {
                $wu = [wmiclass]'\\.\root\ccm\clientsdk:CCM_SoftwareUpdatesManager'
                Write-Log (T 'SCCM клиент обнаружен.' 'SCCM client detected.') -Level Muted
            } catch { }
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    } | Out-Null

    New-DiagBtn $g3 'BtnDiagPendingReboot' 330 22 {
        Write-Log (S 'LogDiagPendingReboot') -Level Step
        $pending = $false
        $reasons = @()
        # Windows Update
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {
            $pending = $true; $reasons += (T 'Windows Update требует перезагрузки' 'Windows Update requires a restart')
        }
        # CBS (Component Based Servicing — DISM/SFC)
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
            $pending = $true; $reasons += (T 'CBS/DISM требует перезагрузки' 'CBS/DISM requires a restart')
        }
        # PendingFileRenameOperations
        $pfro = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction SilentlyContinue).PendingFileRenameOperations
        if ($pfro) { $pending = $true; $reasons += "PendingFileRenameOperations: $($pfro.Count) $(T 'записей' 'entries')" }
        # Computer Rename
        $cr = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName' -ErrorAction SilentlyContinue).ComputerName
        $cn = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -ErrorAction SilentlyContinue).ComputerName
        if ($cr -and $cn -and $cr -ne $cn) { $pending = $true; $reasons += "$(T 'Переименование ПК ожидает' 'PC rename pending'): $cr -> $cn" }

        if ($pending) {
            foreach ($r in $reasons) { Write-Log "  [!] $r" -Level Warn -NoTimestamp }
            Write-Log (S 'MsgPendingYes') -Level Warn
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (S 'MsgPendingYes'), (S 'LogDiagPendingReboot'),
                [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
        } else {
            Write-Log (S 'MsgPendingNo') -Level OK
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (S 'MsgPendingNo'), (S 'LogDiagPendingReboot'),
                [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
        }
    } | Out-Null

    New-DiagBtn $g3 'BtnDiagBattery' 10 56 {
        Write-Log (S 'LogDiagBattery') -Level Step
        try {
            # ── powercfg reports (temp) ───────────────────────────────────
            # Уникальные имена: старый файл от прошлого запуска не может быть прочитан как новый отчёт
            $tmpId = (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
            $xmlPath  = Join-Path $env:TEMP "battery-report-helper_$tmpId.xml"
            $htmlPath = Join-Path $env:TEMP "battery-report-helper_$tmpId.html"
            $pfc = Join-Path $System32Exe 'powercfg.exe'
            & $pfc /batteryreport /xml    /output $xmlPath  2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) {
                Write-Log "powercfg /batteryreport /xml: $(T 'код возврата' 'exit code') $LASTEXITCODE" -Level Warn
                Remove-Item -LiteralPath $xmlPath -Force -ErrorAction SilentlyContinue
            }
            & $pfc /batteryreport         /output $htmlPath 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) {
                Write-Log "powercfg /batteryreport: $(T 'код возврата' 'exit code') $LASTEXITCODE" -Level Warn
                Remove-Item -LiteralPath $htmlPath -Force -ErrorAction SilentlyContinue
            }
            $xml = $null
            if (Test-Path $xmlPath) {
                try { $xml = [xml](Get-Content -Path $xmlPath -Encoding UTF8 -Raw -ErrorAction Stop) } catch { }
            }

            # ── WMI ───────────────────────────────────────────────────────
            $win32Bat  = try { Get-CimInstance Win32_Battery -ErrorAction Stop } catch { $null }
            $batStatic = try { Get-CimInstance -Namespace root\WMI -ClassName BatteryStaticData -ErrorAction Stop } catch { $null }
            $batStatus = try { Get-CimInstance -Namespace root\WMI -ClassName BatteryStatus -ErrorAction Stop } catch { $null }
            $batFull   = try { Get-CimInstance -Namespace root\WMI -ClassName BatteryFullChargedCapacity -ErrorAction Stop } catch { $null }

            # ── Detect no battery ─────────────────────────────────────────
            $xmlBat = $null
            if ($xml) { try { $xmlBat = $xml.BatteryReport.Batteries.Battery } catch { } }
            if (-not $win32Bat -and -not $batStatic -and -not $xmlBat) {
                Write-Log (S 'LogBatteryNA') -Level Warn
                if (Test-Path $xmlPath)  { Remove-Item $xmlPath  -Force -ErrorAction SilentlyContinue }
                if (Test-Path $htmlPath) { Remove-Item $htmlPath -Force -ErrorAction SilentlyContinue }
                return
            }

            # ── String shortcuts ──────────────────────────────────────────
            $NA   = S 'BatteryRptNA'
            $mwhU = S 'BatteryRptMwhUnit'
            $mwU  = S 'BatteryRptMwUnit'
            $mvU  = S 'BatteryRptMvUnit'
            $minU = S 'BatteryRptMinUnit'
            $hU   = S 'BatteryRptHUnit'

            # ── Battery static info ───────────────────────────────────────
            $model = $NA; $mfg = $NA; $chem = $NA; $cycles = $NA
            if ($xmlBat) {
                if ($xmlBat.Id)           { $model  = $xmlBat.Id }
                if ($xmlBat.Manufacturer -and $xmlBat.Manufacturer -ne '') { $mfg = $xmlBat.Manufacturer }
                if ($xmlBat.Chemistry)    { $chem   = $xmlBat.Chemistry }
                if ($xmlBat.CycleCount)   { try { if ([int]$xmlBat.CycleCount -gt 0) { $cycles = $xmlBat.CycleCount } } catch { } }
            }
            if ($model   -eq $NA -and $win32Bat)   { $model  = $win32Bat.Name }
            if ($mfg     -eq $NA -and $batStatic -and $batStatic.ManufactureName) { $mfg = $batStatic.ManufactureName }
            if ($cycles  -eq $NA -and $batStatic -and $batStatic.CycleCount -gt 0) { $cycles = [string]$batStatic.CycleCount }
            if ($chem    -eq $NA -and $win32Bat) {
                $chemMap = @{1='Other';2='Unknown';3='Lead Acid';4='NiCd';5='NiMH';6='Li-Ion';7='NiZn';8='Li-Polymer'}
                $c = $chemMap[[int]$win32Bat.Chemistry]; if ($c) { $chem = $c }
            }

            # ── Capacities ────────────────────────────────────────────────
            $designCap = 0; $fullCap = 0
            if ($xmlBat -and $xmlBat.DesignCapacity)      { try { $designCap = [int]$xmlBat.DesignCapacity }      catch { } }
            if ($xmlBat -and $xmlBat.FullChargeCapacity)  { try { $fullCap   = [int]$xmlBat.FullChargeCapacity }  catch { } }
            if ($designCap -eq 0 -and $batStatic  -and $batStatic.DesignedCapacity)     { try { $designCap = [int]$batStatic.DesignedCapacity }    catch { } }
            if ($fullCap   -eq 0 -and $batFull    -and $batFull.FullChargedCapacity)    { try { $fullCap   = [int]$batFull.FullChargedCapacity }    catch { } }
            if ($designCap -eq 0 -and $win32Bat   -and $win32Bat.DesignCapacity)        { try { $designCap = [int]$win32Bat.DesignCapacity }        catch { } }
            if ($fullCap   -eq 0 -and $win32Bat   -and $win32Bat.FullChargeCapacity)    { try { $fullCap   = [int]$win32Bat.FullChargeCapacity }    catch { } }
            $wearStr = $NA; $healthStr = $NA; $healthPct = $null
            if ($designCap -gt 0 -and $fullCap -gt 0) {
                try {
                    $healthPct = $fullCap / $designCap * 100
                    $wearPct   = [Math]::Max(0.0, (1 - $fullCap / $designCap) * 100)
                    $healthStr = "{0:F1} %" -f $healthPct
                    $wearStr   = "{0:F1} %" -f $wearPct
                } catch { Write-Log "$(S 'LogException') [battery:wear] $($_.Exception.Message)" -Level Error }
            }

            # ── Current state ─────────────────────────────────────────────
            $chargePct  = if ($win32Bat) { $win32Bat.EstimatedChargeRemaining } else { $null }
            $chargeMwh  = if ($batStatus -and $batStatus.RemainingCapacity -gt 0)  { [int]$batStatus.RemainingCapacity } else { $null }
            $dischargeR = if ($batStatus -and $batStatus.Discharging -and $batStatus.DischargeRate -gt 0) { [int]$batStatus.DischargeRate } else { $null }
            $voltMv     = if ($batStatus -and $batStatus.Voltage -gt 0)             { [int]$batStatus.Voltage }          else { $null }
            $runtimeMin = $null
            if ($win32Bat -and $win32Bat.EstimatedRunTime) {
                $rt = [int]$win32Bat.EstimatedRunTime
                if ($rt -gt 0 -and $rt -lt 71582) { $runtimeMin = $rt }
            }
            $statusStr = S 'BatteryRptStatUnknown'
            if ($batStatus) {
                if     ($batStatus.Charging)    { $statusStr = S 'BatteryRptStatCharging' }
                elseif ($batStatus.Discharging) { $statusStr = S 'BatteryRptStatDischarging' }
                elseif ($batStatus.PowerOnline) { $statusStr = S 'BatteryRptStatAC' }
            } elseif ($win32Bat) {
                $bs = [int]$win32Bat.BatteryStatus
                if ($bs -in @(6,7,8,9)) { $statusStr = S 'BatteryRptStatCharging' }
                elseif ($bs -eq 3)      { $statusStr = S 'BatteryRptStatAC' }
            }

            # ── Capacity history from XML ─────────────────────────────────
            $histLines = @()
            if ($xml) {
                try {
                    $hist = $xml.BatteryReport.CapacityHistory.CapacityEntry
                    if ($hist) {
                        foreach ($e in @($hist)) {
                            $sd = if ($e.startDate) { $e.startDate } else { '?' }
                            $fc = 0; $dc = 0
                            try { $fc = [int]$e.FullChargeCapacity } catch { }
                            try { $dc = [int]$e.DesignCapacity }     catch { }
                            $wp = $NA
                            if ($dc -gt 0 -and $fc -gt 0) {
                                $wpVal = [Math]::Max(0.0, (1 - $fc / $dc) * 100)
                                $wp = "{0:F1} %" -f $wpVal
                            }
                            $histLines += "  " + ([string]$sd).PadRight(12) + "  " + ([string]$fc).PadLeft(7) + " $mwhU   $(S 'BatteryRptWear'): $wp"
                        }
                    }
                } catch { }
            }

            # ── Life estimates ────────────────────────────────────────────
            $lifeLines = @()
            if ($xml) {
                try {
                    $les = $xml.BatteryReport.LifeEstimates.LifeEstimate
                    if ($les) {
                        $le100 = @($les) | Where-Object { $_.Capacity -eq '100' } | Select-Object -First 1
                        if (-not $le100) { $le100 = @($les) | Select-Object -First 1 }
                        if ($le100) {
                            $ah = 0; $am = 0; $sh = 0; $sm = 0
                            try { $ah = [int]$le100.ActiveHours }              catch { }
                            try { $am = [int]$le100.ActiveMinutes }            catch { }
                            try { $sh = [int]$le100.ConnectedStandbyHours }    catch { }
                            try { $sm = [int]$le100.ConnectedStandbyMinutes }  catch { }
                            if ($ah -gt 0 -or $am -gt 0) {
                                $lifeLines += "  " + ([string](S 'BatteryRptActiveEst')).PadRight(30) + " $ah $hU $am $minU"
                            }
                            if ($sh -gt 0 -or $sm -gt 0) {
                                $lifeLines += "  " + ([string](S 'BatteryRptStandby')).PadRight(30) + " $sh $hU $sm $minU"
                            }
                        }
                    }
                } catch { }
            }
            if ($lifeLines.Count -eq 0 -and $null -ne $runtimeMin) {
                try {
                    $rh = [int]($runtimeMin / 60); $rm = $runtimeMin % 60
                    $lifeLines += "  " + ([string](S 'BatteryRptActiveEst')).PadRight(30) + " $rh $hU $rm $minU"
                } catch { Write-Log "$(S 'LogException') [battery:life] $($_.Exception.Message)" -Level Error }
            }

            # ── Verdict ───────────────────────────────────────────────────
            $verdictStr = S 'BatteryRptNA'
            if ($null -ne $healthPct) {
                if     ($healthPct -ge 80) { $verdictStr = S 'BatteryRptVerdictOK' }
                elseif ($healthPct -ge 60) { $verdictStr = S 'BatteryRptVerdictWarn' }
                else                       { $verdictStr = S 'BatteryRptVerdictBad' }
            }

            # ── Build report ──────────────────────────────────────────────
            $lines = $null
            try {
            $lines = New-Object 'System.Collections.Generic.List[string]'
            $sep = '=' * 54
            [void]$lines.Add("$(S 'BatteryRptTitle')  —  $env:COMPUTERNAME  —  $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
            [void]$lines.Add('')
            [void]$lines.Add($sep)
            [void]$lines.Add("  $(S 'BatteryRptHdrInfo')")
            [void]$lines.Add($sep)
            [void]$lines.Add("  " + ([string](S 'BatteryRptModel')).PadRight(30)  + " " + [string]$model)
            [void]$lines.Add("  " + ([string](S 'BatteryRptMfg')).PadRight(30)    + " " + [string]$mfg)
            [void]$lines.Add("  " + ([string](S 'BatteryRptChem')).PadRight(30)   + " " + [string]$chem)
            [void]$lines.Add("  " + ([string](S 'BatteryRptCycles')).PadRight(30) + " " + [string]$cycles)
            $designCapStr = if ($designCap -gt 0) { "$designCap $mwhU" } else { $NA }
            $fullCapStr   = if ($fullCap   -gt 0) { "$fullCap $mwhU" }   else { $NA }
            [void]$lines.Add("  " + ([string](S 'BatteryRptDesign')).PadRight(30) + " " + $designCapStr)
            [void]$lines.Add("  " + ([string](S 'BatteryRptFull')).PadRight(30)   + " " + $fullCapStr)
            [void]$lines.Add("  " + ([string](S 'BatteryRptHealth')).PadRight(30) + " " + $healthStr)
            [void]$lines.Add("  " + ([string](S 'BatteryRptWear')).PadRight(30)   + " " + $wearStr)
            [void]$lines.Add('')
            [void]$lines.Add($sep)
            [void]$lines.Add("  $(S 'BatteryRptHdrState')")
            [void]$lines.Add($sep)
            $chargeStr = if ($null -ne $chargePct) { "$chargePct %" } else { $NA }
            if ($null -ne $chargeMwh) { $chargeStr += "  ($chargeMwh $mwhU)" }
            [void]$lines.Add("  " + ([string](S 'BatteryRptCharge')).PadRight(30)  + " " + $chargeStr)
            [void]$lines.Add("  " + ([string](S 'BatteryRptStatus')).PadRight(30)  + " " + $statusStr)
            $rateStr    = if ($null -ne $dischargeR) { "$dischargeR $mwU" } else { $NA }
            $voltageStr = if ($null -ne $voltMv)     { "$voltMv $mvU" }     else { $NA }
            [void]$lines.Add("  " + ([string](S 'BatteryRptRate')).PadRight(30)    + " " + $rateStr)
            [void]$lines.Add("  " + ([string](S 'BatteryRptVoltage')).PadRight(30) + " " + $voltageStr)
            if ($histLines.Count -gt 0) {
                [void]$lines.Add('')
                [void]$lines.Add($sep)
                [void]$lines.Add("  $(S 'BatteryRptHdrTrend')")
                [void]$lines.Add($sep)
                foreach ($h in $histLines) { [void]$lines.Add($h) }
            }
            if ($lifeLines.Count -gt 0) {
                [void]$lines.Add('')
                [void]$lines.Add($sep)
                [void]$lines.Add("  $(S 'BatteryRptHdrLife')")
                [void]$lines.Add($sep)
                foreach ($l in $lifeLines) { [void]$lines.Add($l) }
            }

            [void]$lines.Add('')
            [void]$lines.Add($sep)
            [void]$lines.Add("  $(S 'BatteryRptHdrVerdict')")
            [void]$lines.Add($sep)
            [void]$lines.Add("  $verdictStr")
            [void]$lines.Add('')
            if (Test-Path $htmlPath) {
                [void]$lines.Add("  $(S 'BatteryRptNoteHtmlSaved')")
            } else {
                [void]$lines.Add("  $(S 'BatteryRptNoteNoHtml')")
            }
            } catch { Write-Log "$(S 'LogException') [battery:build] $($_.Exception.Message)" -Level Error }

            # ── Save dialog ───────────────────────────────────────────────
            if ($null -eq $lines -or $lines.Count -eq 0) {
                if (Test-Path $xmlPath)  { Remove-Item $xmlPath  -Force -ErrorAction SilentlyContinue }
                if (Test-Path $htmlPath) { Remove-Item $htmlPath -Force -ErrorAction SilentlyContinue }
                return
            }
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Title = S 'BatteryRptSaveTitle'
            $sfd.Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
            $sfd.FileName = "battery-report_$(Get-Date -Format 'yyyy-MM-dd').txt"
            $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')
            if ($sfd.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                $outPath = $sfd.FileName
                [System.IO.File]::WriteAllLines($outPath, $lines.ToArray(),
                    (New-Object System.Text.UTF8Encoding $false))
                Write-Log (S 'BatteryRptSaved') -Level OK
                Write-Log "  $outPath" -NoTimestamp
                if (Test-Path $htmlPath) {
                    try {
                        $htmlOut = [System.IO.Path]::ChangeExtension($outPath, '.html')
                        Copy-Item $htmlPath $htmlOut -Force -ErrorAction Stop
                        Write-Log (S 'BatteryRptHtmlSaved') -Level OK
                        Write-Log "  $htmlOut" -NoTimestamp
                    } catch {
                        Write-Log "$(S 'LogException') [battery:html] $($_.Exception.Message)" -Level Warn
                    }
                }
                Start-Process (Join-Path $System32Exe 'notepad.exe') -ArgumentList $outPath
            }
            $sfd.Dispose()
            if (Test-Path $xmlPath)  { Remove-Item $xmlPath  -Force -ErrorAction SilentlyContinue }
            if (Test-Path $htmlPath) { Remove-Item $htmlPath -Force -ErrorAction SilentlyContinue }

        } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
    } | Out-Null

    New-DiagBtn $g3 'BtnDiagDxDiag' 330 56 {
        Write-Log (S 'LogDiagDxDiag') -Level Step
        try {
            # Используем /x (XML) вместо /t (текст ANSI) — XML стабильнее по кодировке.
            # Из XML строим отдельный понятный TXT-отчёт: главный итог, видеокарта,
            # драйверы, Direct3D и явные проблемы. Полный XML можно сохранить рядом.
            $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
            $safeComputer = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'COMPUTER' }
            $dest  = Join-Path $env:TEMP ("dxdiag-full_{0}_{1}.xml" -f $safeComputer, $stamp)
            $summaryTemp = Join-Path $env:TEMP ("dxdiag-readable_{0}_{1}.txt" -f $safeComputer, $stamp)
            $dxExe = Join-Path $System32Exe 'dxdiag.exe'

            Write-Log (T 'Генерирую отчёт DirectX в XML (~15 сек)...' 'Generating DirectX report as XML (~15 s)...') -Level Muted
            $proc = Start-Process $dxExe -ArgumentList "/x `"$dest`"" -PassThru -WindowStyle Hidden -ErrorAction Stop
            # Ждём завершения DxDiag (до 2 минут), окно Helper при этом отвечает.
            # Пока процесс работает, XML может быть недописан — такой файл не разбираем.
            $dxDeadline = (Get-Date).AddSeconds(120)
            while (-not $proc.HasExited -and (Get-Date) -lt $dxDeadline) {
                [void]$proc.WaitForExit(250)
                [System.Windows.Forms.Application]::DoEvents()
            }
            if (-not $proc.HasExited) {
                Write-Log (T 'DxDiag не завершился за 2 минуты — отчёт не разобран (файл может быть недописан). Повторите позже.' 'DxDiag did not finish within 2 minutes — report not parsed (file may be incomplete). Try again later.') -Level Warn
                return
            }
            if ($proc.ExitCode -ne 0) { Write-Log "DxDiag: $(T 'код возврата' 'exit code') $($proc.ExitCode)" -Level Warn }

            if (-not (Test-Path $dest)) {
                Write-Log (S 'LogDxNotCreated') -Level Warn
                return
            }

            function _DxText {
                param($Node, [string]$Name)
                if ($null -eq $Node) { return '' }
                try {
                    $n = $Node.SelectSingleNode($Name)
                    if ($n -and $null -ne $n.InnerText) {
                        return (($n.InnerText -replace '\s+', ' ').Trim())
                    }
                } catch { }
                try {
                    $v = $Node.$Name
                    if ($null -ne $v) { return (($v | Out-String) -replace '\s+', ' ').Trim() }
                } catch { }
                return ''
            }

            function _Val {
                param([string]$Value)
                if ([string]::IsNullOrWhiteSpace($Value)) { return '—' }
                return $Value.Trim()
            }

            function _ShortBeforeParen {
                param([string]$Value)
                $v = _Val $Value
                if ($v -eq '—') { return $v }
                if ($v -match '^(.*?)\s+\(') { return $matches[1].Trim() }
                return $v
            }

            function _YearsRu {
                param([int]$Years)
                $n = [math]::Abs($Years)
                $last = $n % 10
                $last2 = $n % 100
                if ($script:Lang -ne 'RU') { if ($n -eq 1) { return "$Years year" } else { return "$Years years" } }
                if ($last -eq 1 -and $last2 -ne 11) { return "$Years год" }
                if (($last -ge 2 -and $last -le 4) -and -not ($last2 -ge 12 -and $last2 -le 14)) { return "$Years года" }
                return "$Years лет"
            }

            function _TryParseDate {
                param([string]$Value)
                if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
                $v = (($Value -replace '\s+', ' ').Trim())
                $dt = [datetime]::MinValue
                $styles = [System.Globalization.DateTimeStyles]::AssumeLocal
                $cultures = @(
                    [System.Globalization.CultureInfo]::CurrentCulture,
                    [System.Globalization.CultureInfo]::InvariantCulture,
                    [System.Globalization.CultureInfo]::GetCultureInfo('en-US'),
                    [System.Globalization.CultureInfo]::GetCultureInfo(1037),
                    [System.Globalization.CultureInfo]::GetCultureInfo('ru-RU')
                )
                foreach ($c in $cultures) {
                    try {
                        if ([datetime]::TryParse($v, $c, $styles, [ref]$dt)) { return $dt }
                    } catch { }
                }
                $formats = @(
                    'dd/MM/yyyy','d/M/yyyy','dd/MM/yyyy HH:mm:ss','d/M/yyyy H:mm:ss','dd/MM/yyyy h:mm:ss tt','d/M/yyyy h:mm:ss tt',
                    'MM/dd/yyyy','M/d/yyyy','MM/dd/yyyy HH:mm:ss','M/d/yyyy H:mm:ss','MM/dd/yyyy h:mm:ss tt','M/d/yyyy h:mm:ss tt',
                    'yyyy-MM-dd','yyyy-MM-dd HH:mm:ss'
                )
                foreach ($f in $formats) {
                    try {
                        if ([datetime]::TryParseExact($v, $f, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$dt)) { return $dt }
                    } catch { }
                }
                return $null
            }

            try {
                $dx = New-Object System.Xml.XmlDocument
                $dx.PreserveWhitespace = $false
                $dx.Load($dest)
                $si = $dx.DxDiag.SystemInformation

                $problems = New-Object 'System.Collections.Generic.List[string]'
                $warnings = New-Object 'System.Collections.Generic.List[string]'
                $lines    = New-Object 'System.Collections.Generic.List[string]'
                $displaySummaries = New-Object 'System.Collections.Generic.List[object]'

                $lines.Add((T 'DirectX диагностика — читаемый отчёт' 'DirectX diagnostics — readable report')) | Out-Null
                $lines.Add(((T 'Дата: {0}' 'Date: {0}') -f (Get-Date).ToString('dd.MM.yyyy HH:mm:ss'))) | Out-Null
                $lines.Add(((T 'Компьютер: {0}' 'Computer: {0}') -f $safeComputer)) | Out-Null
                $lines.Add(((T 'Полный XML: {0}' 'Full XML: {0}') -f $dest)) | Out-Null
                $lines.Add('') | Out-Null
                $lines.Add((T 'ВАЖНО: это не стресс-тест GPU. DxDiag показывает, видит ли Windows видеокарту, запущен ли драйвер и есть ли явные ошибки DirectX/драйвера.' 'IMPORTANT: this is not a GPU stress test. DxDiag shows whether Windows sees the graphics card, whether the driver is running and whether there are obvious DirectX/driver errors.')) | Out-Null
                $lines.Add('') | Out-Null

                $displayNotes = ''
                try { $displayNotes = (_DxText $dx.DxDiag.DxDiag_Notes 'DisplayTab') } catch { }

                $displays = $dx.DxDiag.DisplayDevices.DisplayDevice
                if (-not $displays) {
                    $problems.Add((T 'DxDiag не вернул ни одного видеоадаптера.' 'DxDiag returned no display adapters.')) | Out-Null
                } else {
                    $idx = 0
                    foreach ($d in @($displays)) {
                        $idx++
                        $card = _DxText $d 'CardName'
                        $manufacturer = _DxText $d 'Manufacturer'
                        $chip = _DxText $d 'ChipType'
                        $deviceType = _DxText $d 'DeviceType'
                        $currentMode = _DxText $d 'CurrentMode'
                        $monitor = _DxText $d 'MonitorName'
                        $driverName = _DxText $d 'DriverName'
                        $driverVersion = _DxText $d 'DriverVersion'
                        if (-not $driverVersion) { $driverVersion = _DxText $d 'DriverFileVersion' }
                        $driverDate = _DxText $d 'DriverDate'
                        $driverDateLocal = _DxText $d 'DriverDateLocalValue'
                        $driverModel = _DxText $d 'DriverModel'
                        if (-not $driverModel) { $driverModel = _DxText $d 'DriverModelVersion' }
                        $ddi = _DxText $d 'DDIVersion'
                        $featureLevels = _DxText $d 'FeatureLevels'
                        $d3dStatus = _DxText $d 'D3DStatus'
                        $ddrawStatus = _DxText $d 'DDrawStatus'
                        $agpStatus = _DxText $d 'AGPStatus'
                        $deviceStatus = _DxText $d 'DeviceStatus'
                        $deviceProblem = _DxText $d 'DeviceProblemCode'
                        $driverProblem = _DxText $d 'DriverProblemCode'
                        $whql = _DxText $d 'DriverWHQLLogo'
                        $displayMemory = _DxText $d 'DisplayMemory'
                        $dedicatedMemory = _DxText $d 'DedicatedMemory'
                        $sharedMemory = _DxText $d 'SharedMemory'

                        if ([string]::IsNullOrWhiteSpace($card)) {
                            $problems.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'имя видеокарты пустое.' 'card name is empty.')") | Out-Null
                        }
                        if ($card -match 'Microsoft Basic Display|Базов(ый|ая) видеоадаптер') {
                            $problems.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'используется Microsoft Basic Display Adapter — нормальный драйвер видеокарты не установлен.' 'Microsoft Basic Display Adapter is in use — a proper graphics driver is not installed.')") | Out-Null
                        }
                        if ($deviceProblem -and $deviceProblem -notmatch '^(No Problem|No problems found|None|Unknown)$') {
                            $problems.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: DeviceProblemCode = $deviceProblem") | Out-Null
                        }
                        if ($deviceStatus -match 'DN_HAS_PROBLEM|DN_PRIVATE_PROBLEM|DN_DEVICE_DISCONNECTED|DN_REMOVED|CM_PROB') {
                            $problems.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'DeviceStatus указывает на проблему:' 'DeviceStatus indicates a problem:') $deviceStatus") | Out-Null
                        }
                        if ($deviceStatus -and $deviceStatus -notmatch 'DN_STARTED') {
                            $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'в DeviceStatus нет DN_STARTED. Возможно устройство не стартовало штатно:' 'DeviceStatus has no DN_STARTED. The device may not have started normally:') $deviceStatus") | Out-Null
                        }
                        if ($d3dStatus -and $d3dStatus -notmatch 'Enabled') {
                            $problems.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'Direct3D не включён или недоступен:' 'Direct3D is not enabled or unavailable:') $d3dStatus") | Out-Null
                        }
                        if ($ddrawStatus -and $ddrawStatus -notmatch 'Enabled') {
                            $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'DirectDraw не включён или недоступен:' 'DirectDraw is not enabled or unavailable:') $ddrawStatus") | Out-Null
                        }
                        if ($agpStatus -and $agpStatus -notmatch 'Enabled|Not Available|Not Supported') {
                            $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: AGP status: $agpStatus") | Out-Null
                        }
                        if ([string]::IsNullOrWhiteSpace($driverName)) {
                            $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'имя драйвера пустое.' 'driver name is empty.')") | Out-Null
                        }
                        if ($whql -match 'No|False|Нет') {
                            $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'драйвер не отмечен как WHQL-подписанный:' 'driver is not marked as WHQL-signed:') $whql") | Out-Null
                        }

                        $dateForAge = if ($driverDateLocal) { $driverDateLocal } else { $driverDate }
                        $drvDateObj = _TryParseDate $dateForAge
                        $driverAgeYears = $null
                        if ($drvDateObj -ne $null) {
                            $age = (Get-Date) - $drvDateObj
                            $driverAgeYears = [int][math]::Floor($age.TotalDays / 365.2425)
                            if ($age.Days -gt 1095) {
                                $warnings.Add("$(T 'Видеоадаптер' 'Display adapter') #${idx}: $(T 'драйвер старше 3 лет:' 'driver is older than 3 years:') $dateForAge ($(_YearsRu $driverAgeYears))") | Out-Null
                            }
                        }

                        $displaySummaries.Add([pscustomobject]@{
                            Index = $idx
                            Card = $card
                            DriverVersion = $driverVersion
                            DriverDate = $dateForAge
                            DriverAgeYears = $driverAgeYears
                            DDI = $ddi
                            Direct3D = $d3dStatus
                            DeviceProblem = $deviceProblem
                            Monitor = $monitor
                            CurrentMode = $currentMode
                        }) | Out-Null

                        $lines.Add(((T 'Видеоадаптер #{0}' 'Display adapter #{0}') -f $idx)) | Out-Null
                        $lines.Add(((T '  Карта:              {0}' '  Card:               {0}') -f (_Val $card))) | Out-Null
                        $lines.Add(((T '  Производитель:      {0}' '  Manufacturer:       {0}') -f (_Val $manufacturer))) | Out-Null
                        $lines.Add(((T '  Чип:                {0}' '  Chip:               {0}') -f (_Val $chip))) | Out-Null
                        $lines.Add(((T '  Тип устройства:     {0}' '  Device type:        {0}') -f (_Val $deviceType))) | Out-Null
                        $lines.Add(((T '  Монитор/режим:      {0} | {1}' '  Monitor/mode:       {0} | {1}') -f (_Val $monitor), (_Val $currentMode))) | Out-Null
                        $lines.Add(((T '  Память:             total {0}; dedicated {1}; shared {2}' '  Memory:             total {0}; dedicated {1}; shared {2}') -f (_Val $displayMemory), (_Val $dedicatedMemory), (_Val $sharedMemory))) | Out-Null
                        $lines.Add(((T '  Драйвер:            {0}' '  Driver:             {0}') -f (_Val $driverName))) | Out-Null
                        $lines.Add(((T '  Версия драйвера:    {0}' '  Driver version:     {0}') -f (_Val $driverVersion))) | Out-Null
                        $lines.Add(((T '  Дата драйвера:      {0}' '  Driver date:        {0}') -f (_Val $driverDate))) | Out-Null
                        $lines.Add(((T '  Модель драйвера:    {0}' '  Driver model:       {0}') -f (_Val $driverModel))) | Out-Null
                        $lines.Add(('  DDI / FeatureLevel: {0} / {1}' -f (_Val $ddi), (_Val $featureLevels))) | Out-Null
                        $lines.Add(('  Direct3D:           {0}' -f (_Val $d3dStatus))) | Out-Null
                        $lines.Add(('  DirectDraw:         {0}' -f (_Val $ddrawStatus))) | Out-Null
                        $lines.Add(('  DeviceStatus:       {0}' -f (_Val $deviceStatus))) | Out-Null
                        $lines.Add(('  DeviceProblemCode:  {0}' -f (_Val $deviceProblem))) | Out-Null
                        $lines.Add(('  DriverProblemCode:  {0}' -f (_Val $driverProblem))) | Out-Null
                        $lines.Add('') | Out-Null
                    }
                }

                if ($displayNotes -and $displayNotes -notmatch 'No problems found') {
                    $problems.Add("DxDiag Display Notes: $displayNotes") | Out-Null
                }

                $soundName = ''
                try {
                    $soundNodes = $dx.SelectNodes('//SoundDevice')
                    if ($soundNodes -and $soundNodes.Count -gt 0) {
                        foreach ($snd in $soundNodes) {
                            $candidate = _DxText $snd 'Description'
                            if (-not $candidate) { $candidate = _DxText $snd 'DeviceName' }
                            if (-not $candidate) { $candidate = _DxText $snd 'Name' }
                            if ($candidate) { $soundName = $candidate; break }
                        }
                    }
                } catch { }

                $verdict = 'OK'
                $verdictRu = T 'Явных проблем с видеокартой не обнаружено.' 'No obvious graphics card problems found.'
                $verdictLevel = 'OK'
                if ($problems.Count -gt 0) {
                    $verdict = 'PROBLEM'
                    $verdictRu = T 'ЕСТЬ явные признаки проблемы с видеокартой/драйвером.' 'There ARE obvious signs of a graphics card/driver problem.'
                    $verdictLevel = 'Error'
                }

                $osSummary = _ShortBeforeParen (_DxText $si 'OperatingSystem')
                $cpuSummary = _Val (_DxText $si 'Processor')
                $ramSummary = _Val (_DxText $si 'Memory')
                $dxSummary = _Val (_DxText $si 'DirectXVersion')
                $langSummary = _ShortBeforeParen (_DxText $si 'Language')
                $soundSummary = _Val $soundName
                $notesSummary = _Val $displayNotes
                $primaryVideo = $null
                if ($displaySummaries.Count -gt 0) { $primaryVideo = $displaySummaries[0] }

                $videoSummary = '—'
                $monitorSummary = '—'
                $d3dSummary = '—'
                $problemCodeSummary = '—'
                if ($primaryVideo -ne $null) {
                    $videoSummary = ((T '{0}  |  Драйвер: {1}  |  DDI: {2}' '{0}  |  Driver: {1}  |  DDI: {2}') -f (_Val $primaryVideo.Card), (_Val $primaryVideo.DriverVersion), (_Val $primaryVideo.DDI))
                    $monitorSummary = ('{0}  |  {1}' -f (_Val $primaryVideo.Monitor), (_Val $primaryVideo.CurrentMode))
                    $d3dSummary = _Val $primaryVideo.Direct3D
                    $problemCodeSummary = _Val $primaryVideo.DeviceProblem
                }

                $header = New-Object 'System.Collections.Generic.List[string]'
                $header.Add((T 'СВОДКА DirectX диагностики:' 'DirectX diagnostics SUMMARY:')) | Out-Null
                $header.Add(((T 'ОС:          {0}' 'OS:          {0}') -f $osSummary)) | Out-Null
                $header.Add(((T 'Процессор:   {0}' 'CPU:         {0}') -f $cpuSummary)) | Out-Null
                $header.Add(('RAM:         {0}' -f $ramSummary)) | Out-Null
                $header.Add(('DirectX:     {0}' -f $dxSummary)) | Out-Null
                $header.Add(((T 'Язык:        {0}' 'Language:    {0}') -f $langSummary)) | Out-Null
                $header.Add(((T 'Видео:       {0}' 'Video:       {0}') -f $videoSummary)) | Out-Null
                $header.Add(((T 'Монитор:     {0}' 'Monitor:     {0}') -f $monitorSummary)) | Out-Null

                foreach ($vd in $displaySummaries) {
                    if ($vd.DriverAgeYears -ne $null -and $vd.DriverAgeYears -ge 3) {
                        $header.Add(((T '[!] Драйвер устарел: {0} ({1})  ← автоматическое предупреждение' '[!] Driver is outdated: {0} ({1})  ← automatic warning') -f (_Val $vd.DriverDate), (_YearsRu ([int]$vd.DriverAgeYears)))) | Out-Null
                    }
                }

                $header.Add(((T 'Звук:        {0}' 'Sound:       {0}') -f $soundSummary)) | Out-Null
                if ($problems.Count -gt 0) {
                    $header.Add((T 'Проблема обнаружена:' 'Problem found:')) | Out-Null
                    foreach ($p in $problems) { $header.Add(((T '  [ПРОБЛЕМА] {0}' '  [PROBLEM] {0}') -f $p)) | Out-Null }
                } else {
                    $header.Add(((T 'Проблем не обнаружено (DxDiag Notes: {0})' 'No problems found (DxDiag Notes: {0})') -f $notesSummary)) | Out-Null
                }
                if ($warnings.Count -gt 0) {
                    $header.Add('') | Out-Null
                    $header.Add((T 'Предупреждения:' 'Warnings:')) | Out-Null
                    foreach ($w in $warnings) { $header.Add(('  [!] {0}' -f $w)) | Out-Null }
                }
                $header.Add('------------------------------------------------------------') | Out-Null
                $header.Add('') | Out-Null
                $header.Add((T 'Технические детали видеоадаптера:' 'Display adapter technical details:')) | Out-Null

                $allLines = New-Object 'System.Collections.Generic.List[string]'
                foreach ($x in $header) { $allLines.Add($x) | Out-Null }
                foreach ($x in $lines) { $allLines.Add($x) | Out-Null }

                $utf8Bom = New-Object System.Text.UTF8Encoding $true
                [System.IO.File]::WriteAllLines($summaryTemp, [string[]]$allLines.ToArray(), $utf8Bom)

                Write-Log ('─' * 50) -Level Muted -NoTimestamp
                Write-Log (T '  СВОДКА DirectX диагностики:' '  DirectX diagnostics SUMMARY:') -Level Step -NoTimestamp
                Write-Log ((T '  ОС:          {0}' '  OS:          {0}') -f $osSummary) -Level OK -NoTimestamp
                Write-Log ((T '  Процессор:   {0}' '  CPU:         {0}') -f $cpuSummary) -Level OK -NoTimestamp
                Write-Log ("  RAM:         {0}" -f $ramSummary) -Level OK -NoTimestamp
                Write-Log ("  DirectX:     {0}" -f $dxSummary) -Level OK -NoTimestamp
                Write-Log ((T '  Язык:        {0}' '  Language:    {0}') -f $langSummary) -Level OK -NoTimestamp
                Write-Log ((T '  Видео:       {0}' '  Video:       {0}') -f $videoSummary) -Level OK -NoTimestamp
                Write-Log ((T '  Монитор:     {0}' '  Monitor:     {0}') -f $monitorSummary) -Level OK -NoTimestamp
                foreach ($vd in $displaySummaries) {
                    if ($vd.DriverAgeYears -ne $null -and $vd.DriverAgeYears -ge 3) {
                        Write-Log ((T '  [!] Драйвер устарел: {0} ({1})  ← автоматическое предупреждение' '  [!] Driver is outdated: {0} ({1})  ← automatic warning') -f (_Val $vd.DriverDate), (_YearsRu ([int]$vd.DriverAgeYears))) -Level Warn -NoTimestamp
                    }
                }
                Write-Log ((T '  Звук:        {0}' '  Sound:       {0}') -f $soundSummary) -Level OK -NoTimestamp
                if ($problems.Count -gt 0) {
                    Write-Log (S 'LogProblemFound') -Level Error -NoTimestamp
                    foreach ($p in $problems) { Write-Log "    $(T '[ПРОБЛЕМА]' '[PROBLEM]') $p" -Level Error -NoTimestamp }
                } else {
                    Write-Log ((T '  Проблем не обнаружено (DxDiag Notes: {0})' '  No problems found (DxDiag Notes: {0})') -f $notesSummary) -Level OK -NoTimestamp
                }
                Write-Log ('─' * 50) -Level Muted -NoTimestamp

                Start-Process 'notepad.exe' -ArgumentList "`"$summaryTemp`""
                Write-Log (S 'MsgDxDiagDone') -Level OK
                Write-Log "  $(T 'Краткий отчёт:' 'Short report:') $summaryTemp" -Level Muted -NoTimestamp
                Write-Log "  $(T 'Полный XML:   ' 'Full XML:     ') $dest" -Level Muted -NoTimestamp

                $askSave = [System.Windows.Forms.MessageBox]::Show(
                    $dlg,
                    (T 'Сохранить читаемый TXT-отчёт и полный XML на компьютере?' 'Save the readable TXT report and the full XML on this computer?'),
                    (T 'Сохранить DirectX отчёт' 'Save DirectX report'),
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Question)

                if ($askSave -eq [System.Windows.Forms.DialogResult]::Yes) {
                    $saveDialog = New-Object System.Windows.Forms.SaveFileDialog
                    $saveDialog.Title = T 'Сохранить читаемый DirectX отчёт' 'Save readable DirectX report'
                    $saveDialog.Filter = 'TXT report (*.txt)|*.txt|All files (*.*)|*.*'
                    $saveDialog.FileName = ("DxDiag_READABLE_{0}_{1}.txt" -f $safeComputer, $stamp)
                    $desktop = [Environment]::GetFolderPath('Desktop')
                    if ($desktop) { $saveDialog.InitialDirectory = $desktop }
                    if ($saveDialog.ShowDialog($dlg) -eq [System.Windows.Forms.DialogResult]::OK) {
                        $summarySave = $saveDialog.FileName
                        [System.IO.File]::WriteAllLines($summarySave, [string[]]$allLines.ToArray(), $utf8Bom)
                        $xmlSave = [System.IO.Path]::Combine(
                            [System.IO.Path]::GetDirectoryName($summarySave),
                            ([System.IO.Path]::GetFileNameWithoutExtension($summarySave) + '.full.xml'))
                        Copy-Item -Path $dest -Destination $xmlSave -Force
                        Write-Log (T 'Отчёты DirectX сохранены:' 'DirectX reports saved:') -Level OK
                        Write-Log "  TXT: $summarySave" -Level Muted -NoTimestamp
                        Write-Log "  XML: $xmlSave" -Level Muted -NoTimestamp
                    } else {
                        Write-Log (T 'Сохранение отчёта отменено пользователем.' 'Report saving cancelled by the user.') -Level Muted
                    }
                }

            } catch {
                Write-Log "$(T 'Не удалось разобрать XML:' 'Could not parse XML:') $($_.Exception.Message)" -Level Warn
                Start-Process $dest
                Write-Log "$(T 'Открыт полный XML без краткой сводки:' 'Opened the full XML without a short summary:') $dest" -Level Warn
            }

        } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
    } | Out-Null

    # ── Кнопка Закрыть ───────────────────────────────────────────────────
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'BtnDiagClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, 310)
    $btnClose.Size = New-Object System.Drawing.Size(660, 32)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose)
    $dlg.CancelButton = $btnClose
    $dlg.ClientSize = New-Object System.Drawing.Size(684, 354)

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
}

# ---------- Network / DNS Tools ----------
function Show-NetworkToolsDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgNetTitle'
    $dlg.Size = New-Object System.Drawing.Size(680, 560)
    $dlg.MinimumSize = New-Object System.Drawing.Size(580, 480)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font

    $y = 10

    # ── Чекбоксы сброса ──────────────────────────────────────────────────
    function New-NetCheck {
        param([string]$TextKey, [bool]$Checked, [int]$Top)
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Text = S $TextKey
        $cb.Location = New-Object System.Drawing.Point(12, $Top)
        $cb.Size = New-Object System.Drawing.Size(640, 22)
        $cb.Checked = $Checked
        $dlg.Controls.Add($cb)
        return $cb
    }

    $cbFlush   = New-NetCheck 'DlgNetFlushDns' $true  $y; $y += 28
    $cbWinsock = New-NetCheck 'DlgNetWinsock'  $true  $y; $y += 28
    $cbIpReset = New-NetCheck 'DlgNetIpReset'  $false $y; $y += 28
    $cbRelease = New-NetCheck 'DlgNetRelease'  $false $y; $y += 10

    $noteLbl = New-Object System.Windows.Forms.Label
    $noteLbl.Text = S 'DlgNetWinsockNote'
    $noteLbl.ForeColor = [System.Drawing.Color]::FromArgb(200, 150, 50)
    $noteLbl.Location = New-Object System.Drawing.Point(12, $y)
    $noteLbl.Size = New-Object System.Drawing.Size(640, 20)
    $dlg.Controls.Add($noteLbl); $y += 30

    $btnRun = New-Object System.Windows.Forms.Button
    $btnRun.Text = S 'DlgNetRunSelected'
    $btnRun.Location = New-Object System.Drawing.Point(12, $y)
    $btnRun.Size = New-Object System.Drawing.Size(640, 32)
    $btnRun.BackColor = [System.Drawing.Color]::FromArgb(40, 100, 60)
    $btnRun.ForeColor = [System.Drawing.Color]::White
    $btnRun.FlatStyle = 'Flat'; $btnRun.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($btnRun); $y += 44

    $sep1 = New-Object System.Windows.Forms.Label
    $sep1.BorderStyle = 'Fixed3D'
    $sep1.Location = New-Object System.Drawing.Point(12, $y)
    $sep1.Size = New-Object System.Drawing.Size(640, 2)
    $dlg.Controls.Add($sep1); $y += 10

    # ── Кнопки статуса и прокси ──────────────────────────────────────────
    $btnStatus = New-Object System.Windows.Forms.Button
    $btnStatus.Text = S 'DlgNetStatus'
    $btnStatus.Location = New-Object System.Drawing.Point(12, $y)
    $btnStatus.Size = New-Object System.Drawing.Size(314, 30)
    $dlg.Controls.Add($btnStatus)

    $btnProxy = New-Object System.Windows.Forms.Button
    $btnProxy.Text = S 'DlgNetProxy'
    $btnProxy.Location = New-Object System.Drawing.Point(338, $y)
    $btnProxy.Size = New-Object System.Drawing.Size(314, 30)
    $dlg.Controls.Add($btnProxy); $y += 44

    $sep2 = New-Object System.Windows.Forms.Label
    $sep2.BorderStyle = 'Fixed3D'
    $sep2.Location = New-Object System.Drawing.Point(12, $y)
    $sep2.Size = New-Object System.Drawing.Size(640, 2)
    $dlg.Controls.Add($sep2); $y += 10

    # ── Ping ──────────────────────────────────────────────────────────────
    $pingLbl = New-Object System.Windows.Forms.Label
    $pingLbl.Text = S 'DlgNetPingLabel'
    $pingLblY = $y + 4; $pingLbl.Location = New-Object System.Drawing.Point(12, $pingLblY)
    $pingLbl.Size = New-Object System.Drawing.Size(60, 22)
    $dlg.Controls.Add($pingLbl)

    $pingTb = New-Object System.Windows.Forms.TextBox
    $pingTb.Text = '8.8.8.8'
    $pingTb.Location = New-Object System.Drawing.Point(78, $y)
    $pingTb.Size = New-Object System.Drawing.Size(468, 22)
    $dlg.Controls.Add($pingTb)

    $btnPing = New-Object System.Windows.Forms.Button
    $btnPing.Text = S 'DlgNetGoBtn'
    $btnPing.Location = New-Object System.Drawing.Point(554, $y)
    $btnPing.Size = New-Object System.Drawing.Size(98, 26)
    $dlg.Controls.Add($btnPing); $y += 38

    # ── Tracert ───────────────────────────────────────────────────────────
    $tracertLbl = New-Object System.Windows.Forms.Label
    $tracertLbl.Text = S 'DlgNetTracertLabel'
    $tracertLblY = $y + 4; $tracertLbl.Location = New-Object System.Drawing.Point(12, $tracertLblY)
    $tracertLbl.Size = New-Object System.Drawing.Size(60, 22)
    $dlg.Controls.Add($tracertLbl)

    $tracertTb = New-Object System.Windows.Forms.TextBox
    $tracertTb.Text = 'activation.sls.microsoft.com'
    $tracertTb.Location = New-Object System.Drawing.Point(78, $y)
    $tracertTb.Size = New-Object System.Drawing.Size(468, 22)
    $dlg.Controls.Add($tracertTb)

    $btnTracert = New-Object System.Windows.Forms.Button
    $btnTracert.Text = S 'DlgNetGoBtn'
    $btnTracert.Location = New-Object System.Drawing.Point(554, $y)
    $btnTracert.Size = New-Object System.Drawing.Size(98, 26)
    $dlg.Controls.Add($btnTracert); $y += 44

    $sep3 = New-Object System.Windows.Forms.Label
    $sep3.BorderStyle = 'Fixed3D'
    $sep3.Location = New-Object System.Drawing.Point(12, $y)
    $sep3.Size = New-Object System.Drawing.Size(640, 2)
    $dlg.Controls.Add($sep3); $y += 10

    # ── Hosts File ────────────────────────────────────────────────────────
    $btnHosts = New-Object System.Windows.Forms.Button
    $btnHosts.Text = S 'DlgHostsBtnHosts'
    $btnHosts.Location = New-Object System.Drawing.Point(12, $y)
    $btnHosts.Size = New-Object System.Drawing.Size(314, 30)
    $dlg.Controls.Add($btnHosts)

    # v7.95: Пароли Wi-Fi — рядом с hosts, та же строка
    $btnWifi = New-Object System.Windows.Forms.Button
    $btnWifi.Text = S 'DlgWifiBtn'
    $btnWifi.Location = New-Object System.Drawing.Point(338, $y)
    $btnWifi.Size = New-Object System.Drawing.Size(314, 30)
    $dlg.Controls.Add($btnWifi); $y += 44

    # ── Закрыть ───────────────────────────────────────────────────────────
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgNetClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, $y)
    $btnClose.Size = New-Object System.Drawing.Size(640, 30)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose)
    $dlg.CancelButton = $btnClose

    # ── Высота диалога по содержимому ─────────────────────────────────────
    $dlg.ClientSize = New-Object System.Drawing.Size(664, ($y + 50))

    # ── Обработчики ───────────────────────────────────────────────────────
    $btnRun.Add_Click({
        $any = $cbFlush.Checked -or $cbWinsock.Checked -or $cbIpReset.Checked -or $cbRelease.Checked
        if (-not $any) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (S 'DlgNetNoneSelected'),
                (S 'DlgNetTitle'), [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information)
            return
        }
        $dlg.Enabled = $false
        $needReboot = $false

        if ($cbFlush.Checked) {
            Write-Log (S 'LogNetFlushDns') -Level Step
            $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ipconfig.exe') -Arguments @('/flushdns')
            if ($r.ExitCode -eq 0) { Write-Log (S 'LogDnsOk') -Level OK }
        }
        if ($cbWinsock.Checked) {
            Write-Log (S 'LogNetWinsock') -Level Step
            $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'netsh.exe') -Arguments @('winsock','reset')
            if ($r.ExitCode -eq 0) { $needReboot = $true }
        }
        if ($cbIpReset.Checked) {
            Write-Log (S 'LogNetIpReset') -Level Step
            $logFile = Join-Path $env:TEMP 'netsh_ip_reset.log'
            $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'netsh.exe') -Arguments @('int','ip','reset',$logFile)
            if ($r.ExitCode -eq 0) { $needReboot = $true }
        }
        if ($cbRelease.Checked) {
            Write-Log (S 'LogNetRelease') -Level Step
            [void](Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ipconfig.exe') -Arguments @('/release'))
            Write-Log (S 'LogNetRenew') -Level Step
            [void](Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ipconfig.exe') -Arguments @('/renew'))
        }

        if ($needReboot) { Write-Log (S 'LogNetRebootNeeded') -Level Warn }
        $dlg.Enabled = $true
    })

    $btnStatus.Add_Click({
        Write-Log (S 'LogNetStatus') -Level Step
        # IP-конфигурация
        $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ipconfig.exe') -Arguments @('/all')
        # Активные адаптеры через Get-NetIPConfiguration
        try {
            $adapters = Get-NetIPConfiguration -ErrorAction Stop |
                        Where-Object { $_.NetAdapter.Status -eq 'Up' }
            foreach ($a in $adapters) {
                Write-Log "$(T 'Адаптер' 'Adapter'): $($a.InterfaceAlias)" -Level OK
                if ($a.IPv4Address) {
                    Write-Log "  IPv4: $($a.IPv4Address.IPAddress)  $(T 'Шлюз' 'Gateway'): $($a.IPv4DefaultGateway.NextHop)" -Level OK -NoTimestamp
                }
                $dns = ($a.DNSServer | Where-Object { $_.AddressFamily -eq 2 }).ServerAddresses -join ', '
                if ($dns) { Write-Log "  DNS: $dns" -Level OK -NoTimestamp }
            }
        } catch {
            Write-Log "Get-NetIPConfiguration $(T 'недоступен' 'unavailable'): $($_.Exception.Message)" -Level Warn
        }
    })

    $btnProxy.Add_Click({
        Write-Log (S 'LogNetProxy') -Level Step
        # WinHTTP прокси
        $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'netsh.exe') -Arguments @('winhttp','show','proxy')
        # IE/WinInet прокси из реестра
        try {
            $reg = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
            Write-Log "WinInet (IE/$(T 'браузер' 'browser')):" -Level Muted
            Write-Log "  ProxyEnable: $($reg.ProxyEnable)" -NoTimestamp
            if ($reg.ProxyServer) { Write-Log "  ProxyServer: $($reg.ProxyServer)" -NoTimestamp }
            if ($reg.ProxyOverride) { Write-Log "  ProxyOverride: $($reg.ProxyOverride)" -NoTimestamp }
        } catch { }
    })

    $btnPing.Add_Click({
        $host_ = $pingTb.Text.Trim()
        if (-not $host_) { return }
        Write-Log "$(S 'LogNetPing') $host_" -Level Step
        # Ping выполняем в основном потоке — быстро (4 пакета)
        $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ping.exe') -Arguments @('-n','4',$host_)
    })

    $btnTracert.Add_Click({
        $host_ = $tracertTb.Text.Trim()
        if (-not $host_) { return }
        # Адрес попадает в командную строку cmd: разрешаем только IP или имя узла,
        # иначе &, |, %, ^ и т.п. из вставленной строки стали бы дополнительными командами
        $ipTmp = $null
        $validHost = ([System.Net.IPAddress]::TryParse($host_, [ref]$ipTmp) -and $host_ -match '^[0-9A-Fa-f:.]+$') -or
                     ($host_ -match '^(?=.{1,253}$)[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*\.?$')
        if (-not $validHost) {
            Write-Log "$(T 'Неверный адрес для Tracert (нужен IP или имя узла):' 'Invalid address for Tracert (IP or host name expected):') $host_" -Level Warn
            return
        }
        Write-Log "$(S 'LogNetTracert') $host_ — $(T 'запускаю в отдельном окне...' 'starting in a separate window...')" -Level Step
        # Tracert — в отдельном cmd-окне (может занять минуту)
        try {
            $tracertExe = Join-Path $env:SystemRoot 'System32\tracert.exe'
            $cmd = "`"$tracertExe`" $host_ & echo. & echo. & echo === Tracert $(T 'завершён' 'finished') === & pause"
            Start-Process (Join-Path $System32Exe 'cmd.exe') -ArgumentList '/K', $cmd -ErrorAction Stop
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    $btnHosts.Add_Click({
        Show-HostsDialog
    })

    $btnWifi.Add_Click({
        Show-WifiProfilesDialog
    })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
}

# ---------- Hosts File Dialog ----------
# ---------- v7.95: Пароли Wi-Fi — показать / сохранить / восстановить ----------
# Профили выгружаются через netsh в XML (key=clear) и разбираются как XML:
# так не зависим от языка вывода netsh (RU/EN Windows).
function Test-WlanAvailable {
    # Нужны и служба WLAN, и физический Wi-Fi адаптер (без адаптера netsh ничего не выгружает и не добавляет)
    try {
        $svc = Get-Service -Name 'WlanSvc' -ErrorAction Stop
        if ($svc.Status -ne 'Running') { return $false }
    } catch { return $false }
    try {
        $wifi = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object {
            ([string]$_.PhysicalMediaType -match '802\.11') -or ($_.NdisPhysicalMedium -eq 9)
        })
        return ($wifi.Count -gt 0)
    } catch { return $true }
}

function Export-WifiProfilesTo {
    param([Parameter(Mandatory)][string]$Folder)
    $netsh = Join-Path $System32Exe 'netsh.exe'
    $null = & $netsh wlan export profile "folder=$Folder" key=clear 2>&1
    $result = New-Object System.Collections.ArrayList
    foreach ($f in @(Get-ChildItem -LiteralPath $Folder -Filter *.xml -File -ErrorAction SilentlyContinue)) {
        try {
            $x = [xml](Get-Content -LiteralPath $f.FullName -Encoding UTF8 -Raw -ErrorAction Stop)
            if (-not $x.WLANProfile) { continue }
            $p = $x.WLANProfile
            $ssid = $null
            try { $ssid = [string]$p.SSIDConfig.SSID.name } catch { }
            if (-not $ssid) { $ssid = [string]$p.name }
            $key = $null; $auth = $null
            try { $key = [string]$p.MSM.security.sharedKey.keyMaterial } catch { }
            try { $auth = [string]$p.MSM.security.authEncryption.authentication } catch { }
            [void]$result.Add([pscustomobject]@{ Name = [string]$p.name; Ssid = $ssid; Key = $key; Auth = $auth; File = $f.FullName })
        } catch { }
    }
    return ,$result
}

function Show-WifiProfilesDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgWifiTitle'
    $dlg.Size = New-Object System.Drawing.Size(460, 300)
    $dlg.MinimumSize = New-Object System.Drawing.Size(460, 300)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $y = 12
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = S 'DlgWifiNote'
    $lbl.ForeColor = [System.Drawing.Color]::FromArgb(200, 150, 50)
    $lbl.Location = New-Object System.Drawing.Point(12, $y)
    $lbl.Size = New-Object System.Drawing.Size(420, 36)
    $dlg.Controls.Add($lbl); $y += 44

    $mk = {
        param([string]$Key, [int]$Top)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = S $Key
        $b.Location = New-Object System.Drawing.Point(12, $Top)
        $b.Size = New-Object System.Drawing.Size(420, 32)
        $dlg.Controls.Add($b)
        return $b
    }
    $btnShow    = & $mk 'DlgWifiShow'    $y; $y += 40
    $btnExport  = & $mk 'DlgWifiExport'  $y; $y += 40
    $btnImport  = & $mk 'DlgWifiImport'  $y; $y += 48
    $btnClose   = & $mk 'DlgWifiClose'   $y
    $btnClose.DialogResult = 'Cancel'
    $dlg.CancelButton = $btnClose

    # 1. Показать сети и пароли (через временную папку, которая сразу удаляется)
    $btnShow.Add_Click({
        Write-Log (S 'LogWifiShow') -Level Step
        if (-not (Test-WlanAvailable)) { Write-Log (S 'MsgWifiNoWlan') -Level Warn; return }
        $tmp = Join-Path $env:TEMP ("helper-wifi-" + [guid]::NewGuid().ToString('N'))
        try {
            New-Item -ItemType Directory -Path $tmp -Force | Out-Null
            $profiles = Export-WifiProfilesTo -Folder $tmp
            if ($profiles.Count -eq 0) { Write-Log (S 'MsgWifiNone') -Level Warn; return }
            foreach ($p in ($profiles | Sort-Object Ssid)) {
                $k = if ($p.Key) { $p.Key } else { S 'MsgWifiNoKey' }
                Write-Log ("  " + ([string]$p.Ssid).PadRight(32) + " " + $k) -NoTimestamp
            }
            Write-Log ((S 'MsgWifiCount').Replace('{0}', [string]$profiles.Count)) -Level OK
        } catch {
            Write-Log "$(S 'LogException') [wifi:show] $($_.Exception.Message)" -Level Error
        } finally {
            if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
        }
    })

    # 2. Сохранить в папку: XML-профили + понятный wifi-list.txt
    $btnExport.Add_Click({
        Write-Log (S 'LogWifiExport') -Level Step
        if (-not (Test-WlanAvailable)) { Write-Log (S 'MsgWifiNoWlan') -Level Warn; return }
        $base = Show-FolderPicker -Description (S 'DlgWifiPickExport')
        if (-not $base) { return }
        try {
            $dest = Join-Path $base ("WiFi_" + $env:COMPUTERNAME + "_" + (Get-Date -Format 'yyyy-MM-dd'))
            New-Item -ItemType Directory -Path $dest -Force | Out-Null
            $profiles = Export-WifiProfilesTo -Folder $dest
            if ($profiles.Count -eq 0) { Write-Log (S 'MsgWifiNone') -Level Warn; return }
            $lines = New-Object System.Collections.ArrayList
            [void]$lines.Add("$(S 'DlgWifiTitle')  |  $env:COMPUTERNAME  |  $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
            [void]$lines.Add('')
            foreach ($p in ($profiles | Sort-Object Ssid)) {
                $k = if ($p.Key) { $p.Key } else { S 'MsgWifiNoKey' }
                [void]$lines.Add(([string]$p.Ssid).PadRight(32) + " " + $k)
            }
            [System.IO.File]::WriteAllLines((Join-Path $dest 'wifi-list.txt'), $lines.ToArray(), (New-Object System.Text.UTF8Encoding $true))
            Write-Log ((S 'MsgWifiExported').Replace('{0}', [string]$profiles.Count)) -Level OK
            Write-Log "  $dest" -NoTimestamp
            Write-Log (S 'MsgWifiPlainWarn') -Level Warn
            Start-Process (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList "`"$dest`""
        } catch {
            Write-Log "$(S 'LogException') [wifi:export] $($_.Exception.Message)" -Level Error
        }
    })

    # 3. Восстановить из папки: netsh wlan add profile для каждого XML-профиля
    $btnImport.Add_Click({
        Write-Log (S 'LogWifiImport') -Level Step
        if (-not (Test-WlanAvailable)) { Write-Log (S 'MsgWifiNoWlan') -Level Warn; return }
        $src = Show-FolderPicker -Description (S 'DlgWifiPickImport')
        if (-not $src) { return }
        try {
            $netsh = Join-Path $System32Exe 'netsh.exe'
            $ok = 0; $fail = 0
            foreach ($f in @(Get-ChildItem -LiteralPath $src -Filter *.xml -File -ErrorAction Stop)) {
                $isWlan = $false
                try { $isWlan = [bool]([xml](Get-Content -LiteralPath $f.FullName -Encoding UTF8 -Raw)).WLANProfile } catch { }
                if (-not $isWlan) { continue }
                $null = & $netsh wlan add profile "filename=$($f.FullName)" user=all 2>&1
                if ($LASTEXITCODE -eq 0) { $ok++; Write-Log "  + $($f.BaseName)" -NoTimestamp }
                else { $fail++; Write-Log "  - $($f.BaseName)" -Level Warn -NoTimestamp }
            }
            if (($ok + $fail) -eq 0) { Write-Log (S 'MsgWifiNoFiles') -Level Warn; return }
            $msg = (S 'MsgWifiImported').Replace('{0}', [string]$ok).Replace('{1}', [string]$fail)
            $lvl = if ($fail -gt 0) { 'Warn' } else { 'OK' }
            Write-Log $msg -Level $lvl
        } catch {
            Write-Log "$(S 'LogException') [wifi:import] $($_.Exception.Message)" -Level Error
        }
    })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}

function Show-HostsDialog {
    $hostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgHostsTitle'
    $dlg.Size = New-Object System.Drawing.Size(680, 560)
    $dlg.MinimumSize = New-Object System.Drawing.Size(560, 460)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font

    $y = 10

    # ── Список записей ────────────────────────────────────────────────────
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Location = New-Object System.Drawing.Point(12, $y)
    $lv.Size = New-Object System.Drawing.Size(640, 200)
    $lv.View = 'Details'
    $lv.FullRowSelect = $true
    $lv.GridLines = $true
    $lv.MultiSelect = $false
    [void]$lv.Columns.Add((S 'DlgHostsColIP'),    150)
    [void]$lv.Columns.Add((S 'DlgHostsColHost'),   335)
    [void]$lv.Columns.Add((S 'DlgHostsColActive'), 120)
    $dlg.Controls.Add($lv); $y += 216

    # ── Кнопки управления записями ────────────────────────────────────────
    $btnRemove = New-Object System.Windows.Forms.Button
    $btnRemove.Text = S 'DlgHostsBtnRemove'
    $btnRemove.Location = New-Object System.Drawing.Point(12, $y)
    $btnRemove.Size = New-Object System.Drawing.Size(204, 28)
    $dlg.Controls.Add($btnRemove)

    $btnToggle = New-Object System.Windows.Forms.Button
    $btnToggle.Text = S 'DlgHostsBtnToggle'
    $btnToggle.Location = New-Object System.Drawing.Point(224, $y)
    $btnToggle.Size = New-Object System.Drawing.Size(204, 28)
    $dlg.Controls.Add($btnToggle)

    $btnReload = New-Object System.Windows.Forms.Button
    $btnReload.Text = S 'DlgHostsBtnReload'
    $btnReload.Location = New-Object System.Drawing.Point(436, $y)
    $btnReload.Size = New-Object System.Drawing.Size(216, 28)
    $dlg.Controls.Add($btnReload); $y += 40

    $sep1 = New-Object System.Windows.Forms.Label
    $sep1.BorderStyle = 'Fixed3D'
    $sep1.Location = New-Object System.Drawing.Point(12, $y)
    $sep1.Size = New-Object System.Drawing.Size(640, 2)
    $dlg.Controls.Add($sep1); $y += 12

    # ── Добавить запись ───────────────────────────────────────────────────
    $lblIP = New-Object System.Windows.Forms.Label
    $lblIP.Text = S 'DlgHostsLblIP'
    $lblIP.Location = New-Object System.Drawing.Point(12, ($y + 4))
    $lblIP.Size = New-Object System.Drawing.Size(30, 20)
    $dlg.Controls.Add($lblIP)

    $tbIP = New-Object System.Windows.Forms.TextBox
    $tbIP.Text = '0.0.0.0'
    $tbIP.Location = New-Object System.Drawing.Point(48, $y)
    $tbIP.Size = New-Object System.Drawing.Size(155, 22)
    $dlg.Controls.Add($tbIP)

    $lblHost = New-Object System.Windows.Forms.Label
    $lblHost.Text = S 'DlgHostsLblHost'
    $lblHost.Location = New-Object System.Drawing.Point(214, ($y + 4))
    $lblHost.Size = New-Object System.Drawing.Size(40, 20)
    $dlg.Controls.Add($lblHost)

    $tbHost = New-Object System.Windows.Forms.TextBox
    $tbHost.Location = New-Object System.Drawing.Point(258, $y)
    $tbHost.Size = New-Object System.Drawing.Size(248, 22)
    $dlg.Controls.Add($tbHost)

    $btnAdd = New-Object System.Windows.Forms.Button
    $btnAdd.Text = S 'DlgHostsBtnAdd'
    $btnAdd.Location = New-Object System.Drawing.Point(514, $y)
    $btnAdd.Size = New-Object System.Drawing.Size(138, 26)
    $btnAdd.BackColor = [System.Drawing.Color]::FromArgb(40, 100, 60)
    $btnAdd.ForeColor = [System.Drawing.Color]::White
    $btnAdd.FlatStyle = 'Flat'
    $btnAdd.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($btnAdd); $y += 40

    $sep2 = New-Object System.Windows.Forms.Label
    $sep2.BorderStyle = 'Fixed3D'
    $sep2.Location = New-Object System.Drawing.Point(12, $y)
    $sep2.Size = New-Object System.Drawing.Size(640, 2)
    $dlg.Controls.Add($sep2); $y += 12

    # ── Файловые операции ─────────────────────────────────────────────────
    $btnNotepad = New-Object System.Windows.Forms.Button
    $btnNotepad.Text = S 'DlgHostsBtnNotepad'
    $btnNotepad.Location = New-Object System.Drawing.Point(12, $y)
    $btnNotepad.Size = New-Object System.Drawing.Size(204, 28)
    $dlg.Controls.Add($btnNotepad)

    $btnBackup = New-Object System.Windows.Forms.Button
    $btnBackup.Text = S 'DlgHostsBtnBackup'
    $btnBackup.Location = New-Object System.Drawing.Point(224, $y)
    $btnBackup.Size = New-Object System.Drawing.Size(204, 28)
    $dlg.Controls.Add($btnBackup)

    $btnReset = New-Object System.Windows.Forms.Button
    $btnReset.Text = S 'DlgHostsBtnReset'
    $btnReset.Location = New-Object System.Drawing.Point(436, $y)
    $btnReset.Size = New-Object System.Drawing.Size(216, 28)
    $btnReset.ForeColor = [System.Drawing.Color]::FromArgb(220, 100, 80)
    $dlg.Controls.Add($btnReset); $y += 44

    # ── Закрыть ───────────────────────────────────────────────────────────
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgHostsBtnClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, $y)
    $btnClose.Size = New-Object System.Drawing.Size(640, 30)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose)
    $dlg.CancelButton = $btnClose

    $dlg.ClientSize = New-Object System.Drawing.Size(664, ($y + 50))

    # ── Вспомогательные функции ───────────────────────────────────────────
    function Read-HostsEntries {
        $lv.Items.Clear()
        if (-not (Test-Path $hostsPath)) { return }
        $lines = [System.IO.File]::ReadAllLines($hostsPath,
            [System.Text.Encoding]::UTF8)
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            $isComment = $trimmed.StartsWith('#')
            $content = if ($isComment) { $trimmed.TrimStart('#').Trim() } else { $trimmed }
            if (-not $content) { continue }
            if ($content -match '^(\S+)\s+(.+)') {
                $entryIP   = $Matches[1]
                $entryHost = ($Matches[2] -replace '\s*#.*$', '').Trim()
                if (-not $entryHost) { continue }
                $item = New-Object System.Windows.Forms.ListViewItem($entryIP)
                [void]$item.SubItems.Add($entryHost)
                if ($isComment) {
                    [void]$item.SubItems.Add((S 'DlgHostsCommented'))
                    $item.ForeColor = [System.Drawing.Color]::FromArgb(130, 130, 130)
                } else {
                    [void]$item.SubItems.Add((S 'DlgHostsActive'))
                    $item.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
                }
                $item.Tag = $line
                [void]$lv.Items.Add($item)
            }
        }
    }

    function Get-HostsLines {
        if (-not (Test-Path $hostsPath)) { return [string[]]@() }
        [System.IO.File]::ReadAllLines($hostsPath, [System.Text.Encoding]::UTF8)
    }

    function Write-HostsFile {
        param($Lines)
        [System.IO.File]::WriteAllLines($hostsPath, [string[]]$Lines,
            (New-Object System.Text.UTF8Encoding $false))
    }

    function Backup-HostsAuto {
        $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
        $backupPath = "${hostsPath}_${stamp}.bak"
        try {
            Copy-Item $hostsPath $backupPath -ErrorAction Stop
            Write-Log (S 'LogHostsBackupOk') -Level OK
            Write-Log "  $backupPath" -NoTimestamp
            return $true
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
            return $false
        }
    }

    function Flush-DnsAuto {
        $r = Invoke-NativeCommandLogged -FilePath (Join-Path $System32Exe 'ipconfig.exe') -Arguments @('/flushdns')
        if ($r.ExitCode -eq 0) { Write-Log (S 'LogDnsOk') -Level OK }
    }

    Read-HostsEntries

    # ── Обработчики ───────────────────────────────────────────────────────
    $btnReload.Add_Click({ Read-HostsEntries })

    $btnRemove.Add_Click({
        if (-not $lv.SelectedItems.Count) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg,
                (S 'DlgHostsNoSelect'), (S 'DlgHostsTitle'),
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information)
            return
        }
        $origLine = $lv.SelectedItems[0].Tag
        try {
            if (-not (Backup-HostsAuto)) { return }
            $lines = Get-HostsLines
            $newLines = New-Object 'System.Collections.Generic.List[string]'
            foreach ($l in $lines) { if ($l -ne $origLine) { [void]$newLines.Add($l) } }
            Write-HostsFile $newLines.ToArray()
            Flush-DnsAuto
            Write-Log (S 'LogHostsRemove') -Level Step
            Write-Log "  $origLine" -NoTimestamp
            Read-HostsEntries
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    $btnToggle.Add_Click({
        if (-not $lv.SelectedItems.Count) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg,
                (S 'DlgHostsNoSelect'), (S 'DlgHostsTitle'),
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information)
            return
        }
        $origLine = $lv.SelectedItems[0].Tag
        $trimmed  = $origLine.Trim()
        $newLine  = if ($trimmed.StartsWith('#')) { $trimmed.TrimStart('#').Trim() } else { '# ' + $trimmed }
        try {
            if (-not (Backup-HostsAuto)) { return }
            $lines = Get-HostsLines
            $idx = [Array]::IndexOf($lines, $origLine)
            if ($idx -ge 0) { $lines[$idx] = $newLine }
            Write-HostsFile $lines
            Flush-DnsAuto
            Write-Log (S 'LogHostsToggle') -Level Step
            Write-Log "  $newLine" -NoTimestamp
            Read-HostsEntries
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    $btnAdd.Add_Click({
        $ip       = $tbIP.Text.Trim()
        $hostname = $tbHost.Text.Trim()
        if (-not $ip) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg,
                (S 'DlgHostsInvalidIP'), (S 'DlgHostsTitle'),
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning)
            return
        }
        if (-not $hostname) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg,
                (S 'DlgHostsInvalidHost'), (S 'DlgHostsTitle'),
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning)
            return
        }
        $newEntry = "$ip`t$hostname"
        try {
            $lines = Get-HostsLines
            $dup = $false
            foreach ($l in $lines) {
                $t = $l.Trim()
                if ($t.StartsWith('#')) { continue }
                if ($t -match '^(\S+)\s+(\S+)' -and $Matches[1] -eq $ip -and $Matches[2] -eq $hostname) {
                    $dup = $true; break
                }
            }
            if ($dup) {
                [void][System.Windows.Forms.MessageBox]::Show($dlg,
                    (S 'DlgHostsDupEntry'), (S 'DlgHostsTitle'),
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Information)
                return
            }
            if (-not (Backup-HostsAuto)) { return }
            $allLines = New-Object 'System.Collections.Generic.List[string]'
            foreach ($l in $lines) { [void]$allLines.Add($l) }
            [void]$allLines.Add($newEntry)
            Write-HostsFile $allLines.ToArray()
            Flush-DnsAuto
            Write-Log (S 'LogHostsAdd') -Level OK
            Write-Log "  $newEntry" -NoTimestamp
            $tbHost.Text = ''
            Read-HostsEntries
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    $btnNotepad.Add_Click({
        try {
            Start-Process (Join-Path $System32Exe 'notepad.exe') -ArgumentList $hostsPath -ErrorAction Stop
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    $btnBackup.Add_Click({
        Write-Log (S 'LogHostsBackup') -Level Step
        Backup-HostsAuto
    })

    $btnReset.Add_Click({
        $res = [System.Windows.Forms.MessageBox]::Show($dlg,
            (S 'DlgHostsResetQ'), (S 'DlgHostsResetTitle'),
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning)
        if ($res -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Write-Log (S 'LogHostsReset') -Level Step
        if (-not (Backup-HostsAuto)) { return }
        $defaultContent = @(
            '# Copyright (c) 1993-2009 Microsoft Corp.',
            '#',
            '# This is a sample HOSTS file used by Microsoft TCP/IP for Windows.',
            '#',
            '# This file contains the mappings of IP addresses to host names. Each',
            '# entry should be kept on an individual line. The IP address should',
            '# be placed in the first column followed by the corresponding host name.',
            '# The column entries should be separated by a space.',
            '#',
            '# Additionally, comments (such as these) may be inserted on individual',
            '# lines or following the machine name denoted by a ''#'' symbol.',
            '#',
            '# For example:',
            '#',
            '#      102.54.94.97     rhino.acme.com          # source server',
            '#       38.25.63.10     x.acme.com              # x client host',
            '',
            '# localhost name resolution is handled within DNS itself.',
            "#`t127.0.0.1       localhost",
            "#`t::1             localhost"
        )
        try {
            Write-HostsFile $defaultContent
            Flush-DnsAuto
            Write-Log (S 'LogHostsResetOk') -Level OK
            Read-HostsEntries
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
}

# ---------- AppX / Bloatware Cleanup ----------
$script:AppxBloatware = @(
    'Microsoft.Xbox','Microsoft.XboxApp','Microsoft.XboxGame',
    'Microsoft.XboxIdentity','Microsoft.XboxSpeech','Microsoft.XboxGaming',
    'Microsoft.549981C3F5F10',   # Cortana
    'Microsoft.MixedReality','Microsoft.Microsoft3DViewer',
    'Microsoft.SkypeApp',
    'Microsoft.BingNews','Microsoft.BingWeather',
    'Microsoft.WindowsFeedbackHub',
    'Microsoft.Getstarted',
    'Microsoft.MicrosoftOfficeHub',
    'Microsoft.MicrosoftSolitaireCollection',
    'Microsoft.People',
    'Microsoft.ZuneVideo',
    'Microsoft.Messaging','Microsoft.OneConnect','Microsoft.Print3D',
    'Microsoft.MSPaint',         # Paint 3D (не обычный Paint)
    'Microsoft.WindowsMaps',
    'Microsoft.PowerAutomateDesktop',
    'MicrosoftTeams',            # встроенный Teams Win11
    'Clipchamp',
    'Disney.','Netflix.','TikTok.','Instagram.',
    'Amazon.','SpotifyAB.','BytedanceInc.'
)

$script:AppxDescriptions = @{
    'Microsoft.549981C3F5F10'          = 'Cortana — голосовой ассистент. Обычно не нужен на рабочих станциях.'
    'Microsoft.Xbox'                   = 'Xbox — игровая платформа Microsoft.'
    'Microsoft.XboxApp'                = 'Xbox — приложение игровой платформы.'
    'Microsoft.XboxGame'               = 'Xbox Game Bar — оверлей для записи игр.'
    'Microsoft.XboxGaming'             = 'Xbox Gaming Overlay — оверлей.'
    'Microsoft.XboxIdentity'           = 'Xbox Identity Provider — авторизация Xbox.'
    'Microsoft.XboxSpeech'             = 'Xbox Speech — голосовые функции Xbox.'
    'Microsoft.MixedReality'           = 'Mixed Reality Portal — VR/AR компонент. Не нужен на обычных ПК.'
    'Microsoft.Microsoft3DViewer'      = '3D Viewer — просмотр 3D-объектов.'
    'Microsoft.SkypeApp'               = 'Skype — предустановленная версия мессенджера.'
    'Microsoft.BingNews'               = 'Microsoft News — новостная лента.'
    'Microsoft.BingWeather'            = 'MSN Weather — виджет погоды.'
    'Microsoft.WindowsFeedbackHub'     = 'Feedback Hub — отправка отзывов в Microsoft.'
    'Microsoft.GetHelp'                = 'Get Help — справка и средства устранения неполадок Windows 11. Рекомендуем оставить.'
    'Microsoft.Getstarted'             = 'Tips — советы по использованию Windows.'
    'Microsoft.MicrosoftOfficeHub'     = 'Office Hub — реклама подписки Microsoft 365.'
    'Microsoft.MicrosoftSolitaireCollection' = 'Solitaire Collection — пасьянсы с рекламой.'
    'Microsoft.People'                 = 'People — адресная книга с интеграцией соцсетей.'
    'Microsoft.ZuneVideo'              = 'Movies & TV — медиаплеер Microsoft.'
    'Microsoft.ZuneMusic'              = 'Медиаплеер Windows 11 (раньше Groove Music). Рекомендуем оставить.'
    'Microsoft.Messaging'              = 'Messaging — SMS через Bluetooth.'
    'Microsoft.OneConnect'             = 'Mobile Plans — управление мобильными тарифами.'
    'Microsoft.Print3D'                = 'Print 3D — утилита 3D-печати.'
    'Microsoft.MSPaint'                = 'Paint 3D — 3D-версия Paint. Обычный Paint отдельно.'
    'Microsoft.WindowsMaps'            = 'Maps — карты Microsoft.'
    'Microsoft.PowerAutomateDesktop'   = 'Power Automate Desktop — автоматизация задач.'
    'MicrosoftTeams'                   = 'Microsoft Teams (встроенный) — чат Win11. Не путать с устанавливаемым Teams.'
    'Clipchamp'                        = 'Clipchamp — видеоредактор Microsoft.'
    # Рекомендуем оставить:
    'Microsoft.Windows.Photos'         = 'Photos — просмотр и редактирование фотографий. Рекомендуем оставить.'
    'Microsoft.WindowsCalculator'      = 'Calculator — калькулятор. Рекомендуем оставить.'
    'Microsoft.WindowsNotepad'         = 'Notepad — блокнот. Рекомендуем оставить.'
    'Microsoft.WindowsCamera'          = 'Camera — приложение камеры.'
    'Microsoft.WindowsAlarms'          = 'Clock & Alarms — часы и будильники.'
    'Microsoft.ScreenSketch'           = 'Snipping Tool — инструмент захвата экрана. Рекомендуем оставить.'
    'Microsoft.MicrosoftStickyNotes'   = 'Sticky Notes — стикеры на рабочем столе.'
    'Microsoft.WindowsStore'           = 'Microsoft Store — магазин приложений. Удаление может сломать обновления.'
    'Microsoft.WindowsTerminal'        = 'Windows Terminal — терминал. Рекомендуем оставить.'
    'Microsoft.Paint'                  = 'Paint — обычный Paint (не 3D). Рекомендуем оставить.'
    'Microsoft.WindowsMediaPlayer'     = 'Windows Media Player. Рекомендуем оставить.'
}

$script:AppxDescriptionsEn = @{
    'Microsoft.549981C3F5F10'                  = 'Cortana — voice assistant. Usually not needed on workstations.'
    'Microsoft.Xbox'                           = 'Xbox — Microsoft gaming platform.'
    'Microsoft.XboxApp'                        = 'Xbox — gaming platform app.'
    'Microsoft.XboxGame'                       = 'Xbox Game Bar — game recording overlay.'
    'Microsoft.XboxGaming'                     = 'Xbox Gaming Overlay.'
    'Microsoft.XboxIdentity'                   = 'Xbox Identity Provider — Xbox sign-in.'
    'Microsoft.XboxSpeech'                     = 'Xbox Speech — Xbox voice features.'
    'Microsoft.MixedReality'                   = 'Mixed Reality Portal — VR/AR component. Not needed on ordinary PCs.'
    'Microsoft.Microsoft3DViewer'              = '3D Viewer — views 3D objects.'
    'Microsoft.SkypeApp'                       = 'Skype — preinstalled messenger.'
    'Microsoft.BingNews'                       = 'Microsoft News — news feed.'
    'Microsoft.BingWeather'                    = 'MSN Weather — weather app.'
    'Microsoft.WindowsFeedbackHub'             = 'Feedback Hub — sends feedback to Microsoft.'
    'Microsoft.GetHelp'                        = 'Get Help — help and Windows 11 troubleshooters. Recommended to keep.'
    'Microsoft.Getstarted'                     = 'Tips — Windows usage tips.'
    'Microsoft.MicrosoftOfficeHub'             = 'Office Hub — Microsoft 365 subscription promotion.'
    'Microsoft.MicrosoftSolitaireCollection'   = 'Solitaire Collection — card games with ads.'
    'Microsoft.People'                         = 'People — address book.'
    'Microsoft.ZuneVideo'                      = 'Movies & TV — Microsoft video player.'
    'Microsoft.ZuneMusic'                      = 'Windows 11 Media Player (formerly Groove Music). Recommended to keep.'
    'Microsoft.Messaging'                      = 'Messaging — SMS app.'
    'Microsoft.OneConnect'                     = 'Mobile Plans — cellular plan management.'
    'Microsoft.Print3D'                        = 'Print 3D — 3D printing tool.'
    'Microsoft.MSPaint'                        = 'Paint 3D — 3D version of Paint. The regular Paint is separate.'
    'Microsoft.WindowsMaps'                    = 'Maps — Microsoft maps.'
    'Microsoft.PowerAutomateDesktop'           = 'Power Automate Desktop — task automation.'
    'MicrosoftTeams'                           = 'Microsoft Teams (built-in) — Windows 11 chat. Not the installable Teams.'
    'Clipchamp'                                = 'Clipchamp — Microsoft video editor.'
    'Microsoft.Windows.Photos'                 = 'Photos — views and edits photos. Recommended to keep.'
    'Microsoft.WindowsCalculator'              = 'Calculator. Recommended to keep.'
    'Microsoft.WindowsNotepad'                 = 'Notepad. Recommended to keep.'
    'Microsoft.WindowsCamera'                  = 'Camera app.'
    'Microsoft.WindowsAlarms'                  = 'Clock & Alarms.'
    'Microsoft.ScreenSketch'                   = 'Snipping Tool — screen capture. Recommended to keep.'
    'Microsoft.MicrosoftStickyNotes'           = 'Sticky Notes.'
    'Microsoft.WindowsStore'                   = 'Microsoft Store. Removing it may break app updates.'
    'Microsoft.WindowsTerminal'                = 'Windows Terminal. Recommended to keep.'
    'Microsoft.Paint'                          = 'Paint — the regular one (not 3D). Recommended to keep.'
    'Microsoft.WindowsMediaPlayer'             = 'Windows Media Player. Recommended to keep.'
}

function Test-IsAppxBloatware {
    param([string]$Name)
    foreach ($b in $script:AppxBloatware) {
        if ($Name -like "$b*") { return $true }
    }
    return $false
}

function Get-AppxDescription {
    param([string]$Name)
    $table = if ($script:Lang -eq 'RU') { $script:AppxDescriptions } else { $script:AppxDescriptionsEn }
    # Самый длинный ключ первым: иначе «Microsoft.Xbox» перехватывал бы «Microsoft.XboxGame»
    foreach ($key in @($table.Keys | Sort-Object Length -Descending)) {
        if ($Name -like "$key*") { return $table[$key] }
    }
    return S 'DlgAppxNoDesc'
}

function Show-AppxCleanupDialog {
    Write-Log (S 'LogAppxCleanup') -Level Step
    $packages = @()
    try {
        $packages = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop |
                      Sort-Object DisplayName)
    } catch {
        Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        return
    }
    if ($packages.Count -eq 0) {
        Write-Log (S 'LogAppxNone') -Level Warn
        return
    }
    Write-Log "$(T 'Найдено предустановленных пакетов:' 'Provisioned packages found:') $($packages.Count)" -Level OK

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text    = S 'DlgAppxTitle'
    $dlg.Size    = New-Object System.Drawing.Size(860, 640)
    $dlg.MinimumSize = New-Object System.Drawing.Size(700, 520)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font    = $form.Font

    $hdr = New-Object System.Windows.Forms.Label
    $hdr.Text    = S 'DlgAppxHeader'
    $hdr.Location = New-Object System.Drawing.Point(12, 8)
    $hdr.Size    = New-Object System.Drawing.Size(820, 34)
    $dlg.Controls.Add($hdr)

    # Список пакетов
    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.Location     = New-Object System.Drawing.Point(12, 50)
    $clb.Size         = New-Object System.Drawing.Size(440, 510)
    $clb.CheckOnClick = $true
    $clb.IntegralHeight = $false
    $clb.Anchor = 'Top,Bottom,Left'
    $dlg.Controls.Add($clb)

    # Описание выбранного
    $descBox = New-Object System.Windows.Forms.RichTextBox
    $descBox.Location   = New-Object System.Drawing.Point(464, 50)
    $descBox.Size       = New-Object System.Drawing.Size(372, 160)
    $descBox.ReadOnly   = $true
    $descBox.BorderStyle = 'FixedSingle'
    $descBox.BackColor  = [System.Drawing.SystemColors]::Control
    $descBox.Font       = $form.Font
    $descBox.Anchor     = 'Top,Right'
    $dlg.Controls.Add($descBox)

    # Счётчик
    $statsLbl = New-Object System.Windows.Forms.Label
    $statsLbl.Location = New-Object System.Drawing.Point(464, 218)
    $statsLbl.Size     = New-Object System.Drawing.Size(372, 36)
    $statsLbl.Anchor   = 'Top,Right'
    $dlg.Controls.Add($statsLbl)

    function Update-AppxStats {
        param([int]$Delta = 0)
        $c = $clb.CheckedItems.Count + $Delta
        $statsLbl.Text = ([string](S 'DlgAppxTotal') -f $packages.Count) + "`n" +
                         ([string](S 'DlgAppxSelected') -f $c)
    }

    function Set-AppxDefaults {
        for ($i = 0; $i -lt $packages.Count; $i++) {
            $clb.SetItemChecked($i, (Test-IsAppxBloatware $packages[$i].DisplayName))
        }
        Update-AppxStats
    }

    # Заполняем список
    foreach ($pkg in $packages) {
        $label = $pkg.DisplayName
        if (Test-IsAppxBloatware $label) { $label += '  *' }
        [void]$clb.Items.Add($label)
    }
    Set-AppxDefaults

    $clb.Add_SelectedIndexChanged({
        $idx = $clb.SelectedIndex
        if ($idx -ge 0 -and $idx -lt $packages.Count) {
            $pkg  = $packages[$idx]
            $desc = Get-AppxDescription $pkg.DisplayName
            $mark = if (Test-IsAppxBloatware $pkg.DisplayName) { S 'DlgAppxBloatMark' } else { S 'DlgAppxSafeMark' }
            $descBox.Text = "$($pkg.DisplayName)`n$mark`n`n$desc`n`nPackageName:`n$($pkg.PackageName)"
        }
    })
    # Событие приходит до изменения галочки, поэтому текущий щелчок учитываем сами
    $clb.Add_ItemCheck({
        param($sender, $e)
        Update-AppxStats -Delta ([int]([string]$e.NewValue -eq 'Checked') - [int]([string]$e.CurrentValue -eq 'Checked'))
    })

    $top = 262
    function New-DlgBtn { param([string]$Text,[int]$Top,[int]$H=32) $b=New-Object System.Windows.Forms.Button; $b.Text=$Text; $b.Location=New-Object System.Drawing.Point(464,$Top); $b.Size=New-Object System.Drawing.Size(372,$H); $b.Anchor='Top,Right'; $dlg.Controls.Add($b); return $b }

    $btnAll  = New-DlgBtn (S 'DlgAppxSelectAll')   $top;       $top += 36
    $btnNone = New-DlgBtn (S 'DlgAppxDeselectAll')  $top;       $top += 36
    $btnDef  = New-DlgBtn (S 'DlgAppxDefaults')     $top;       $top += 50

    $btnDel  = New-DlgBtn (S 'DlgAppxRemove')       $top 42;    $top += 48
    $btnDel.BackColor = [System.Drawing.Color]::FromArgb(180, 50, 50)
    $btnDel.ForeColor = [System.Drawing.Color]::White
    $btnDel.FlatStyle = 'Flat'; $btnDel.FlatAppearance.BorderSize = 0

    $btnClose = New-DlgBtn (S 'DlgAppxClose')       $top
    $btnClose.DialogResult = 'Cancel'
    $dlg.CancelButton = $btnClose

    $btnAll.Add_Click({
        for ($i = 0; $i -lt $packages.Count; $i++) { $clb.SetItemChecked($i, $true) }
        Update-AppxStats
    })
    $btnNone.Add_Click({
        for ($i = 0; $i -lt $packages.Count; $i++) { $clb.SetItemChecked($i, $false) }
        Update-AppxStats
    })
    $btnDef.Add_Click({ Set-AppxDefaults })

    $btnDel.Add_Click({
        $selected = @()
        for ($i = 0; $i -lt $packages.Count; $i++) {
            if ($clb.GetItemChecked($i)) { $selected += $packages[$i] }
        }
        if ($selected.Count -eq 0) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg, (S 'DlgAppxNoneSelected'),
                (S 'DlgAppxTitle'), [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information)
            return
        }
        $confirm = [System.Windows.Forms.MessageBox]::Show($dlg,
            ([string](S 'DlgAppxConfirm') -f $selected.Count),
            (S 'DlgAppxTitle'),
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $dlg.Enabled = $false
        $removed = 0; $failed = 0
        foreach ($pkg in $selected) {
            Write-Log "$(S 'LogAppxRemoving') $($pkg.DisplayName)" -Level Step
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -ErrorAction Stop | Out-Null
                Write-Log "  $($pkg.DisplayName)" -Level OK -NoTimestamp
                $removed++
            } catch {
                Write-Log "  $($pkg.DisplayName): $($_.Exception.Message)" -Level Error -NoTimestamp
                $failed++
            }
        }
        $lvl = if ($failed -eq 0) { 'OK' } else { 'Warn' }
        Write-Log ([string](S 'LogAppxDone') -f $removed, $failed) -Level $lvl
        $dlg.Enabled = $true

        [void][System.Windows.Forms.MessageBox]::Show($dlg,
            ([string](S 'DlgAppxDone') -f $removed, $failed),
            (S 'DlgAppxTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information)
        $dlg.Close()
    })

    [void]$dlg.ShowDialog($form)
}

# ---------- Wrapper для операций ----------
$script:actionButtons = New-Object System.Collections.ArrayList

function Confirm-CopyModeDialog {
    # Режим «только копировать» действует на кнопки ленты; внутри этих окон команды выполняются — предупреждаем
    if (-not $copyModeCheck.Checked) { return $true }
    $r = [System.Windows.Forms.MessageBox]::Show($form, (S 'MsgCopyModeDialog'), (Get-WindowTitle), [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    return ($r -eq 'Yes')
}

function Invoke-Action {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string[]]$CopyCmds,
        [scriptblock]$ExecuteBlock
    )
    Write-Log ('=' * 60) -Level Muted
    Write-Log "$Title" -Level Step
    if ($copyModeCheck.Checked) {
        $text = $CopyCmds -join ' && '
        Set-Clipboard -Value $text
        Write-Log (S 'LogCopied') -Level OK
        Write-Log "  $text" -NoTimestamp
        Write-Log ''; return
    }
    if (-not $ExecuteBlock) { Write-Log 'No execute block.' -Level Error; return }
    foreach ($b in $script:actionButtons) { $b.Enabled = $false }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try { & $ExecuteBlock }
    catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
    finally {
        foreach ($b in $script:actionButtons) { $b.Enabled = $true }
        # «DISM: ремонт» включается не всегда, а только когда проверка нашла, что чинить
        Update-DismRepairButton
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
    Write-Log ''
}

# ---------- Создание группы и кнопки ----------
# ---------- Главная форма ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = Get-WindowTitle
$form.Size = New-Object System.Drawing.Size(1350, 700)
$form.KeyPreview = $true
$form.MinimumSize = New-Object System.Drawing.Size(820, 520)
$form.StartPosition = 'CenterScreen'
$form.Icon = [System.Drawing.SystemIcons]::Shield
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$tooltip = New-Object System.Windows.Forms.ToolTip
$tooltip.AutoPopDelay = 8000; $tooltip.InitialDelay = 500; $tooltip.ReshowDelay = 300; $tooltip.ShowAlways = $true

$script:actionButtons = New-Object System.Collections.ArrayList

# ==========================================================================
# Общие действия кнопок ленты
# ==========================================================================
$script:Actions = @{}

$script:Actions.ShowStatus = {
    Invoke-Action -Title (S 'LogShowStatus') -CopyCmds @('slmgr /dlv') -ExecuteBlock {
        [void](Invoke-SlmgrStep -Arguments @('/dlv')); Show-ActivationResult }
}
$script:Actions.ShowKey = {
    Invoke-Action -Title (S 'LogShowKey') -CopyCmds @('powershell -c "(Get-CimInstance SoftwareLicensingService).OA3xOriginalProductKey"') -ExecuteBlock {
        $k = Get-ProductKey
        Write-Log (S 'LogKeyResults') -Level Step
        if ($k.OemKey) { $ln = "$(S 'LogOemKey') $($k.OemKey)"; if ($k.OemEdition) { $ln += "  [$($k.OemEdition)]" }; Write-Log $ln -Level OK -NoTimestamp }
        else { Write-Log (S 'LogOemNotFound') -Level Muted -NoTimestamp }
        if ($k.RegKey) {
            if ($k.RegKey -like 'generic*') { $ln = "$(S 'LogRegKeyGeneric') $($k.RegKey)"; if ($k.RegEdition) { $ln += "  [$($k.RegEdition)]" }; Write-Log $ln -Level Warn -NoTimestamp; Write-Log (S 'LogRegKeyDigital') -Level Muted -NoTimestamp }
            else { $ln = "$(S 'LogRegKey') $($k.RegKey)"; if ($k.RegEdition) { $ln += "  [$($k.RegEdition)]" }; Write-Log $ln -Level OK -NoTimestamp }
        } else { Write-Log (S 'LogRegNotFound') -Level Muted -NoTimestamp }
        if ($k.PartialKey)  { Write-Log "$(S 'LogPartial') $($k.PartialKey)"  -Level Muted -NoTimestamp }
        if ($k.LicenseType) { Write-Log "$(S 'LogLicType') $($k.LicenseType)" -Level Muted -NoTimestamp }
        $best = if ($k.OemKey) { $k.OemKey } elseif ($k.RegKey -and $k.RegKey -notlike 'generic*') { $k.RegKey } else { '' }
        $msg = ''
        if ($k.OemKey) { $msg += "$(S 'MsgKeyOem')`n$($k.OemKey)"; if ($k.OemEdition) { $msg += "`n$(S 'MsgKeyEdition') $($k.OemEdition)" }; $msg += "`n`n" }
        if ($k.RegKey) { if ($k.RegKey -like 'generic*') { $msg += "$(S 'MsgKeyRegGeneric') $($k.RegKey)"; if ($k.RegEdition) { $msg += "`n$(S 'MsgKeyEdition') $($k.RegEdition)" }; $msg += "`n$(S 'MsgKeyDigital')`n`n" } else { $msg += "$(S 'MsgKeyReg')`n$($k.RegKey)"; if ($k.RegEdition) { $msg += "`n$(S 'MsgKeyEdition') $($k.RegEdition)" }; $msg += "`n`n" } }
        if ($k.PartialKey)  { $msg += "$(S 'MsgKeyPartial') $($k.PartialKey)`n" }
        if ($k.LicenseType) { $msg += "$(S 'MsgKeyLic') $($k.LicenseType)`n" }
        if (-not $msg) { $msg = S 'MsgKeyNotFound' }
        $dlgR = [System.Windows.Forms.MessageBox]::Show($form, $msg + "`n$(S 'MsgKeyCopyQ')", (S 'MsgKeyTitle'), [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information)
        if ($dlgR -eq [System.Windows.Forms.DialogResult]::Yes -and $best) { Set-Clipboard -Value $best; Write-Log "$(S 'LogKeyCopied') $best" -Level OK }
        elseif ($dlgR -eq [System.Windows.Forms.DialogResult]::Yes) { Write-Log (S 'LogNoKeyToCopy') -Level Warn }
    }
}
$script:Actions.RefreshBadge = { Update-StatusBadge; Write-Log (S 'LogRefreshBadge') -Level OK }
$script:Actions.About = {
    Invoke-Action -Title (S 'LogAbout') -CopyCmds @('powershell -NoProfile -Command "$PSVersionTable; Get-ComputerInfo | Select-Object WindowsProductName,WindowsVersion,OsHardwareAbstractionLayer"') -ExecuteBlock {
        Show-AboutDialog
    }
}





$script:Actions.BiosBeep = {
    Show-BiosBeepDialog
}

$script:Actions.LaptopKeys = {
    Show-LaptopKeysDialog
}

$script:Actions.WindowsErrors = {
    Show-WindowsErrorsDialog
}

$script:Actions.CpuGpuDiag = {
    Invoke-CpuGpuDiag
}

$script:Actions.Diagnostics = {
    if (Confirm-CopyModeDialog) { Show-DiagnosticsDialog }
}

$script:Actions.NetworkTools = {
    if (Confirm-CopyModeDialog) { Show-NetworkToolsDialog }
}

$script:Actions.AppxCleanup = {
    if (Confirm-CopyModeDialog) { Show-AppxCleanupDialog }
}

$script:Actions.OemInfo = {
    $data = Show-OemInfoDialog
    if (-not $data) { Write-Log (S 'Cancelled') -Level Warn; return }

    $cmds = @(
        'reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation" /f',
        'reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation" /v Manufacturer /t REG_SZ /d "<manufacturer>" /f',
        'reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation" /v SupportPhone /t REG_SZ /d "<phone>" /f',
        'reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation" /v Logo /t REG_SZ /d "<logo_path>" /f'
    )

    Invoke-Action -Title (S 'LogOemInfo') -CopyCmds $cmds -ExecuteBlock {
        try {
            if (-not (Test-Path -Path $OemInfoRegPath)) {
                New-Item -Path $OemInfoRegPath -Force -ErrorAction Stop | Out-Null
            }

            $values = @{
                Manufacturer = $data.Manufacturer
                Model        = $data.Model
                SupportPhone = $data.SupportPhone
                SupportURL   = $data.SupportURL
            }

            foreach ($name in $values.Keys) {
                if ([string]::IsNullOrWhiteSpace([string]$values[$name])) {
                    Remove-ItemProperty -Path $OemInfoRegPath -Name $name -ErrorAction SilentlyContinue
                } else {
                    Set-ItemProperty -Path $OemInfoRegPath -Name $name -Value ([string]$values[$name]) -Type String -Force -ErrorAction Stop
                    Write-Log "  $name = $($values[$name])" -NoTimestamp
                }
            }

            if ([string]::IsNullOrWhiteSpace($data.Logo)) {
                Remove-ItemProperty -Path $OemInfoRegPath -Name Logo -ErrorAction SilentlyContinue
            } else {
                if (-not (Test-Path -LiteralPath $data.Logo)) {
                    Write-Log "Logo file not found: $($data.Logo)" -Level Error
                    return
                }

                if ([System.IO.Path]::GetExtension($data.Logo) -notmatch '^\.bmp$') {
                    Write-Log (S 'LogOemInfoLogoWarning') -Level Warn
                }

                $destDir = Join-Path $env:SystemRoot 'System32\oobe\info'
                if (-not (Test-Path -LiteralPath $destDir)) {
                    New-Item -Path $destDir -ItemType Directory -Force -ErrorAction Stop | Out-Null
                }

                $destLogo = Join-Path $destDir 'OEMLogo.bmp'
                Copy-Item -LiteralPath $data.Logo -Destination $destLogo -Force -ErrorAction Stop
                Set-ItemProperty -Path $OemInfoRegPath -Name Logo -Value $destLogo -Type String -Force -ErrorAction Stop
                Write-Log "$(S 'LogOemInfoLogoCopied') $destLogo" -Level OK
            }

            Write-Log (S 'LogOemInfoApplied') -Level OK
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    }
}
$script:Actions.RenameJoin = {
    $data = Show-RenameJoinDialog
    if (-not $data) { Write-Log (S 'Cancelled') -Level Warn; return }

    $copy = @()
    if ($data.Domain) {
        $copy += 'Add-Computer -DomainName "' + $data.Domain + '" -NewName "' + $data.NewName + '" -Credential (Get-Credential) -Force'
    } elseif ($data.NewName -and ($data.NewName -ne $env:COMPUTERNAME)) {
        $copy += 'Rename-Computer -NewName "' + $data.NewName + '" -Force'
    } else {
        $copy += 'hostname'
    }

    Invoke-Action -Title (S 'LogRenameJoin') -CopyCmds $copy -ExecuteBlock {
        try {
            if ($data.Domain) {
                $cred = Get-Credential -Message "Domain credentials for $($data.Domain)"
                if (-not $cred) { Write-Log (S 'Cancelled') -Level Warn; return }
                if ($data.NewName) {
                    Add-Computer -DomainName $data.Domain -NewName $data.NewName -Credential $cred -Force -ErrorAction Stop
                } else {
                    Add-Computer -DomainName $data.Domain -Credential $cred -Force -ErrorAction Stop
                }
                Write-Log (S 'LogDomainJoinDone') -Level OK
                Write-Log (S 'LogRebootNeeded') -Level Warn
            } elseif ($data.NewName -and ($data.NewName -ne $env:COMPUTERNAME)) {
                Rename-Computer -NewName $data.NewName -Force -ErrorAction Stop
                Write-Log (S 'LogRenameOnlyDone') -Level OK
                Write-Log (S 'LogRebootNeeded') -Level Warn
            } else {
                Write-Log 'Computer name is unchanged.' -Level Warn
            }
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    }
}
$script:Actions.AutopilotHash = {
    $choice = [System.Windows.Forms.MessageBox]::Show(
        $form, (S 'DlgAutopilotMode'), (S 'DlgAutopilotTitle'),
        [System.Windows.Forms.MessageBoxButtons]::YesNoCancel,
        [System.Windows.Forms.MessageBoxIcon]::Question,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button1
    )
    if ($choice -eq [System.Windows.Forms.DialogResult]::Cancel) { Write-Log (S 'Cancelled') -Level Warn; return }

    $online = ($choice -eq [System.Windows.Forms.DialogResult]::No)
    $outFile = $null

    if (-not $online) {
        $sfd = New-Object System.Windows.Forms.SaveFileDialog
        $sfd.Title = S 'DlgAutopilotTitle'
        $sfd.Filter = 'CSV files (*.csv)|*.csv|All files (*.*)|*.*'
        $sfd.FileName = "AutopilotHWID_$env:COMPUTERNAME.csv"
        $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')
        if ($sfd.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
            $sfd.Dispose(); Write-Log (S 'Cancelled') -Level Warn; return
        }
        $outFile = $sfd.FileName
        $sfd.Dispose()
    }

    $copyCmd = if ($online) { 'Get-WindowsAutoPilotInfo -Online' } else { "Get-WindowsAutoPilotInfo -OutputFile `"$outFile`"" }
    Invoke-Action -Title (S 'LogAutopilotHash') -CopyCmds @($copyCmd) -ExecuteBlock {
        $scriptPath = Ensure-AutopilotScript
        if (-not $scriptPath) { Write-Log (S 'LogAutopilotNotFound') -Level Error; return }

        try {
            Write-Log "$(S 'LogRunning') $scriptPath" -Level Step
            if ($online) {
                & $scriptPath -Online
                Write-Log (S 'LogAutopilotOnline') -Level OK
            } else {
                & $scriptPath -OutputFile $outFile
                Write-Log "$(S 'LogAutopilotSaved') $outFile" -Level OK
            }
        } catch {
            Write-Log "$(S 'LogAutopilotFailed') $($_.Exception.Message)" -Level Error
        }
    }
}
$script:Actions.BitLocker = {
    $drive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') } else { 'C:' }
    Invoke-Action -Title (S 'LogBitLocker') -CopyCmds @("manage-bde -status $drive", "manage-bde -off $drive") -ExecuteBlock {
        $info = Get-SystemDriveBitLockerInfo
        Write-Log "$(S 'LogBitLockerDrive') $($info.Drive)" -Level Step
        Write-Log "Source: $($info.Source)" -Level Muted
        Write-Log "$(S 'LogBitLockerProtection') $($info.ProtectionStatus)" -NoTimestamp
        Write-Log "$(S 'LogBitLockerConversion') $($info.ConversionStatus)" -NoTimestamp
        Write-Log "$(S 'LogBitLockerEncrypted') $($info.EncryptionPercentage)%" -NoTimestamp
        if ($info.LockStatus) { Write-Log "$(S 'LogBitLockerLocked') $($info.LockStatus)" -NoTimestamp }
        if ($info.RawStatus) {
            Write-Log (S 'LogBitLockerRaw') -Level Muted
            foreach ($line in ($info.RawStatus -split "`r?`n")) {
                if ($line.Trim()) { Write-Log "  $line" -Level Muted -NoTimestamp }
            }
        }
        if (-not $info.IsKnown) { Write-Log (S 'LogBitLockerUnknown') -Level Warn; return }
        if (-not $info.IsEnabled) { Write-Log (S 'LogBitLockerNotEnabled') -Level OK; return }
        $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgBitLockerDisable'),(S 'DlgBitLockerDisableTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
        $res = Invoke-ManageBde -Arguments @('-off', $info.Drive)
        if ($res.Output) {
            foreach ($line in ($res.Output -split "`r?`n")) {
                if ($line.Trim()) { Write-Log "  $line" -NoTimestamp }
            }
        }
        if ($res.ExitCode -and $res.ExitCode -ne 0) { Write-Log "manage-bde exit code: $($res.ExitCode)" -Level Warn }
        else { Write-Log (S 'LogBitLockerOffStarted') -Level OK }
    }
}

$script:Actions.CheckActivationServer = {
    $server = 'activation.sls.microsoft.com'
    $port = 443
    Invoke-Action -Title (S 'LogCheckActivationServer') -CopyCmds @("Test-NetConnection $server -Port $port") -ExecuteBlock {
        Write-Log "$(S 'LogActivationServerTarget') $($server):$port" -Level Step
        $usedFallback = $false
        try {
            $cmd = Get-Command Test-NetConnection -ErrorAction SilentlyContinue
            if ($cmd) {
                $r = Test-NetConnection -ComputerName $server -Port $port -InformationLevel Detailed -WarningAction SilentlyContinue -ErrorAction Stop
                if ($r.RemoteAddress) { Write-Log "$(S 'LogActivationServerDns') $($r.RemoteAddress)" -NoTimestamp }
                Write-Log "$(S 'LogActivationServerTcp') $($r.TcpTestSucceeded)" -NoTimestamp
                if ($r.TcpTestSucceeded) { Write-Log (S 'LogActivationServerOk') -Level OK; return }
                Write-Log (S 'LogActivationServerFail') -Level Error
                return
            }
            $usedFallback = $true
        } catch {
            Write-Log "$(S 'LogActivationServerFallback') $($_.Exception.Message)" -Level Warn
            $usedFallback = $true
        }

        if ($usedFallback) {
            $client = $null
            try {
                $client = New-Object System.Net.Sockets.TcpClient
                $async = $client.BeginConnect($server, $port, $null, $null)
                $ok = $async.AsyncWaitHandle.WaitOne(5000, $false)
                if (-not $ok) { throw 'TCP connect timeout after 5 seconds.' }
                $client.EndConnect($async)
                Write-Log (S 'LogActivationServerOk') -Level OK
            } catch {
                Write-Log "$(S 'LogActivationServerFail') $($_.Exception.Message)" -Level Error
            } finally {
                if ($client) { $client.Close(); $client.Dispose() }
            }
        }
    }
}
# Точка восстановления: общая для кнопки «Создать точку восстановления» и установки драйверов (там — в фоне)
function New-HelperRestorePoint {
    # -Quiet: неудача — одна строка-предупреждение без подсказок
    param([Parameter(Mandatory)][string]$Description, [switch]$Quiet)
    Write-Log "$(S 'LogRestorePointDescription') $Description" -Level Step
    try {
        # Если точка уже создавалась за последние 24 часа, Windows не создаёт новую и сообщает об этом только предупреждением
        $warn = $null
        Checkpoint-Computer -Description $Description -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable warn
        if (@($warn).Count -gt 0) {
            Write-Log "$(S 'LogRestorePointFailed') $($warn[0])" -Level Warn
            return [pscustomobject]@{ Created = $false; Message = [string]$warn[0] }
        }
        Write-Log (S 'LogRestorePointCreated') -Level OK
        return [pscustomobject]@{ Created = $true; Message = '' }
    } catch {
        Write-Log "$(S 'LogRestorePointFailed') $($_.Exception.Message)" -Level $(if ($Quiet) { 'Warn' } else { 'Error' })
        if (-not $Quiet) { Write-Log (S 'LogRestorePointHint') -Level Warn }
        return [pscustomobject]@{ Created = $false; Message = $_.Exception.Message }
    }
}
$script:Actions.CreateRestorePoint = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgCreateRestorePoint'),(S 'DlgRestorePointTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button1)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    $desc = 'Activation Helper ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    Invoke-Action -Title (S 'LogCreateRestorePoint') -CopyCmds @('Checkpoint-Computer -Description "Activation Helper" -RestorePointType MODIFY_SETTINGS') -ExecuteBlock {
        [void](New-HelperRestorePoint -Description $desc)
    }
}
$script:Actions.RebootNow = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgRebootNow'),(S 'DlgPowerTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title (S 'LogRebootNow') -CopyCmds @('shutdown.exe /r /t 0') -ExecuteBlock {
        if (-not (Test-Path -LiteralPath $ShutdownExe)) { Write-Log (S 'LogShutdownExeNotFound') -Level Error; return }
        Write-Log (S 'LogRebooting') -Level Warn
        Start-Process -FilePath $ShutdownExe -ArgumentList '/r','/t','0' -ErrorAction Stop
    }
}
$script:Actions.ShutdownNow = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgShutdownNow'),(S 'DlgPowerTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title (S 'LogShutdownNow') -CopyCmds @('shutdown.exe /s /t 0') -ExecuteBlock {
        if (-not (Test-Path -LiteralPath $ShutdownExe)) { Write-Log (S 'LogShutdownExeNotFound') -Level Error; return }
        Write-Log (S 'LogShuttingDown') -Level Warn
        Start-Process -FilePath $ShutdownExe -ArgumentList '/s','/t','0' -ErrorAction Stop
    }
}
$script:Actions.DismHealth = {
    Invoke-Action -Title (S 'LogDismHealth') -CopyCmds @('DISM.exe /Online /Cleanup-Image /CheckHealth','DISM.exe /Online /Cleanup-Image /ScanHealth') -ExecuteBlock {
        $r1 = Invoke-DismWithProgress -Title 'DISM CheckHealth' -Arguments @('/Online','/Cleanup-Image','/CheckHealth')
        if ($r1.ExitCode -notin 0,3010) {
            Write-Log 'CheckHealth failed. ScanHealth was not started.' -Level Error
            return
        }

        $r2 = Invoke-DismWithProgress -Title 'DISM ScanHealth' -Arguments @('/Online','/Cleanup-Image','/ScanHealth')
        if ($r2.ExitCode -notin 0,3010) { return }
        Write-Log (S 'LogDismHealthStarted') -Level OK
        Set-OperationProgress -Hide

        # Код 0 у ScanHealth бывает и при найденном повреждении — итог определяем по содержанию ответа
        $state = Get-DismImageHealthState -LogFile $r2.LogFile
        $repairName = S 'BtnDismRestore'
        switch ($state) {
            'Healthy' {
                $script:DismRepairNeeded = $false
                $msg = T 'Итог проверки DISM: повреждений образа Windows не найдено. Ремонт не нужен.' 'DISM check result: no Windows image corruption found. No repair needed.'
                Write-Log $msg -Level OK
                $icon = [System.Windows.Forms.MessageBoxIcon]::Information
            }
            'Repairable' {
                $script:DismRepairNeeded = $true
                $msg = (T "Итог проверки DISM: найдено повреждение образа Windows, его можно исправить.`nНужно применить ремонт: кнопка «{0}» (секция «Инструменты») теперь активна." "DISM check result: Windows image corruption found, it can be repaired.`nApply the repair: the '{0}' button (Tools section) is now enabled.") -f $repairName
                Write-Log ($msg -replace "`n", ' ') -Level Warn
                $icon = [System.Windows.Forms.MessageBoxIcon]::Warning
            }
            'NonRepairable' {
                $script:DismRepairNeeded = $false
                $msg = T "Итог проверки DISM: найдено повреждение образа Windows, которое DISM исправить не может.`nНужна переустановка Windows или обновление «поверх» с ISO той же версии." "DISM check result: Windows image corruption found that DISM cannot repair.`nReinstall Windows or run an in-place upgrade from an ISO of the same version."
                Write-Log ($msg -replace "`n", ' ') -Level Error
                $icon = [System.Windows.Forms.MessageBoxIcon]::Error
            }
            default {
                # Итог не распознан (например, необычный ответ DISM) — ремонт не запрещаем
                $script:DismRepairNeeded = $true
                $msg = (T "Не удалось распознать итог проверки DISM — смотрите вывод в журнале.`nКнопка «{0}» включена на случай, если ремонт нужен." "Could not recognize the DISM check result - see the output in the log.`nThe '{0}' button is enabled in case a repair is needed.") -f $repairName
                Write-Log ($msg -replace "`n", ' ') -Level Warn
                $icon = [System.Windows.Forms.MessageBoxIcon]::Warning
            }
        }
        Update-DismRepairButton
        [void][System.Windows.Forms.MessageBox]::Show($form, $msg, (S 'LogDismHealth'), [System.Windows.Forms.MessageBoxButtons]::OK, $icon)
    }
}

# Итог проверки образа: Healthy / Repairable / NonRepairable / Unknown
function Get-DismImageHealthState {
    param([string]$LogFile)
    # 1) Текст ответа DISM (английская Windows)
    $text = ''
    if ($LogFile -and (Test-Path -LiteralPath $LogFile)) {
        try { $text = [string](Get-Content -LiteralPath $LogFile -Raw -ErrorAction Stop) } catch { }
    }
    if ($text -match 'No component store corruption detected') { return 'Healthy' }
    if ($text -match 'cannot be repaired|not repairable') { return 'NonRepairable' }
    if ($text -match 'component store is repairable') { return 'Repairable' }
    # 2) Не зависит от языка Windows: состояние, сохранённое последней проверкой (быстро, без повторного сканирования)
    try {
        $ProgressPreference = 'SilentlyContinue'
        $r = Repair-WindowsImage -Online -CheckHealth -ErrorAction Stop
        $st = [string]$r.ImageHealthState
        if ($st -in @('Healthy', 'Repairable', 'NonRepairable')) { return $st }
    } catch { }
    return 'Unknown'
}

# Кнопка «DISM: ремонт» активна, только если последняя проверка DISM нашла, что чинить
$script:DismRepairNeeded = $false
function Update-DismRepairButton {
    $b = $script:ribBtnDismRestore
    if (-not $b) { return }
    $on = [bool]$script:DismRepairNeeded
    $b.Enabled = $on
    if ($on) {
        # Янтарный — привлечь внимание: есть что чинить
        $b.BackColor = [System.Drawing.Color]::FromArgb(110, 80, 10)
        $b.ForeColor = [System.Drawing.Color]::FromArgb(255, 215, 110)
        $b.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(200, 150, 40)
    } else {
        $b.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 68)
        $b.ForeColor = [System.Drawing.Color]::FromArgb(210, 210, 235)
        $b.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(70, 70, 100)
    }
}

$script:Actions.DismRestore = {
    if (-not $copyModeCheck.Checked) {
        $q = T "Запустить ремонт образа Windows (DISM /RestoreHealth)?`n`nЗаймёт 10–30 минут, нужен интернет: исправные файлы берутся из Windows Update.`nПосле ремонта нужна перезагрузка." "Start the Windows image repair (DISM /RestoreHealth)?`n`nTakes 10-30 minutes and needs internet: good files are taken from Windows Update.`nA reboot is required after the repair."
        $r = [System.Windows.Forms.MessageBox]::Show($form, $q, (S 'BtnDismRestore'), [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    }
    Invoke-Action -Title (S 'BtnDismRestore') -CopyCmds @('DISM.exe /Online /Cleanup-Image /RestoreHealth') -ExecuteBlock {
        $res = Invoke-DismWithProgress -Title 'DISM RestoreHealth' -Arguments @('/Online','/Cleanup-Image','/RestoreHealth')
        Set-OperationProgress -Hide
        if ($res.ExitCode -in 0,3010) {
            $script:DismRepairNeeded = $false
            Write-Log (T 'Ремонт образа Windows выполнен. Для завершения нужна перезагрузка.' 'Windows image repair completed. A reboot is required to finish.') -Level OK
            $ans = [System.Windows.Forms.MessageBox]::Show($form,
                (T "Ремонт образа Windows выполнен успешно.`nЧтобы изменения применились, нужно перезагрузить компьютер.`n`nПерезагрузить сейчас?" "The Windows image repair completed successfully.`nThe computer must be restarted to apply the changes.`n`nRestart now?"),
                (S 'BtnDismRestore'), [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
            if ($ans -eq 'Yes') {
                if (-not (Test-Path -LiteralPath $ShutdownExe)) { Write-Log (S 'LogShutdownExeNotFound') -Level Error; return }
                Write-Log (S 'LogRebooting') -Level Warn
                Start-Process -FilePath $ShutdownExe -ArgumentList '/r','/t','0' -ErrorAction Stop
            } else {
                Write-Log (T 'Перезагрузка отложена — перезагрузите компьютер позже.' 'Reboot postponed - restart the computer later.') -Level Warn
            }
        } else {
            # Кнопка остаётся активной — можно повторить после устранения причины
            $hex = Resolve-WindowsErrorCode ([string]$res.ExitCode)
            $hint = if ($hex -eq '0x800F081F') { T ' Не найдены исходные файлы: проверьте интернет или укажите install.wim с ISO той же версии (DISM /Source).' ' Source files not found: check internet or specify install.wim from an ISO of the same version (DISM /Source).' } else { '' }
            Write-Log "$(T 'Ремонт не выполнен, код' 'Repair failed, code') $($res.ExitCode)$(if ($hex) { " ($hex)" }).$hint" -Level Error
            [void][System.Windows.Forms.MessageBox]::Show($form,
                "$(T 'Ремонт не выполнен, код' 'Repair failed, code') $($res.ExitCode)$(if ($hex) { " ($hex)" }).$hint`n`n$(T 'Подробности — в журнале Helper.' 'Details are in the Helper log.')",
                (S 'BtnDismRestore'), [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
        }
    }
}

# Длительное диагностическое чтение — в отдельном runspace: окно Helper не «зависает» (кнопки действий
# уже заблокированы Invoke-Action). В фон передаются функции этого скрипта и переменные уровня скрипта,
# кроме контролов WinForms; Write-Log там — пустышка (контролы можно трогать только из GUI-потока).
# Если фоновый запуск не удался — функция выполняется как раньше, в GUI-потоке.
function Invoke-HelperFunctionInBackground {
    param([Parameter(Mandatory)][string]$FunctionName)
    $ps = $null; $rs = $null
    try {
        $self = $PSCommandPath
        $defs = New-Object System.Text.StringBuilder
        foreach ($f in @(Get-ChildItem function: | Where-Object { $_.ScriptBlock.File -and $_.ScriptBlock.File -eq $self })) {
            [void]$defs.AppendLine("function $($f.Name) {")
            [void]$defs.AppendLine($f.Definition)
            [void]$defs.AppendLine('}')
        }
        [void]$defs.AppendLine('function Write-Log { }')
        $vars = @{}
        $skipVars = @('_', 'args', 'input', 'this', 'MyInvocation', 'PSCommandPath', 'PSScriptRoot', 'PSBoundParameters', 'PSCmdlet', 'foreach', 'switch', 'Matches', 'LASTEXITCODE', 'Error', 'StackTrace')
        foreach ($v in @(Get-Variable -Scope Script)) {
            if ($skipVars -contains $v.Name -or $v.Name -like '__Helper*') { continue }
            if ($v.Options -band ([System.Management.Automation.ScopedItemOptions]::Constant -bor [System.Management.Automation.ScopedItemOptions]::ReadOnly)) { continue }
            if ($null -eq $v.Value) { continue }
            $tn = $v.Value.GetType().FullName
            if ($tn -like 'System.Windows.Forms.*' -or $tn -like 'System.Drawing.*') { continue }
            if ($v.Value -is [string] -or $v.Value -is [ValueType] -or $v.Value -is [hashtable] -or
                $v.Value -is [System.Collections.Specialized.OrderedDictionary] -or $v.Value -is [object[]]) { $vars[$v.Name] = $v.Value }
        }
        $rs = [runspacefactory]::CreateRunspace()
        $rs.Open()
        $ps = [PowerShell]::Create()
        $ps.Runspace = $rs
        # Имена параметров не должны совпадать с переменными Helper ($Name, $k и т.п.) — иначе Set-Variable их перезапишет
        [void]$ps.AddScript({
            param($__HelperDefs, $__HelperVars, $__HelperFunc)
            foreach ($__HelperKey in @($__HelperVars.Keys)) { Set-Variable -Name $__HelperKey -Value $__HelperVars[$__HelperKey] -Scope Script -ErrorAction SilentlyContinue }
            . ([scriptblock]::Create($__HelperDefs))
            & $__HelperFunc
        }.ToString()).AddArgument($defs.ToString()).AddArgument($vars).AddArgument($FunctionName)
        $handle = $ps.BeginInvoke()
        while (-not $handle.IsCompleted) {
            [void]$handle.AsyncWaitHandle.WaitOne(100)
            [System.Windows.Forms.Application]::DoEvents()
        }
        $out = $ps.EndInvoke($handle)
        if ($out.Count -eq 0) {
            if ($ps.Streams.Error.Count -gt 0) { throw $ps.Streams.Error[0].Exception }
            throw 'no output'
        }
        return @($out | ForEach-Object { $_ })
    } catch {
        Write-Log "$(T 'Фоновый запуск не удался, выполняю в основном потоке:' 'Background run failed, running in the main thread:') $($_.Exception.Message)" -Level Warn
        return (& $FunctionName)
    } finally {
        if ($ps) { $ps.Dispose() }
        if ($rs) { $rs.Dispose() }
    }
}

$script:Actions.HardwareReport = {
    $sfd = New-Object System.Windows.Forms.SaveFileDialog
    $sfd.Title = S 'DlgHardwareReportTitle'
    $sfd.Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
    $sfd.FileName = "HardwareReport_$env:COMPUTERNAME`_$(Get-Date -Format 'yyyyMMdd_HHmm').txt"
    $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')
    if ($sfd.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
        $sfd.Dispose(); Write-Log (S 'Cancelled') -Level Warn; return
    }
    $outFile = $sfd.FileName
    $sfd.Dispose()

    Invoke-Action -Title (S 'LogHardwareReport') -CopyCmds @('Get-CimInstance Win32_ComputerSystem, Win32_BIOS, Win32_DiskDrive, Win32_NetworkAdapter') -ExecuteBlock {
        try {
            # Сбор занимает до полуминуты — в фоне, окно Helper при этом отвечает
            $report = [string](Invoke-HelperFunctionInBackground -FunctionName 'Get-HardwareReportText')
            Set-Content -LiteralPath $outFile -Value $report -Encoding UTF8 -Force
            Write-Log "$(S 'LogReportSaved') $outFile" -Level OK
            Write-Log '--- Summary ---' -Level Muted
            foreach ($line in (($report -split "`r?`n") | Select-Object -First 35)) {
                if ($line.Trim()) { Write-Log "  $line" -NoTimestamp }
            }
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
        }
    }
}

# v8.26: проверка разметки вместе с проверкой драйверов
function Get-DiskLayoutCheck {
    # Решает сам Expand-SystemDisk.ps1 (-Check, только чтение), чтобы правила были в одном месте. $null — проверить не удалось
    $path = Join-Path $script:HelperDir 'Expand-SystemDisk.ps1'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Write-Log "$(T 'Разметка диска не проверена: рядом с Helper нет файла' 'Disk layout was not checked: file not found next to Helper:') Expand-SystemDisk.ps1" -Level Warn
        return $null
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $System32Exe 'WindowsPowerShell\v1.0\powershell.exe'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$path`" -Check -Lang $script:Lang"
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $proc = $null
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        $out = $proc.StandardOutput.ReadToEndAsync(); $err = $proc.StandardError.ReadToEndAsync()
        $limit = (Get-Date).AddSeconds(60)
        while (-not $proc.WaitForExit(100)) {
            [System.Windows.Forms.Application]::DoEvents()
            if ((Get-Date) -gt $limit) { $proc.Kill(); throw (T 'нет ответа за 60 секунд' 'no answer within 60 seconds') }
        }
        $line = @($out.Result -split "`r?`n" | Where-Object { $_ -match '^\{.*\}$' }) | Select-Object -Last 1
        if (-not $line) { throw "ExitCode $($proc.ExitCode). $(([string]$err.Result).Trim())" }
        return ($line | ConvertFrom-Json)
    } catch {
        Write-Log "$(T 'Разметка диска не проверена:' 'Disk layout was not checked:') $($_.Exception.Message)" -Level Warn
        return $null
    } finally { if ($proc) { $proc.Dispose() } }
}

function Confirm-DiskLayoutFix {
    param([Parameter(Mandatory)]$Check)
    $q = "$(T 'На диске осталось свободное место, которое не отдано Windows.' 'The disk has free space that is not given to Windows.')`n`n" +
         "$($Check.drive): $($Check.sizeGB) GB  ->  $($Check.newSizeGB) GB  (+$($Check.gainGB) GB)"
    if ($Check.move -gt 0) { $q += "`n$(T 'Разделы восстановления будут перенесены в конец диска вместе с файлами:' 'Recovery partitions to be moved to the end of the disk with their files:') $($Check.move)" }
    if ($Check.factory) { $q += "`n`n$(T 'Похоже, есть заводской образ. Файлы сохранятся, но запуск заводского восстановления клавишей производителя после переноса не гарантирован.' 'There seems to be a factory image. Its files are kept, but starting the factory recovery with the vendor key is not guaranteed after the move.')" }
    $q += "`n`n$(T 'Во время работы не выключай компьютер.' 'Do not turn the computer off while it is working.')`n`n$(T 'Исправить сейчас?' 'Fix it now?')"
    $r = [System.Windows.Forms.MessageBox]::Show($form, $q, (T 'Разметка диска' 'Disk layout'), [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    return ($r -eq 'Yes')
}

function Start-ExpandDiskScript {
    # Отдельное окно консоли; права администратора наследует от Helper. -Confirmed — согласие уже получено в окне Helper
    param([Parameter(Mandatory)][string]$Path, [switch]$Confirmed)
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$Path`" -Apply -Pause -Lang $script:Lang"
    if ($Confirmed) { $a += ' -Yes' }
    Write-Log "$(S 'LogRunning') $Path" -Level Step
    Start-Process -FilePath (Join-Path $System32Exe 'WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $a -WorkingDirectory $script:HelperDir -ErrorAction Stop
    Write-Log (S 'LogScriptStarted') -Level OK
}

function Invoke-DiskLayoutCheck {
    # В режиме копирования ничего не запускаем: в буфере уже лежит команда проверки драйверов
    if ($copyModeCheck.Checked) { return }
    Invoke-Action -Title (T 'Проверка разметки диска' 'Disk layout check') -CopyCmds @('Expand-SystemDisk.ps1 -Check') -ExecuteBlock {
        $c = Get-DiskLayoutCheck
        if (-not $c) { return }
        switch ([string]$c.status) {
            'ok'      { Write-Log "$(T 'Разметка в порядке: свободного места за' 'The layout is fine: no unused space after') $($c.drive): $(T 'не осталось.' '')".TrimEnd() -Level OK; break }
            'skip'    { Write-Log $c.why -Level Muted; break }
            'blocked' {
                Write-Log "$(T 'На диске есть нераспределённое место, но автоматически его не отдать:' 'The disk has unallocated space, but it cannot be added automatically:') $($c.gainGB) GB" -Level Warn
                Write-Log "  $($c.why)" -Level Warn -NoTimestamp; break
            }
            'extend'  {
                Write-Log "$(T 'Разметка неправильная: не отдано Windows' 'The layout is wrong: not given to Windows') $($c.gainGB) GB. $($c.drive): $($c.sizeGB) GB -> $($c.newSizeGB) GB" -Level Warn
                if (Confirm-DiskLayoutFix -Check $c) { Start-ExpandDiskScript -Path (Join-Path $script:HelperDir 'Expand-SystemDisk.ps1') -Confirmed }
                else { Write-Log (T 'Разметка оставлена как есть. Исправить позже: кнопка «Расширить системный диск».' 'The layout was left as is. To fix it later, use the "Extend system disk" button.') -Level Warn }
                break
            }
            default   { Write-Log "$(T 'Разметка диска не проверена:' 'Disk layout was not checked:') $($c.status)" -Level Warn }
        }
    }
}

function Write-DriverProblemsToLog {
    # v8.28: бывшая кнопка «Проверить драйверы», теперь первый шаг «Драйверы: WU». Только чтение, интернет не нужен
    Write-Log (S 'LogProblemDevices') -Level Step
    $phantomCount = Get-PhantomDeviceCount
    if ($phantomCount -gt 0) {
        Write-Log "$(T 'Скрыто старых/отключённых устройств, которые не считаются проблемой драйвера:' 'Hidden old/disconnected devices that are not driver problems:') $phantomCount" -Level Muted
    }

    $items = Get-DriverHealthInfo
    if ($script:DriverHealthCheckError) {
        # Список устройств не прочитан — нельзя утверждать, что проблем нет
        Write-Log "$(T 'Проверка драйверов не выполнена: не удалось прочитать список устройств (Win32_PnPEntity).' 'Driver check was not performed: the device list (Win32_PnPEntity) could not be read.') $script:DriverHealthCheckError" -Level Error
        if (@($items).Count -gt 0) { Write-DeviceListToLog -Items $items }
        return
    }
    if (-not $items -or @($items).Count -eq 0) {
        Write-Log (S 'LogNoProblemDevices') -Level OK
        return
    }

    Write-Log "$(T 'Найдены реальные проблемы драйверов/устройств:' 'Real driver/device problems found:') $(@($items).Count)" -Level Warn
    Write-DeviceListToLog -Items $items
}

$script:Actions.ExportDrivers = {
    $folder = Show-FolderPicker -Description (S 'DlgExportDriversFolder')
    if (-not $folder) { Write-Log (S 'Cancelled') -Level Warn; return }
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }

    Invoke-Action -Title (S 'LogExportDrivers') -CopyCmds @("pnputil /export-driver * `"$folder`"") -ExecuteBlock {
        if (-not (Test-Path -LiteralPath $PnpUtilExe)) { Write-Log (S 'LogPnputilNotFound') -Level Error; return }
        $res = Invoke-NativeCommandLogged -FilePath $PnpUtilExe -Arguments @('/export-driver','*',$folder)
        if ($res.ExitCode -eq 0) { Write-Log (S 'LogDriverExportDone') -Level OK }
    }
}

$script:Actions.InstallDrivers = {
    $folder = Show-FolderPicker -Description (S 'DlgInstallDriversFolder')
    if (-not $folder) { Write-Log (S 'Cancelled') -Level Warn; return }
    $infPath = Join-Path $folder '*.inf'

    Invoke-Action -Title (S 'LogInstallDrivers') -CopyCmds @("pnputil /add-driver `"$infPath`" /subdirs /install") -ExecuteBlock {
        if (-not (Test-Path -LiteralPath $PnpUtilExe)) { Write-Log (S 'LogPnputilNotFound') -Level Error; return }
        $res = Install-DriverFolder -Folder $folder
        switch ($res.State) {
            'Installed' { Write-Log (S 'LogDriverInstallDone') -Level OK }
            'NoChange'  { Write-Log (S 'LogDriverNoChange') -Level Warn }
            default     { Write-Log "$(S 'LogDriverInstallFail') ($($res.Error))" -Level Error }
        }
        if ($res.Reboot) { Write-Log (S 'LogDriverRebootNeeded') -Level Warn }
    }
}

# ==========================================================================
# v8.24: драйверы только от Microsoft — Windows Update + Microsoft Update Catalog
# ==========================================================================
# Подбор только по Hardware ID. У каталога нет API: разбираем HTML Search.aspx, страницу деталей
# (ScopedViewInline.aspx: разрядность и список поддерживаемых Hardware ID) и ответ DownloadDialog.aspx.
# Долгая работа идёт в отдельном runspace, который живёт, пока открыто окно: COM-объекты найденных
# обновлений Windows Update остаются в нём, и для установки повторный поиск не нужен.
$script:CatalogBaseUrl = 'https://www.catalog.update.microsoft.com/'

# Функции, которые передаются в фоновый runspace (Write-Log там заменён очередью, см. New-DriverWorker)
$script:DriverWorkerFunctions = @(
    'S', 'T', 'ConvertTo-CmdArg', 'Invoke-NativeCommandLogged', 'Format-SizeText',
    'Convert-CmProblemCodeToText', 'Get-DriverSignedInfoMap', 'New-DriverHealthItem', 'Get-DriverHealthInfo',
    'Get-ComputerSearchContext', 'Get-SubsystemVendorName', 'Get-PnpStringProperty', 'Get-DriverSearchInfo',
    'New-HelperRestorePoint', 'Test-WindowsAuditMode', 'Invoke-DriverRestorePoint', 'Set-DriverWorkerStatus', 'Test-DriverWorkerCancel', 'Get-DriverOsTarget',
    'Invoke-CatalogRequest', 'ConvertFrom-CatalogHtml', 'Get-CatalogMinBuild', 'ConvertFrom-CatalogSearchHtml',
    'Get-CatalogSearchPage', 'Get-CatalogUpdateDetails', 'Request-CatalogDetails', 'Get-CatalogDownloadFiles', 'Test-DriverIdSpecific',
    'Get-DriverIdList', 'Get-CatalogQueryList', 'Find-CatalogDriver', 'ConvertTo-DriverVersion', 'New-DriverUpdateRow',
    'New-CatalogDriverRow', 'Get-DriverDeviceTable', 'Get-CatalogTargetDevices', 'Get-WuErrorText',
    'Search-WindowsUpdateDrivers', 'Test-DriverInternet', 'Search-DriverUpdates', 'Search-CatalogManual',
    'Get-PresentDeviceIds', 'Get-DeviceDriverMap', 'Get-PreviousDriverText',
    'Get-OemInfNames', 'Get-InfDriverVersion', 'Test-DriverCatalogSignature', 'Install-DriverFolder',
    'Install-CatalogDriver', 'Install-WuDriver', 'Install-SelectedDrivers', 'Install-LocalLanDrivers',
    'Get-DriverJournalPath', 'Add-DriverJournalEntry', 'Get-DriverJournalEntries', 'Test-DriverJournalInf', 'Undo-JournalDriver'
)

function Set-DriverWorkerStatus {
    param([string]$Text, [int]$Percent = -1)
    if ($script:DriverSync) { $script:DriverSync.Status = $Text; $script:DriverSync.Percent = $Percent }
}

function Test-DriverWorkerCancel {
    return [bool]($script:DriverSync -and $script:DriverSync.Cancel)
}

function Get-DriverOsTarget {
    $build = 0
    try { $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).CurrentBuildNumber } catch { }
    if ($build -le 0) { $build = [Environment]::OSVersion.Version.Build }
    # В 32-битном процессе настоящая разрядность Windows — в PROCESSOR_ARCHITEW6432
    $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    return [pscustomobject]@{ Build = $build; Arch = ([string]$arch).ToUpperInvariant() }
}

# ---------- Каталог: запросы и разбор HTML ----------
function Invoke-CatalogRequest {
    # Текст страницы или (с -OutFile) файл на диск; до трёх попыток
    param(
        [Parameter(Mandatory)][string]$Uri,
        [string]$Body = '',
        [string]$OutFile = '',
        [int]$TimeoutSec = 40,
        [int]$Attempts = 3
    )
    # Windows PowerShell 5.1 сам TLS 1.2 может не включить
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    for ($try = 1; $try -le $Attempts; $try++) {
        if (Test-DriverWorkerCancel) { throw (T 'Отменено' 'Cancelled') }
        $resp = $null; $stream = $null; $reader = $null; $file = $null
        try {
            $req = [Net.HttpWebRequest][Net.WebRequest]::Create($Uri)
            $req.Timeout = $TimeoutSec * 1000
            $req.ReadWriteTimeout = $TimeoutSec * 1000
            $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
            # Даты и подписи каталога — на английском, независимо от языка Windows
            $req.Headers.Add('Accept-Language', 'en-US')
            if ($req.Proxy) { $req.Proxy.Credentials = [Net.CredentialCache]::DefaultCredentials }
            if ($Body) {
                $bytes = [Text.Encoding]::UTF8.GetBytes($Body)
                $req.Method = 'POST'
                $req.ContentType = 'application/x-www-form-urlencoded'
                $req.ContentLength = $bytes.Length
                $out = $req.GetRequestStream()
                try { $out.Write($bytes, 0, $bytes.Length) } finally { $out.Dispose() }
            }
            $resp = $req.GetResponse()
            $stream = $resp.GetResponseStream()
            if (-not $OutFile) {
                $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
                return $reader.ReadToEnd()
            }
            $total = [double]$resp.ContentLength
            $done = [double]0
            $buffer = New-Object byte[] 131072
            $file = [IO.File]::Create($OutFile)
            while (($n = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $file.Write($buffer, 0, $n)
                $done += $n
                if ($script:DriverSync -and $total -gt 0) { $script:DriverSync.Percent = [int][Math]::Min(100, 100 * $done / $total) }
                if (Test-DriverWorkerCancel) { throw (T 'Отменено' 'Cancelled') }
            }
            if ($total -gt 0 -and $done -ne $total) { throw (T 'Файл скачан не полностью' 'Incomplete download') }
            return $OutFile
        } catch {
            if ($try -ge $Attempts -or (Test-DriverWorkerCancel)) { throw }
            Start-Sleep -Seconds (2 * $try)
        } finally {
            if ($file) { $file.Dispose() }
            if ($reader) { $reader.Dispose() }
            if ($stream) { $stream.Dispose() }
            if ($resp) { $resp.Close() }
        }
    }
}

function ConvertFrom-CatalogHtml {
    param([string]$Html)
    $t = [Net.WebUtility]::HtmlDecode(($Html -replace '<[^>]+>', ' '))
    return ($t -replace '\s+', ' ').Trim()
}

function Get-CatalogMinBuild {
    # Столбец Products -> минимальная сборка Windows, с которой подходит драйвер; 0 — для этой Windows не подходит.
    # «Windows 10 ... and later» подходит и для Windows 11 (у неё сборка 22000 и выше).
    param([string]$Products, [int]$OsBuild)
    $versions = @{
        '1507' = 10240; '1511' = 10586; '1607' = 14393; '1703' = 15063; '1709' = 16299; '1803' = 17134; '1809' = 17763
        '1903' = 18362; '1909' = 18363; '2004' = 19041; '20H2' = 19042; '21H1' = 19043; '22H2' = 22621; '23H2' = 22631
        '24H2' = 26100; '25H2' = 26200; '26H2' = 26300; '26H1' = 28000
    }
    $best = 0
    foreach ($p in ([regex]::Split($Products, ',\s*(?=Windows)'))) {
        # Только клиентская Windows 10/11; S-режим и серверы — отдельные продукты
        if ($p -notmatch '^Windows (10|11|- Client)' -or $p -match '^Windows (10 S|11 Client S|- Client S)\b') { continue }
        $min = 0
        if ($p -match 'version\s+(\d{2}H\d|\d{4})') {
            $v = $Matches[1].ToUpperInvariant()
            if ($v -eq '21H2') { $min = if ($p -match '^Windows 10') { 19044 } else { 22000 } }
            elseif ($v -eq '22H2' -and $p -match '^Windows 10') { $min = 19045 }
            elseif ($versions.ContainsKey($v)) { $min = $versions[$v] }
        }
        elseif ($p -match 'Vibranium') { $min = 19041 }
        elseif ($p -match 'Fall Creators Update') { $min = 16299 }
        elseif ($p -match 'Creators Update') { $min = 15063 }
        elseif ($p -match 'Anniversary Update') { $min = 14393 }
        elseif ($p -match '^Windows 11(\s+(and later|drivers).*)?$') { $min = 22000 }
        elseif ($p -match '^Windows 10(\s+(and later|LTSB|drivers).*)?$') { $min = 10240 }
        if ($min -eq 0 -or $min -gt $OsBuild) { continue }
        # Без «and later» — только то же поколение Windows
        if ($p -notmatch 'and later' -and $min -lt 22000 -and $OsBuild -ge 22000) { continue }
        if ($min -gt $best) { $best = $min }
    }
    return $best
}

function ConvertFrom-CatalogSearchHtml {
    param([string]$Html)
    $rows = New-Object System.Collections.ArrayList
    $culture = [Globalization.CultureInfo]::InvariantCulture
    foreach ($m in [regex]::Matches($Html, '(?s)<tr id="([0-9a-fA-F-]{36})_R\d+"[^>]*>(.*?)</tr>')) {
        $cells = @([regex]::Matches($m.Groups[2].Value, '(?s)<td[^>]*>(.*?)</td>') | ForEach-Object { $_.Groups[1].Value })
        if ($cells.Count -lt 7) { continue }
        $date = [datetime]::MinValue
        [void][datetime]::TryParseExact((ConvertFrom-CatalogHtml $cells[4]), 'M/d/yyyy', $culture, [Globalization.DateTimeStyles]::None, [ref]$date)
        $size = [double]0
        if ($cells[6] -match '_originalSize">\s*(\d+)') { $size = [double]$Matches[1] }
        [void]$rows.Add([pscustomobject]@{
            UpdateId       = $m.Groups[1].Value.ToLowerInvariant()
            Title          = ConvertFrom-CatalogHtml $cells[1]
            Products       = ConvertFrom-CatalogHtml $cells[2]
            Classification = ConvertFrom-CatalogHtml $cells[3]
            Date           = $date
            Version        = ConvertFrom-CatalogHtml $cells[5]
            Size           = $size
        })
    }
    # Пустая выдача и незнакомая страница — разные вещи: во втором случае нельзя говорить «не найдено»
    if ($rows.Count -eq 0 -and $Html -notmatch 'catalogBody_noResultText') {
        throw (T 'Каталог Microsoft вернул неожиданную страницу (возможно, изменился формат сайта)' 'Microsoft Catalog returned an unexpected page (the site format may have changed)')
    }
    return [pscustomobject]@{ Rows = $rows.ToArray(); HasNext = [bool]($Html -match 'id="ctl00_catalogBody_nextPageLinkText"') }
}

function Get-CatalogSearchPage {
    # Page — с нуля; в выдаче 25 строк на страницу, свежие сверху
    param([Parameter(Mandatory)][string]$Query, [int]$Page = 0)
    $uri = $script:CatalogBaseUrl + 'Search.aspx?q=' + [Uri]::EscapeDataString($Query)
    if ($Page -gt 0) { $uri += "&p=$Page" }
    return (ConvertFrom-CatalogSearchHtml (Invoke-CatalogRequest -Uri $uri))
}

function Get-CatalogUpdateDetails {
    param([Parameter(Mandatory)][string]$UpdateId, [string]$Html = '')
    if (-not $script:CatalogDetailsCache) { $script:CatalogDetailsCache = @{} }
    if ($script:CatalogDetailsCache.ContainsKey($UpdateId)) { return $script:CatalogDetailsCache[$UpdateId] }
    if (-not $Html) { $Html = Invoke-CatalogRequest -Uri ($script:CatalogBaseUrl + 'ScopedViewInline.aspx?updateid=' + $UpdateId) }
    $get = {
        param([string]$Id)
        $m = [regex]::Match($html, '(?s)<span id="ScopedViewHandler_' + $Id + '">(.*?)</span>')
        if ($m.Success) { ConvertFrom-CatalogHtml $m.Groups[1].Value } else { '' }
    }
    $arch = ''
    $m = [regex]::Match($html, '(?s)<div id="archDiv">.*?</span>(.*?)</div>')
    if ($m.Success) { $arch = (ConvertFrom-CatalogHtml $m.Groups[1].Value).ToUpperInvariant() }
    $ids = @()
    $m = [regex]::Match($html, '(?s)id="driverhwIDs"[^>]*>(.*?)<span id="ScopedViewHandler_labelSupportedUpdateIDs"')
    if ($m.Success) {
        $ids = @([regex]::Matches($m.Groups[1].Value, '(?s)<div[^>]*>(.*?)</div>') |
            ForEach-Object { (ConvertFrom-CatalogHtml $_.Groups[1].Value).ToUpperInvariant() } | Where-Object { $_ })
    }
    $det = [pscustomobject]@{
        Arch         = $arch
        HardwareIds  = $ids
        Manufacturer = [string](& $get 'manufacturer')
        Class        = [string](& $get 'driverClass')
        Model        = [string](& $get 'driverModel')
        Version      = [string](& $get 'version')
    }
    $script:CatalogDetailsCache[$UpdateId] = $det
    return $det
}

function Request-CatalogDetails {
    # Несколько страниц деталей одновременно (по одной — до минуты на устройство). Что не загрузилось,
    # потом запросит Get-CatalogUpdateDetails обычным путём, с повторами.
    param([string[]]$UpdateIds)
    if (-not $script:CatalogDetailsCache) { $script:CatalogDetailsCache = @{} }
    $ids = @($UpdateIds | Where-Object { -not $script:CatalogDetailsCache.ContainsKey($_) })
    if ($ids.Count -lt 2) { return }
    # По умолчанию .NET Framework держит не больше двух соединений с одним сервером
    [Net.ServicePointManager]::FindServicePoint([Uri]$script:CatalogBaseUrl).ConnectionLimit = 8
    $jobs = @(foreach ($id in $ids) {
        $wc = New-Object System.Net.WebClient
        $wc.Encoding = [Text.Encoding]::UTF8
        $wc.Headers.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)')
        $wc.Headers.Add('Accept-Language', 'en-US')
        if ($wc.Proxy) { $wc.Proxy.Credentials = [Net.CredentialCache]::DefaultCredentials }
        [pscustomobject]@{ Id = $id; Client = $wc; Task = $wc.DownloadStringTaskAsync([Uri]($script:CatalogBaseUrl + 'ScopedViewInline.aspx?updateid=' + $id)) }
    })
    $limit = (Get-Date).AddSeconds(20)
    while (@($jobs | Where-Object { -not $_.Task.IsCompleted }).Count -gt 0 -and (Get-Date) -lt $limit -and -not (Test-DriverWorkerCancel)) { Start-Sleep -Milliseconds 40 }
    foreach ($j in $jobs) {
        if (-not $j.Task.IsCompleted) { $j.Client.CancelAsync() }
        elseif (-not $j.Task.IsFaulted -and -not $j.Task.IsCanceled) { [void](Get-CatalogUpdateDetails -UpdateId $j.Id -Html $j.Task.Result) }
        $j.Client.Dispose()
    }
}

function Get-CatalogDownloadFiles {
    param([Parameter(Mandatory)][string]$UpdateId)
    $json = '[{"size":0,"languages":"","uidInfo":"' + $UpdateId + '","updateID":"' + $UpdateId + '"}]'
    $html = Invoke-CatalogRequest -Uri ($script:CatalogBaseUrl + 'DownloadDialog.aspx') -Body ('updateIDs=' + [Net.WebUtility]::UrlEncode($json))
    $files = New-Object System.Collections.ArrayList
    foreach ($m in [regex]::Matches($html, "downloadInformation\[0\]\.files\[(\d+)\]\.url\s*=\s*'([^']+)'")) {
        $url = $m.Groups[2].Value
        # Скачиваем только с серверов Microsoft и только .cab
        $u = [Uri]$url
        if ($u.Host -notmatch '(^|\.)(windowsupdate|microsoft)\.com$' -or $u.AbsolutePath -notmatch '\.cab$') { continue }
        $sha = ''
        $h = [regex]::Match($html, "downloadInformation\[0\]\.files\[" + $m.Groups[1].Value + "\]\.sha256\s*=\s*'([^']*)'")
        if ($h.Success) { $sha = $h.Groups[1].Value }
        [void]$files.Add([pscustomobject]@{ Url = $url; Sha256 = $sha })
    }
    return $files.ToArray()
}

# ---------- Подбор по Hardware ID ----------
function Test-DriverIdSpecific {
    # Только ID конкретной модели устройства: общие (PCI\VEN_8086, USB\Class_03, PNP0C0A) для подбора опасны
    param([string]$Id)
    if ($Id -match '^(ROOT|SWD|SW|SYNTHETIC_DISPLAY)\b' -or $Id -match 'PNP[0-9A-F]{4}|VEN_PNP') { return $false }
    if ($Id -match 'VEN_') { return ($Id -match '(^|[\\&])VEN_[0-9A-Z]{3,4}&DEV_[0-9A-Z]{4}') }
    if ($Id -match 'VID_') { return ($Id -match 'VID_[0-9A-F]{4}&PID_[0-9A-F]{4}') }
    return ($Id -match '^(\*|[A-Z]+\\)[A-Z]{3,4}[0-9A-F]{4}$')
}

function Get-DriverIdList {
    # Hardware ID от точного к общему, затем совместимые ID (у PCI именно там лежит VEN_xxxx&DEV_xxxx)
    param([string[]]$HardwareIds, [string[]]$CompatibleIds)
    $list = New-Object 'System.Collections.Generic.List[string]'
    foreach ($id in @(@($HardwareIds) + @($CompatibleIds) | Where-Object { $_ } | ForEach-Object { $_.Trim().ToUpperInvariant() })) { [void]$list.Add($id) }
    # Windows всегда даёт PCI-устройству ещё VEN&DEV&REV и VEN&DEV, а в каталоге часто указан именно ID с REV.
    # Если совместимые ID прочитать не удалось, получаем их из полного ID.
    foreach ($id in $list.ToArray()) {
        if ($id -match '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})&SUBSYS_[0-9A-F]{8}(&REV_[0-9A-F]{2})') {
            $rev = $Matches[1] + $Matches[2]; $base = $Matches[1]
            if (-not $list.Contains($rev)) { $at = $list.IndexOf($base); if ($at -ge 0) { $list.Insert($at, $rev) } else { [void]$list.Add($rev) } }
            if (-not $list.Contains($base)) { [void]$list.Add($base) }
        }
    }
    return @($list | Where-Object { Test-DriverIdSpecific $_ } | Select-Object -Unique)
}

function Get-CatalogQueryList {
    # Поисковые запросы от точного к общему. Подходит ли найденное, решает не запрос, а список ID на странице деталей.
    param([string[]]$Ids)
    $list = New-Object 'System.Collections.Generic.List[string]'
    foreach ($id in @($Ids | Where-Object { $_ -notmatch '&CC_' })) { [void]$list.Add($id.TrimStart('*')) }
    foreach ($id in @($Ids)) {
        if ($id -match '^([A-Z]+\\(FUNC_\d+&)?VEN_[0-9A-Z]{3,4}&DEV_[0-9A-Z]{4})' -or $id -match '^([A-Z]+\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4})') { [void]$list.Add($Matches[1]) }
    }
    return @($list | Select-Object -Unique | Sort-Object { -$_.Length } | Select-Object -First 6)
}

function Find-CatalogDriver {
    # -Ids: ID устройства, нужен хотя бы один точно совпавший с драйвером (так же сравнивает сама Windows).
    # -Fragment: ручной поиск по куску ID, драйвер подходит, если кусок есть в одном из его ID.
    param([string[]]$Ids, [string]$Fragment = '', [Parameter(Mandatory)]$Target, [int]$MaxResults = 1)
    $found = New-Object System.Collections.ArrayList
    # Выдача ограничена 1000 строк, и сверху обычно Windows 11. Для Windows 10 сразу уточняем запрос;
    # для Windows 11 уточнение — запасной ход: ей подходят и драйверы «Windows 10 ... and later».
    $suffixes = if ($Target.Build -lt 22000) { @(' Windows 10') } else { @('', ' Windows 10') }
    $queries = if ($Fragment) { @($Fragment) } else { @(Get-CatalogQueryList $Ids) }
    $checked = @{}
    foreach ($query in $queries) {
      foreach ($suffix in $suffixes) {
        $budget = [Math]::Min(25, 75 - $checked.Count)   # страниц деталей: на один запрос и на всё устройство
        $page = $null
        for ($pageNo = 0; $pageNo -lt 3 -and $budget -gt 0; $pageNo++) {
            $page = Get-CatalogSearchPage -Query ($query + $suffix) -Page $pageNo
            $fit = @(foreach ($r in $page.Rows) {
                $min = Get-CatalogMinBuild -Products $r.Products -OsBuild $Target.Build
                if ($min -gt 0 -and $r.Classification -match '^Drivers' -and -not $checked.ContainsKey($r.UpdateId)) {
                    $r | Add-Member -NotePropertyName MinBuild -NotePropertyValue $min -Force -PassThru
                }
            })
            $fit = @($fit | Sort-Object @{ Expression = 'Date'; Descending = $true }, @{ Expression = { ConvertTo-DriverVersion $_.Version }; Descending = $true }, @{ Expression = 'MinBuild'; Descending = $true })
            for ($i = 0; $i -lt $fit.Count; $i++) {
                if ($budget -le 0) { break }
                $r = $fit[$i]
                if ($i % 6 -eq 0) { Request-CatalogDetails -UpdateIds @($fit[$i..([Math]::Min($i + [Math]::Min(6, $budget), $fit.Count) - 1)] | ForEach-Object { $_.UpdateId }) }
                if (Test-DriverWorkerCancel) { throw (T 'Отменено' 'Cancelled') }
                $budget--
                $checked[$r.UpdateId] = $true
                $det = Get-CatalogUpdateDetails -UpdateId $r.UpdateId
                if (@($det.Arch -split '[,\s]+') -notcontains $Target.Arch) { continue }
                $match = if ($Fragment) { @($det.HardwareIds | Where-Object { $_.Contains($Fragment) }) | Select-Object -First 1 }
                         else { @($Ids | Where-Object { $det.HardwareIds -contains $_ }) | Select-Object -First 1 }
                if (-not $match) { continue }
                if (@($found | Where-Object { $_.Row.Version -eq $r.Version }).Count -gt 0) { continue }
                [void]$found.Add([pscustomobject]@{ Row = $r; Details = $det; MatchedId = $match })
                if ($found.Count -ge $MaxResults) { return $found.ToArray() }
            }
            if (-not $page.HasNext) { break }
        }
        if ($found.Count -gt 0) { return $found.ToArray() }
        # Выдача просмотрена до конца — уточнённый запрос даст только её часть
        if ($page -and -not $page.HasNext -and $budget -gt 0) { break }
      }
    }
    return $found.ToArray()
}

function ConvertTo-DriverVersion {
    param([string]$Text)
    $m = [regex]::Match([string]$Text, '\d+(\.\d+){1,3}')
    $v = $null
    if ($m.Success -and [version]::TryParse($m.Value, [ref]$v)) { return $v }
    return [version]'0.0'
}

function New-DriverUpdateRow {
    param([string]$Key, [string]$Source, [string]$Device, [string]$Manufacturer, [string]$Class, [string]$Version,
          $Date, [double]$Size, [string]$HardwareId, [string]$DeviceId, [string]$Before, [bool]$Checked = $true, [string]$Note = '')
    return [pscustomobject]@{
        Key = $Key; Source = $Source; Device = $Device; Manufacturer = $Manufacturer; Class = $Class; Version = $Version
        Date = $(if ($Date -and ([datetime]$Date).Year -gt 1980) { ([datetime]$Date).ToString('yyyy-MM-dd') } else { '' })
        Size = $Size; HardwareId = $HardwareId; DeviceId = $DeviceId; Before = $Before; Checked = $Checked; Note = $Note
        State = ''; StateText = ''; OemInf = ''; After = ''; Now = ''; PrevInf = ''
    }
}

function New-CatalogDriverRow {
    param([Parameter(Mandatory)]$Hit, [string]$Device, [string]$DeviceId, [string]$Before, [string]$Provider, [bool]$Checked = $true, [string]$Note = '')
    $ver = if ($Hit.Row.Version -match '\d') { $Hit.Row.Version } else { $Hit.Details.Version }
    # Стоит драйвер производителя не старее найденного — не навязываем, но показываем
    if ($Checked -and $Before -and $Provider -notmatch 'Microsoft' -and (ConvertTo-DriverVersion $Before) -ge (ConvertTo-DriverVersion $ver)) {
        $Checked = $false
        $Note = T 'установленный не старее' 'installed one is not older'
    }
    return (New-DriverUpdateRow -Key $Hit.Row.UpdateId -Source 'Catalog' -Device $(if ($Device) { $Device } else { ($Hit.Details.Model -split ',')[0] }) `
        -Manufacturer $Hit.Details.Manufacturer -Class $Hit.Details.Class -Version $ver -Date $Hit.Row.Date -Size $Hit.Row.Size `
        -HardwareId $Hit.MatchedId -DeviceId $DeviceId -Before $Before -Checked $Checked -Note $Note)
}

function Get-DriverDeviceTable {
    # Все подключённые устройства: ID и текущий драйвер
    $drivers = Get-DriverSignedInfoMap
    return @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
        Where-Object { $_.PNPDeviceID -and @(24, 45) -notcontains [int]$_.ConfigManagerErrorCode } | ForEach-Object {
            $drv = $drivers[[string]$_.PNPDeviceID]
            [pscustomobject]@{
                DeviceId = [string]$_.PNPDeviceID
                Name     = [string]$_.Name
                AllIds   = @(@($_.HardwareID) + @($_.CompatibleID) | Where-Object { $_ } | ForEach-Object { ([string]$_).ToUpperInvariant() })
                Version  = if ($drv) { [string]$drv.DriverVersion } else { '' }
                Provider = if ($drv) { [string]$drv.DriverProviderName } else { '' }
                InfName  = if ($drv) { [string]$drv.InfName } else { '' }
            }
        })
}

function Get-CatalogTargetDevices {
    # Устройства, которым нужен драйвер: ошибки драйвера (как в Write-DriverProblemsToLog) и базовые драйверы Microsoft
    param([object[]]$Devices)
    # Отключённые, ждущие перезагрузки и конфликт ресурсов драйвером не лечатся
    $driverCodes = @('1', '3', '10', '18', '28', '31', '37', '39', '40', '41', '43', '48', '52', 'GENERIC_DISPLAY')
    $basicInf = @('display.inf', 'basicdisplay.inf', 'hdaudio.inf')
    $list = New-Object System.Collections.ArrayList
    $seen = @{}
    $ctx = Get-ComputerSearchContext
    foreach ($item in @(Get-DriverHealthInfo)) {
        if (-not $item -or $driverCodes -notcontains [string]$item.ConfigManagerErrorCode) { continue }
        $si = Get-DriverSearchInfo -Item $item -Context $ctx
        $seen[[string]$item.DeviceID] = $true
        $dev = $Devices | Where-Object { $_.DeviceId -eq $item.DeviceID } | Select-Object -First 1
        [void]$list.Add([pscustomobject]@{
            DeviceId = [string]$item.DeviceID; Name = [string]$item.Name; Problem = [string]$item.ProblemText
            AllIds   = @(@($si.HardwareIds) + @($si.CompatibleIds) | Where-Object { $_ } | ForEach-Object { $_.ToUpperInvariant() })
            Version  = [string]$item.DriverVersion; Provider = $(if ($dev) { $dev.Provider } else { [string]$item.DriverProvider })
        })
    }
    foreach ($d in @($Devices)) {
        if ($seen.ContainsKey($d.DeviceId) -or $basicInf -notcontains $d.InfName) { continue }
        [void]$list.Add([pscustomobject]@{
            DeviceId = $d.DeviceId; Name = $d.Name; Problem = (T 'Базовый драйвер Microsoft' 'Microsoft basic driver')
            AllIds   = $d.AllIds; Version = $d.Version; Provider = $d.Provider
        })
    }
    return $list.ToArray()
}

# ---------- Поиск ----------
function Get-WuErrorText {
    param($ErrorObject)
    $ex = $ErrorObject.Exception
    if ($ex.InnerException) { $ex = $ex.InnerException }
    $code = '0x{0:X8}' -f $ex.HResult
    $hint = switch ($code) {
        '0x80070422' { T 'служба Windows Update отключена' 'the Windows Update service is disabled'; break }
        '0x8024500C' { T 'доступ к Windows Update запрещён политикой' 'access to Windows Update is blocked by policy'; break }
        '0x80240438' { T 'нет связи с сервером обновлений' 'no connection to the update server'; break }
        '0x8024402C' { T 'нет связи с сервером обновлений (DNS/прокси)' 'no connection to the update server (DNS/proxy)'; break }
        '0x80072EE7' { T 'нет связи с сервером обновлений (DNS)' 'no connection to the update server (DNS)'; break }
        '0x80072EFD' { T 'нет связи с сервером обновлений' 'no connection to the update server'; break }
        default { ([string]$ex.Message).Trim() }
    }
    return "$hint ($code)"
}

function Search-WindowsUpdateDrivers {
    param([object[]]$Devices)
    $script:DriverWuSession = New-Object -ComObject Microsoft.Update.Session
    $script:DriverWuSession.ClientApplicationID = 'Windows Helper'
    $script:DriverWuUpdates = @{}
    $searcher = $script:DriverWuSession.CreateUpdateSearcher()
    $searcher.ServerSelection = 2   # ssWindowsUpdate: сразу серверы Microsoft, а не WSUS организации
    $result = $searcher.Search("IsInstalled=0 and Type='Driver'")
    if (@(2, 3) -notcontains [int]$result.ResultCode) { throw "Windows Update: ResultCode $([int]$result.ResultCode)" }
    $rows = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $result.Updates.Count; $i++) {
        $u = $result.Updates.Item($i)
        $key = "$($u.Identity.UpdateID)_$($u.Identity.RevisionNumber)"
        $script:DriverWuUpdates[$key] = $u
        $hwid = ([string]$u.DriverHardwareID).ToUpperInvariant()
        $dev = $null
        if ($hwid) { $dev = $Devices | Where-Object { $_.AllIds -contains $hwid } | Select-Object -First 1 }
        $name = if ($dev -and $dev.Name) { $dev.Name } elseif ($u.DriverModel) { [string]$u.DriverModel } else { [string]$u.Title }
        # Отдельного свойства с версией у COM-объекта нет — она есть в названии
        $ver = ConvertTo-DriverVersion ([string]$u.Title)
        [void]$rows.Add((New-DriverUpdateRow -Key $key -Source 'WU' -Device $name -Manufacturer ([string]$u.DriverManufacturer) `
            -Class ([string]$u.DriverClass) -Version $(if ($ver.Major -or $ver.Minor) { [string]$ver } else { '' }) -Date $u.DriverVerDate `
            -Size ([double]$u.MaxDownloadSize) -HardwareId $hwid -DeviceId $(if ($dev) { $dev.DeviceId } else { '' }) `
            -Before $(if ($dev) { $dev.Version } else { '' })))
    }
    return $rows.ToArray()
}

function Test-DriverInternet {
    foreach ($u in @('http://www.msftconnecttest.com/connecttest.txt', $script:CatalogBaseUrl)) {
        try {
            $text = Invoke-CatalogRequest -Uri $u -TimeoutSec 15 -Attempts 1
            # Страница входа гостевого Wi-Fi тоже отвечает — проверяем содержимое
            if ($text -match 'Microsoft') { return $true }
        } catch { }
    }
    return $false
}

function Search-DriverUpdates {
    $res = [pscustomobject]@{ Offline = $false; WuError = ''; DeviceError = ''; Rows = @(); NotFound = @(); CatalogErrors = @() }
    Set-DriverWorkerStatus (T 'Проверяю интернет...' 'Checking internet...')
    if (-not (Test-DriverInternet)) { $res.Offline = $true; return $res }

    Set-DriverWorkerStatus (T 'Читаю список устройств...' 'Reading the device list...')
    $devices = @()
    try { $devices = @(Get-DriverDeviceTable) } catch { $res.DeviceError = $_.Exception.Message; Write-Log "Win32_PnPEntity: $($res.DeviceError)" -Level Error }

    $rows = New-Object System.Collections.ArrayList
    Set-DriverWorkerStatus (T 'Ищу драйверы в Windows Update (обычно 1–3 минуты)...' 'Searching Windows Update for drivers (usually 1-3 minutes)...')
    Write-Log (T 'Поиск драйверов в Windows Update' 'Searching Windows Update for drivers') -Level Step
    try {
        foreach ($r in @(Search-WindowsUpdateDrivers -Devices $devices)) { [void]$rows.Add($r) }
        Write-Log "Windows Update: $(T 'найдено драйверов' 'drivers found') - $($rows.Count)" -Level OK
    } catch {
        $res.WuError = Get-WuErrorText $_
        Write-Log "$(T 'Поиск в Windows Update не удался:' 'Windows Update search failed:') $($res.WuError)" -Level Error
    }
    try {
        $pol = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction Stop
        if ([int]$pol.ExcludeWUDriversInQualityUpdate -eq 1) { Write-Log (T 'Политика на этом ПК запрещает драйверы из Windows Update (ExcludeWUDriversInQualityUpdate=1) — список может быть пустым.' 'A policy on this PC blocks drivers from Windows Update (ExcludeWUDriversInQualityUpdate=1) - the list may be empty.') -Level Warn }
    } catch { }

    $notFound = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    $wuIds = @($rows | ForEach-Object { $_.HardwareId } | Where-Object { $_ })
    $wuDevices = @($rows | ForEach-Object { $_.DeviceId } | Where-Object { $_ })
    $targets = @(Get-CatalogTargetDevices -Devices $devices)
    if ($script:DriverHealthCheckError) { $res.DeviceError = $script:DriverHealthCheckError }
    $targets = @($targets | Where-Object { $t0 = $_; $wuDevices -notcontains $t0.DeviceId -and @($t0.AllIds | Where-Object { $wuIds -contains $_ }).Count -eq 0 })
    $target = Get-DriverOsTarget
    $n = 0
    foreach ($d in $targets) {
        $n++
        if (Test-DriverWorkerCancel) { break }
        Set-DriverWorkerStatus ("$(T 'Каталог Microsoft' 'Microsoft Catalog'): $n / $($targets.Count) - $($d.Name)") ([int](100 * ($n - 1) / $targets.Count))
        $ids = @(Get-DriverIdList -HardwareIds $d.AllIds)
        $info = [pscustomobject]@{ Device = $d.Name; Problem = $d.Problem; HardwareId = $(if ($ids.Count) { $ids[0] } elseif (@($d.AllIds).Count) { @($d.AllIds)[0] } else { $d.DeviceId }) }
        if ($ids.Count -eq 0) { [void]$notFound.Add($info); continue }
        try {
            $hit = @(Find-CatalogDriver -Ids $ids -Target $target) | Select-Object -First 1
            if (-not $hit) {
                [void]$notFound.Add($info)
                Write-Log "$(T 'Нет ни в Windows Update, ни в каталоге:' 'Not in Windows Update nor in the catalog:') $($d.Name)  $($info.HardwareId)" -Level Warn
                continue
            }
            $row = New-CatalogDriverRow -Hit $hit -Device $d.Name -DeviceId $d.DeviceId -Before $d.Version -Provider $d.Provider
            Write-Log "$(T 'Каталог' 'Catalog'): $($d.Name) -> $($row.Version) ($($row.Date))" -Level OK
            $same = $rows | Where-Object { $_.Key -eq $row.Key } | Select-Object -First 1
            if ($same) { if ($same.Device -ne $row.Device) { $same.Device += " + $($row.Device)" }; if ($row.Checked) { $same.Checked = $true; $same.Note = '' } }
            else { [void]$rows.Add($row) }
        } catch {
            if (Test-DriverWorkerCancel) { break }
            [void]$errors.Add([pscustomobject]@{ Device = $d.Name; HardwareId = $info.HardwareId; Error = $_.Exception.Message })
            Write-Log "$(T 'Каталог, ошибка поиска:' 'Catalog search error:') $($d.Name): $($_.Exception.Message)" -Level Error
        }
    }
    $res.Rows = $rows.ToArray(); $res.NotFound = $notFound.ToArray(); $res.CatalogErrors = $errors.ToArray()
    return $res
}

function Search-CatalogManual {
    param([Parameter(Mandatory)][string]$Text)
    $id = $Text.Trim().Trim('"').ToUpperInvariant()
    # Вставлен путь экземпляра целиком (PCI\VEN_...\4&123) — хвост после второй черты не нужен
    if ($id -match '^([^\\]+\\[^\\]+)\\') { $id = $Matches[1] }
    $target = Get-DriverOsTarget
    $rows = New-Object System.Collections.ArrayList
    Set-DriverWorkerStatus "$(T 'Каталог Microsoft' 'Microsoft Catalog'): $id"
    # Если такое устройство есть в этом ПК — подбираем по полному списку его ID
    $devices = @()
    try { $devices = @(Get-DriverDeviceTable | Where-Object { @($_.AllIds | Where-Object { $_.Contains($id) }).Count -gt 0 } | Select-Object -First 3) } catch { }
    foreach ($d in $devices) {
        $ids = @(Get-DriverIdList -HardwareIds $d.AllIds)
        if ($ids.Count -eq 0) { continue }
        foreach ($hit in @(Find-CatalogDriver -Ids $ids -Target $target)) {
            [void]$rows.Add((New-CatalogDriverRow -Hit $hit -Device $d.Name -DeviceId $d.DeviceId -Before $d.Version -Provider $d.Provider))
        }
    }
    if ($rows.Count -eq 0) {
        # Нет такого устройства или точного совпадения: показываем найденное, но не отмечаем
        $note = if ($devices.Count) { T 'ID устройства не совпал' 'device ID does not match' } else { T 'устройства нет в этом ПК' 'device is not in this PC' }
        $parts = @($id, ($id -replace '&REV_[0-9A-F]+', ''), ($id -replace '&SUBSYS_[0-9A-F]+', '' -replace '&REV_[0-9A-F]+', '')) | Select-Object -Unique
        foreach ($p in $parts) {
            foreach ($hit in @(Find-CatalogDriver -Fragment $p -Target $target -MaxResults 5)) {
                [void]$rows.Add((New-CatalogDriverRow -Hit $hit -Checked $false -Note $note))
            }
            if ($rows.Count -gt 0) { break }
        }
    }
    return [pscustomobject]@{ Id = $id; Rows = $rows.ToArray() }
}

# ---------- Точка восстановления и копия прежних драйверов ----------
function Test-WindowsAuditMode {
    # Режим аудита Sysprep: любой из признаков в реестре
    try { if ([int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\Setup\Status' -Name AuditBoot -ErrorAction Stop).AuditBoot -ne 0) { return $true } } catch { }
    try { if ([int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\Setup' -Name AuditInProgress -ErrorAction Stop).AuditInProgress -ne 0) { return $true } } catch { }
    try {
        $is = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State' -Name ImageState -ErrorAction Stop).ImageState
        if ($is -match 'AUDIT|IMAGE_STATE_UNDEPLOYABLE') { return $true }
    } catch { }
    return $false
}

function Invoke-DriverRestorePoint {
    # Точка восстановления здесь — дополнительная защита: не создалась — предупреждаем и продолжаем
    if (Test-WindowsAuditMode) {
        Write-Log (T 'Режим аудита: точка восстановления не создаётся, отката через неё не будет. Работает откат по журналу Helper.' 'Audit mode: no restore point is created, so it cannot be used to roll back. Rollback by the Helper journal works.') -Level Warn
        return $false
    }
    Set-DriverWorkerStatus (T 'Создаю точку восстановления...' 'Creating a restore point...')
    return [bool](New-HelperRestorePoint -Description ('Helper Drivers ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) -Quiet).Created
}

function Get-PresentDeviceIds {
    # Подключённые устройства и все их ID (без медленного Win32_PnPSignedDriver)
    return @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop | Where-Object { $_.PNPDeviceID -and @(24, 45) -notcontains [int]$_.ConfigManagerErrorCode } | ForEach-Object {
        [pscustomobject]@{ DeviceId = [string]$_.PNPDeviceID; AllIds = @(@($_.HardwareID) + @($_.CompatibleID) | Where-Object { $_ } | ForEach-Object { ([string]$_).ToUpperInvariant() }) }
    })
}

function Get-DeviceDriverMap {
    # Устройство -> INF и версия текущего драйвера; из реестра, чтобы сверять после каждой установки
    param([string[]]$DeviceIds)
    $map = @{}
    foreach ($id in $DeviceIds) {
        try {
            $key = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Enum\$id" -Name Driver -ErrorAction Stop).Driver
            if (-not $key) { continue }
            $drv = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$key" -ErrorAction Stop
            if ($drv.InfPath) { $map[$id] = [pscustomobject]@{ Inf = ([string]$drv.InfPath).ToLowerInvariant(); Version = [string]$drv.DriverVersion } }
        } catch { }   # у устройства нет драйвера
    }
    return $map
}

function Get-PreviousDriverText {
    # Что будет с устройством после удаления нового пакета. Прежние пакеты Helper не удаляет: /add-driver оставляет их в хранилище Windows
    param([Parameter(Mandatory)]$Entry)
    $prev = @([string]$Entry.PrevInf -split '\|' | Where-Object { $_ })
    if ($prev.Count -eq 0) { return (T 'прежнего драйвера не было или он неизвестен' 'there was no previous driver or it is unknown') }
    $msg = @()
    $store = @(Get-OemInfNames)
    $oem = @($prev | Where-Object { $_ -match '^oem\d+\.inf$' })
    $kept = @($oem | Where-Object { $store -contains $_ })
    $gone = @($oem | Where-Object { $store -notcontains $_ })
    $inbox = @($prev | Where-Object { $oem -notcontains $_ })
    if ($kept.Count -gt 0) { $msg += "$(T 'Windows сама вернётся к прежнему драйверу, он остался в её хранилище' 'Windows goes back to the previous driver by itself, it is still in the Windows driver store') ($($kept -join ', '))" }
    if ($gone.Count -gt 0) { $msg += "$(T 'прежнего драйвера в хранилище Windows уже нет, она возьмёт другой подходящий' 'the previous driver is no longer in the Windows driver store, Windows will use another suitable one') ($($gone -join ', '))" }
    if ($inbox.Count -gt 0) { $msg += "$(T 'Windows сама вернётся к встроенному драйверу' 'Windows goes back to its built-in driver by itself') ($($inbox -join ', '))" }
    return ($msg -join '; ')
}

# ---------- Установка ----------
function Get-OemInfNames {
    return @(Get-ChildItem -Path (Join-Path $env:SystemRoot 'INF') -Filter 'oem*.inf' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^oem\d+\.inf$' } | ForEach-Object { $_.Name.ToLowerInvariant() })
}

function Get-InfDriverVersion {
    param([string]$Path)
    try {
        $m = [regex]::Match([string](Get-Content -LiteralPath $Path -Raw -ErrorAction Stop), '(?im)^\s*DriverVer\s*=\s*[^,\r\n]*,\s*([\d\.]+)')
        if ($m.Success) { return $m.Groups[1].Value }
    } catch { }
    return ''
}

function Test-DriverCatalogSignature {
    # У каждого .cat должна быть действующая подпись Microsoft (WHQL). Пустая строка — всё в порядке, иначе причина отказа.
    param([Parameter(Mandatory)][string]$Folder)
    $cats = @(Get-ChildItem -LiteralPath $Folder -Filter '*.cat' -File -Recurse -ErrorAction SilentlyContinue)
    if ($cats.Count -eq 0) { return (T 'в пакете нет файла подписи (.cat)' 'the package has no signature file (.cat)') }
    foreach ($c in $cats) {
        $sig = Get-AuthenticodeSignature -LiteralPath $c.FullName
        if ([string]$sig.Status -ne 'Valid') { return "$($c.Name): $(T 'подпись недействительна' 'invalid signature') ($($sig.Status))" }
        if ([string]$sig.SignerCertificate.Subject -notmatch 'O="?Microsoft Corporation') { return "$($c.Name): $(T 'подписан не Microsoft' 'not signed by Microsoft')" }
    }
    return ''
}

function Install-DriverFolder {
    # pnputil: 0 — установлено; 3010/1641 — нужна перезагрузка; 259 — в хранилище добавлено, но Windows оставила текущий драйвер
    param([Parameter(Mandatory)][string]$Folder)
    if (-not (Test-Path -LiteralPath $PnpUtilExe)) { throw (S 'LogPnputilNotFound') }
    $res = Invoke-NativeCommandLogged -FilePath $PnpUtilExe -Arguments @('/add-driver', (Join-Path $Folder '*.inf'), '/subdirs', '/install')
    $state = switch ($res.ExitCode) { 0 { 'Installed'; break } 3010 { 'Installed'; break } 1641 { 'Installed'; break } 259 { 'NoChange'; break } default { 'Failed' } }
    return [pscustomobject]@{ State = $state; Reboot = (@(3010, 1641) -contains $res.ExitCode); Error = $(if ($state -eq 'Failed') { "pnputil: $($res.ExitCode)" } else { '' }) }
}

function Install-CatalogDriver {
    param([Parameter(Mandatory)]$Row)
    $work = Join-Path (Join-Path $env:TEMP 'Helper-Drivers') ([guid]::NewGuid().ToString('N'))
    $unpacked = Join-Path $work 'inf'
    try {
        [void](New-Item -ItemType Directory -Path $unpacked -Force -ErrorAction Stop)
        $files = @(Get-CatalogDownloadFiles -UpdateId $Row.Key)
        if ($files.Count -eq 0) { throw (T 'каталог не дал ссылку на .cab' 'the catalog returned no .cab link') }
        $i = 0
        foreach ($f in $files) {
            $i++
            $cab = Join-Path $work "$i.cab"
            [void](Invoke-CatalogRequest -Uri $f.Url -OutFile $cab)
            if ($f.Sha256) {
                $sha = [Security.Cryptography.SHA256]::Create()
                $fs = [IO.File]::OpenRead($cab)
                try { $hash = [Convert]::ToBase64String($sha.ComputeHash($fs)) } finally { $fs.Dispose(); $sha.Dispose() }
                if ($hash -cne $f.Sha256) { throw (T 'контрольная сумма SHA256 не совпала' 'SHA256 checksum mismatch') }
            }
            $dest = Join-Path $unpacked "$i"
            [void](New-Item -ItemType Directory -Path $dest -Force -ErrorAction Stop)
            # Список распакованных файлов бывает в сотни строк — в журнал он не нужен
            $out = & (Join-Path $System32Exe 'expand.exe') '-F:*' $cab $dest 2>&1
            if ($LASTEXITCODE -ne 0) { throw "expand: $LASTEXITCODE $(($out | Select-Object -Last 1))" }
        }
        $bad = Test-DriverCatalogSignature -Folder $unpacked
        if ($bad) { throw $bad }
        return (Install-DriverFolder -Folder $unpacked)
    } finally {
        if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Install-WuDriver {
    param([Parameter(Mandatory)]$Row)
    $u = $script:DriverWuUpdates[$Row.Key]
    if (-not $u) { throw (T 'обновление не найдено, повтори поиск' 'update not found, search again') }
    if (-not $u.EulaAccepted) { [void]$u.AcceptEula() }
    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$coll.Add($u)
    if (-not $u.IsDownloaded) {
        $dl = $script:DriverWuSession.CreateUpdateDownloader()
        $dl.Updates = $coll
        $dr = $dl.Download()
        if ([int]$dr.ResultCode -ne 2) { throw ("$(T 'не скачалось' 'download failed') (0x{0:X8})" -f [int]$dr.HResult) }
    }
    $inst = $script:DriverWuSession.CreateUpdateInstaller()
    $inst.Updates = $coll
    $ir = $inst.Install()
    $one = $ir.GetUpdateResult(0)
    # 2 — успешно, 3 — успешно с замечаниями
    if (@(2, 3) -notcontains [int]$one.ResultCode) { throw ("$(T 'не установилось' 'install failed') (0x{0:X8})" -f [int]$one.HResult) }
    return [pscustomobject]@{ State = 'Installed'; Reboot = [bool]$ir.RebootRequired; Error = '' }
}

function Install-SelectedDrivers {
    param([Parameter(Mandatory)][object[]]$Rows)
    $res = [pscustomobject]@{ Reboot = $false; JournalError = '' }
    $present = @()
    try { $present = @(Get-PresentDeviceIds) } catch { Write-Log "Win32_PnPEntity: $($_.Exception.Message)" -Level Error }
    $map = Get-DeviceDriverMap -DeviceIds @($present | ForEach-Object { $_.DeviceId })
    $n = 0
    foreach ($row in $Rows) {
        $n++
        if (Test-DriverWorkerCancel) { $row.State = 'Skipped'; $row.StateText = T 'пропущен' 'skipped'; continue }
        Set-DriverWorkerStatus "$(T 'Устанавливаю' 'Installing') $n / $($Rows.Count): $($row.Device)" ([int](100 * ($n - 1) / $Rows.Count))
        Write-Log "[$n/$($Rows.Count)] $($row.Source): $($row.Device) $($row.Version)" -Level Step
        # Чем устройства пользуются сейчас: к этому Windows вернётся при откате
        $prev = New-Object 'System.Collections.Generic.List[string]'
        foreach ($d in $present) {
            if ($d.DeviceId -ne $row.DeviceId -and -not ($row.HardwareId -and $d.AllIds -contains $row.HardwareId)) { continue }
            if (-not $map.ContainsKey($d.DeviceId)) { continue }
            $old = $map[$d.DeviceId]
            if (-not $prev.Contains($old.Inf)) { $prev.Add($old.Inf) }
            if (-not $row.Before) { $row.Before = $old.Version }
        }
        $before = @(Get-OemInfNames)
        try {
            $r = if ($row.Source -eq 'WU') { Install-WuDriver -Row $row } else { Install-CatalogDriver -Row $row }
            $row.State = $r.State
            if ($r.Reboot) { $res.Reboot = $true }
            $row.StateText = switch ($r.State) {
                'Installed' { T 'установлен' 'installed'; break }
                'NoChange'  { T 'Windows оставила текущий' 'Windows kept the current one'; break }
                default     { "$(T 'ошибка' 'error'): $($r.Error)" }
            }
        } catch {
            $row.State = 'Failed'
            $row.StateText = "$(T 'ошибка' 'error'): $($_.Exception.Message)"
        }
        # Новые oemNN.inf — то, что добавила именно эта установка; пакет, лежавший в хранилище раньше, в откат не попадёт
        $new = @(Get-OemInfNames | Where-Object { $before -notcontains $_ })
        $row.OemInf = $new -join '|'
        $row.After = ''
        foreach ($f in $new) { if (-not $row.After) { $row.After = Get-InfDriverVersion (Join-Path (Join-Path $env:SystemRoot 'INF') $f) } }
        if (-not $row.After -and $row.State -eq 'Installed') { $row.After = $row.Version }
        # Пакет мог сменить драйвер и у других устройств
        $mapNow = Get-DeviceDriverMap -DeviceIds @($present | ForEach-Object { $_.DeviceId })
        foreach ($id in @($map.Keys)) {
            $old = $map[$id].Inf
            if ($mapNow.ContainsKey($id) -and $mapNow[$id].Inf -ne $old -and -not $prev.Contains($old)) { $prev.Add($old) }
        }
        $map = $mapNow
        $row.PrevInf = $prev -join '|'
        if ($row.State -eq 'Installed' -and $new.Count -eq 0) { Write-Log (T 'Пакет уже был в хранилище Windows: в список отката он не попадёт.' 'The package was already in the Windows store: it will not be in the rollback list.') -Level Warn }
        # Пишем сразу после каждого драйвера: если дальше будет синий экран, запись уже на диске
        if ($row.State -eq 'Installed' -or $new.Count -gt 0) {
            $je = Add-DriverJournalEntry -Row $row
            if ($je) { $res.JournalError = $je; Write-Log "$(T 'Журнал драйверов не записан:' 'Driver journal was not written:') $je" -Level Error }
        }
        $lvl = switch ($row.State) { 'Installed' { 'OK'; break } 'NoChange' { 'Warn'; break } default { 'Error' } }
        Write-Log "$($row.Device): $($row.StateText) $($row.OemInf)" -Level $lvl
    }
    # Что стоит на самом деле
    Set-DriverWorkerStatus (T 'Проверяю результат...' 'Verifying the result...') 100
    $signed = Get-DriverSignedInfoMap
    foreach ($row in $Rows) { if ($row.DeviceId -and $signed.ContainsKey($row.DeviceId)) { $row.Now = [string]$signed[$row.DeviceId].DriverVersion } }
    return $res
}

function Install-LocalLanDrivers {
    param([Parameter(Mandatory)][string]$Folder)
    Set-DriverWorkerStatus (T 'Ставлю драйверы сети из Drivers\LAN...' 'Installing network drivers from Drivers\LAN...')
    $ids = @()
    try { $ids = @(Get-PresentDeviceIds | ForEach-Object { $_.DeviceId }) } catch { Write-Log "Win32_PnPEntity: $($_.Exception.Message)" -Level Error }
    $map = Get-DeviceDriverMap -DeviceIds $ids
    $before = @(Get-OemInfNames)
    $r = Install-DriverFolder -Folder $Folder
    # Какие устройства затронет папка, заранее неизвестно: смотрим, у кого драйвер сменился
    $mapNow = Get-DeviceDriverMap -DeviceIds $ids
    $prev = @(@($map.Keys) | Where-Object { $mapNow.ContainsKey($_) -and $mapNow[$_].Inf -ne $map[$_].Inf } | ForEach-Object { $map[$_].Inf } | Select-Object -Unique)
    foreach ($f in @(Get-OemInfNames | Where-Object { $before -notcontains $_ })) {
        $row = New-DriverUpdateRow -Key $f -Source 'LAN' -Device 'Drivers\LAN' -Version ''
        $row.OemInf = $f; $row.PrevInf = $prev -join '|'
        $row.After = Get-InfDriverVersion (Join-Path (Join-Path $env:SystemRoot 'INF') $f)
        $je = Add-DriverJournalEntry -Row $row
        if ($je) { Write-Log "$(T 'Журнал драйверов не записан:' 'Driver journal was not written:') $je" -Level Error }
    }
    return $r
}

# ---------- Журнал установленного и откат ----------
function Get-DriverJournalPath {
    # Только на самом ПК: на флешке рядом с Helper данные клиента не остаются
    return (Join-Path (Join-Path $env:ProgramData 'Windows Helper') 'drivers-installed.csv')
}

function Add-DriverJournalEntry {
    # Возвращает пустую строку или текст ошибки
    param([Parameter(Mandatory)]$Row)
    $hashes = @($Row.OemInf -split '\|' | Where-Object { $_ } | ForEach-Object {
        try { (Get-FileHash -LiteralPath (Join-Path (Join-Path $env:SystemRoot 'INF') $_) -Algorithm SHA256 -ErrorAction Stop).Hash } catch { '-' }
    })
    $entry = [pscustomobject][ordered]@{
        Time = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        Device = $Row.Device; HardwareId = $Row.HardwareId; Source = $Row.Source
        VersionBefore = $Row.Before; VersionAfter = $Row.After; OemInf = $Row.OemInf; InfHash = ($hashes -join '|')
        PrevInf = $Row.PrevInf; RolledBack = ''
    }
    try {
        $path = Get-DriverJournalPath
        $dir = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop) }
        $csv = @($entry | ConvertTo-Csv -Delimiter ';' -NoTypeInformation)
        $text = if (Test-Path -LiteralPath $path) { $csv[1] } else { $csv[0] + "`r`n" + $csv[1] }
        [IO.File]::AppendAllText($path, $text + "`r`n", (New-Object Text.UTF8Encoding($true)))
        return ''
    } catch { return $_.Exception.Message }
}

function Get-DriverJournalEntries {
    $path = Get-DriverJournalPath
    if (Test-Path -LiteralPath $path) { Import-Csv -LiteralPath $path -Delimiter ';' -Encoding UTF8 }
}

function Test-DriverJournalInf {
    # Номер oemNN.inf после удаления пакета Windows отдаёт другому драйверу — сверяем содержимое, чтобы не удалить чужой
    param([Parameter(Mandatory)]$Entry)
    $names = @($Entry.OemInf -split '\|' | Where-Object { $_ })
    $hashes = @($Entry.InfHash -split '\|')
    $ok = @()
    for ($i = 0; $i -lt $names.Count; $i++) {
        if ($names[$i] -notmatch '^oem\d+\.inf$' -or $i -ge $hashes.Count) { continue }
        $p = Join-Path (Join-Path $env:SystemRoot 'INF') $names[$i]
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try { if ((Get-FileHash -LiteralPath $p -Algorithm SHA256 -ErrorAction Stop).Hash -eq $hashes[$i]) { $ok += $names[$i] } } catch { }
    }
    return $ok
}

function Undo-JournalDriver {
    param([Parameter(Mandatory)]$Entry)
    # Удаляем только пакеты, которые поставил Helper; к прежнему драйверу Windows возвращается сама
    $res = [pscustomobject]@{ Ok = $true; Reboot = $false; Message = '' }
    $names = @(Test-DriverJournalInf -Entry $Entry)
    if ($names.Count -eq 0) { $res.Ok = $false; return $res }
    foreach ($n in $names) {
        Set-DriverWorkerStatus "$(T 'Удаляю драйвер' 'Removing driver') $n"
        $r = Invoke-NativeCommandLogged -FilePath $PnpUtilExe -Arguments @('/delete-driver', $n, '/uninstall')
        if (@(3010, 1641) -contains $r.ExitCode) { $res.Reboot = $true }
        elseif ($r.ExitCode -ne 0) { $res.Ok = $false }
    }
    if ($res.Ok) {
        $res.Message = Get-PreviousDriverText -Entry $Entry
        try {
            $path = Get-DriverJournalPath
            $rows = @(Import-Csv -LiteralPath $path -Delimiter ';' -Encoding UTF8)
            foreach ($x in $rows) {
                if ($x.Time -eq $Entry.Time -and $x.OemInf -eq $Entry.OemInf -and $x.InfHash -eq $Entry.InfHash) { $x.RolledBack = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
            }
            $text = (@($rows | ConvertTo-Csv -Delimiter ';' -NoTypeInformation) -join "`r`n") + "`r`n"
            [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($true)))
        } catch { Write-Log "$(T 'Журнал драйверов не записан:' 'Driver journal was not written:') $($_.Exception.Message)" -Level Error }
    }
    return $res
}

# ---------- Фоновый runspace окна ----------
function New-DriverWorker {
    $sync = [hashtable]::Synchronized(@{
        Log = [System.Collections.Queue]::Synchronized((New-Object System.Collections.Queue)); Status = ''; Percent = -1; Cancel = $false
    })
    $defs = New-Object System.Text.StringBuilder
    foreach ($name in $script:DriverWorkerFunctions) {
        [void]$defs.AppendLine("function $name {")
        [void]$defs.AppendLine((Get-Command -Name $name -CommandType Function -ErrorAction Stop).Definition)
        [void]$defs.AppendLine('}')
    }
    [void]$defs.AppendLine('function Write-Log { param([string]$Text = "", [string]$Level = "Default", [switch]$NoTimestamp, [switch]$Bold) $script:DriverSync.Log.Enqueue(@{ Text = $Text; Level = $Level; NoTimestamp = [bool]$NoTimestamp }) }')
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = [Threading.ApartmentState]::MTA
    # Один и тот же поток на все вызовы: в нём живут COM-объекты Windows Update
    $rs.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
    $rs.Open()
    $vars = @{
        DriverSync = $sync; Lang = $script:Lang; Strings = $script:Strings; HelperDir = $script:HelperDir; CatalogBaseUrl = $script:CatalogBaseUrl
        PnpUtilExe = $PnpUtilExe; System32Exe = $System32Exe; ProgressPreference = 'SilentlyContinue'
    }
    foreach ($k in $vars.Keys) { $rs.SessionStateProxy.SetVariable($k, $vars[$k]) }
    $ps = [PowerShell]::Create()
    $ps.Runspace = $rs
    try {
        [void]$ps.AddScript($defs.ToString()).Invoke()
        if ($ps.Streams.Error.Count -gt 0) { throw $ps.Streams.Error[0].Exception }
    } finally { $ps.Dispose() }
    return [pscustomobject]@{ Runspace = $rs; Sync = $sync; Abandon = $false }
}

function Invoke-DriverWorker {
    # Выполняет функцию в фоне; окно отвечает. $null — окно закрыли, не дождавшись поиска.
    param([Parameter(Mandatory)]$Worker, [Parameter(Mandatory)][string]$Command, [hashtable]$Parameters = @{}, [scriptblock]$OnTick)
    $Worker.Sync.Status = ''; $Worker.Sync.Percent = -1
    $drain = { while ($Worker.Sync.Log.Count -gt 0) { $e = $Worker.Sync.Log.Dequeue(); Write-Log $e.Text -Level $e.Level -NoTimestamp:$e.NoTimestamp } }
    $ps = [PowerShell]::Create()
    $ps.Runspace = $Worker.Runspace
    [void]$ps.AddCommand($Command)
    foreach ($k in $Parameters.Keys) { [void]$ps.AddParameter($k, $Parameters[$k]) }
    $handle = $ps.BeginInvoke()
    while (-not $handle.IsCompleted) {
        [void]$handle.AsyncWaitHandle.WaitOne(80)
        & $drain
        if ($OnTick) { & $OnTick }
        [System.Windows.Forms.Application]::DoEvents()
        if ($Worker.Abandon) {
            # Поиск Windows Update прервать нельзя: просим остановиться и не ждём
            [void]$ps.BeginStop($null, $null)
            return $null
        }
    }
    try {
        $out = @($ps.EndInvoke($handle))
        & $drain
        if ($out.Count -eq 0) {
            if ($ps.Streams.Error.Count -gt 0) { throw $ps.Streams.Error[0].Exception }
            return $null
        }
        return $out[$out.Count - 1]
    } finally { $ps.Dispose() }
}

function Get-DriverUpdateReportText {
    param([Parameter(Mandatory)]$State)
    $lines = New-Object 'System.Collections.Generic.List[string]'
    [void]$lines.Add((T 'Отчёт: драйверы Windows Update и каталог Microsoft' 'Report: Windows Update and Microsoft Catalog drivers'))
    [void]$lines.Add("$(T 'Дата' 'Date'): $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    [void]$lines.Add("$(T 'Компьютер' 'Computer'): $env:COMPUTERNAME")
    [void]$lines.Add("$(T 'Версия скрипта' 'Script version'): $script:ScriptVersion")
    if ($State.WuError) { [void]$lines.Add("$(T 'Поиск в Windows Update не удался' 'Windows Update search failed'): $($State.WuError)") }
    if ($State.DeviceError) { [void]$lines.Add("$(T 'Список устройств прочитан не полностью' 'The device list was not fully read'): $($State.DeviceError)") }
    $sections = @(
        @{ Title = (T 'УСТАНОВЛЕНО' 'INSTALLED');                             Rows = @($State.Rows | Where-Object { $_.State -eq 'Installed' }) }
        @{ Title = (T 'WINDOWS ОСТАВИЛА ТЕКУЩИЙ ДРАЙВЕР' 'WINDOWS KEPT THE CURRENT DRIVER'); Rows = @($State.Rows | Where-Object { $_.State -eq 'NoChange' }) }
        @{ Title = (T 'НЕ УСТАНОВИЛОСЬ' 'FAILED');                            Rows = @($State.Rows | Where-Object { $_.State -eq 'Failed' }) }
        @{ Title = (T 'НАЙДЕНО, НО НЕ УСТАНАВЛИВАЛОСЬ' 'FOUND, NOT INSTALLED'); Rows = @($State.Rows | Where-Object { @('', 'Skipped') -contains $_.State }) }
    )
    foreach ($sec in $sections) {
        if ($sec.Rows.Count -eq 0) { continue }
        Write-SectionLines -Lines $lines -Title "$($sec.Title): $($sec.Rows.Count)"
        foreach ($r in $sec.Rows) {
            $src = if ($r.Source -eq 'WU') { 'Windows Update' } else { T 'Каталог' 'Catalog' }
            [void]$lines.Add("[$src] $($r.Device)")
            [void]$lines.Add("    $(T 'Версия' 'Version'): $(if ($r.Before) { $r.Before } else { '-' }) -> $(if ($r.After) { $r.After } else { $r.Version })  $($r.Date)")
            if ($r.Now) { [void]$lines.Add("    $(T 'Сейчас у устройства' 'Device now uses'): $($r.Now)") }
            if ($r.HardwareId) { [void]$lines.Add("    Hardware ID: $($r.HardwareId)") }
            if ($r.OemInf) { [void]$lines.Add("    INF: $($r.OemInf)") }
            if ($r.PrevInf) { [void]$lines.Add("    $(T 'Прежний драйвер' 'Previous driver'): $($r.PrevInf)") }
            if ($r.StateText -or $r.Note) { [void]$lines.Add("    $(($r.StateText, $r.Note | Where-Object { $_ }) -join '; ')") }
        }
    }
    if (@($State.NotFound).Count -gt 0) {
        Write-SectionLines -Lines $lines -Title "$(T 'НЕ НАШЛОСЬ НИГДЕ' 'NOT FOUND ANYWHERE'): $(@($State.NotFound).Count)"
        foreach ($d in $State.NotFound) { [void]$lines.Add("$($d.Device)  |  $($d.HardwareId)  |  $($d.Problem)") }
    }
    if (@($State.CatalogErrors).Count -gt 0) {
        Write-SectionLines -Lines $lines -Title (T 'КАТАЛОГ НЕ ОТВЕТИЛ (не проверено)' 'CATALOG ERRORS (not checked)')
        foreach ($d in $State.CatalogErrors) { [void]$lines.Add("$($d.Device)  |  $($d.HardwareId)  |  $($d.Error)") }
    }
    [void]$lines.Add('')
    [void]$lines.Add("$(T 'Нужна перезагрузка' 'Restart required'): $(if ($State.Reboot) { T 'да' 'yes' } else { T 'нет' 'no' })")
    return ($lines -join "`r`n")
}

function Show-DriverRollbackDialog {
    param([Parameter(Mandatory)]$Worker, [Parameter(Mandatory)]$Owner)
    $rb = New-Object System.Windows.Forms.Form
    $rb.Text = T 'Откат драйверов, поставленных через Helper' 'Roll back drivers installed by Helper'
    $rb.ClientSize = New-Object System.Drawing.Size(860, 380)
    $rb.StartPosition = 'CenterParent'; $rb.FormBorderStyle = 'FixedDialog'
    $rb.MaximizeBox = $false; $rb.MinimizeBox = $false
    $rb.Font = $form.Font

    $rbList = New-Object System.Windows.Forms.ListView
    $rbList.Location = New-Object System.Drawing.Point(12, 12); $rbList.Size = New-Object System.Drawing.Size(836, 280)
    $rbList.View = 'Details'; $rbList.FullRowSelect = $true; $rbList.GridLines = $true; $rbList.MultiSelect = $false; $rbList.HideSelection = $false
    [void]$rbList.Columns.Add((T 'Время' 'Time'), 115)
    [void]$rbList.Columns.Add((T 'Устройство' 'Device'), 225)
    [void]$rbList.Columns.Add((T 'Источник' 'Source'), 65)
    [void]$rbList.Columns.Add((T 'Было' 'Before'), 100)
    [void]$rbList.Columns.Add((T 'Стало' 'After'), 100)
    [void]$rbList.Columns.Add('INF', 75)
    [void]$rbList.Columns.Add((T 'Прежний драйвер' 'Previous driver'), 130)
    $rb.Controls.Add($rbList)

    $rbStatus = New-Object System.Windows.Forms.Label
    $rbStatus.Location = New-Object System.Drawing.Point(12, 300); $rbStatus.Size = New-Object System.Drawing.Size(836, 32); $rbStatus.UseMnemonic = $false
    $rb.Controls.Add($rbStatus)

    $rbDelete = New-Object System.Windows.Forms.Button
    $rbDelete.Text = T 'Откатить выбранный драйвер' 'Roll back the selected driver'
    $rbDelete.Location = New-Object System.Drawing.Point(124, 338); $rbDelete.Size = New-Object System.Drawing.Size(230, 30)
    $rb.Controls.Add($rbDelete)
    $rbClose = New-Object System.Windows.Forms.Button
    $rbClose.Text = T 'Закрыть' 'Close'; $rbClose.DialogResult = 'Cancel'
    $rbClose.Location = New-Object System.Drawing.Point(738, 338); $rbClose.Size = New-Object System.Drawing.Size(110, 30)
    $rb.Controls.Add($rbClose); $rb.CancelButton = $rbClose

    $rbState = @{ Busy = $false }
    $rbPrev = {
        param($Item)
        if ($Item.PrevInf -match 'oem\d+\.inf') { T 'сторонний' 'third-party' }
        elseif ($Item.PrevInf) { T 'встроенный Windows' 'built into Windows' }
        else { T 'нет / неизвестен' 'none / unknown' }
    }
    $rbFill = {
        $rbList.Items.Clear()
        try {
            foreach ($e in @(Get-DriverJournalEntries | Sort-Object Time -Descending)) {
                if ($e.RolledBack -or -not $e.OemInf) { continue }
                # Показываем только то, что действительно стоит в этой Windows
                $inf = @(Test-DriverJournalInf -Entry $e)
                if ($inf.Count -eq 0) { continue }
                $it = New-Object System.Windows.Forms.ListViewItem([string]$e.Time)
                foreach ($v in @($e.Device, $(if ($e.Source -eq 'Catalog') { T 'Каталог' 'Catalog' } else { $e.Source }), $e.VersionBefore, $e.VersionAfter, ($inf -join ', '), (& $rbPrev $e))) { [void]$it.SubItems.Add([string]$v) }
                $it.Tag = $e
                [void]$rbList.Items.Add($it)
            }
            $rbStatus.Text = if ($rbList.Items.Count) { T 'Откат удаляет новый драйвер. К прежнему, стороннему или встроенному, Windows возвращается сама: он остаётся в её хранилище.' 'Rollback removes the new driver. Windows goes back to the previous one, third-party or built-in, by itself: it stays in the Windows driver store.' }
                             else { T 'В этой Windows нет драйверов, поставленных через эту функцию.' 'No drivers installed by this function in this Windows.' }
        } catch { $rbStatus.Text = "$(T 'Журнал не прочитан:' 'Journal could not be read:') $($_.Exception.Message)" }
        $rbDelete.Enabled = ($rbList.Items.Count -gt 0)
    }

    $rbDelete.Add_Click({
        if ($rbState.Busy) { return }
        if ($rbList.SelectedItems.Count -eq 0) { $rbStatus.Text = T 'Выбери драйвер в списке.' 'Select a driver in the list.'; return }
        $entry = $rbList.SelectedItems[0].Tag
        $q = "$(T 'Откатить драйвер?' 'Roll back the driver?')`n`n$($entry.Device)`n$($entry.VersionAfter)  ($($entry.OemInf))`n$(T 'Прежний драйвер' 'Previous driver'): $(& $rbPrev $entry) $($entry.VersionBefore)`n$(T 'Время' 'Time'): $($entry.Time)`n`n$(T 'Устройство может временно перестать работать. Если это сетевая карта, пропадёт интернет.' 'The device may stop working for a while. If it is a network card, the internet connection will be lost.')"
        $a = [System.Windows.Forms.MessageBox]::Show($rb, $q, $rb.Text, [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($a -ne 'Yes') { return }
        $rbState.Busy = $true; $rbDelete.Enabled = $false; $rbClose.Enabled = $false
        $msg = ''
        try {
            $r = Invoke-DriverWorker -Worker $Worker -Command 'Undo-JournalDriver' -Parameters @{ Entry = $entry } -OnTick { $rbStatus.Text = $Worker.Sync.Status }
            if ($r -and $r.Ok) {
                $msg = "$(T 'Новый драйвер удалён' 'New driver removed'); $($r.Message).$(if ($r.Reboot) { ' ' + (T 'Нужна перезагрузка.' 'Restart required.') })"
                Write-Log "$($entry.Device): $msg" -Level OK
            } else {
                $msg = T 'Удалить не удалось, подробности в журнале Helper.' 'Removal failed, see the Helper log.'
                Write-Log "$($entry.Device): $msg" -Level Error
            }
        } catch { $msg = $_.Exception.Message; Write-Log "$(S 'LogException') $msg" -Level Error }
        finally { $rbState.Busy = $false; $rbClose.Enabled = $true }
        & $rbFill
        $rbStatus.Text = $msg
    })
    $rb.Add_FormClosing({ param($sender, $e) if ($rbState.Busy) { $e.Cancel = $true } })
    & $rbFill
    Add-ScreenshotButtonToDialog -Dialog $rb | Out-Null
    [void]$rb.ShowDialog($Owner)
    $rb.Dispose()
}

function Show-DriverUpdateDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgDriverUpdateTitle'
    $dlg.ClientSize = New-Object System.Drawing.Size(1060, 560)
    $dlg.StartPosition = 'CenterParent'; $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    # v8.29: отметить или снять все сразу. AutoCheck выключен: состояние считает $syncAll по строкам (часть отмечена — квадратик)
    $chkAll = New-Object System.Windows.Forms.CheckBox
    $chkAll.Text = T 'Отметить / снять все' 'Check / uncheck all'
    $chkAll.Location = New-Object System.Drawing.Point(18, 9); $chkAll.Size = New-Object System.Drawing.Size(400, 22)
    $chkAll.ThreeState = $true; $chkAll.AutoCheck = $false; $chkAll.Enabled = $false
    $dlg.Controls.Add($chkAll)

    $lv = New-Object System.Windows.Forms.ListView
    $lv.Location = New-Object System.Drawing.Point(12, 34); $lv.Size = New-Object System.Drawing.Size(1036, 358)
    $lv.View = 'Details'; $lv.CheckBoxes = $true; $lv.FullRowSelect = $true; $lv.GridLines = $true; $lv.ShowItemToolTips = $true
    [void]$lv.Columns.Add((T 'Устройство' 'Device'), 240)
    [void]$lv.Columns.Add((T 'Производитель' 'Manufacturer'), 129)
    [void]$lv.Columns.Add((T 'Класс' 'Class'), 90)
    [void]$lv.Columns.Add((T 'Версия' 'Version'), 110)
    [void]$lv.Columns.Add((T 'Стоит сейчас' 'Installed now'), 110)
    [void]$lv.Columns.Add((T 'Дата' 'Date'), 75)
    [void]$lv.Columns.Add((T 'Размер' 'Size'), 75)
    [void]$lv.Columns.Add((T 'Источник' 'Source'), 86)
    [void]$lv.Columns.Add((T 'Состояние' 'State'), 115)
    $dlg.Controls.Add($lv)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Location = New-Object System.Drawing.Point(12, 398); $lblStatus.Size = New-Object System.Drawing.Size(1036, 34); $lblStatus.UseMnemonic = $false
    $dlg.Controls.Add($lblStatus)
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Location = New-Object System.Drawing.Point(12, 436); $bar.Size = New-Object System.Drawing.Size(1036, 12)
    $bar.MarqueeAnimationSpeed = 30; $bar.Visible = $false
    $dlg.Controls.Add($bar)

    $lblManual = New-Object System.Windows.Forms.Label
    $lblManual.Text = T 'Hardware ID вручную:' 'Hardware ID manually:'
    $lblManual.Location = New-Object System.Drawing.Point(12, 465); $lblManual.Size = New-Object System.Drawing.Size(150, 20)
    $dlg.Controls.Add($lblManual)
    $txtManual = New-Object System.Windows.Forms.TextBox
    $txtManual.Location = New-Object System.Drawing.Point(166, 462); $txtManual.Size = New-Object System.Drawing.Size(640, 24)
    $dlg.Controls.Add($txtManual)

    $mk = {
        param([string]$Text, [int]$Left, [int]$Top, [int]$Width)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Text
        $b.Location = New-Object System.Drawing.Point($Left, $Top); $b.Size = New-Object System.Drawing.Size($Width, 30)
        $dlg.Controls.Add($b)
        return $b
    }
    $btnManual   = & $mk (T 'Найти в каталоге' 'Find in catalog') 816 458 232
    $btnInstall  = & $mk (T 'Установить отмеченные' 'Install checked') 124 516 210
    $btnSearch   = & $mk (T 'Искать заново' 'Search again') 342 516 150
    $btnRollback = & $mk (T 'Откат...' 'Roll back...') 500 516 130
    $btnReport   = & $mk (T 'Сохранить отчёт' 'Save report') 638 516 170
    $btnClose    = & $mk (T 'Закрыть' 'Close') 938 516 110
    $btnClose.DialogResult = 'Cancel'; $dlg.CancelButton = $btnClose
    $btnInstall.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
    $btnInstall.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)

    # Busy: '' / 'search' / 'install'. SortCol: сразу по классу (колонка 2)
    $st = @{ Worker = $null; Busy = ''; Rows = @(); NotFound = @(); CatalogErrors = @(); WuError = ''; DeviceError = ''; Reboot = $false; Searched = $false; Bulk = $false; SortCol = 2; SortDesc = $false }
    $colTitles = @($lv.Columns | ForEach-Object { $_.Text })

    $tick = {
        $sync = $st.Worker.Sync
        if ($sync.Status -and $lblStatus.Text -ne $sync.Status) { $lblStatus.Text = $sync.Status }
        if ($sync.Percent -ge 0) { $bar.Style = 'Continuous'; $bar.Value = [Math]::Min(100, [int]$sync.Percent) }
        else { $bar.Style = 'Marquee' }
    }
    $setBusy = {
        param([string]$Mode)
        $st.Busy = $Mode
        $idle = -not $Mode
        foreach ($c in @($lv, $txtManual, $btnManual, $btnSearch, $btnRollback)) { $c.Enabled = $idle }
        $btnInstall.Enabled = ($idle -and $st.Rows.Count -gt 0)
        $chkAll.Enabled = $btnInstall.Enabled
        $btnReport.Enabled = ($idle -and $st.Searched)
        $bar.Visible = -not $idle
    }
    # Фоновый вызов с общей обработкой ошибок; $null — ошибка или окно закрывают
    $run = {
        param([string]$Mode, [string]$Command, [hashtable]$Parameters)
        & $setBusy $Mode
        try {
            if (-not $st.Worker) { $st.Worker = New-DriverWorker }
            $st.Worker.Sync.Cancel = $false
            return (Invoke-DriverWorker -Worker $st.Worker -Command $Command -Parameters $Parameters -OnTick $tick)
        } catch {
            Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error
            $lblStatus.Text = "$(T 'Ошибка:' 'Error:') $($_.Exception.Message)"
            return $null
        } finally { & $setBusy '' }
    }
    # Уже установленные в этом окне повторно не ставятся, поэтому «все» — это остальные строки
    $syncAll = {
        $open = @($lv.Items | Where-Object { $_.Tag.State -ne 'Installed' })
        $on = @($open | Where-Object { $_.Checked }).Count
        $chkAll.CheckState = if ($on -eq 0) { 'Unchecked' } elseif ($on -eq $open.Count) { 'Checked' } else { 'Indeterminate' }
    }
    $fill = {
        $st.Bulk = $true
        $lv.BeginUpdate()
        $lv.Items.Clear()
        # Сортируется только показ: порядок $st.Rows — это порядок установки и отчёта
        $key = switch ($st.SortCol) {
            0 { { $_.Device } } 1 { { $_.Manufacturer } } 2 { { $_.Class } }
            3 { { ConvertTo-DriverVersion $_.Version } } 4 { { ConvertTo-DriverVersion $_.Before } }
            5 { { $_.Date } } 6 { { [double]$_.Size } } 7 { { $_.Source } }
            default { { if ($_.StateText) { $_.StateText } else { $_.Note } } }
        }
        $view = @($st.Rows | Sort-Object -Property @{ Expression = $key; Descending = $st.SortDesc }, @{ Expression = { $_.Device }; Descending = $false })
        for ($i = 0; $i -lt $colTitles.Count; $i++) {
            $arrow = if ($i -ne $st.SortCol) { '' } elseif ($st.SortDesc) { [string][char]0x25BC + ' ' } else { [string][char]0x25B2 + ' ' }
            $lv.Columns[$i].Text = $arrow + $colTitles[$i]
        }
        foreach ($r in $view) {
            $it = New-Object System.Windows.Forms.ListViewItem([string]$r.Device)
            $src = if ($r.Source -eq 'WU') { 'WU' } else { T 'Каталог' 'Catalog' }
            $size = if ($r.Size -gt 0) { Format-SizeText $r.Size } else { '' }
            $state = if ($r.StateText) { $r.StateText } else { $r.Note }
            foreach ($v in @($r.Manufacturer, $r.Class, $r.Version, $r.Before, $r.Date, $size, $src, $state)) { [void]$it.SubItems.Add([string]$v) }
            $it.Checked = [bool]$r.Checked
            $it.ToolTipText = "$($r.HardwareId)`n$state"
            $it.Tag = $r
            [void]$lv.Items.Add($it)
        }
        $lv.EndUpdate()
        $st.Bulk = $false
        & $syncAll
        $btnInstall.Enabled = ($st.Rows.Count -gt 0)
        $chkAll.Enabled = $btnInstall.Enabled
    }
    $ask = {
        param([string]$Text, [System.Windows.Forms.MessageBoxIcon]$Icon = 'Question', [System.Windows.Forms.MessageBoxDefaultButton]$Default = 'Button1')
        return ([System.Windows.Forms.MessageBox]::Show($dlg, $Text, $dlg.Text, [System.Windows.Forms.MessageBoxButtons]::YesNo, $Icon, $Default) -eq 'Yes')
    }

    $offline = {
        $msg = T 'Нет интернета: Windows Update и каталог Microsoft недоступны. Проверь кабель или Wi-Fi.' 'No internet: Windows Update and Microsoft Catalog are unavailable. Check the cable or Wi-Fi.'
        $lblStatus.Text = $msg
        Write-Log $msg -Level Error
        $lan = if ($script:HelperDir) { Join-Path $script:HelperDir 'Drivers\LAN' } else { '' }
        $hasLan = $lan -and (Test-Path -LiteralPath $lan) -and @(Get-ChildItem -LiteralPath $lan -Filter '*.inf' -File -Recurse -ErrorAction SilentlyContinue).Count -gt 0
        if (-not $hasLan) {
            [void][System.Windows.Forms.MessageBox]::Show($dlg, "$msg`n`n$(T 'Если нет драйвера сетевой карты: положи драйверы (.inf) в папку Drivers\LAN рядом с Helper, и они будут предложены здесь.' 'If the network card driver is missing: put drivers (.inf) into the Drivers\LAN folder next to Helper and they will be offered here.')",
                $dlg.Text, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            return
        }
        if (-not (& $ask "$msg`n`n$(T 'Поставить драйверы сетевых карт из папки?' 'Install network card drivers from the folder?')`n$lan")) { return }
        $r = & $run 'install' 'Install-LocalLanDrivers' @{ Folder = $lan }
        if (-not $r) { return }
        $lblStatus.Text = switch ($r.State) {
            'Installed' { "$(T 'Драйверы сети установлены. Подожди несколько секунд и нажми «Искать заново».' 'Network drivers installed. Wait a few seconds and press "Search again".')$(if ($r.Reboot) { ' ' + (T 'Нужна перезагрузка.' 'Restart required.') })"; break }
            'NoChange'  { T 'В Drivers\LAN нет драйвера, подходящего этому ПК.' 'Drivers\LAN has no driver suitable for this PC.'; break }
            default     { "$(T 'Драйверы сети не установились:' 'Network drivers failed to install:') $($r.Error)" }
        }
    }

    $search = {
        $st.Rows = @(); $st.NotFound = @(); $st.CatalogErrors = @(); $st.WuError = ''; $st.DeviceError = ''; $st.Searched = $false
        & $fill
        $r = & $run 'search' 'Search-DriverUpdates' @{}
        if (-not $r) { return }
        if ($r.Offline) { & $offline; return }
        $st.Rows = @($r.Rows); $st.NotFound = @($r.NotFound); $st.CatalogErrors = @($r.CatalogErrors); $st.WuError = $r.WuError; $st.DeviceError = $r.DeviceError; $st.Searched = $true
        & $fill
        $btnReport.Enabled = $true
        $wu = @($st.Rows | Where-Object { $_.Source -eq 'WU' }).Count
        $text = "Windows Update: $(if ($st.WuError) { "$(T 'ошибка' 'error') - $($st.WuError)" } else { $wu })  |  $(T 'Каталог' 'Catalog'): $($st.Rows.Count - $wu)  |  $(T 'не нашлось' 'not found'): $($st.NotFound.Count)"
        if ($st.CatalogErrors.Count) { $text += "  |  $(T 'каталог не ответил' 'catalog errors'): $($st.CatalogErrors.Count)" }
        if ($st.DeviceError) { $text += "  |  $(T 'список устройств прочитан не полностью' 'device list was not fully read')" }
        if ($st.NotFound.Count) { $text += "`n$(T 'Не нашлось' 'Not found'): $((@($st.NotFound | ForEach-Object { $_.Device }) | Select-Object -Unique) -join ', ')" }
        $lblStatus.Text = $text
    }

    $saveReport = {
        $sfd = New-Object System.Windows.Forms.SaveFileDialog
        $sfd.Title = T 'Сохранить отчёт по драйверам' 'Save driver report'
        $sfd.Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
        $sfd.FileName = "DriversReport_$env:COMPUTERNAME`_$(Get-Date -Format 'yyyyMMdd_HHmm').txt"
        $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')
        try {
            if ($sfd.ShowDialog($dlg) -ne [System.Windows.Forms.DialogResult]::OK) { return }
            Set-Content -LiteralPath $sfd.FileName -Value (Get-DriverUpdateReportText -State $st) -Encoding UTF8 -Force -ErrorAction Stop
            Write-Log "$(S 'LogReportSaved') $($sfd.FileName)" -Level OK
        } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
        finally { $sfd.Dispose() }
    }

    $chkAll.Add_Click({
        # Отмечено всё — снять, иначе (ничего или часть) — отметить всё
        $on = $chkAll.CheckState -ne 'Checked'
        $st.Bulk = $true
        foreach ($it in $lv.Items) { $it.Checked = ($on -and $it.Tag.State -ne 'Installed') }
        $st.Bulk = $false
        & $syncAll
    })
    $lv.Add_ColumnClick({
        param($sender, $e)
        # Повторный щелчок по той же колонке — обратный порядок; отметки сохраняем
        $st.SortDesc = ($st.SortCol -eq $e.Column -and -not $st.SortDesc)
        $st.SortCol = $e.Column
        foreach ($it in $lv.Items) { $it.Tag.Checked = $it.Checked }
        & $fill
    })
    $lv.Add_ItemChecked({ if (-not $st.Bulk) { & $syncAll } })
    $btnSearch.Add_Click({ & $search })
    $btnReport.Add_Click({ & $saveReport })
    $btnManual.Add_Click({
        $id = $txtManual.Text.Trim()
        if ($id.Length -lt 6) { $lblStatus.Text = T 'Вставь Hardware ID, например VEN_10EC&DEV_8168' 'Paste a Hardware ID, e.g. VEN_10EC&DEV_8168'; return }
        $r = & $run 'search' 'Search-CatalogManual' @{ Text = $id }
        if (-not $r) { return }
        # Отметки, сделанные до поиска, сохраняем
        foreach ($it in $lv.Items) { $it.Tag.Checked = $it.Checked }
        $new = @($r.Rows | Where-Object { $k = $_.Key; @($st.Rows | Where-Object { $_.Key -eq $k }).Count -eq 0 })
        $st.Rows = @($st.Rows) + $new
        $st.Searched = $true
        & $fill
        $btnReport.Enabled = $true
        $lblStatus.Text = if (@($r.Rows).Count -eq 0) { "$(T 'В каталоге нет подходящего драйвера для этой Windows:' 'The catalog has no suitable driver for this Windows:') $($r.Id)" }
                          else { "$(T 'Каталог, найдено' 'Catalog, found'): $(@($r.Rows).Count)  ($($r.Id))" }
    })
    $btnRollback.Add_Click({
        try {
            if (-not $st.Worker) { $st.Worker = New-DriverWorker }
            Show-DriverRollbackDialog -Worker $st.Worker -Owner $dlg
        } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
    })

    $btnInstall.Add_Click({
        foreach ($it in $lv.Items) { $it.Tag.Checked = $it.Checked }
        $rows = @($st.Rows | Where-Object { $_.Checked -and $_.State -ne 'Installed' })
        if ($rows.Count -eq 0) { $lblStatus.Text = T 'Отметь хотя бы один драйвер.' 'Check at least one driver.'; return }
        $sum = ($rows | Measure-Object -Property Size -Sum).Sum
        $q = "$(T 'Установить отмеченные драйверы?' 'Install the checked drivers?')`n`n$(T 'Количество' 'Count'): $($rows.Count), $(Format-SizeText $sum)`n$(T 'Новый драйвер можно будет удалить кнопкой «Откат...».' 'A new driver can be removed later with the Rollback button.')"
        $icon = 'Question'
        $fw = @($rows | Where-Object { $_.Class -match 'Firmware' -or $_.HardwareId -match '^UEFI\\' -or $_.Device -match 'Firmware|BIOS|UEFI' })
        if ($fw.Count -gt 0) {
            $icon = 'Warning'
            $q += "`n`n$(T 'ВНИМАНИЕ, среди них прошивки (BIOS/устройств). Откатить их через Helper нельзя, питание не выключать:' 'WARNING, firmware (BIOS/devices) is included. Helper cannot roll it back, do not power off:')`n$((@($fw | ForEach-Object { $_.Device })) -join "`n")"
        }
        if (-not (& $ask $q $icon)) { return }

        [void](& $run 'install' 'Invoke-DriverRestorePoint' @{})
        if (-not $st.Worker) { return }
        if ($st.Worker.Sync.Cancel) { $lblStatus.Text = S 'Cancelled'; return }

        $r = & $run 'install' 'Install-SelectedDrivers' @{ Rows = $rows }
        foreach ($x in $rows) { $x.Checked = ($x.State -eq 'Failed') }
        & $fill
        if (-not $r) { return }
        if ($r.Reboot) { $st.Reboot = $true }
        $ok = @($rows | Where-Object { $_.State -eq 'Installed' }).Count
        $bad = @($rows | Where-Object { $_.State -eq 'Failed' }).Count
        $text = "$(T 'Установлено' 'Installed'): $ok $(T 'из' 'of') $($rows.Count), $(T 'ошибок' 'errors'): $bad, $(T 'не нашлось нигде' 'not found anywhere'): $($st.NotFound.Count)."
        $text += "`n$(if ($st.Reboot) { T 'Нужна перезагрузка.' 'Restart required.' } else { T 'Перезагрузка не нужна.' 'No restart required.' })"
        if ($r.JournalError) { $text += "`n$(T 'Журнал драйверов не записан, откат через Helper будет недоступен.' 'Driver journal was not written, rollback via Helper will not be available.')" }
        $lblStatus.Text = $text
        Write-Log ($text -replace "`n", ' ') -Level $(if ($bad) { 'Warn' } else { 'OK' })
        foreach ($line in ((Get-DriverUpdateReportText -State $st) -split "`r?`n")) { if ($line.Trim()) { Write-Log "  $line" -NoTimestamp } }
        if (& $ask "$text`n`n$(T 'Сохранить отчёт?' 'Save the report?')" 'Information') { & $saveReport }
    })

    # Во время фоновой работы кнопка с DialogResult сама закрытие не запускает — вызываем Close() явно
    $btnClose.Add_Click({ if ($st.Busy) { $dlg.Close() } })
    $dlg.Add_FormClosing({
        param($sender, $e)
        if (-not $st.Busy) { return }
        if ($st.Busy -eq 'install') {
            # Обрывать установку драйвера посередине нельзя
            $e.Cancel = $true
            if (& $ask (T 'Идёт установка. Остановиться после текущего драйвера?' 'Installation is in progress. Stop after the current driver?') 'Warning' 'Button2') { if ($st.Busy) { $st.Worker.Sync.Cancel = $true } }
            return
        }
        if ($st.Worker) { $st.Worker.Sync.Cancel = $true; $st.Worker.Abandon = $true }
    })
    $dlg.Add_Shown({ & $search })
    & $setBusy ''
    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    if ($st.Worker) {
        # Брошенный поиск ещё может держать поток — не ждём его
        if ($st.Worker.Abandon) { $st.Worker.Runspace.CloseAsync() } else { $st.Worker.Runspace.Dispose() }
    }
    $dlg.Dispose()
}

$script:Actions.DriverUpdate = {
    Invoke-Action -Title (S 'DlgDriverUpdateTitle') -CopyCmds @(
        "powershell -NoProfile -Command `"Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode<>0 and ConfigManagerErrorCode<>24 and ConfigManagerErrorCode<>45' | Select-Object Name, ConfigManagerErrorCode, PNPDeviceID`"",
        "powershell -NoProfile -Command `"(New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search('IsInstalled=0 and Type=''Driver''').Updates | Select-Object Title, DriverModel, DriverVerDate`"",
        'pnputil /add-driver "%TEMP%\Helper-Drivers\*.inf" /subdirs /install'
    ) -ExecuteBlock {
        # Причины — в журнал до окна: без интернета окно их не покажет. Сбой проверки не мешает поиску драйверов
        try { Write-DriverProblemsToLog } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
        Show-DriverUpdateDialog
    }
    # После окна, а не до: разделы нельзя двигать, пока ставятся драйверы
    Invoke-DiskLayoutCheck
}

$script:Actions.StorageCheck = {
    Invoke-Action -Title (S 'LogStorageCheck') -CopyCmds @('Get-CimInstance Win32_PnPEntity | ? { $_.PNPClass -eq "SCSIAdapter" -or $_.Name -match "VMD|RST|RAID|AHCI|NVMe" }') -ExecuteBlock {
        try { $entities = @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop) } catch { $entities = @() }
        try { $disks = @(Get-CimInstance Win32_DiskDrive -ErrorAction Stop) } catch { $disks = @() }

        $storage = @($entities | Where-Object {
            ($_.PNPClass -eq 'SCSIAdapter') -or
            ($_.PNPClass -eq 'Storage') -or
            ($_.Name -match 'VMD|RST|Rapid Storage|RAID|AHCI|NVMe|NVM Express|SATA')
        })

        $vmd = @($storage | Where-Object { $_.Name -match 'VMD|RST|Rapid Storage' })
        $raid = @($storage | Where-Object { $_.Name -match 'RAID' })
        $ahci = @($storage | Where-Object { $_.Name -match 'AHCI|SATA AHCI' })
        $nvmeDisks = @($disks | Where-Object { $_.Model -match 'NVMe|NVM Express' -or $_.PNPDeviceID -match 'NVME|SCSI\\DISK&VEN_NVME' })
        $problemStorage = @($storage | Where-Object {
            ($_.ConfigManagerErrorCode -ne $null) -and
            ($_.ConfigManagerErrorCode -ne 0) -and
            ($_.ConfigManagerErrorCode -ne 24)
        })

        if ($script:Lang -eq 'ru') {
            Write-Log 'Короткий вывод:' -Level Step
            if ($vmd.Count -gt 0 -or $raid.Count -gt 0) {
                Write-Log (S 'LogStorageRst') -Level Warn
                Write-Log 'Что это значит: внутренний NVMe/SSD может быть спрятан за Intel RST/VMD-контроллером.' -NoTimestamp
                Write-Log 'Для текущей Windows это НЕ ошибка: система видит диск и работает.' -NoTimestamp
                Write-Log (S 'LogStorageRstRisk') -Level Warn -NoTimestamp
                Write-Log 'Что делать перед backup/recovery/установкой:' -NoTimestamp
                Write-Log '  1) Экспортировать драйверы этой кнопкой: "Экспорт всех драйверов".' -NoTimestamp
                Write-Log '  2) Держать рядом Dell/Intel RST/VMD storage driver.' -NoTimestamp
                Write-Log '  3) Если WinPE/Setup не видит диск — загрузить этот драйвер вручную.' -NoTimestamp
            } elseif ($ahci.Count -gt 0) {
                Write-Log (S 'LogStorageAhci') -Level OK
            } elseif ($nvmeDisks.Count -gt 0) {
                Write-Log (S 'LogStorageNvme') -Level OK
            } else {
                Write-Log (S 'LogStorageUnknown') -Level Warn
            }

            if ($disks.Count -gt 0) {
                Write-Log 'Диски, которые текущая Windows видит сейчас:' -NoTimestamp
                foreach ($d in $disks) {
                    $size = Convert-BytesToGBText $d.Size
                    Write-Log "  - $($d.Model) | $($d.InterfaceType) | $size" -NoTimestamp
                }
            }

            if ($vmd.Count -gt 0 -or $raid.Count -gt 0) {
                Write-Log 'Ключевой контроллер:' -NoTimestamp
                foreach ($c in @(($vmd + $raid) | Select-Object -Unique)) {
                    Write-Log "  - $($c.Name)" -NoTimestamp
                }
            }

            if ($problemStorage.Count -gt 0) {
                Write-Log (S 'LogStorageErrors') -Level Error
                Write-DeviceListToLog -Items $problemStorage
            } else {
                Write-Log (S 'LogStorageOk') -Level OK
            }
        } else {
            Write-Log 'Short verdict:' -Level Step
            if ($vmd.Count -gt 0 -or $raid.Count -gt 0) {
                Write-Log (S 'LogStorageRst') -Level Warn
                Write-Log 'Meaning: the internal NVMe/SSD may be behind an Intel RST/VMD controller.' -NoTimestamp
                Write-Log 'This is NOT an error for the running Windows installation.' -NoTimestamp
                Write-Log (S 'LogStorageRstRisk') -Level Warn -NoTimestamp
                Write-Log 'Before backup/recovery/install:' -NoTimestamp
                Write-Log '  1) Export drivers using "Export all drivers".' -NoTimestamp
                Write-Log '  2) Keep the Dell/Intel RST/VMD storage driver available.' -NoTimestamp
                Write-Log '  3) If WinPE/Setup does not see the disk, load that driver manually.' -NoTimestamp
            } elseif ($ahci.Count -gt 0) {
                Write-Log (S 'LogStorageAhci') -Level OK
            } elseif ($nvmeDisks.Count -gt 0) {
                Write-Log (S 'LogStorageNvme') -Level OK
            } else {
                Write-Log (S 'LogStorageUnknown') -Level Warn
            }

            if ($disks.Count -gt 0) {
                Write-Log 'Disks currently visible to Windows:' -NoTimestamp
                foreach ($d in $disks) {
                    $size = Convert-BytesToGBText $d.Size
                    Write-Log "  - $($d.Model) | $($d.InterfaceType) | $size" -NoTimestamp
                }
            }

            if ($vmd.Count -gt 0 -or $raid.Count -gt 0) {
                Write-Log 'Key controller:' -NoTimestamp
                foreach ($c in @(($vmd + $raid) | Select-Object -Unique)) {
                    Write-Log "  - $($c.Name)" -NoTimestamp
                }
            }

            if ($problemStorage.Count -gt 0) {
                Write-Log (S 'LogStorageErrors') -Level Error
                Write-DeviceListToLog -Items $problemStorage
            } else {
                Write-Log 'No real storage-controller errors found.' -Level OK
            }
        }
    }
}

$script:Actions.TpmSecureBoot = {
    Invoke-Action -Title (S 'LogTpmSecureBoot') -CopyCmds @('Get-Tpm','Confirm-SecureBootUEFI','manage-bde -status %SystemDrive%') -ExecuteBlock {
        # Требования Windows 11 из этой проверки: TPM 2.0, UEFI, поддержка Secure Boot (процессор/память здесь не проверяются)
        $missing = New-Object System.Collections.ArrayList
        $unknown = New-Object System.Collections.ArrayList

        # ── TPM ──
        try {
            $tpm = Get-Tpm -ErrorAction Stop
            # Версия TPM: Get-Tpm её не даёт, берём SpecVersion («2.0, 0, 1.59») из Win32_Tpm
            $tpmVer = ''
            try {
                $wt = Get-CimInstance -Namespace 'root\cimv2\security\microsofttpm' -ClassName Win32_Tpm -ErrorAction Stop | Select-Object -First 1
                if ($wt -and $wt.SpecVersion) { $tpmVer = (([string]$wt.SpecVersion) -split ',')[0].Trim() }
            } catch { }
            # Название производителя иногда приходит с нулевым символом в конце — он обрывал строку в журнале
            $maker = ([string]$tpm.ManufacturerIdTxt) -replace '[\x00-\x1F]', ''
            $makerText = if ($maker.Trim()) { " ($(T 'производитель' 'manufacturer') $($maker.Trim()))" } else { '' }
            $verText = if ($tpmVer) { "$(T 'версия' 'version') $tpmVer" } else { T 'версия не определена' 'version unknown' }
            if (-not $tpm.TpmPresent) {
                Write-Log (T 'TPM: не найден (возможно, выключен в BIOS: fTPM / Intel PTT)' 'TPM: not found (may be disabled in BIOS: fTPM / Intel PTT)') -Level Error
                [void]$missing.Add((T 'нет TPM — включите fTPM / Intel PTT в BIOS' 'no TPM - enable fTPM / Intel PTT in BIOS'))
            } elseif (-not ($tpm.TpmReady -and $tpm.TpmEnabled)) {
                Write-Log "$(T 'TPM: есть' 'TPM: present'), $verText, $(T 'но выключен или не готов' 'but disabled or not ready')$makerText" -Level Warn
                [void]$missing.Add((T 'TPM выключен или не готов — включите в BIOS' 'TPM disabled or not ready - enable it in BIOS'))
            } else {
                $lvl = if ($tpmVer -and $tpmVer -notlike '2*') { 'Warn' } else { 'OK' }
                Write-Log "$(T 'TPM: есть' 'TPM: present'), $verText, $(T 'включён и готов' 'enabled and ready')$makerText" -Level $lvl
            }
            if ($tpm.TpmPresent) {
                if (-not $tpmVer) { [void]$unknown.Add((T 'версия TPM' 'TPM version')) }
                elseif ($tpmVer -notlike '2*') { [void]$missing.Add(((T 'TPM {0}, нужен 2.0' 'TPM {0}, 2.0 required') -f $tpmVer)) }
            }
        } catch {
            Write-Log "$(T 'TPM: проверка не удалась' 'TPM: check failed'): $($_.Exception.Message)" -Level Warn
            [void]$unknown.Add('TPM')
        }

        # ── Режим загрузки ── (переменная окружения firmware_type задаёт сама Windows; PEFirmwareType есть не везде)
        $fw = [string]$env:firmware_type
        if (-not $fw) {
            try {
                $pe = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control' -ErrorAction Stop).PEFirmwareType
                $fw = switch ([int]$pe) { 1 { 'Legacy' } 2 { 'UEFI' } default { '' } }
            } catch { }
        }
        if ($fw -eq 'UEFI') { Write-Log (T 'Режим загрузки: UEFI' 'Boot mode: UEFI') -Level OK }
        elseif ($fw -eq 'Legacy') {
            Write-Log (T 'Режим загрузки: Legacy BIOS (CSM)' 'Boot mode: Legacy BIOS (CSM)') -Level Warn
            [void]$missing.Add((T 'загрузка Legacy BIOS, нужен UEFI (диск в GPT)' 'Legacy BIOS boot, UEFI required (GPT disk)'))
        } else {
            Write-Log (T 'Режим загрузки: не определён' 'Boot mode: unknown') -Level Warn
            [void]$unknown.Add((T 'режим загрузки' 'boot mode'))
        }

        # ── Secure Boot ── (True — включён; False — поддерживается, но выключен; ошибка — не поддерживается / Legacy)
        try {
            $sb = Confirm-SecureBootUEFI -ErrorAction Stop
            if ($sb) { Write-Log (T 'Secure Boot: включён' 'Secure Boot: enabled') -Level OK }
            else { Write-Log (T 'Secure Boot: поддерживается, но выключен — рекомендуется включить в BIOS' 'Secure Boot: supported but disabled - enabling it in BIOS is recommended') -Level Warn }
        } catch {
            if ($fw -eq 'Legacy') {
                Write-Log (T 'Secure Boot: недоступен в режиме Legacy BIOS' 'Secure Boot: not available in Legacy BIOS mode') -Level Warn
            } else {
                Write-Log (S 'LogSecureBootUnsupported') -Level Warn
                [void]$unknown.Add('Secure Boot')
            }
        }

        try {
            $bl = Get-SystemDriveBitLockerInfo
            if (-not $bl.IsKnown) { Write-Log "BitLocker $($bl.Drive) $(T 'состояние неизвестно' 'state unknown')" -NoTimestamp }
            else { Write-Log "BitLocker $($bl.Drive) $(T 'защита' 'protection') $($bl.ProtectionStatus), $($bl.ConversionStatus), $(T 'зашифровано' 'encrypted') $($bl.EncryptionPercentage)%" -NoTimestamp }
        } catch { }

        # ── Итог для Windows 11 ──
        if ($missing.Count -gt 0) {
            Write-Log "$(T 'Для Windows 11 не хватает:' 'Windows 11 requirements not met:') $($missing -join '; ')" -Level Error
        } elseif ($unknown.Count -gt 0) {
            Write-Log "$(T 'Для Windows 11: не удалось проверить' 'Windows 11: could not check') $($unknown -join ', ')" -Level Warn
        } else {
            Write-Log (T 'Для Windows 11 (TPM 2.0, UEFI, Secure Boot): требования выполнены. Процессор и память здесь не проверяются.' 'Windows 11 (TPM 2.0, UEFI, Secure Boot): requirements met. CPU and memory are not checked here.') -Level OK
        }
    }
}

function Invoke-ActivationTroubleshoot {
    Write-Log (S 'LogTroubleshootActivation') -Level Step
    Start-Process 'ms-settings:activation'
}

# ---------- Ключи из файлов WinKeys\WinKeys Pro.txt / WinKeys Home.txt ----------
# v8.14: папка WinKeys рядом с helper-gui.ps1, отдельный файл для каждой редакции.
# Старый WinKeys.txt (без папки) по-прежнему подходит как файл Pro.
# Формат файла: один ключ в строке. Пометки дописываются в конец строки:
#   XXXXX-XXXXX-XXXXX-XXXXX-XXXXX  # USED|BAD|FAILED yyyy-MM-dd HH:mm PC-NAME
# Выдаются ключи без пометки и с пометкой FAILED (повторная попытка).
$script:KeyFileName      = 'WinKeys.txt'
$script:KeyDirName       = 'WinKeys'
$script:KeyEditionFiles  = @{ Pro = 'WinKeys Pro.txt'; Home = 'WinKeys Home.txt' }
$script:KeyLowThreshold  = 3
$script:KeyLinePattern   = '^\s*([A-Za-z0-9]{5}(?:-[A-Za-z0-9]{5}){4})(?![A-Za-z0-9-])'
$script:KeyMarkPattern   = '#\s*(USED|BAD|FAILED)\b'
$script:KeyMarkStripPattern = '\s*#\s*(USED|BAD|FAILED)\b.*$'
# Коды ошибок, при которых ключ считается неверным/заблокированным (BAD).
# Остальные ошибки (сеть, время, права, редакция) -> FAILED, ключ остаётся доступным.
# v8.19: 0xC004C004 — сервер активации считает ключ недействительным.
$script:KeyBadCodes      = @('0xC004C003','0xC004C004','0xC004C060','0xC004C008','0xC004C020','0xC004F050')
$script:_installKeyFile  = $null

function Show-KeySourceDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgKeySourceTitle'
    $dlg.Size = New-Object System.Drawing.Size(570, 150)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = S 'DlgKeySourcePrompt'
    $lbl.Location = New-Object System.Drawing.Point(12, 12)
    $lbl.Size = New-Object System.Drawing.Size(530, 30)
    $dlg.Controls.Add($lbl)

    $manualBtn = New-Object System.Windows.Forms.Button
    $manualBtn.Text = S 'BtnKeyManual'; $manualBtn.Location = New-Object System.Drawing.Point(12, 60)
    $manualBtn.Size = New-Object System.Drawing.Size(140, 30); $manualBtn.DialogResult = 'Yes'
    $dlg.Controls.Add($manualBtn); $dlg.AcceptButton = $manualBtn

    # Pro — голубая, Home — приглушённая красная, чтобы не путать
    $fileBtn = New-Object System.Windows.Forms.Button
    $fileBtn.Text = S 'BtnKeyFromFile'; $fileBtn.Location = New-Object System.Drawing.Point(160, 60)
    $fileBtn.Size = New-Object System.Drawing.Size(140, 30); $fileBtn.DialogResult = 'No'
    $fileBtn.BackColor = [System.Drawing.Color]::FromArgb(50, 90, 160); $fileBtn.ForeColor = [System.Drawing.Color]::White
    $fileBtn.FlatStyle = 'Flat'; $fileBtn.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($fileBtn)

    $homeBtn = New-Object System.Windows.Forms.Button
    $homeBtn.Text = S 'BtnKeyFromFileHome'; $homeBtn.Location = New-Object System.Drawing.Point(308, 60)
    $homeBtn.Size = New-Object System.Drawing.Size(140, 30); $homeBtn.DialogResult = 'Retry'
    $homeBtn.BackColor = [System.Drawing.Color]::FromArgb(150, 62, 62); $homeBtn.ForeColor = [System.Drawing.Color]::White
    $homeBtn.FlatStyle = 'Flat'; $homeBtn.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($homeBtn)

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = S 'Exit'
    $cancelBtn.Location = New-Object System.Drawing.Point(456, 60)
    $cancelBtn.Size = New-Object System.Drawing.Size(84, 30); $cancelBtn.DialogResult = 'Cancel'
    $dlg.Controls.Add($cancelBtn); $dlg.CancelButton = $cancelBtn

    $res = $dlg.ShowDialog($form)
    $dlg.Dispose()
    if ($res -eq [System.Windows.Forms.DialogResult]::Yes) { return 'Manual' }
    if ($res -eq [System.Windows.Forms.DialogResult]::No)  { return 'Pro' }
    if ($res -eq [System.Windows.Forms.DialogResult]::Retry) { return 'Home' }
    return $null
}

function Find-WinKeysFile {
    # v7.98: сначала папка самого Helper (WinKeys.txt рядом с helper-gui.ps1),
    # затем, как раньше: корень диска с Helper -> диск с меткой Lab -> корень любого диска
    # v8.14: в каждом месте сначала WinKeys\WinKeys <редакция>.txt; для Pro затем старый WinKeys.txt
    param([ValidateSet('Pro','Home')][string]$Edition = 'Pro')
    $names = New-Object System.Collections.Generic.List[string]
    $names.Add((Join-Path $script:KeyDirName $script:KeyEditionFiles[$Edition]))
    if ($Edition -eq 'Pro') { $names.Add($script:KeyFileName) }
    $dir = $script:HelperDir
    if (-not $dir) { $self = try { $PSCommandPath } catch { $null }; if ($self) { $dir = Split-Path -Parent $self } }
    if ($dir) {
        foreach ($n in $names) {
            $own = Join-Path $dir $n
            if (Test-Path -LiteralPath $own -PathType Leaf) { return $own }
        }
    }
    $roots = New-Object System.Collections.Generic.List[string]
    $self = try { $PSCommandPath } catch { $null }
    if ($self) { try { $roots.Add([System.IO.Path]::GetPathRoot($self)) } catch { } }
    $drives = @()
    try { $drives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -ne 'CDRom' -and $_.IsReady }) } catch { }
    foreach ($d in $drives) {
        $label = try { $d.VolumeLabel } catch { '' }
        if ($label -eq 'Lab') { $roots.Add($d.RootDirectory.FullName) }
    }
    foreach ($d in $drives) { $roots.Add($d.RootDirectory.FullName) }
    foreach ($r in $roots) {
        if (-not $r) { continue }
        foreach ($n in $names) {
            $p = Join-Path $r $n
            if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
        }
    }
    return $null
}

function Read-WinKeysFile {
    param([Parameter(Mandatory)][string]$Path)
    # Сохраняем исходную кодировку и переводы строк файла
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $enc = [System.Text.Encoding]::Default; $bomLen = 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $enc = New-Object System.Text.UTF8Encoding($true); $bomLen = 3
    } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $enc = [System.Text.Encoding]::Unicode; $bomLen = 2
    }
    $text = $enc.GetString($bytes, $bomLen, $bytes.Length - $bomLen)
    $nl = if ($text.Contains("`r`n") -or -not $text.Contains("`n")) { "`r`n" } else { "`n" }
    $lines = [regex]::Split($text, '\r?\n')
    $entries = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $lines.Length; $i++) {
        $m = [regex]::Match($lines[$i], $script:KeyLinePattern)
        if (-not $m.Success) { continue }
        $status = 'NEW'
        $mm = [regex]::Match($lines[$i], $script:KeyMarkPattern, 'IgnoreCase')
        if ($mm.Success) { $status = $mm.Groups[1].Value.ToUpper() }
        $entries.Add([pscustomobject]@{ Index = $i; Key = $m.Groups[1].Value.ToUpper(); Status = $status })
    }
    return [pscustomobject]@{ Path = $Path; Encoding = $enc; NewLine = $nl; Lines = $lines; Entries = $entries }
}

function Get-NextFileKey {
    param([ValidateSet('Pro','Home')][string]$Edition = 'Pro')
    $edFile = $script:KeyEditionFiles[$Edition]
    $path = Find-WinKeysFile -Edition $Edition
    if (-not $path) {
        [void][System.Windows.Forms.MessageBox]::Show($form, ((S 'DlgKeyFileNotFound') -f (Join-Path $script:KeyDirName $edFile)), (S 'DlgKeySourceTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = "$edFile|$edFile|Text files (*.txt)|*.txt"
        $ofd.Title = S 'DlgKeySourceTitle'
        if ($ofd.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) {
            $ofd.Dispose(); Write-Log (S 'Cancelled') -Level Warn; return $null
        }
        $path = $ofd.FileName; $ofd.Dispose()
    }
    try { $kf = Read-WinKeysFile -Path $path }
    catch {
        Write-Log "$(S 'LogKeyFileError') $path — $($_.Exception.Message)" -Level Error
        [void][System.Windows.Forms.MessageBox]::Show($form, "$(S 'LogKeyFileError')`n$path`n`n$($_.Exception.Message)", (S 'DlgKeySourceTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
        return $null
    }
    $total = $kf.Entries.Count
    $used  = @($kf.Entries | Where-Object { $_.Status -eq 'USED' }).Count
    $bad   = @($kf.Entries | Where-Object { $_.Status -eq 'BAD' }).Count
    # v8.19: сначала ключи без пометки, FAILED — только когда новых не осталось,
    # иначе ключ с повторяющейся ошибкой выдаётся снова и снова и закрывает остальные.
    $avail = @(@($kf.Entries | Where-Object { $_.Status -eq 'NEW' }) + @($kf.Entries | Where-Object { $_.Status -eq 'FAILED' }))
    if ($avail.Count -eq 0) {
        $msg = (S 'DlgKeysExhausted') -f $path, $total, $used, $bad
        Write-Log ($msg -replace "`n+", ' ') -Level Warn
        [void][System.Windows.Forms.MessageBox]::Show($form, $msg, (S 'DlgKeysExhaustedTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
        return $null
    }
    $e = $avail[0]
    $msg = (S 'DlgKeyFileConfirm') -f $e.Key, $path, ($e.Index + 1), $avail.Count
    $r = [System.Windows.Forms.MessageBox]::Show($form, $msg, (S 'Confirm'), [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button1)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return $null }
    Write-Log ((S 'LogKeyFileUsing') -f $path, ($e.Index + 1)) -Level Step
    return [pscustomobject]@{ Key = $e.Key; Path = $path }
}

function Get-KeyMarkMachineId {
    # Серийный номер из BIOS (Service Tag). Если пустой или заглушка — имя компьютера.
    $sn = ''
    try { $sn = [string](Get-CimInstance Win32_BIOS -ErrorAction Stop).SerialNumber } catch { $sn = '' }
    $sn = ($sn.Trim() -replace '\s+', '_')
    $placeholders = @('To_Be_Filled_By_O.E.M.','Default_string','System_Serial_Number','Not_Specified','Not_Applicable','None','N/A','Chassis_Serial_Number','123456789')
    $isPlaceholder = (-not $sn) -or ($sn -match '^[0_\-\.]+$') -or ($placeholders | Where-Object { $_ -eq $sn })
    if ($isPlaceholder) { return "PC:$env:COMPUTERNAME" }
    return "SN:$sn"
}

function Set-FileKeyStatus {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][ValidateSet('USED','BAD','FAILED')][string]$Status
    )
    try {
        $kf = Read-WinKeysFile -Path $Path
        $e = $kf.Entries | Where-Object { $_.Key -eq $Key -and ($_.Status -eq 'NEW' -or $_.Status -eq 'FAILED') } | Select-Object -First 1
        if (-not $e) { throw "$Key not found in $Path" }
        $base = ($kf.Lines[$e.Index] -replace $script:KeyMarkStripPattern, '').TrimEnd()
        $kf.Lines[$e.Index] = "$base  # $Status $(Get-Date -Format 'yyyy-MM-dd HH:mm') $(Get-KeyMarkMachineId)"
        [System.IO.File]::WriteAllText($Path, ($kf.Lines -join $kf.NewLine), $kf.Encoding)
        $lvl = if ($Status -eq 'USED') { 'OK' } else { 'Warn' }
        Write-Log ((S 'LogKeyFileMarked') -f $Status) -Level $lvl
        $left = @($kf.Entries | Where-Object { $_.Index -ne $e.Index -and ($_.Status -eq 'NEW' -or $_.Status -eq 'FAILED') }).Count
        if ($Status -eq 'FAILED') { $left++ }
        if ($left -le $script:KeyLowThreshold) { Write-Log ((S 'LogKeysLow') -f $left) -Level Warn }
        return $true
    } catch {
        Write-Log "$(S 'LogKeyFileMarkFailed') $($_.Exception.Message)" -Level Error
        return $false
    }
}

function Update-FileKeyAfterStep {
    # Вызывается только если ключ взят из файла. Success -> USED, иначе BAD/FAILED по коду ошибки slmgr.
    param([bool]$Success)
    if (-not $script:_installKeyFile) { return }
    $status = 'USED'
    if (-not $Success) {
        $hex = '0x{0:X8}' -f ([int]$script:LastSlmgrExitCode -band 0xFFFFFFFF)
        $status = if ($script:KeyBadCodes -contains $hex) { 'BAD' } else { 'FAILED' }
    }
    [void](Set-FileKeyStatus -Path $script:_installKeyFile -Key $script:_installKey -Status $status)
    $script:_installKeyFile = $null
}

$script:Actions.InstallKey = {
    $script:_installKey = $null; $script:_installKeyFile = $null
    $keySource = Show-KeySourceDialog
    if ($keySource -eq 'Pro' -or $keySource -eq 'Home') {
        $fileKey = Get-NextFileKey -Edition $keySource
        if (-not $fileKey) { return }
        $script:_installKey = $fileKey.Key; $script:_installKeyFile = $fileKey.Path
    } elseif ($keySource -eq 'Manual') {
        $script:_installKey = Show-InputDialog -Title (S 'DlgKeyTitle') -Prompt (S 'DlgKeyPrompt') -Pattern '^[A-Z0-9]{5}-[A-Z0-9]{5}-[A-Z0-9]{5}-[A-Z0-9]{5}-[A-Z0-9]{5}$' -ValidationMessage (S 'DlgKeyInvalid') -Uppercase -ProductKeyFormat
    }
    if (-not $script:_installKey) { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title "$(S 'LogInstallKey'): $script:_installKey" -CopyCmds @("slmgr /ipk $script:_installKey",'slmgr /ato','slmgr /xpr') -ExecuteBlock {
        if (-not (Invoke-SlmgrStep @('/ipk', $script:_installKey))) { Update-FileKeyAfterStep -Success $false; Show-ActivationResult -ShowMessageBox; return }
        if (-not (Invoke-SlmgrStep @('/ato'))) {
            Update-FileKeyAfterStep -Success $false
            Show-ActivationResult -ShowMessageBox
            $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgAtoFailed'),(S 'Confirm'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button1)
            if ($r -eq 'Yes') { Invoke-ActivationTroubleshoot }
            return }
        Update-FileKeyAfterStep -Success $true
        [void](Invoke-SlmgrStep @('/xpr')); Show-ActivationResult -ShowMessageBox }
}
$script:Actions.TroubleshootActivation = {
    Invoke-Action -Title (S 'LogTroubleshootActivation') -CopyCmds @('ms-settings:activation') -ExecuteBlock {
        Invoke-ActivationTroubleshoot
    }
}
$script:Actions.RemoveKey = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgRemoveKey'),(S 'Confirm'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title (S 'LogRemoveKey') -CopyCmds @('slmgr /upk','slmgr /cpky') -ExecuteBlock {
        if (-not (Invoke-SlmgrStep @('/upk'))) { Show-ActivationResult; return }
        [void](Invoke-SlmgrStep @('/cpky')); Show-ActivationResult }
}
$script:Actions.UpgradeNormal = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgUpgradeNormal'),(S 'DlgUpgradeNormalTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title "$(S 'LogUpgradeNormal') (key: $ProGenericKey)" -CopyCmds @("changepk.exe /productkey $ProGenericKey") -ExecuteBlock {
        $cands = @($ChangepkExe)
        $cpk = $null; foreach ($p in $cands) { if (Test-Path -LiteralPath $p) { $cpk = $p; break } }
        if (-not $cpk) { try { $f = & where.exe changepk.exe 2>$null; if ($f) { $cpk = ($f | Select-Object -First 1).Trim() } } catch {} }
        if (-not $cpk) { Write-Log (S 'LogChangepkNotFound') -Level Error; Write-Log (S 'LogUseDisminstead') -Level Warn; return }
        Write-Log "$(S 'LogFound') $cpk" -Level OK; Write-Log "$(S 'LogRunning') $cpk /productkey $ProGenericKey" -Level Step
        try { $proc = Start-Process -FilePath $cpk -ArgumentList '/productkey',$ProGenericKey -PassThru -ErrorAction Stop; Start-Sleep -Seconds 2
            if ($proc.HasExited) { $code=$proc.ExitCode; $hex='0x{0:X8}' -f ($code -band 0xFFFFFFFF); if ($code -eq 0) { Write-Log (S 'LogChangepkCode0') -Level Warn } else { Write-Log "$(S 'LogChangepkError') $code ($hex)." -Level Error; Write-Log (S 'LogAuditModeError') -Level Warn } }
            else { Write-Log "$(S 'LogUpgradeRunning') $($proc.Id))." -Level OK; Write-Log (S 'LogRebootNeeded') -Level Warn }
        } catch { Write-Log "$(S 'LogException') $($_.Exception.Message)" -Level Error }
    }
}
$script:Actions.UpgradeAudit = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgUpgradeAudit'),(S 'DlgUpgradeAuditTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title "$(S 'LogUpgradeAudit') (key: $ProGenericKey)" -CopyCmds @("DISM.exe /online /Set-Edition:Professional /ProductKey:$ProGenericKey /AcceptEula") -ExecuteBlock {
        try {
            $is = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State' -ErrorAction Stop).ImageState
            Write-Log "$(S 'LogImageState') $is" -Level Muted
            if ($is -match 'AUDIT') { Write-Log (S 'LogAuditMode') -Level OK }
            elseif ($is -match 'OOBE') { Write-Log (S 'LogOobeMode') -Level Muted }
            else { Write-Log (S 'LogNormalMode') -Level Muted }
        } catch {
            Write-Log (S 'LogImageStateErr') -Level Warn
        }

        $res = Invoke-DismWithProgress -Title 'DISM Edition Upgrade' -Arguments @('/online','/Set-Edition:Professional',"/ProductKey:$ProGenericKey",'/AcceptEula')
        if ($res.ExitCode -in 0,3010) {
            Write-Log (S 'LogDismReboot') -Level Warn
            Prompt-RebootAfterDism
        }
    }
}
$script:Actions.UpgradeW11 = {
    # Меняет реестр и запускает тихую установку Windows 11 — только после подтверждения, как смена редакции
    if (-not $copyModeCheck.Checked) {
        $r = [System.Windows.Forms.MessageBox]::Show($form,
            (T "Обновление Windows 10 → 11:`n`n• в реестр будет записан обход проверки TPM/CPU (MoSetup\AllowUpgradesWithUnsupportedTPMOrCPU = 1);`n• будет скачан и запущен Windows 11 Installation Assistant в тихом режиме (/quietinstall).`n`nУстановка занимает 30–90 минут и несколько перезагрузок.`n`nПродолжить?" "Upgrade Windows 10 → 11:`n`n• a TPM/CPU check bypass will be written to the registry (MoSetup\AllowUpgradesWithUnsupportedTPMOrCPU = 1);`n• Windows 11 Installation Assistant will be downloaded and started silently (/quietinstall).`n`nThe upgrade takes 30–90 minutes and several restarts.`n`nContinue?"),
            'Windows 11', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    }
    Invoke-Action -Title 'Upgrade Windows 10 -> 11' -CopyCmds @('reg add "HKLM\SYSTEM\Setup\MoSetup" /v AllowUpgradesWithUnsupportedTPMOrCPU /t REG_DWORD /d 1 /f','start "" "%TEMP%\Windows11InstallationAssistant.exe" /quietinstall') -ExecuteBlock {
        # Установщик запускается только с действительной подписью Microsoft (и уже лежащий в TEMP, и скачанный)
        $testSig = {
            param([string]$Path)
            try {
                $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
                $subj = if ($sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
                return [pscustomobject]@{ Ok = ($sig.Status -eq 'Valid' -and $subj -match 'O=Microsoft Corporation'); Status = [string]$sig.Status; Subject = $subj }
            } catch { return [pscustomobject]@{ Ok = $false; Status = $_.Exception.Message; Subject = '' } }
        }
        $dest = Join-Path $env:TEMP 'Windows11InstallationAssistant.exe'
        if (Test-Path -LiteralPath $dest) {
            $chk = & $testSig $dest
            if ($chk.Ok) { Write-Log "$(T 'Файл уже есть, подпись Microsoft действительна:' 'File already exists, Microsoft signature is valid:') $dest" -Level OK }
            else {
                Write-Log "$(T 'Файл в TEMP без действительной подписи Microsoft — удаляю и скачиваю заново.' 'File in TEMP has no valid Microsoft signature — deleting and downloading again.') ($($chk.Status))" -Level Warn
                try { Remove-Item -LiteralPath $dest -Force -ErrorAction Stop } catch { Write-Log "$(T 'Не удалось удалить:' 'Could not delete:') $($_.Exception.Message)" -Level Error; return }
            }
        }
        if (-not (Test-Path -LiteralPath $dest)) {
            Write-Log (T 'Скачиваю Windows 11 Installation Assistant (~4MB)...' 'Downloading Windows 11 Installation Assistant (~4MB)...') -Level Step
            $tmp = Join-Path $env:TEMP ('Windows11InstallationAssistant_' + [guid]::NewGuid().ToString('N') + '.exe')
            try {
                $wc = New-Object System.Net.WebClient
                try { $wc.DownloadFile('https://go.microsoft.com/fwlink/?linkid=2171764', $tmp) } finally { $wc.Dispose() }
                $chk = & $testSig $tmp
                if (-not $chk.Ok) { throw "$(T 'подпись недействительна' 'invalid signature'): $($chk.Status) $($chk.Subject)" }
                Move-Item -LiteralPath $tmp -Destination $dest -Force -ErrorAction Stop
                Write-Log "$(T 'Скачано, подпись Microsoft действительна:' 'Downloaded, Microsoft signature is valid:') $dest ($([math]::Round((Get-Item -LiteralPath $dest).Length/1MB,1)) MB)" -Level OK
            } catch {
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
                Write-Log "$(T 'Не удалось скачать:' 'Download failed:') $($_.Exception.Message)" -Level Error; return
            }
        }
        Write-Log 'Registry bypass TPM/CPU...' -Level Step
        try { $mp = 'HKLM:\SYSTEM\Setup\MoSetup'; if (-not (Test-Path $mp)) { New-Item -Path $mp -Force -ErrorAction Stop | Out-Null }; Set-ItemProperty -Path $mp -Name 'AllowUpgradesWithUnsupportedTPMOrCPU' -Value 1 -Type DWord -Force -ErrorAction Stop; Write-Log 'AllowUpgradesWithUnsupportedTPMOrCPU = 1' -Level OK }
        catch { Write-Log "Registry bypass failed: $($_.Exception.Message)" -Level Error; return }
        try { Start-Process -FilePath $dest -ArgumentList '/quietinstall' -ErrorAction Stop; Write-Log (T 'Installation Assistant запущен. 30-90 минут, несколько перезагрузок.' 'Installation Assistant started. 30-90 minutes, several restarts.') -Level OK; Write-Log (T 'Не выключайте ПК до завершения.' 'Do not turn off the PC until it finishes.') -Level Warn }
        catch { Write-Log "$(T 'Не удалось запустить:' 'Could not start:') $($_.Exception.Message)" -Level Error }
    }
}
$script:Actions.ResetTokens = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgResetTokens'),(S 'Confirm'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    $backupRoot = Join-Path $env:SystemRoot 'Temp\ActivationHelperBackup'
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $backupDir = Join-Path $backupRoot ("store_2.0_$stamp")
    $resetName = "tokens.dat.reset.$stamp"
    Invoke-Action -Title (S 'LogResetTokens') -CopyCmds @('net stop sppsvc',"robocopy `"$SppStoreDir`" `"$backupDir`" /E", "ren `"$TokensDat`" `"$resetName`"",'net start sppsvc','slmgr /ato','slmgr /xpr') -ExecuteBlock {
        try { Write-Log (S 'LogStoppingSppsvc') -Level Step; Stop-Service -Name sppsvc -Force -ErrorAction Stop; Write-Log (S 'LogSppsvcStopped') -Level OK } catch { Write-Log "$(S 'LogSppsvcStopFail') $($_.Exception.Message)" -Level Error; return }
        try {
            if (-not (Test-Path -LiteralPath $backupRoot)) { New-Item -Path $backupRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null }
            Copy-Item -LiteralPath $SppStoreDir -Destination $backupDir -Recurse -Force -ErrorAction Stop
            Write-Log "$(S 'LogBackupCreated') $backupDir" -Level OK
        } catch {
            Write-Log "$(S 'LogBackupFolderFail') $($_.Exception.Message)" -Level Error
            Start-Service -Name sppsvc -ErrorAction SilentlyContinue
            return
        }
        if (Test-Path -LiteralPath $TokensDat) {
            $bak = Join-Path $SppStoreDir $resetName
            try { Move-Item -LiteralPath $TokensDat -Destination $bak -Force -ErrorAction Stop; Write-Log "$(S 'LogBackupCreated') $bak" -Level OK }
            catch { Write-Log "$(S 'LogMoveFail') $($_.Exception.Message)" -Level Error; Start-Service -Name sppsvc -ErrorAction SilentlyContinue; return }
        }
        else { Write-Log (S 'LogTokensNotFound') -Level Warn }
        try { Write-Log (S 'LogStartingSppsvc') -Level Step; Start-Service -Name sppsvc -ErrorAction Stop; Write-Log (S 'LogSppsvcStarted') -Level OK } catch { Write-Log "$(S 'LogSppsvcStartFail') $($_.Exception.Message)" -Level Error; return }
        Start-Sleep -Seconds 1; [void](Invoke-SlmgrStep @('/ato')); [void](Invoke-SlmgrStep @('/xpr')); Show-ActivationResult -ShowMessageBox
    }
}
$script:Actions.GetDti = { Invoke-Action -Title (S 'LogGetDti') -CopyCmds @('slmgr /dti') -ExecuteBlock { [void](Invoke-SlmgrStep @('/dti')) } }
$script:Actions.OpenActivationPortal = {
    $url = 'https://visualsupport.microsoft.com/'
    Invoke-Action -Title (S 'LogOpenActivationPortal') -CopyCmds @("start $url") -ExecuteBlock {
        try {
            Start-Process $url -ErrorAction Stop
            Write-Log "$(S 'LogPortalOpened') $url" -Level OK
            Write-Log (S 'LogActivationPortalHelp') -Level Warn
        } catch {
            Write-Log "$(S 'LogPortalFailed') $($_.Exception.Message)" -Level Error
            Write-Log "URL: $url" -NoTimestamp
        }
    }
}
$script:Actions.ApplyCid = {
    $script:_cid = Show-InputDialog -Title (S 'DlgCidTitle') -Prompt (S 'DlgCidPrompt') -Pattern '^[\d\-]+$' -ValidationMessage (S 'DlgCidInvalid')
    if (-not $script:_cid) { Write-Log (S 'Cancelled') -Level Warn; return }
    if (($script:_cid -replace '\D','').Length -lt 48) { Write-Log (S 'DlgCidShort') -Level Error; return }
    Invoke-Action -Title (S 'LogApplyCid') -CopyCmds @("slmgr /atp $script:_cid",'slmgr /ato','slmgr /xpr') -ExecuteBlock {
        if (-not (Invoke-SlmgrStep @('/atp', $script:_cid))) { Show-ActivationResult -ShowMessageBox; return }
        if (-not (Invoke-SlmgrStep @('/ato')))       { Show-ActivationResult -ShowMessageBox; return }
        [void](Invoke-SlmgrStep @('/xpr')); Show-ActivationResult -ShowMessageBox }
}
$script:Actions.Rearm = {
    $n = Get-RearmCount
    if ($n -eq 0) {
        Write-Log (T 'Rearm недоступен — счётчик исчерпан (0/3).' 'Rearm unavailable — counter exhausted (0/3).') -Level Error
        [void][System.Windows.Forms.MessageBox]::Show($form,
            (T "Rearm недоступен.`n`nСчётчик исчерпан (0 из 3 попыток осталось)." "Rearm unavailable.`n`nCounter exhausted (0 of 3 attempts left)."),
            'Rearm', [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error)
        return
    }
    $remaining = if ($n -lt 0) { T 'неизвестно' 'unknown' } else { T "$n из 3" "$n of 3" }
    $r = [System.Windows.Forms.MessageBox]::Show($form,
        (T "Осталось попыток rearm: $remaining`n`nПосле нажатия «Да» будет выполнен slmgr /rearm.`nПосле этого потребуется перезагрузка.`n`nПродолжить?" "Rearm attempts left: $remaining`n`nAfter you click Yes, slmgr /rearm will run.`nA restart will be required afterwards.`n`nContinue?"),
        'Rearm', [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne [System.Windows.Forms.DialogResult]::Yes) {
        Write-Log (T 'Rearm отменён пользователем.' 'Rearm cancelled by the user.') -Level Warn
        return
    }
    Invoke-Action -Title (T 'Rearm (сброс grace-периода)' 'Rearm (reset grace period)') -CopyCmds @('slmgr /rearm') -ExecuteBlock {
        Write-Log (T 'Выполняю slmgr /rearm...' 'Running slmgr /rearm...') -Level Step
        $res = Invoke-Slmgr -Arguments @('/rearm')
        if ($res.Output) {
            foreach ($line in ($res.Output -split "`r?`n")) {
                if ($line.Trim()) { Write-Log "  $line" -NoTimestamp }
            }
        } else { Write-Log '  (no output)' -Level Muted -NoTimestamp }
        if ($res.ExitCode -and $res.ExitCode -ne 0) {
            $lines = @(Get-SlmgrErrorDescription -Code $res.ExitCode)
            Write-Log "[X] $($lines[0])" -Level Error
            for ($i = 1; $i -lt $lines.Count; $i++) { Write-Log "    $($lines[$i])" -Level Error -NoTimestamp }
        } else {
            Write-Log (T 'Rearm выполнен. Перезагрузите систему.' 'Rearm done. Restart the system.') -Level OK
            # Обновляем счётчик на кнопках
            Update-RearmBtnText
        }
    }
}
$script:Actions.SysprepGui = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgSysprepGui'),(S 'Confirm'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title (S 'LogSysprepGui') -CopyCmds @("`"$SysprepExe`"") -ExecuteBlock { Write-Log "$(S 'LogRunning') $SysprepExe ..." -Level Step; Start-Process -FilePath $SysprepExe; Write-Log (S 'LogSysprepRunning') -Level OK }
}
$script:Actions.SysprepGen = {
    $r = [System.Windows.Forms.MessageBox]::Show($form,(S 'DlgSysprepGen'),(S 'DlgSysprepGenTitle'),[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning,[System.Windows.Forms.MessageBoxDefaultButton]::Button2)
    if ($r -ne 'Yes') { Write-Log (S 'Cancelled') -Level Warn; return }
    $c = Show-InputDialog -Title (S 'DlgSysprepFinalTitle') -Prompt (S 'DlgSysprepFinal') -Pattern '^YES$' -ValidationMessage (S 'DlgSysprepFinalInvalid') -Uppercase
    if (-not $c) { Write-Log (S 'Cancelled') -Level Warn; return }
    Invoke-Action -Title (S 'LogSysprepGen') -CopyCmds @("`"$SysprepExe`" /generalize /oobe /shutdown") -ExecuteBlock { Write-Log "$(S 'LogRunning') $SysprepExe /generalize /oobe /shutdown ..." -Level Step; Start-Process -FilePath $SysprepExe -ArgumentList '/generalize','/oobe','/shutdown'; Write-Log (S 'LogSysprepShutdown') -Level OK }
}

# ---------- Сетевые диски: Share-Drive.cmd / Connect-Drive.cmd (лежат в папке Helper) ----------
$script:HelperDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

function Find-PortableTool {
    param([Parameter(Mandatory)][string]$RelativePath)
    $ownRoot = $null
    if ($script:HelperDir) {
        $ownRoot = [IO.Path]::GetPathRoot($script:HelperDir)
        $path = Join-Path $ownRoot $RelativePath
        if (Test-Path -LiteralPath $path -PathType Leaf -ErrorAction SilentlyContinue) { return $path }
    }
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -ne 'CDRom' -and $drive.IsReady -and $drive.RootDirectory.FullName -ne $ownRoot) {
            $path = Join-Path $drive.RootDirectory.FullName $RelativePath
            if (Test-Path -LiteralPath $path -PathType Leaf -ErrorAction SilentlyContinue) { return $path }
        }
    }
    return $null
}

function Start-UnelevatedProcess {
    param([Parameter(Mandatory)][string]$FilePath, [string]$Arguments = '')
    # Obtain the desktop's application, not a Shell.Application created in our elevated process.
    # Explorer executes with its own interactive token and accepts arguments separately.
    # https://devblogs.microsoft.com/oldnewthing/20131118-00/?p=2643
    $shell = $null; $windows = $null; $desktop = $null; $document = $null; $application = $null
    try {
        $shell = New-Object -ComObject Shell.Application -ErrorAction Stop
        $windows = $shell.Windows()
        $desktopHwnd = 0
        $desktop = $windows.FindWindowSW(0, 0, 8, [ref]$desktopHwnd, 1) # SWC_DESKTOP, SWFO_NEEDDISPATCH
        if (-not $desktop) { throw (S 'ErrDesktopShell') }
        $document = $desktop.Document
        $application = $document.Application
        [void]$application.ShellExecute($FilePath, $Arguments, (Split-Path -Parent $FilePath), 'open', 1)
    } finally {
        foreach ($com in @($application, $document, $desktop, $windows, $shell)) {
            if ($null -ne $com -and [Runtime.InteropServices.Marshal]::IsComObject($com)) {
                [void][Runtime.InteropServices.Marshal]::ReleaseComObject($com)
            }
        }
    }
}

function Test-AgentDiskGuard {
    # Права администратора — только агенту со сторожем дисков: 30.12.2026 агент без него отформатировал диск, с которого работал
    param([Parameter(Mandatory)][string]$AgentCmd)
    $dir = Split-Path -Parent $AgentCmd
    foreach ($name in @('disk-guard.ps1', 'disk-op.ps1', 'lib\DiskGuard.ps1')) {
        if (-not (Test-Path -LiteralPath (Join-Path $dir $name) -PathType Leaf)) { return $false }
    }
    $launcher = Join-Path $dir $(if ((Split-Path -Leaf $AgentCmd) -eq 'Start-Codex.cmd') { 'start-codex.ps1' } else { 'start-windows.ps1' })
    return ((Test-Path -LiteralPath $launcher -PathType Leaf) -and [IO.File]::ReadAllText($launcher).Contains('Assert-DiskGuardWorks $PSScriptRoot'))
}

function Start-ElevatedTool {
    param([Parameter(Mandatory)][string]$FilePath, [string]$Arguments = '')
    # Helper работает от администратора, дочерний процесс наследует его права.
    # Handy тоже нужен повышенным: иначе Windows (UIPI) не даст ему печатать в окно агента.
    $start = @{ FilePath = $FilePath; WorkingDirectory = (Split-Path -Parent $FilePath); ErrorAction = 'Stop' }
    if ($Arguments) { $start.ArgumentList = $Arguments }
    Start-Process @start
}

function Stop-ForeignHandy {
    # Handy держит один экземпляр: уже запущенный с обычными правами не печатает в окно администратора,
    # а новый запуск лишь передаст ему управление. Закрываем его и возвращаем путь для повторного запуска.
    # Экземпляр, поднятый этим Helper, не трогаем ($null).
    $running = @(Get-Process -Name handy -ErrorAction SilentlyContinue)
    if ($running.Count -eq 0 -or ($script:HandyStarted -and -not $script:HandyStarted.HasExited)) { return $null }
    $path = $running | ForEach-Object { $_.Path } | Where-Object { $_ } | Select-Object -First 1
    $running | Stop-Process -Force -ErrorAction SilentlyContinue
    $running | Wait-Process -Timeout 5 -ErrorAction SilentlyContinue
    Write-ToolLaunchLog "Handy: closed running copy '$path' to restart it as administrator"
    return $path
}

function Start-ElevatedHandy {
    param([Parameter(Mandatory)][string]$FilePath)
    $process = Start-Process -FilePath $FilePath -WorkingDirectory (Split-Path -Parent $FilePath) -PassThru -ErrorAction Stop
    if (-not $script:HandyStarted -or $script:HandyStarted.HasExited) { $script:HandyStarted = $process }
}

function Confirm-AgentCloudConsent {
    return ([System.Windows.Forms.MessageBox]::Show($form, (S 'DlgAgentCloudConsent'), (S 'Confirm'),
        [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2) -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Write-ToolLaunchLog {
    param([string]$Message)
    try {
        $dir = if ($script:HelperDir) { $script:HelperDir } else { $env:TEMP }
        $line = '{0} [{1}\{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $env:USERNAME, $Message
        [IO.File]::AppendAllText((Join-Path $dir 'tools-launch.log'), $line + [Environment]::NewLine, (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

function Start-PortableTechnicianTool {
    param([ValidateSet('Agent','Gpt','Handy')][string]$Tool)
    $relativePath = switch ($Tool) { 'Agent' { 'BOX\1PROBLEMS\Claude activation-helper\AI-Agent\Start-Windows.cmd' } 'Gpt' { 'BOX\1PROBLEMS\Claude activation-helper\AI-Agent\Start-Codex.cmd' } default { 'PortableApps\PortableApps\Handy\handy.exe' } }
    $title = switch ($Tool) { 'Agent' { 'Claude' } 'Gpt' { 'GPT' } default { S 'BtnHandy' } }
    $isAgent = $Tool -in @('Agent','Gpt')
    try {
        $path = $null
        if ($isAgent) {
            $localName = if ($Tool -eq 'Gpt') { 'Start-Codex.cmd' } else { 'Start-Windows.cmd' }
            $localAgent = if ($script:HelperDir) { Join-Path $script:HelperDir ('AI-Agent\' + $localName) } else { $null }
            if ($localAgent -and (Test-Path -LiteralPath $localAgent -PathType Leaf)) { $path = $localAgent }
        }
        if (-not $path) { $path = Find-PortableTool $relativePath }
        if (-not $path) {
            $message = (S 'DlgPortableToolMissing') -f $relativePath
            Write-ToolLaunchLog "${Tool}: not found ($relativePath)"
        } else {
            if ($isAgent -and -not (Confirm-AgentCloudConsent)) { return }
            $elevated = $isAgent -and (Test-AgentDiskGuard $path)
            $arguments = if ($elevated) { '-CloudConsent -AllowAdmin' } elseif ($isAgent) { '-CloudConsent' } else { '' }
            if ($isAgent -and -not $elevated) { Write-Log (S 'LogAgentNoGuard') -Level Warn }
            Write-ToolLaunchLog "${Tool}: starting '$path' args='$arguments' elevated=$($elevated -or -not $isAgent)"
            if ($isAgent) {
                if ($elevated) { Start-ElevatedTool -FilePath $path -Arguments $arguments }
                else { Start-UnelevatedProcess -FilePath $path -Arguments $arguments }
                # Сбой Handy не должен мешать агенту
                try { $handyPath = Stop-ForeignHandy; if ($handyPath) { Start-ElevatedHandy -FilePath $handyPath } }
                catch { Write-ToolLaunchLog "Handy: restart ERROR $($_.Exception.Message)" }
            } else {
                [void](Stop-ForeignHandy)
                Start-ElevatedHandy -FilePath $path
            }
            Write-ToolLaunchLog "${Tool}: Start-Process returned without error"
            $script:ToolCheckName = switch ($Tool) { 'Handy' { 'handy' } 'Gpt' { 'codex' } default { 'claude' } }
            $script:ToolCheckTool = $Tool
            $checkTimer = New-Object System.Windows.Forms.Timer
            $checkTimer.Interval = 7000
            $checkTimer.Add_Tick({ $this.Stop(); $this.Dispose(); $alive = @(Get-Process -Name $script:ToolCheckName -ErrorAction SilentlyContinue).Count; Write-ToolLaunchLog "$($script:ToolCheckTool): after 7 s process '$($script:ToolCheckName)' running=$($alive -gt 0) (count $alive)" })
            $checkTimer.Start()
            Write-Log "$(S 'LogRunning') $path $arguments" -Level Step
            return
        }
    } catch {
        $message = (S 'DlgPortableToolFailed') -f $title, $_.Exception.Message
        Write-ToolLaunchLog "${Tool}: ERROR $($_.Exception.Message)"
    }
    Write-Log $message -Level Error
    [void][System.Windows.Forms.MessageBox]::Show($form, $message, $title,
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
}

$script:Actions.TechnicianAgent = { Start-PortableTechnicianTool -Tool Agent }
$script:Actions.TechnicianGpt = { Start-PortableTechnicianTool -Tool Gpt }
$script:Actions.Handy = { Start-PortableTechnicianTool -Tool Handy }

function Get-HelperScriptPath {
    # Возвращает полный путь к скрипту в папке Helper или $null (с сообщением), если файла нет
    param([Parameter(Mandatory)][string]$FileName)
    $path = Join-Path $script:HelperDir $FileName
    if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    $msg = (S 'DlgScriptNotFound') -f $path, $FileName
    Write-Log ($msg -replace "`n+", ' ') -Level Error
    [void][System.Windows.Forms.MessageBox]::Show($form, $msg, 'Error',
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
    return $null
}

$script:Actions.ShareDrive = {
    $script:_shareDrivePath = Get-HelperScriptPath -FileName 'Share-Drive.cmd'
    if (-not $script:_shareDrivePath) { return }
    Invoke-Action -Title (S 'LogShareDrive') -CopyCmds @("`"$script:_shareDrivePath`"") -ExecuteBlock {
        # Нужны права администратора — Helper уже запущен от администратора, окно консоли их наследует
        Write-Log "$(S 'LogRunning') $script:_shareDrivePath" -Level Step
        Start-Process -FilePath $env:ComSpec -ArgumentList "/c `"`"$script:_shareDrivePath`"`"" -WorkingDirectory $script:HelperDir
        Write-Log (S 'LogScriptStarted') -Level OK
    }
}
$script:Actions.ExpandDisk = {
    $script:_expandDiskPath = Get-HelperScriptPath -FileName 'Expand-SystemDisk.ps1'
    if (-not $script:_expandDiskPath) { return }
    Invoke-Action -Title (S 'LogExpandDisk') -CopyCmds @("powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$script:_expandDiskPath`" -Apply -Pause -Lang $script:Lang") -ExecuteBlock {
        # Без -Confirmed: скрипт сам показывает план и спрашивает подтверждение
        Start-ExpandDiskScript -Path $script:_expandDiskPath
    }
}
$script:Actions.ConnectDrive = {
    $script:_connectDrivePath = Get-HelperScriptPath -FileName 'Connect-Drive.cmd'
    if (-not $script:_connectDrivePath) { return }
    Invoke-Action -Title (S 'LogConnectDrive') -CopyCmds @("`"$script:_connectDrivePath`"") -ExecuteBlock {
        # Запуск через explorer.exe — без прав администратора, иначе подключённый диск не виден в Проводнике
        Write-Log "$(S 'LogRunning') $script:_connectDrivePath" -Level Step
        Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList "`"$script:_connectDrivePath`""
        Write-Log (S 'LogScriptStarted') -Level OK
    }
}
$script:Actions.ShareInfo = {
    # Папка Helper — туда Share-Drive.cmd сохраняет Подключение_*.txt; выделяем самый свежий файл, если он есть
    $latest = Get-ChildItem -LiteralPath $script:HelperDir -Filter 'Подключение_*.txt' -File -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $script:_shareInfoFile = if ($latest) { $latest.FullName } else { $null }
    Invoke-Action -Title (S 'BtnShareInfo') -CopyCmds @("explorer.exe `"$script:HelperDir`"") -ExecuteBlock {
        $explorer = Join-Path $env:WINDIR 'explorer.exe'
        if ($script:_shareInfoFile) {
            Write-Log "$(S 'LogShareInfo') $script:_shareInfoFile" -Level Step
            Start-Process -FilePath $explorer -ArgumentList "/select,`"$script:_shareInfoFile`""
        } else {
            Write-Log "$(S 'LogShareInfo') $script:HelperDir" -Level Step
            Start-Process -FilePath $explorer -ArgumentList "`"$script:HelperDir`""
        }
    }
}
function Start-MasLauncher {
    # -Local: the same pinned MAS_AIO.cmd shipped next to Helper (no download); the SHA256 check is the same.
    param([switch]$Local)
    $localMas = ''
    if ($Local) {
        $localMas = Join-Path $script:HelperDir 'MAS_AIO.cmd'
        if (-not (Test-Path -LiteralPath $localMas -PathType Leaf)) {
            $missingMsg = (S 'DlgMasLocalMissing') -f $localMas
            Write-Log $missingMsg -Level Error
            [void][System.Windows.Forms.MessageBox]::Show($form, $missingMsg, (S 'DlgMasLocalTitle'),
                [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
            return
        }
        Write-Log "MAS: local file = $localMas" -Level Step
    }
    # Pin the reviewed upstream revision: only its process-list routine is changed.
    # Never patch an unverified/new release or launch the original as a fallback.
    $masLauncher = @'
& {
    $ru = __MAS_RU__
    $localMas = '__MAS_LOCAL__'
    $masFile = $null
    try {
        if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
            throw 'MAS requires FullLanguage; the current language policy was not changed.'
        }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $uri = 'https://raw.githubusercontent.com/massgravel/Microsoft-Activation-Scripts/6cfd6f455ffb4983ce567231d800f08c44c39f00/MAS/All-In-One-Version-KL/MAS_AIO.cmd'
        if ($localMas) { $response = [IO.File]::ReadAllText($localMas, [Text.Encoding]::ASCII) }
        else { $response = Invoke-RestMethod -Uri $uri -ErrorAction Stop }
        if ($response -isnot [string]) { throw 'MAS download did not return text.' }
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($response))).Replace('-', '') }
        finally { $sha.Dispose() }
        if ($hash -ne 'FDB7D70AE8A9577C5C6B0B2947ED93E664AC4E2C7A58BBF3DB9ABE9D2F6B9F01') {
            throw "MAS SHA256 mismatch: $hash. Launch aborted."
        }
        $pattern = '(?ms)^:oh_checkapps\r?\n.*?^exit /b\r?$'
        if ([regex]::Matches($response, $pattern).Count -ne 1) { throw 'MAS process-check routine was not uniquely identified.' }
        $replacement = @"
:oh_checkapps
set checkapps=
set checknames=
set "oh_apps=Access_msaccess.exe Excel_excel.exe Groove_groove.exe Lync_lync.exe OneNote_onenote.exe Outlook_outlook.exe PowerPoint_powerpnt.exe Project_winproj.exe Publisher_mspub.exe Visio_visio.exe Word_winword.exe Lime_lime.exe"
for %%# in (%oh_apps%) do (
for /f "tokens=1 delims=_" %%A in ("%%#") do set "oh_seen_%%A="
)
for /f "tokens=1 delims=," %%i in ('tasklist /FO CSV /NH 2^>nul') do (
for %%# in (%oh_apps%) do (
for /f "tokens=1-2 delims=_" %%A in ("%%#") do (
if /i "%%~i"=="%%B" set "oh_seen_%%A=1"
)
)
)
for %%# in (%oh_apps%) do (
for /f "tokens=1 delims=_" %%A in ("%%#") do (
if defined oh_seen_%%A (
if defined checknames (set "checknames=!checknames! %%A") else (set "checknames=%%A")
)
set "oh_seen_%%A="
)
)
set "oh_apps="
exit /b
"@
        $patched = [regex]::Replace($response, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{param($match) $replacement})
        $patched = $patched.Replace("`r`n", "`n").Replace("`n", "`r`n")
        $tempDir = if ([bool]([Security.Principal.WindowsIdentity]::GetCurrent().Groups -match 'S-1-5-32-544')) { Join-Path $env:SystemRoot 'Temp' } else { [IO.Path]::GetTempPath() }
        $masFile = Join-Path $tempDir ('MAS_Helper_' + [guid]::NewGuid().ToString('N') + '.cmd')
        # CreateNew prevents accidental overwrite. MAS uses an ASCII batch file.
        $stream = [IO.File]::Open($masFile, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        try {
            $bytes = [Text.Encoding]::ASCII.GetBytes($patched)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally { $stream.Dispose() }
        Write-Host $(if ($ru) { 'MAS: Проверена закреплённая версия 3.14; исправлена проверка списка процессов Ohook.' } else { 'MAS: Pinned version 3.14 verified; Ohook process-list check corrected.' })
        # Keep an interactive, elevated CMD. No activation/unattended switches.
        $env:ComSpec = Join-Path $env:SystemRoot 'System32\cmd.exe'
        Start-Process -FilePath $env:ComSpec -ArgumentList ('/c ""{0}" -el"' -f $masFile) -Wait -Verb RunAs -ErrorAction Stop
    } catch {
        Write-Host ($(if ($ru) { 'MAS: Ошибка: ' } else { 'MAS: Error: ' }) + $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host $(if ($ru) { 'Нажмите Enter, чтобы закрыть окно' } else { 'Press Enter to close this window' }))
    } finally {
        # Upstream can relaunch CMD/conhost and return before the menu exits.
        # Keep this unique file for those processes; do not delete a file still in use.
        if ($masFile) { Write-Host ($(if ($ru) { 'MAS: Временный CMD-файл: ' } else { 'MAS: Temporary CMD file: ' }) + $masFile) }
    }
}
'@
    $masLauncher = $masLauncher.Replace('__MAS_RU__', $(if ($script:Lang -eq 'RU') { '$true' } else { '$false' }))
    $masLauncher = $masLauncher.Replace('__MAS_LOCAL__', $localMas.Replace("'", "''"))
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($masLauncher))
    $arguments = '-NoProfile -ExecutionPolicy Bypass -EncodedCommand ' + $encoded
    $masCommand = "& (Join-Path `$env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') $arguments"
    Invoke-Action -Title $(if ($Local) { S 'DlgMasLocalTitle' } else { S 'BtnMas' }) -CopyCmds @($masCommand) -ExecuteBlock {
        # Use the same architecture-aware path policy as the rest of Helper.
        # Sysnative is required when a 32-bit host launches native PowerShell on x64 Windows.
        $psExe = Join-Path $System32Exe 'WindowsPowerShell\v1.0\powershell.exe'
        Write-Log "MAS: PowerShell path = $psExe" -Level Step
        Write-Log "MAS: PSHost=$($PSVersionTable.PSVersion); Is64BitOS=$([Environment]::Is64BitOperatingSystem); Is64BitProcess=$([Environment]::Is64BitProcess); Admin=$(Test-Admin)" -Level Muted
        try {
            if (-not (Test-Path -LiteralPath $psExe -PathType Leaf)) {
                throw [System.IO.FileNotFoundException]::new('Windows PowerShell executable was not found.', $psExe)
            }
            Start-Process -FilePath $psExe -ArgumentList $arguments -ErrorAction Stop
            Write-Log $(if ($script:Lang -eq 'RU') { 'MAS: Процесс PowerShell запущен; проверка загрузки и исправление выполняются в его окне. Результат MAS ещё не подтверждён.' } else { 'MAS: PowerShell process started; download verification and the fix run in its window. MAS result is not yet verified.' }) -Level Step
        }
        catch {
            $err = $_
            Write-Log "$(S 'LogException') $($err.Exception.Message)" -Level Error
            Write-Log "MAS: Exception=$($err.Exception.GetType().FullName); HResult=0x$('{0:X8}' -f ($err.Exception.HResult -band 0xffffffff))" -Level Error
            if ($err.Exception -is [System.ComponentModel.Win32Exception]) {
                Write-Log "MAS: NativeErrorCode=$($err.Exception.NativeErrorCode)" -Level Error
            }
            if ($err.Exception.InnerException) {
                Write-Log "MAS: InnerException=$($err.Exception.InnerException.Message)" -Level Error
            }
            Write-Log "MAS: Command was not started. Check application-control / security logs; no protection was disabled." -Level Warn
            try {
                Set-Clipboard -Value $masCommand -ErrorAction Stop
                Write-Log 'MAS: Manual command copied to clipboard.' -Level Warn
            } catch {
                Write-Log "MAS: Could not copy manual command: $($_.Exception.Message)" -Level Warn
            }
        }
    }
}
$script:Actions.Mas = { Start-MasLauncher }
$script:Actions.MasLocal = { Start-MasLauncher -Local }

# ==========================================================================
# Скриншот
# ==========================================================================
$script:screenshotBusy = $false

# ==========================================================================
# v7.97: окно «Клиент» — перенос данных клиента и очистка временных файлов
# ==========================================================================

# Здоровье дисков (SMART): логика для «Диагностика → Здоровье дисков»
function Get-DiskHealthInfo {
    $pDisks = @()
    try { $pDisks = @(Get-PhysicalDisk -ErrorAction Stop | Sort-Object { [int]$_.DeviceId }) } catch { $pDisks = @() }
    $predict = @()
    try { $predict = @(Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictStatus -ErrorAction Stop) } catch { $predict = @() }
    $drives = @()
    try { $drives = @(Get-CimInstance Win32_DiskDrive -ErrorAction Stop) } catch { $drives = @() }

    $result = New-Object System.Collections.ArrayList
    foreach ($pd in $pDisks) {
        $rc = $null
        try { $rc = $pd | Get-StorageReliabilityCounter -ErrorAction Stop } catch { $rc = $null }

        $predicted = $null
        $dd = $drives | Where-Object { [string]$_.Index -eq [string]$pd.DeviceId } | Select-Object -First 1
        if ($dd -and $predict.Count -gt 0) {
            $pnp = ([string]$dd.PNPDeviceID).ToUpper()
            $pr = $predict | Where-Object { ([string]$_.InstanceName).ToUpper().StartsWith($pnp) } | Select-Object -First 1
            if ($pr) { $predicted = [bool]$pr.PredictFailure }
        }

        $bus = [string]$pd.BusType
        $media = [string]$pd.MediaType
        $type = if ($bus -eq 'NVMe') { 'NVMe SSD' } elseif ($media -eq 'SSD') { 'SSD' } elseif ($media -eq 'HDD') { 'HDD' } else { '' }
        $health = [string]$pd.HealthStatus

        $wear = $null; $temp = $null; $hours = $null; $cycles = $null; $rErr = $null; $wErr = $null
        if ($rc) {
            if ($null -ne $rc.Wear -and $type -ne 'HDD') { $wear = [int]$rc.Wear }
            if ($null -ne $rc.Temperature -and [int]$rc.Temperature -gt 0) { $temp = [int]$rc.Temperature }
            if ($null -ne $rc.PowerOnHours) { $hours = [long]$rc.PowerOnHours }
            if ($null -ne $rc.StartStopCycleCount) { $cycles = [long]$rc.StartStopCycleCount }
            if ($null -ne $rc.ReadErrorsUncorrected) { $rErr = [long]$rc.ReadErrorsUncorrected }
            if ($null -ne $rc.WriteErrorsUncorrected) { $wErr = [long]$rc.WriteErrorsUncorrected }
        }
        $haveCounters = ($null -ne $wear) -or ($null -ne $temp) -or ($null -ne $hours) -or ($null -ne $rErr) -or ($null -ne $wErr)

        $level = 0
        $reasons = New-Object System.Collections.ArrayList
        if ($predicted -eq $true) { $level = 2; [void]$reasons.Add([string](S 'SmartReasonPredict')) }
        if ($health -eq 'Unhealthy') { $level = 2; [void]$reasons.Add([string](S 'SmartReasonHealth')) }
        elseif ($health -eq 'Warning') { if ($level -lt 1) { $level = 1 }; [void]$reasons.Add([string](S 'SmartReasonWarnH')) }
        if ($null -ne $wear -and $wear -ge 80) {
            if ($level -lt 1) { $level = 1 }
            [void]$reasons.Add(([string](S 'SmartReasonWear')).Replace('{0}', [string]$wear))
        }
        $errSum = 0
        if ($null -ne $rErr) { $errSum += $rErr }
        if ($null -ne $wErr) { $errSum += $wErr }
        if ($errSum -gt 0) {
            if ($level -lt 1) { $level = 1 }
            [void]$reasons.Add(([string](S 'SmartReasonErr')).Replace('{0}', [string]$errSum))
        }
        if ($null -ne $temp -and $temp -gt 70) {
            if ($level -lt 1) { $level = 1 }
            [void]$reasons.Add(([string](S 'SmartReasonTemp')).Replace('{0}', [string]$temp))
        }
        # Нет ни статуса Windows (Unknown/пусто), ни ответа SMART о прогнозе, ни счётчиков — это не «норма»
        if ($level -eq 0 -and $health -ne 'Healthy' -and $null -eq $predicted -and -not $haveCounters) { $level = -1 }

        [void]$result.Add([pscustomobject]@{
            Id = $pd.DeviceId; Model = [string]$pd.FriendlyName; Type = $type; Size = $pd.Size; Bus = $bus
            Health = $health; Predicted = $predicted; Wear = $wear; Temp = $temp; Hours = $hours; Cycles = $cycles
            ReadErr = $rErr; WriteErr = $wErr; HaveCounters = $haveCounters; Level = $level; Reasons = @($reasons)
        })
    }
    return ,$result
}

function Get-DiskVerdictText {
    param($Disk)
    $v = switch ($Disk.Level) { 2 { [string](S 'SmartVerdictBad') } 1 { [string](S 'SmartVerdictWarn') } -1 { [string](S 'SmartVerdictUnknown') } default { [string](S 'SmartVerdictOk') } }
    if ($Disk.Reasons.Count -gt 0) { $v += ': ' + ($Disk.Reasons -join '; ') }
    return $v
}

function Get-FolderSizeBytes {
    param([string[]]$Paths)
    $sum = [long]0
    foreach ($p in $Paths) {
        if (-not $p -or -not (Test-Path -LiteralPath $p)) { continue }
        try {
            $m = Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
            if ($m.Sum) { $sum += [long]$m.Sum }
        } catch { }
    }
    return $sum
}

function Format-SizeText {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N0} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

# Профили пользователей на этом ПК (только настоящие — с NTUSER.DAT)
function Get-UserProfileList {
    $skip = @('Public', 'Default', 'Default User', 'All Users', 'defaultuser0', 'WDAGUtilityAccount')
    $root = Join-Path $env:SystemDrive 'Users'
    return @(Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
        ($skip -notcontains $_.Name) -and (Test-Path -LiteralPath (Join-Path $_.FullName 'NTUSER.DAT'))
    } | Sort-Object Name)
}

# Что переносим: имя папки в архиве -> путь внутри профиля
function Get-ClientDataMap {
    return @(
        [pscustomobject]@{ Key = 'Desktop';   Name = 'Desktop';           Rel = 'Desktop';   Known = $true }
        [pscustomobject]@{ Key = 'Documents'; Name = 'Documents';         Rel = 'Documents'; Known = $true }
        [pscustomobject]@{ Key = 'Downloads'; Name = 'Downloads';         Rel = 'Downloads'; Known = $true }
        [pscustomobject]@{ Key = 'Pictures';  Name = 'Pictures';          Rel = 'Pictures';  Known = $true }
        [pscustomobject]@{ Key = 'Videos';    Name = 'Videos';            Rel = 'Videos';    Known = $true }
        [pscustomobject]@{ Key = 'Music';     Name = 'Music';             Rel = 'Music';     Known = $true }
        [pscustomobject]@{ Key = 'Favorites'; Name = 'Favorites';         Rel = 'Favorites'; Known = $false }
        [pscustomobject]@{ Key = 'Browsers';  Name = 'Browsers\Chrome';   Rel = 'AppData\Local\Google\Chrome\User Data';  Known = $false }
        [pscustomobject]@{ Key = 'Browsers';  Name = 'Browsers\Edge';     Rel = 'AppData\Local\Microsoft\Edge\User Data'; Known = $false }
        [pscustomobject]@{ Key = 'Browsers';  Name = 'Browsers\Firefox';  Rel = 'AppData\Roaming\Mozilla\Firefox';        Known = $false }
    )
}

# Куда на самом деле указывают папки профиля (перенос «Загрузок» на D:, «Документов» в OneDrive и т.п.).
# Читаем User Shell Folders из реестра пользователя; если его реестр не загружен — временно загружаем NTUSER.DAT.
function Get-ProfileShellFolders {
    param([string]$ProfilePath)
    $names = @{
        Desktop = 'Desktop'; Documents = 'Personal'; Downloads = '{374DE290-123F-4565-9164-39C4925E467B}'
        Pictures = 'My Pictures'; Videos = 'My Video'; Music = 'My Music'; Favorites = 'Favorites'
    }
    $result = @{}
    $sub = 'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $hive = $null; $loadedByUs = $false
    # Пустой результат бывает и «папки не перенесены», и «реестр профиля не прочитан».
    # Во втором случае перенесённые папки (Документы на D: и т.п.) не попадут в копию — вызывающий код предупреждает
    $script:ProfileShellFoldersError = $null
    try {
        $up = Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { $_.LocalPath -eq $ProfilePath } | Select-Object -First 1
        if ($up -and (Test-Path "Registry::HKEY_USERS\$($up.SID)\$sub")) {
            $hive = "HKEY_USERS\$($up.SID)"
        } else {
            $ntuser = Join-Path $ProfilePath 'NTUSER.DAT'
            if (Test-Path -LiteralPath $ntuser) {
                $null = & (Join-Path $System32Exe 'reg.exe') load 'HKU\HelperProfileTmp' $ntuser 2>&1
                if ($LASTEXITCODE -eq 0) { $hive = 'HKEY_USERS\HelperProfileTmp'; $loadedByUs = $true }
                else { $script:ProfileShellFoldersError = "reg load NTUSER.DAT: exit code $LASTEXITCODE" }
            } else { $script:ProfileShellFoldersError = "NTUSER.DAT not found" }
        }
        if ($hive) {
            $key = Get-Item -LiteralPath "Registry::$hive\$sub" -ErrorAction Stop
            foreach ($k in $names.Keys) {
                # без раскрытия %USERPROFILE% — раскрываем сами, относительно ЭТОГО профиля
                $raw = $key.GetValue($names[$k], $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if (-not $raw) { continue }
                $path = ([string]$raw) -replace '(?i)%USERPROFILE%', $ProfilePath
                $path = [Environment]::ExpandEnvironmentVariables($path)
                $result[$k] = $path
            }
            $key.Close()
        }
    } catch { $script:ProfileShellFoldersError = $_.Exception.Message
    } finally {
        if ($loadedByUs) {
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            $null = & (Join-Path $System32Exe 'reg.exe') unload 'HKU\HelperProfileTmp' 2>&1
        }
    }
    return $result
}

# Источники папки в профиле: обычная, перенесённая (реестр) и в OneDrive
function Get-ProfileFolderSources {
    param([string]$ProfilePath, $Item, [hashtable]$ShellFolders = @{})
    $src = @()
    $main = Join-Path $ProfilePath $Item.Rel
    if (Test-Path -LiteralPath $main) { $src += $main }
    $redir = $ShellFolders[$Item.Key]
    if ($redir -and (Test-Path -LiteralPath $redir) -and -not ($src | Where-Object { $_ -ieq $redir })) { $src += $redir }
    if ($Item.Known) {
        foreach ($od in @(Get-ChildItem -LiteralPath $ProfilePath -Directory -Force -Filter 'OneDrive*' -ErrorAction SilentlyContinue)) {
            $p = Join-Path $od.FullName $Item.Rel
            if ((Test-Path -LiteralPath $p) -and -not ($src | Where-Object { $_ -ieq $p })) { $src += $p }
        }
    }
    return $src
}

# Путь совпадает с Parent или лежит внутри него (без учёта регистра, после нормализации)
function Test-HelperPathInside {
    param([string]$Path, [string]$Parent)
    try {
        $p = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') + '\'
        $q = [System.IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
        return $p.StartsWith($q, [System.StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

# Имя папки в резервной копии для второго и следующих источников одной папки:
# «Documents (OneDrive - Company)», «Documents (redirected)». Первый источник — просто «Documents».
function Get-ClientDataExtraName {
    param([string]$ProfilePath, $Item, [string]$Src, [string[]]$Used)
    $label = 'redirected'
    $rel = $Src.Substring(0, [Math]::Min($Src.Length, $ProfilePath.Length))
    if ($rel -ieq $ProfilePath) {
        $first = ($Src.Substring($ProfilePath.Length).TrimStart('\') -split '\\')[0]
        if ($first -like 'OneDrive*') { $label = $first }
    }
    $name = "$($Item.Name) ($label)"
    $n = 2
    while ($Used -contains $name) { $name = "$($Item.Name) ($label $n)"; $n++ }
    return $name
}

function Show-ClientDataDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgCdTitle'
    $dlg.Size = New-Object System.Drawing.Size(560, 560)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $y = 12
    $rbSave = New-Object System.Windows.Forms.RadioButton
    $rbSave.Text = S 'DlgCdModeSave'; $rbSave.Checked = $true
    $rbSave.Location = New-Object System.Drawing.Point(12, $y); $rbSave.Size = New-Object System.Drawing.Size(520, 22)
    $dlg.Controls.Add($rbSave); $y += 26
    $rbRestore = New-Object System.Windows.Forms.RadioButton
    $rbRestore.Text = S 'DlgCdModeRestore'
    $rbRestore.Location = New-Object System.Drawing.Point(12, $y); $rbRestore.Size = New-Object System.Drawing.Size(520, 22)
    $dlg.Controls.Add($rbRestore); $y += 34

    $lblProf = New-Object System.Windows.Forms.Label
    $lblProf.Text = S 'DlgCdProfile'
    $lblProf.Location = New-Object System.Drawing.Point(12, ($y + 3)); $lblProf.Size = New-Object System.Drawing.Size(170, 22)
    $dlg.Controls.Add($lblProf)
    $cbProf = New-Object System.Windows.Forms.ComboBox
    $cbProf.DropDownStyle = 'DropDownList'
    $cbProf.Location = New-Object System.Drawing.Point(186, $y); $cbProf.Size = New-Object System.Drawing.Size(346, 24)
    $profiles = Get-UserProfileList
    foreach ($p in $profiles) { [void]$cbProf.Items.Add($p.Name) }
    $cur = $profiles | Where-Object { $_.Name -eq $env:USERNAME } | Select-Object -First 1
    if ($cur) { $cbProf.SelectedItem = $cur.Name } elseif ($cbProf.Items.Count -gt 0) { $cbProf.SelectedIndex = 0 }
    $dlg.Controls.Add($cbProf); $y += 36

    $lblWhat = New-Object System.Windows.Forms.Label
    $lblWhat.Text = S 'DlgCdWhat'
    $lblWhat.Location = New-Object System.Drawing.Point(12, $y); $lblWhat.Size = New-Object System.Drawing.Size(520, 20)
    $dlg.Controls.Add($lblWhat); $y += 22

    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.CheckOnClick = $true
    $clb.Location = New-Object System.Drawing.Point(12, $y); $clb.Size = New-Object System.Drawing.Size(520, 156)
    $keys = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Videos', 'Music', 'Favorites', 'Browsers')
    foreach ($k in $keys) { [void]$clb.Items.Add((S ('DlgCdItem' + $k)), $true) }
    $dlg.Controls.Add($clb); $y += 164

    $note = New-Object System.Windows.Forms.Label
    $note.Text = S 'DlgCdNote'
    $note.ForeColor = [System.Drawing.Color]::FromArgb(200, 150, 50)
    $note.Location = New-Object System.Drawing.Point(12, $y); $note.Size = New-Object System.Drawing.Size(520, 64)
    $dlg.Controls.Add($note); $y += 70

    $btnStart = New-Object System.Windows.Forms.Button
    $btnStart.Text = S 'DlgCdStart'
    $btnStart.Location = New-Object System.Drawing.Point(12, $y); $btnStart.Size = New-Object System.Drawing.Size(520, 34)
    $btnStart.BackColor = [System.Drawing.Color]::FromArgb(40, 100, 60); $btnStart.ForeColor = [System.Drawing.Color]::White
    $btnStart.FlatStyle = 'Flat'; $btnStart.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($btnStart); $y += 42
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgClientClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, $y); $btnClose.Size = New-Object System.Drawing.Size(520, 30)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose); $dlg.CancelButton = $btnClose

    $btnStart.Add_Click({
        if (-not $cbProf.SelectedItem) { return }
        $profilePath = Join-Path (Join-Path $env:SystemDrive 'Users') ([string]$cbProf.SelectedItem)
        $selKeys = @()
        for ($i = 0; $i -lt $clb.Items.Count; $i++) { if ($clb.GetItemChecked($i)) { $selKeys += $keys[$i] } }
        if ($selKeys.Count -eq 0) { Write-Log (S 'MsgCdNothing') -Level Warn; return }
        $map = @(Get-ClientDataMap | Where-Object { $selKeys -contains $_.Key })

        # Браузеры должны быть закрыты, иначе их файлы заняты
        if ($selKeys -contains 'Browsers') {
            $open = @(Get-Process -Name chrome, msedge, firefox -ErrorAction SilentlyContinue)
            if ($open.Count -gt 0) {
                $ans = [System.Windows.Forms.MessageBox]::Show((S 'DlgCdBrowsersOpen'), (S 'DlgCdTitle'),
                    [System.Windows.Forms.MessageBoxButtons]::YesNoCancel, [System.Windows.Forms.MessageBoxIcon]::Warning)
                if ($ans -eq [System.Windows.Forms.DialogResult]::Cancel) { return }
                if ($ans -eq [System.Windows.Forms.DialogResult]::Yes) {
                    $open | Stop-Process -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Seconds 2
                }
            }
        }

        $jobs = New-Object System.Collections.ArrayList   # @{ Src; Dst; Name }
        $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
        if ($rbSave.Checked) {
            $base = Show-FolderPicker -Description (S 'DlgCdPickSave')
            if (-not $base) { return }
            $rootBase = Join-Path $base ("ClientData_" + [string]$cbProf.SelectedItem + "_" + $env:COMPUTERNAME + "_" + $stamp)
            $root = $rootBase; $n = 2
            while (Test-Path -LiteralPath $root) { $root = "${rootBase}_$n"; $n++ }
            $shellFolders = Get-ProfileShellFolders -ProfilePath $profilePath
            if ($script:ProfileShellFoldersError) {
                Write-Log "$(T 'Не удалось прочитать, куда перенесены папки профиля (реестр пользователя). Папки, перенесённые на другой диск, в копию не попадут — проверьте их вручную:' 'Could not read where profile folders are redirected (user registry). Folders moved to another drive will not be copied - check them manually:') $script:ProfileShellFoldersError" -Level Warn
            }
            $usedNames = @()
            foreach ($it in $map) {
                # Обычная, перенесённая и OneDrive-папка — каждая в свою папку копии, иначе одноимённые файлы затирают друг друга
                foreach ($src in (Get-ProfileFolderSources -ProfilePath $profilePath -Item $it -ShellFolders $shellFolders)) {
                    $name = if ($usedNames -notcontains $it.Name) { $it.Name } else { Get-ClientDataExtraName -ProfilePath $profilePath -Item $it -Src $src -Used $usedNames }
                    $usedNames += $name
                    [void]$jobs.Add(@{ Src = $src; Dst = (Join-Path $root $name); Name = $name })
                }
            }
        } else {
            $root = Show-FolderPicker -Description (S 'DlgCdPickRestore')
            if (-not $root) { return }
            # Защита от выбора самой папки профиля (иначе профиль копируется сам в себя)
            if ($root.TrimEnd('\') -ieq $profilePath.TrimEnd('\')) {
                Write-Log (S 'MsgCdRestoreIsProfile') -Level Warn
                [void][System.Windows.Forms.MessageBox]::Show((S 'MsgCdRestoreIsProfile'), (S 'DlgCdTitle'),
                    [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
                return
            }
            if (-not (Test-Path -LiteralPath (Join-Path $root 'info.txt'))) {
                $ans = [System.Windows.Forms.MessageBox]::Show(((S 'DlgCdRestoreNoInfo').Replace('{0}', $root)), (S 'DlgCdTitle'),
                    [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
                if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            }
            # Куда на самом деле указывают папки ЦЕЛЕВОГО профиля («Документы» на D:, в OneDrive и т.п.)
            $shellFolders = Get-ProfileShellFolders -ProfilePath $profilePath
            if ($script:ProfileShellFoldersError) {
                Write-Log "$(T 'Не удалось прочитать, куда перенесены папки профиля (реестр пользователя). Данные будут возвращены в стандартные папки внутри профиля:' 'Could not read where profile folders are redirected (user registry). Data will be restored to the standard folders inside the profile:') $script:ProfileShellFoldersError" -Level Warn
            }
            foreach ($it in $map) {
                $dst = Join-Path $profilePath $it.Rel
                $redir = $shellFolders[$it.Key]
                if ($redir -and (Test-Path -LiteralPath $redir)) { $dst = $redir }
                $src = Join-Path $root $it.Name
                if (Test-Path -LiteralPath $src) { [void]$jobs.Add(@{ Src = $src; Dst = $dst; Name = $it.Name }) }
                # Копии из перенесённой/OneDrive-папки («Documents (OneDrive - …)») — в подпапку, чтобы не затереть одноимённые файлы
                if ($it.Key -ne 'Browsers') {
                    foreach ($extra in @(Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue |
                            Where-Object { $_.Name -like "$($it.Name) (*)" })) {
                        [void]$jobs.Add(@{ Src = $extra.FullName; Dst = (Join-Path $dst $extra.Name); Name = $extra.Name })
                    }
                }
            }
            foreach ($j in $jobs) { Write-Log "  $($j.Name)  =>  $($j.Dst)" -Level Muted -NoTimestamp }
        }
        if ($jobs.Count -eq 0) { Write-Log (S 'MsgCdNoSources') -Level Warn; return }

        # Копирование в саму себя или внутрь источника (например, резервная копия на рабочий стол того же профиля)
        $destRoot = if ($rbSave.Checked) { $root } else { $null }
        foreach ($j in $jobs) {
            $into = if ($destRoot) { $destRoot } else { $j.Dst }
            if (Test-HelperPathInside -Path $into -Parent $j.Src) {
                $msgIn = (S 'MsgCdDestInsideSource').Replace('{0}', $j.Src).Replace('{1}', $into)
                Write-Log $msgIn -Level Warn
                [void][System.Windows.Forms.MessageBox]::Show($msgIn, (S 'DlgCdTitle'),
                    [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
                return
            }
        }

        # Оценка объёма и места
        $dlg.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        Write-Log (S 'LogCdMeasure') -Level Step
        $need = [long]0
        foreach ($j in $jobs) { $need += (Get-FolderSizeBytes -Paths @($j.Src)) }
        $dlg.Cursor = [System.Windows.Forms.Cursors]::Default
        $free = $null
        try {
            $rootPath = if ($rbSave.Checked) { $root } else { $profilePath }
            $drvRoot = [System.IO.Path]::GetPathRoot($rootPath)
            if ($drvRoot -match '^[A-Za-z]:\\$') { $free = ([System.IO.DriveInfo]::new($drvRoot)).AvailableFreeSpace }
        } catch { $free = $null }
        $freeText = if ($null -ne $free) { Format-SizeText $free } else { S 'SmartNA' }
        $msg = (S 'DlgCdConfirm').Replace('{0}', [string]$jobs.Count).Replace('{1}', (Format-SizeText $need)).Replace('{2}', $freeText).Replace('{3}', $root)
        if ($null -ne $free -and $need -gt $free) { $msg += "`n`n" + (S 'DlgCdNoSpace') }
        $ans = [System.Windows.Forms.MessageBox]::Show($msg, (S 'DlgCdTitle'),
            [System.Windows.Forms.MessageBoxButtons]::OKCancel, [System.Windows.Forms.MessageBoxIcon]::Question)
        if ($ans -ne [System.Windows.Forms.DialogResult]::OK) { return }

        # Копирование robocopy в отдельном окне (Helper не зависает); журнал — рядом с данными
        try {
            if ($rbSave.Checked) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
            $logFile = if ($rbSave.Checked) { Join-Path $root 'transfer-log.txt' } else { Join-Path $root ("restore-log_" + $stamp + ".txt") }
            # Окно копирования — 64-битный cmd ($System32Exe\cmd.exe), Sysnative ему не виден:
            # внутри .cmd robocopy берём из обычного System32 (как в SFC)
            $robo = '%SystemRoot%\System32\robocopy.exe'
            $xd = '"Cache" "Code Cache" "GPUCache" "ShaderCache" "GrShaderCache" "Service Worker" "cache2" "Crashpad"'
            $sb = New-Object System.Text.StringBuilder
            [void]$sb.AppendLine('@echo off')
            [void]$sb.AppendLine('chcp 65001 >nul')
            [void]$sb.AppendLine('title Helper - ' + (S 'DlgCdTitle'))
            foreach ($j in $jobs) {
                [void]$sb.AppendLine('echo.')
                [void]$sb.AppendLine('echo ===== ' + $j.Name + ' =====')
                $extra = if ($j.Name -like 'Browsers*') { ' /XD ' + $xd } else { '' }
                [void]$sb.AppendLine(('"{0}" "{1}" "{2}" /E /COPY:DAT /DCOPY:T /R:1 /W:1 /XJ /MT:8 /NP /NDL /NFL /TEE /UNILOG+:"{3}"{4}' -f $robo, $j.Src, $j.Dst, $logFile, $extra))
            }
            [void]$sb.AppendLine('echo.')
            [void]$sb.AppendLine('echo ===== ' + (S 'MsgCdCmdDone') + ' =====')
            [void]$sb.AppendLine('echo ' + $logFile)
            [void]$sb.AppendLine('pause')
            $cmdPath = Join-Path $env:TEMP ("helper-clientdata_" + $stamp + "_" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".cmd")
            [System.IO.File]::WriteAllText($cmdPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding $false))
            if ($rbSave.Checked) {
                $info = @("Helper $script:ScriptVersion", "PC: $env:COMPUTERNAME", "User: $($cbProf.SelectedItem)", "Date: $stamp", '') + @($jobs | ForEach-Object { "$($_.Name)  <=  $($_.Src)" })
                [System.IO.File]::WriteAllLines((Join-Path $root 'info.txt'), $info, (New-Object System.Text.UTF8Encoding $true))
            }
            Start-Process (Join-Path $System32Exe 'cmd.exe') -ArgumentList @('/C', "`"$cmdPath`"")
            Write-Log (S 'MsgCdStarted') -Level OK
            Write-Log "  $root" -NoTimestamp
            if ($selKeys -contains 'Browsers') { Write-Log (S 'MsgCdBrowserPwd') -Level Warn }
            $dlg.Close()
        } catch {
            Write-Log "$(S 'LogException') [clientdata] $($_.Exception.Message)" -Level Error
        }
    })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}

function Show-TempCleanupDialog {
    $users = @(Get-ChildItem -LiteralPath (Join-Path $env:SystemDrive 'Users') -Directory -Force -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'AppData\Local\Temp' } | Where-Object { Test-Path -LiteralPath $_ })
    $recycle = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path ($_.DeviceID + '\') '$Recycle.Bin' } | Where-Object { Test-Path -LiteralPath $_ })
    $items = @(
        [pscustomobject]@{ Key = 'CleanUserTemp'; Paths = $users;   Recycle = $false; Services = @() }
        [pscustomobject]@{ Key = 'CleanWinTemp';  Paths = @((Join-Path $env:WINDIR 'Temp')); Recycle = $false; Services = @() }
        [pscustomobject]@{ Key = 'CleanWuCache';  Paths = @((Join-Path $env:WINDIR 'SoftwareDistribution\Download')); Recycle = $false; Services = @('wuauserv', 'bits') }
        [pscustomobject]@{ Key = 'CleanRecycle';  Paths = $recycle; Recycle = $true;  Services = @() }
    )

    Write-Log (S 'LogCleanMeasure') -Level Step
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    foreach ($it in $items) { $it | Add-Member -NotePropertyName Size -NotePropertyValue (Get-FolderSizeBytes -Paths $it.Paths) }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgCleanTitle'
    $dlg.Size = New-Object System.Drawing.Size(500, 320)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $y = 12
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = S 'DlgCleanNote'
    $lbl.Location = New-Object System.Drawing.Point(12, $y); $lbl.Size = New-Object System.Drawing.Size(460, 36)
    $dlg.Controls.Add($lbl); $y += 42
    $boxes = @()
    foreach ($it in $items) {
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Text = (S $it.Key) + '  —  ' + (Format-SizeText $it.Size)
        $cb.Checked = ($it.Size -gt 0)
        $cb.Location = New-Object System.Drawing.Point(12, $y); $cb.Size = New-Object System.Drawing.Size(460, 24)
        $dlg.Controls.Add($cb); $boxes += $cb; $y += 28
    }
    $y += 10
    $btnRun = New-Object System.Windows.Forms.Button
    $btnRun.Text = S 'DlgCleanRun'
    $btnRun.Location = New-Object System.Drawing.Point(12, $y); $btnRun.Size = New-Object System.Drawing.Size(460, 34)
    $btnRun.BackColor = [System.Drawing.Color]::FromArgb(140, 60, 40); $btnRun.ForeColor = [System.Drawing.Color]::White
    $btnRun.FlatStyle = 'Flat'; $btnRun.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($btnRun); $y += 42
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgClientClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, $y); $btnClose.Size = New-Object System.Drawing.Size(460, 30)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose); $dlg.CancelButton = $btnClose

    $btnRun.Add_Click({
        $sel = @()
        for ($i = 0; $i -lt $items.Count; $i++) { if ($boxes[$i].Checked) { $sel += $items[$i] } }
        if ($sel.Count -eq 0) { return }
        $dlg.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        Write-Log (S 'LogCleanRun') -Level Step
        $freed = [long]0
        foreach ($it in $sel) {
            # Останавливаем только работающие службы и потом запускаем только их (bits/wuauserv часто стоят — и это норма)
            $wasRunning = @($it.Services | Where-Object { (Get-Service -Name $_ -ErrorAction SilentlyContinue).Status -eq 'Running' })
            try {
                foreach ($svc in $wasRunning) { Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue -WarningAction SilentlyContinue }
                if ($it.Recycle) {
                    Clear-RecycleBin -Force -ErrorAction SilentlyContinue
                } else {
                    foreach ($p in $it.Paths) {
                        Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue |
                            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
                    }
                }
            } catch {
                Write-Log "$(S 'LogException') [clean] $($_.Exception.Message)" -Level Warn
            } finally {
                foreach ($svc in $wasRunning) { Start-Service -Name $svc -ErrorAction SilentlyContinue -WarningAction SilentlyContinue }
            }
            $after = Get-FolderSizeBytes -Paths $it.Paths
            $done = [long]$it.Size - [long]$after
            if ($done -lt 0) { $done = 0 }
            $freed += $done
            Write-Log ("  " + (S $it.Key) + ": " + (Format-SizeText $done) + " " + (S 'MsgCleanFreedShort')) -NoTimestamp
        }
        $dlg.Cursor = [System.Windows.Forms.Cursors]::Default
        Write-Log ((S 'MsgCleanDone').Replace('{0}', (Format-SizeText $freed))) -Level OK
        $dlg.Close()
    })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}

function Show-ClientDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgClientTitle'
    $dlg.Size = New-Object System.Drawing.Size(460, 210)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $y = 12
    $mk = {
        param([string]$Key, [int]$Top)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = S $Key
        $b.Location = New-Object System.Drawing.Point(12, $Top)
        $b.Size = New-Object System.Drawing.Size(420, 34)
        $dlg.Controls.Add($b)
        return $b
    }
    # v8.01: сначала очистка, потом перенос данных — так логичнее по порядку работы
    $bClean  = & $mk 'DlgClientClean'  $y; $y += 42
    $bData   = & $mk 'DlgClientData'   $y; $y += 50
    $bClose  = & $mk 'DlgClientClose'  $y
    $bClose.DialogResult = 'Cancel'; $dlg.CancelButton = $bClose

    $bData.Add_Click({ Show-ClientDataDialog })
    $bClean.Add_Click({ Show-TempCleanupDialog })

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}

# ---------- v7.99: Классические окна Windows (.cpl / .msc / старые утилиты) ----------
function Get-ClassicToolsList {
    $s32 = $System32Exe
    $ctl = Join-Path $s32 'control.exe'
    $mmc = Join-Path $s32 'mmc.exe'
    # Kind: exe — запустить файл; cpl — control.exe <file.cpl>; msc — mmc.exe <file.msc>; ctl — control.exe <аргументы>
    $T = {
        param([string]$Group, [string]$Key, [string]$Kind, [string]$Target, [string]$CtlArgs = '')
        switch ($Kind) {
            'exe' { $file = if ($Target -like '*\*') { $Target } else { Join-Path $s32 $Target }
                    [pscustomobject]@{ Group = $Group; Key = $Key; File = $file; Args = $null; Check = $file } }
            'cpl' { $cpl = Join-Path $s32 $Target
                    [pscustomobject]@{ Group = $Group; Key = $Key; File = $ctl; Args = $Target; Check = $cpl } }
            'msc' { $msc = Join-Path $s32 $Target
                    # Проверка наличия — по пути, видимому Helper (может быть Sysnative); а 64-битному mmc.exe
                    # передаём обычный System32: псевдокаталог Sysnative существует только для 32-битных процессов
                    $mscNative = Join-Path (Join-Path $env:SystemRoot 'System32') $Target
                    [pscustomobject]@{ Group = $Group; Key = $Key; File = $mmc; Args = "`"$mscNative`""; Check = $msc } }
            'ctl' { [pscustomobject]@{ Group = $Group; Key = $Key; File = $ctl; Args = $CtlArgs; Check = $ctl } }
        }
    }
    return @(
        & $T 'System' 'ClsControlPanel'   'ctl' '' ''
        & $T 'System' 'ClsSysdm'          'cpl' 'sysdm.cpl'
        & $T 'System' 'ClsSysAdvanced'    'exe' 'SystemPropertiesAdvanced.exe'
        & $T 'System' 'ClsSysProtection'  'exe' 'SystemPropertiesProtection.exe'
        & $T 'System' 'ClsPower'          'cpl' 'powercfg.cpl'
        & $T 'System' 'ClsMsconfig'       'exe' 'msconfig.exe'
        & $T 'System' 'ClsMsinfo'         'exe' 'msinfo32.exe'
        & $T 'System' 'ClsAppwiz'         'cpl' 'appwiz.cpl'
        & $T 'System' 'ClsFeatures'       'exe' 'OptionalFeatures.exe'
        & $T 'System' 'ClsTimeDate'       'cpl' 'timedate.cpl'
        & $T 'System' 'ClsRegion'         'cpl' 'intl.cpl'
        & $T 'Manage' 'ClsCompMgmt'       'msc' 'compmgmt.msc'
        & $T 'Manage' 'ClsDevMgmt'        'msc' 'devmgmt.msc'
        & $T 'Manage' 'ClsServices'       'msc' 'services.msc'
        & $T 'Manage' 'ClsEventVwr'       'msc' 'eventvwr.msc'
        & $T 'Manage' 'ClsTaskSchd'       'msc' 'taskschd.msc'
        & $T 'Manage' 'ClsResmon'         'exe' 'resmon.exe'
        & $T 'Manage' 'ClsNetplwiz'       'exe' 'Netplwiz.exe'
        & $T 'Manage' 'ClsLusrmgr'        'msc' 'lusrmgr.msc'
        & $T 'Manage' 'ClsCredMgr'        'ctl' '' '/name Microsoft.CredentialManager'
        & $T 'Manage' 'ClsGpedit'         'msc' 'gpedit.msc'
        & $T 'Manage' 'ClsRegedit'        'exe' (Join-Path $env:WINDIR 'regedit.exe')
        & $T 'Network' 'ClsNcpa'          'cpl' 'ncpa.cpl'
        & $T 'Network' 'ClsNetCenter'     'ctl' '' '/name Microsoft.NetworkAndSharingCenter'
        & $T 'Network' 'ClsInetcpl'       'cpl' 'inetcpl.cpl'
        & $T 'Network' 'ClsFirewall'      'cpl' 'firewall.cpl'
        & $T 'Network' 'ClsWf'            'msc' 'wf.msc'
        & $T 'Network' 'ClsFsmgmt'        'msc' 'fsmgmt.msc'
        & $T 'Disks' 'ClsCleanmgr'        'exe' 'cleanmgr.exe'
        & $T 'Disks' 'ClsDiskMgmt'        'msc' 'diskmgmt.msc'
        & $T 'Disks' 'ClsDfrgui'          'exe' 'dfrgui.exe'
        & $T 'Hardware' 'ClsPrinters'     'ctl' '' 'printers'
        & $T 'Hardware' 'ClsSound'        'cpl' 'mmsys.cpl'
        & $T 'Hardware' 'ClsMouse'        'cpl' 'main.cpl'
    )
}

function Show-ClassicToolsDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = S 'DlgClassicTitle'
    $dlg.Size = New-Object System.Drawing.Size(800, 560)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $tools = Get-ClassicToolsList
    $tip = New-Object System.Windows.Forms.ToolTip

    # Три колонки: Система | Управление | Сеть + Диски + Оборудование
    $layout = @(
        @{ X = 12;  Groups = @('System') }
        @{ X = 270; Groups = @('Manage') }
        @{ X = 528; Groups = @('Network', 'Disks', 'Hardware') }
    )
    $btnH = 28; $step = 32
    $maxBottom = 0
    foreach ($col in $layout) {
        $y = 10
        foreach ($g in $col.Groups) {
            $items = @($tools | Where-Object { $_.Group -eq $g })
            $gb = New-Object System.Windows.Forms.GroupBox
            $gb.Text = S ('ClsGrp' + $g)
            $gb.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
            $gb.Location = New-Object System.Drawing.Point($col.X, $y)
            $gb.Size = New-Object System.Drawing.Size(248, (24 + $items.Count * $step))
            $dlg.Controls.Add($gb)
            $by = 20
            foreach ($it in $items) {
                $b = New-Object System.Windows.Forms.Button
                $b.Text = S $it.Key
                $b.Font = New-Object System.Drawing.Font('Segoe UI', 9)
                $b.Location = New-Object System.Drawing.Point(8, $by)
                $b.Size = New-Object System.Drawing.Size(232, $btnH)
                $b.Tag = $it
                if (-not (Test-Path -LiteralPath $it.Check)) {
                    $b.Enabled = $false
                    $tip.SetToolTip($b, (S 'ClsMissing'))
                }
                $b.Add_Click({
                    param($sender, $e)
                    $t = $sender.Tag
                    Write-Log "$(S 'LogClassic') $(S $t.Key)" -Level Step
                    try {
                        if ($t.Args) { Start-Process -FilePath $t.File -ArgumentList $t.Args -ErrorAction Stop }
                        else { Start-Process -FilePath $t.File -ErrorAction Stop }
                    } catch {
                        Write-Log "$(S 'LogException') [classic] $($_.Exception.Message)" -Level Error
                    }
                })
                $gb.Controls.Add($b)
                $by += $step
            }
            $y += $gb.Height + 10
        }
        if ($y -gt $maxBottom) { $maxBottom = $y }
    }

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = S 'DlgClientClose'
    $btnClose.Location = New-Object System.Drawing.Point(12, $maxBottom)
    $btnClose.Size = New-Object System.Drawing.Size(764, 30)
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose); $dlg.CancelButton = $btnClose
    $dlg.ClientSize = New-Object System.Drawing.Size(788, ($maxBottom + 42))

    Add-ScreenshotButtonToDialog -Dialog $dlg | Out-Null
    [void]$dlg.ShowDialog($form)
    $tip.Dispose()
    $dlg.Dispose()
}

function Take-Screenshot {
    param(
        [System.Windows.Forms.Form]$TargetForm
    )

    if ($script:screenshotBusy) { return }
    $script:screenshotBusy = $true

    try {
        if (-not $TargetForm) {
            $active = [System.Windows.Forms.Form]::ActiveForm
            if ($active -and (($active -eq $form) -or ($active.Owner -eq $form))) {
                $TargetForm = $active
            } else {
                $TargetForm = $form
            }
        }

        if (-not $TargetForm -or $TargetForm.IsDisposed -or -not $TargetForm.Visible) {
            $TargetForm = $form
        }

        $formsToCapture = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Form]'

        if ($form -and -not $form.IsDisposed -and $form.Visible) {
            [void]$formsToCapture.Add($form)
        }

        if ($TargetForm -and ($TargetForm -ne $form) -and -not $TargetForm.IsDisposed -and $TargetForm.Visible) {
            [void]$formsToCapture.Add($TargetForm)
        }

        if ($formsToCapture.Count -eq 0) {
            throw 'No Helper window is available for screenshot.'
        }

        foreach ($f in $formsToCapture) {
            try {
                $f.Activate()
                $f.Refresh()
            } catch { }
        }

        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 150

        # Снимаем только прямоугольники окон Helper, а не PrimaryScreen/VirtualScreen.
        $left   = ($formsToCapture | ForEach-Object { $_.Bounds.Left   } | Measure-Object -Minimum).Minimum
        $top    = ($formsToCapture | ForEach-Object { $_.Bounds.Top    } | Measure-Object -Minimum).Minimum
        $right  = ($formsToCapture | ForEach-Object { $_.Bounds.Right  } | Measure-Object -Maximum).Maximum
        $bottom = ($formsToCapture | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum

        $width  = [int]($right - $left)
        $height = [int]($bottom - $top)

        if ($width -le 0 -or $height -le 0) {
            throw 'Invalid Helper screenshot bounds.'
        }

        $bmp = New-Object System.Drawing.Bitmap($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)

        try {
            $g.Clear([System.Drawing.Color]::Transparent)

            foreach ($f in $formsToCapture) {
                $b = $f.Bounds
                if ($b.Width -le 0 -or $b.Height -le 0) { continue }

                $dst = New-Object System.Drawing.Point(($b.Left - $left), ($b.Top - $top))
                $g.CopyFromScreen($b.Location, $dst, $b.Size)
            }
        } finally {
            $g.Dispose()
        }

        $owner = if ($TargetForm -and -not $TargetForm.IsDisposed) { $TargetForm } else { $form }

        $sfd = New-Object System.Windows.Forms.SaveFileDialog
        $sfd.Title = S 'DlgScreenshotTitle'
        $sfd.Filter = 'PNG image (*.png)|*.png|All files (*.*)|*.*'
        $sfd.FileName = ('HelperScreenshot_{0}_{1}.png' -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd_HHmmss'))
        $sfd.InitialDirectory = [Environment]::GetFolderPath('Desktop')

        if ($sfd.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
            $bmp.Save($sfd.FileName, [System.Drawing.Imaging.ImageFormat]::Png)
            Write-Log (S 'LogScreenshot') -Level OK
            Write-Log "  $($sfd.FileName)" -NoTimestamp
        }

        $sfd.Dispose()
        $bmp.Dispose()
    } catch {
        Write-Log "$(S 'LogException') [screenshot] $($_.Exception.Message)" -Level Error
    } finally {
        $script:screenshotBusy = $false
    }
}
function Add-ScreenshotButtonToDialog {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Dialog
    )

    try {
        $allButtons = @($Dialog.Controls | Where-Object { $_ -is [System.Windows.Forms.Button] })

        if (@($allButtons | Where-Object { [string]$_.Tag -eq 'HelperScreenshotButton' }).Count -gt 0) { return }

        $closeBtn = @(
            $allButtons |
            Where-Object {
                $txt = ([string]$_.Text).Trim()
                ($_.DialogResult -eq [System.Windows.Forms.DialogResult]::Cancel) -or
                ($txt -eq 'Закрыть') -or ($txt -eq 'Close')
            } |
            Sort-Object Top -Descending |
            Select-Object -First 1
        )
        $closeBtn = if ($closeBtn.Count -gt 0) { $closeBtn[0] } else { $null }

        $margin  = 12
        $gap     = 10
        $btnW    = 100
        $rowY    = if ($closeBtn) { $closeBtn.Top } else { [Math]::Max(8, $Dialog.ClientSize.Height - 42) }
        $btnH    = if ($closeBtn) { $closeBtn.Height } else { 28 }
        $ssRight = $margin + $btnW + $gap

        $btn = New-Object System.Windows.Forms.Button
        $btn.Text      = S 'BtnScreenshot'
        $btn.Size      = New-Object System.Drawing.Size($btnW, $btnH)
        $btn.Location  = New-Object System.Drawing.Point($margin, $rowY)
        $btn.Anchor    = if ($closeBtn) { $closeBtn.Anchor } else { [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left }
        $btn.Tag       = 'HelperScreenshotButton'
        $btn.BackColor = [System.Drawing.Color]::FromArgb(90, 58, 28)
        $btn.ForeColor = [System.Drawing.Color]::FromArgb(228, 196, 152)

        # Сдвинуть все кнопки нижнего ряда, которые перекрываются со Screenshot.
        @($allButtons | Where-Object { [Math]::Abs($_.Top - $rowY) -le 4 -and $_.Left -lt $ssRight }) |
            ForEach-Object {
                $wasFullWidth = $_.Width -ge ($Dialog.ClientSize.Width - 60)
                $_.Left = $ssRight
                if ($wasFullWidth) {
                    $_.Width = [Math]::Max(100, $Dialog.ClientSize.Width - $ssRight - $margin)
                }
            }

        try { if ($tooltip) { $tooltip.SetToolTip($btn, (S 'TipScreenshot')) } } catch { }

        $btn.Add_Click({ Take-Screenshot -TargetForm $Dialog }.GetNewClosure())

        $Dialog.Controls.Add($btn)
        $btn.BringToFront()
        return $btn
    } catch {
        Write-Log "$(S 'LogException') [screenshot-button] $($_.Exception.Message)" -Level Warn
        return $null
    }
}

# ==========================================================================
# Цвета лога
# ==========================================================================
$ColorDefault = [System.Drawing.Color]::FromArgb(180, 230, 180)
$ColorOK      = [System.Drawing.Color]::FromArgb(120, 230, 120)
$ColorWarn    = [System.Drawing.Color]::FromArgb(240, 200, 100)
$ColorError   = [System.Drawing.Color]::FromArgb(240, 110, 110)
$ColorStep    = [System.Drawing.Color]::FromArgb(120, 200, 240)
$ColorMuted   = [System.Drawing.Color]::FromArgb(140, 140, 140)

# ==========================================================================
# Футер
# ==========================================================================
$footerPanel = New-Object System.Windows.Forms.Panel
$footerPanel.Dock = 'Bottom'; $footerPanel.Height = 40; $footerPanel.BorderStyle = 'FixedSingle'

$copyModeCheck = New-Object System.Windows.Forms.CheckBox
$copyModeCheck.Text = S 'CopyMode'; $copyModeCheck.AutoSize = $true; $copyModeCheck.Location = New-Object System.Drawing.Point(10, 10)
$footerPanel.Controls.Add($copyModeCheck)
$tooltip.SetToolTip($copyModeCheck, (S 'TipCopyMode'))

$footerRight = New-Object System.Windows.Forms.FlowLayoutPanel
# v7.97: ширина 700 — 6 кнопок с отступами занимают ~670px; при 620 последняя уходила в скрытую 2-ю строку
$footerRight.Dock = 'Right'; $footerRight.FlowDirection = 'RightToLeft'; $footerRight.Width = 700; $footerRight.Padding = New-Object System.Windows.Forms.Padding(2)
$footerPanel.Controls.Add($footerRight)

$exitBtn = New-Object System.Windows.Forms.Button
$exitBtn.Text = S 'Exit'; $exitBtn.Size = New-Object System.Drawing.Size(100, 30); $exitBtn.Add_Click({ $form.Close() })
$footerRight.Controls.Add($exitBtn)

$clearBtn = New-Object System.Windows.Forms.Button
$clearBtn.Text = S 'ClearLog'; $clearBtn.Size = New-Object System.Drawing.Size(100, 30)
$footerRight.Controls.Add($clearBtn)

$downloadLogBtn = New-Object System.Windows.Forms.Button
$downloadLogBtn.Text = S 'DownloadLog'; $downloadLogBtn.Size = New-Object System.Drawing.Size(110, 30)
$footerRight.Controls.Add($downloadLogBtn)
$tooltip.SetToolTip($downloadLogBtn, (S 'TipDownloadLog'))

$screenshotBtn = New-Object System.Windows.Forms.Button
$screenshotBtn.Text = S 'BtnScreenshot'; $screenshotBtn.Size = New-Object System.Drawing.Size(100, 30)
$screenshotBtn.BackColor = [System.Drawing.Color]::FromArgb(90, 58, 28); $screenshotBtn.ForeColor = [System.Drawing.Color]::FromArgb(228, 196, 152)
$footerRight.Controls.Add($screenshotBtn)
$tooltip.SetToolTip($screenshotBtn, (S 'TipScreenshot'))
$screenshotBtn.Add_Click({ Take-Screenshot })

$langBtn = New-Object System.Windows.Forms.Button
$langBtn.Text = S 'LangBtn'; $langBtn.Size = New-Object System.Drawing.Size(110, 30)
$langBtn.BackColor = [System.Drawing.Color]::FromArgb(50, 90, 160); $langBtn.ForeColor = [System.Drawing.Color]::White
$langBtn.FlatStyle = 'Flat'; $langBtn.FlatAppearance.BorderSize = 0
$footerRight.Controls.Add($langBtn)

# v7.97: окно «Клиент» — перенос данных и очистка
$clientBtn = New-Object System.Windows.Forms.Button
$clientBtn.Text = S 'BtnClient'; $clientBtn.Size = New-Object System.Drawing.Size(110, 30)
$clientBtn.BackColor = [System.Drawing.Color]::FromArgb(28, 90, 90); $clientBtn.ForeColor = [System.Drawing.Color]::FromArgb(190, 240, 240)
$clientBtn.FlatStyle = 'Flat'; $clientBtn.FlatAppearance.BorderSize = 0
$footerRight.Controls.Add($clientBtn)
$tooltip.SetToolTip($clientBtn, (S 'TipClient'))
$clientBtn.Add_Click({ if (Confirm-CopyModeDialog) { Show-ClientDialog } })


# ==========================================================================
# Область лога
# ==========================================================================
$logContainer = New-Object System.Windows.Forms.Panel; $logContainer.Dock = 'Fill'

$logPaddingPanel = New-Object System.Windows.Forms.Panel
$logPaddingPanel.Dock = 'Fill'; $logPaddingPanel.Padding = New-Object System.Windows.Forms.Padding(8, 4, 8, 4); $logPaddingPanel.BackColor = [System.Drawing.Color]::FromArgb(20, 20, 20)
$logContainer.Controls.Add($logPaddingPanel)

$logBox = New-Object System.Windows.Forms.RichTextBox
$logBox.BorderStyle = 'None'; $logBox.ReadOnly = $true; $logBox.Dock = 'Fill'
$logBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$logBox.BackColor = [System.Drawing.Color]::FromArgb(20, 20, 20); $logBox.ForeColor = $ColorDefault
$logBox.WordWrap = $true; $logBox.ScrollBars = 'Vertical'; $logBox.DetectUrls = $false
$logPaddingPanel.Controls.Add($logBox)

$script:progressPanel = New-Object System.Windows.Forms.Panel
$script:progressPanel.Dock = 'Top'
$script:progressPanel.Height = 24
$script:progressPanel.Visible = $false
$script:progressPanel.BackColor = [System.Drawing.Color]::FromArgb(35, 35, 35)

$script:progressLabel = New-Object System.Windows.Forms.Label
$script:progressLabel.Dock = 'Left'
$script:progressLabel.Width = 210
$script:progressLabel.TextAlign = 'MiddleLeft'
$script:progressLabel.ForeColor = [System.Drawing.Color]::FromArgb(210, 210, 210)
$script:progressPanel.Controls.Add($script:progressLabel)

$script:progressBar = New-Object System.Windows.Forms.ProgressBar
$script:progressBar.Dock = 'Fill'
$script:progressBar.Minimum = 0
$script:progressBar.Maximum = 100
$script:progressBar.Style = 'Continuous'
$script:progressPanel.Controls.Add($script:progressBar)

$logContainer.Controls.Add($script:progressPanel)

$statusBadge = New-Object System.Windows.Forms.Label
$statusBadge.Dock = 'Top'; $statusBadge.Height = 44; $statusBadge.TextAlign = 'MiddleCenter'
$statusBadge.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$statusBadge.BackColor = [System.Drawing.Color]::FromArgb(80, 80, 80); $statusBadge.ForeColor = [System.Drawing.Color]::White
$statusBadge.Text = S 'StatusUnknown'
$logContainer.Controls.Add($statusBadge)

function Save-CurrentLog {
    $logText = $logBox.Text
    if ([string]::IsNullOrWhiteSpace($logText)) {
        Write-Log (S 'LogEmpty') -Level Warn
        return
    }

    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Title = S 'DlgSaveLogTitle'
    $dlg.Filter = 'Text log (*.txt)|*.txt|All files (*.*)|*.*'
    $dlg.FileName = ('ActivationHelperLog_{0}_{1}.txt' -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $dlg.InitialDirectory = [Environment]::GetFolderPath('Desktop')

    if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return }

    try {
        $header = @(
            "Activation and Sysprep Helper $script:ScriptVersion",
            "Host: $env:COMPUTERNAME",
            "User: $env:USERNAME",
            "Saved: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
            '',
            '----- LOG -----'
        ) -join [Environment]::NewLine

        $content = $header + [Environment]::NewLine + $logText
        [System.IO.File]::WriteAllText($dlg.FileName, $content, [System.Text.Encoding]::UTF8)
        Write-Log "$(S 'LogSaved') $($dlg.FileName)" -Level OK
    } catch {
        Write-Log "$(S 'LogSaveFailed') $($_.Exception.Message)" -Level Error
    }
}

$clearBtn.Add_Click({ $logBox.Clear() })
$downloadLogBtn.Add_Click({ Save-CurrentLog })

$form.Add_KeyDown({
    param($sender, $e)
    if ($e.KeyCode -eq [System.Windows.Forms.Keys]::F5) {
        $e.SuppressKeyPress = $true
        & $script:Actions.RefreshBadge
    } elseif ($e.Control -and $e.KeyCode -eq [System.Windows.Forms.Keys]::L) {
        $e.SuppressKeyPress = $true
        $logBox.Clear()
    }
})

# ==========================================================================
# Макет 1: RIBBON (горизонтальная лента)
# ==========================================================================
$ribbonPanel = New-Object System.Windows.Forms.Panel
$ribbonPanel.Dock = 'Top'; $ribbonPanel.Height = 240; $ribbonPanel.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 46)

$ribbonFlow = New-Object System.Windows.Forms.FlowLayoutPanel
$ribbonFlow.Dock = 'Fill'; $ribbonFlow.FlowDirection = 'LeftToRight'; $ribbonFlow.WrapContents = $false; $ribbonFlow.AutoScroll = $true
$ribbonFlow.Padding = New-Object System.Windows.Forms.Padding(2, 0, 0, 0)
$ribbonPanel.Controls.Add($ribbonFlow)

function New-RibbonSection {
    param([string]$LabelKey, [int]$Width = 130)
    $wrapper = New-Object System.Windows.Forms.Panel
    $wrapper.Width = $Width + 1; $wrapper.Height = 238; $wrapper.Margin = New-Object System.Windows.Forms.Padding(0)
    $wrapper.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 46)

    $divider = New-Object System.Windows.Forms.Panel
    $divider.Dock = 'Right'; $divider.Width = 1; $divider.BackColor = [System.Drawing.Color]::FromArgb(65, 65, 90)
    $wrapper.Controls.Add($divider)

    $sec = New-Object System.Windows.Forms.Panel; $sec.Dock = 'Fill'; $sec.BackColor = [System.Drawing.Color]::Transparent
    $wrapper.Controls.Add($sec)

    $secLabel = New-Object System.Windows.Forms.Label
    $secLabel.Text = S $LabelKey; $secLabel.Dock = 'Bottom'; $secLabel.Height = 20; $secLabel.TextAlign = 'MiddleCenter'
    $secLabel.Font = New-Object System.Drawing.Font('Segoe UI', 8)
    $secLabel.ForeColor = [System.Drawing.Color]::FromArgb(130, 130, 165); $secLabel.BackColor = [System.Drawing.Color]::FromArgb(22, 22, 36)
    $sec.Controls.Add($secLabel)

    $secFlow = New-Object System.Windows.Forms.FlowLayoutPanel
    $secFlow.Dock = 'Fill'; $secFlow.FlowDirection = 'TopDown'; $secFlow.WrapContents = $false
    $secFlow.Padding = New-Object System.Windows.Forms.Padding(5, 4, 5, 0); $secFlow.BackColor = [System.Drawing.Color]::Transparent
    $sec.Controls.Add($secFlow)

    $ribbonFlow.Controls.Add($wrapper)
    return $wrapper, $secFlow, $secLabel
}

function Join-RibbonBtnRow {
    # Две кнопки секции — в одну строку на месте первой; LeftPercent — доля левой половины
    param([System.Windows.Forms.FlowLayoutPanel]$Parent, $Left, $Right, [int]$LeftPercent = 50)
    $index = $Parent.Controls.GetChildIndex($Left)
    $row = New-Object System.Windows.Forms.TableLayoutPanel
    $row.ColumnCount = 2; $row.RowCount = 1
    foreach ($w in @($LeftPercent, (100 - $LeftPercent))) { [void]$row.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, $w))) }
    $row.Size = $Left.Size; $row.Margin = $Left.Margin
    $row.Padding = New-Object System.Windows.Forms.Padding(0)
    $Parent.Controls.Remove($Left); $Parent.Controls.Remove($Right)
    foreach ($half in @($Left, $Right)) { $half.Dock = 'Fill'; $half.Margin = New-Object System.Windows.Forms.Padding(0) }
    $row.Controls.Add($Left, 0, 0); $row.Controls.Add($Right, 1, 0)
    $Parent.Controls.Add($row); $Parent.Controls.SetChildIndex($row, $index)
}

function New-RibbonBtn {
    param([System.Windows.Forms.FlowLayoutPanel]$Parent, [string]$Text, [scriptblock]$OnClick, [int]$Height = 42,
          [System.Drawing.Color]$ForeOverride, [System.Drawing.Color]$BackOverride)
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $Text; $btn.Size = New-Object System.Drawing.Size(($Parent.Parent.Parent.Width - 12), $Height)
    $btn.Font = New-Object System.Drawing.Font('Segoe UI', 9); $btn.FlatStyle = 'Flat'
    $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(70, 70, 100); $btn.FlatAppearance.BorderSize = 1
    $btn.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 68); $btn.ForeColor = [System.Drawing.Color]::FromArgb(210, 210, 235)
    $btn.TextAlign = 'MiddleCenter'; $btn.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 3)
    if ($PSBoundParameters.ContainsKey('ForeOverride')) { $btn.ForeColor = $ForeOverride }
    if ($PSBoundParameters.ContainsKey('BackOverride')) { $btn.BackColor = $BackOverride }
    $btn.Add_Click($OnClick); $Parent.Controls.Add($btn); [void]$script:actionButtons.Add($btn)
    return $btn
}

# Ribbon секции и кнопки
$secInfo, $secInfoFlow, $secInfoLbl     = New-RibbonSection 'RibSecInfo' 150
$ribBtnStatus   = New-RibbonBtn $secInfoFlow (S 'BtnShowStatus')   $script:Actions.ShowStatus
$ribBtnShowKey  = New-RibbonBtn $secInfoFlow (S 'BtnShowKey')  $script:Actions.ShowKey
$ribBtnRefresh  = New-RibbonBtn $secInfoFlow (S 'BtnRefreshBadge')  $script:Actions.RefreshBadge
$ribBtnAbout    = New-RibbonBtn $secInfoFlow (S 'BtnAbout') $script:Actions.About
$tooltip.SetToolTip($ribBtnStatus, (S 'TipShowStatus')); $tooltip.SetToolTip($ribBtnShowKey, (S 'TipShowKey')); $tooltip.SetToolTip($ribBtnRefresh, (S 'TipRefreshBadge')); $tooltip.SetToolTip($ribBtnAbout, (S 'TipAbout'))

$secKey, $secKeyFlow, $secKeyLbl        = New-RibbonSection 'RibSecKey' 140
$ribBtnInstall  = New-RibbonBtn $secKeyFlow  (S 'BtnInstallKey')  $script:Actions.InstallKey
$ribBtnInstall.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnInstall.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnInstall.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$ribBtnTroubleshoot = New-RibbonBtn $secKeyFlow (S 'BtnTroubleshootActivation') $script:Actions.TroubleshootActivation
$ribBtnRemove   = New-RibbonBtn $secKeyFlow  (S 'BtnRemoveKey')   $script:Actions.RemoveKey
$tooltip.SetToolTip($ribBtnInstall, (S 'TipInstallKey')); $tooltip.SetToolTip($ribBtnTroubleshoot, (S 'TipTroubleshootActivation')); $tooltip.SetToolTip($ribBtnRemove, (S 'TipRemoveKey'))

$secEd, $secEdFlow, $secEdLbl           = New-RibbonSection 'RibSecEdition' 150
$ribBtnUpNormal = New-RibbonBtn $secEdFlow   (S 'BtnUpgradeNormal') $script:Actions.UpgradeNormal
$ribBtnUpAudit  = New-RibbonBtn $secEdFlow   (S 'BtnUpgradeAudit')  $script:Actions.UpgradeAudit
$ribBtnUpAudit.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnUpAudit.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnUpAudit.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$ribBtnUpW11    = New-RibbonBtn $secEdFlow   (S 'BtnUpgradeW11')    $script:Actions.UpgradeW11
# v8.18: TPM / Secure Boot — из «Железо / драйверы» (там 9-я кнопка не помещалась и была закрыта подписью секции); рядом с Win11 — это его требования
$ribBtnTpmSecureBoot = New-RibbonBtn $secEdFlow (S 'BtnTpmSecureBoot') $script:Actions.TpmSecureBoot
$tooltip.SetToolTip($ribBtnUpNormal, (S 'TipUpgradeNormal')); $tooltip.SetToolTip($ribBtnUpAudit, (S 'TipUpgradeAudit')); $tooltip.SetToolTip($ribBtnUpW11, (S 'TipUpgradeW11'))

$secAct, $secActFlow, $secActLbl        = New-RibbonSection 'RibSecActivation' 205
# v8.18: в секции 7 кнопок (добавлены «Проверить сервер» и MAS) — однострочные кнопки 26 px, двухстрочная tokens.dat — 35 px
$ribBtnTokens   = New-RibbonBtn $secActFlow  (S 'BtnResetTokens')   $script:Actions.ResetTokens -Height 35
$ribBtnDti      = New-RibbonBtn $secActFlow  (S 'BtnGetDti')        $script:Actions.GetDti -Height 26
$ribBtnPortal   = New-RibbonBtn $secActFlow  (S 'BtnActivationPortal') $script:Actions.OpenActivationPortal -Height 26
$ribBtnPortal.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnPortal.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnPortal.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$ribBtnCid      = New-RibbonBtn $secActFlow  (S 'BtnApplyCid')      $script:Actions.ApplyCid -Height 26
$script:ribBtnRearm = New-RibbonBtn $secActFlow  (S 'BtnRearm') $script:Actions.Rearm -Height 26
# v8.18: перенесены сюда из «Инструментов» и «Системы»; MAS — красным, как Sysprep generalize
$ribBtnActServer = New-RibbonBtn $secActFlow (S 'BtnCheckActivationServer') $script:Actions.CheckActivationServer -Height 26
$ribBtnMas       = New-RibbonBtn $secActFlow (S 'RibBtnMas') $script:Actions.Mas -Height 26 `
    -ForeOverride ([System.Drawing.Color]::FromArgb(240, 100, 110)) `
    -BackOverride ([System.Drawing.Color]::FromArgb(60, 20, 28))
# v8.22: одна кнопка MAS из двух частей: слева загрузка с GitHub, справа «Локально» — MAS_AIO.cmd из папки Helper
$ribBtnMasLocal  = New-RibbonBtn $secActFlow (S 'BtnMasLocal') $script:Actions.MasLocal -Height 26 `
    -ForeOverride ([System.Drawing.Color]::FromArgb(240, 100, 110)) `
    -BackOverride ([System.Drawing.Color]::FromArgb(38, 12, 18))
$masRowIndex = $secActFlow.Controls.GetChildIndex($ribBtnMas)
$masRow = New-Object System.Windows.Forms.TableLayoutPanel
$masRow.ColumnCount = 2; $masRow.RowCount = 1
[void]$masRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 62)))
[void]$masRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 38)))
$masRow.Size = New-Object System.Drawing.Size($ribBtnMas.Width, $ribBtnMas.Height)
$masRow.Margin = $ribBtnMas.Margin
$masRow.Padding = New-Object System.Windows.Forms.Padding(0)
$secActFlow.Controls.Remove($ribBtnMas); $secActFlow.Controls.Remove($ribBtnMasLocal)
foreach ($half in @($ribBtnMas, $ribBtnMasLocal)) { $half.Dock = 'Fill'; $half.Margin = New-Object System.Windows.Forms.Padding(0) }
$masRow.Controls.Add($ribBtnMas, 0, 0); $masRow.Controls.Add($ribBtnMasLocal, 1, 0)
$secActFlow.Controls.Add($masRow); $secActFlow.Controls.SetChildIndex($masRow, $masRowIndex)
$tooltip.SetToolTip($ribBtnMasLocal, (S 'TipMasLocal'))
$tooltip.SetToolTip($ribBtnTokens, (S 'TipResetTokens')); $tooltip.SetToolTip($ribBtnDti, (S 'TipGetDti')); $tooltip.SetToolTip($ribBtnPortal, (S 'TipActivationPortal')); $tooltip.SetToolTip($ribBtnCid, (S 'TipApplyCid')); $tooltip.SetToolTip($script:ribBtnRearm, (S 'TipRearm'))

$secSys, $secSysFlow, $secSysLbl        = New-RibbonSection 'RibSecSysprep' 155
$ribBtnSysGui   = New-RibbonBtn $secSysFlow  (S 'BtnSysprepGui') $script:Actions.SysprepGui
$ribBtnSysGen   = New-RibbonBtn $secSysFlow  (S 'BtnSysprepGen') $script:Actions.SysprepGen `
    -ForeOverride ([System.Drawing.Color]::FromArgb(240, 100, 110)) `
    -BackOverride ([System.Drawing.Color]::FromArgb(60, 20, 28))
# Невидимый промежуток размером с кнопку (как в «Инструментах», высота 24)
$ribSysSpacer   = New-Object System.Windows.Forms.Panel
$ribSysSpacer.Size = New-Object System.Drawing.Size(($secSysFlow.Parent.Parent.Width - 12), 24)
$ribSysSpacer.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 3); $ribSysSpacer.BackColor = [System.Drawing.Color]::Transparent
$secSysFlow.Controls.Add($ribSysSpacer)
$ribBtnShareDrive   = New-RibbonBtn $secSysFlow (S 'BtnShareDrive')   $script:Actions.ShareDrive 24
$ribBtnConnectDrive = New-RibbonBtn $secSysFlow (S 'BtnConnectDrive') $script:Actions.ConnectDrive
$ribBtnShareInfo    = New-RibbonBtn $secSysFlow (S 'BtnShareInfo')    $script:Actions.ShareInfo 24
# v8.00: выделение цветом (сине-фиолетовый)
$ribBtnShareInfo.BackColor = [System.Drawing.Color]::FromArgb(40, 48, 100)
$ribBtnShareInfo.ForeColor = [System.Drawing.Color]::FromArgb(165, 185, 255)
$ribBtnShareInfo.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(80, 100, 190)
$tooltip.SetToolTip($ribBtnSysGui, (S 'TipSysprepGui')); $tooltip.SetToolTip($ribBtnSysGen, (S 'TipSysprepGen'))
$tooltip.SetToolTip($ribBtnShareDrive, (S 'TipShareDrive')); $tooltip.SetToolTip($ribBtnConnectDrive, (S 'TipConnectDrive')); $tooltip.SetToolTip($ribBtnShareInfo, (S 'TipShareInfo'))

$secTools, $secToolsFlow, $secToolsLbl  = New-RibbonSection 'RibSecTools' 180
$ribBtnRestore   = New-RibbonBtn $secToolsFlow (S 'BtnCreateRestorePoint')    $script:Actions.CreateRestorePoint 24
$ribBtnBitLocker = New-RibbonBtn $secToolsFlow (S 'BtnBitLocker')             $script:Actions.BitLocker 24
$ribBtnBitLocker.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnBitLocker.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnBitLocker.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$ribBtnNetwork   = New-RibbonBtn $secToolsFlow (S 'BtnNetworkTools')          $script:Actions.NetworkTools 24
$ribBtnAppx      = New-RibbonBtn $secToolsFlow (S 'BtnAppxCleanup') $script:Actions.AppxCleanup 24
$ribBtnOemInfo   = New-RibbonBtn $secToolsFlow (S 'BtnOemInfo')               $script:Actions.OemInfo 24
$ribBtnRenameJoin = New-RibbonBtn $secToolsFlow (S 'BtnRenameJoin')           $script:Actions.RenameJoin 24
$ribBtnAutopilot = New-RibbonBtn $secToolsFlow (S 'BtnAutopilotHash')         $script:Actions.AutopilotHash 24
# v8.25: проверка и ремонт образа — одна строка. Ремонт неактивен, пока проверка не найдёт повреждение (см. Update-DismRepairButton)
$ribBtnDismHealth = New-RibbonBtn $secToolsFlow (S 'BtnDismHealthShort') $script:Actions.DismHealth 24
$script:ribBtnDismRestore = New-RibbonBtn $secToolsFlow (S 'BtnDismRestoreShort') $script:Actions.DismRestore 24
Join-RibbonBtnRow $secToolsFlow $ribBtnDismHealth $script:ribBtnDismRestore 64
$tooltip.SetToolTip($script:ribBtnDismRestore, (S 'TipDismRestore'))
Update-DismRepairButton
$tooltip.SetToolTip($ribBtnActServer, (S 'TipCheckActivationServer')); $tooltip.SetToolTip($ribBtnRestore, (S 'TipCreateRestorePoint')); $tooltip.SetToolTip($ribBtnBitLocker, (S 'TipBitLocker'))
$tooltip.SetToolTip($ribBtnAppx, (S 'TipAppxCleanup')); $tooltip.SetToolTip($ribBtnNetwork, (S 'TipNetworkTools')); $tooltip.SetToolTip($ribBtnOemInfo, (S 'TipOemInfo')); $tooltip.SetToolTip($ribBtnRenameJoin, (S 'TipRenameJoin')); $tooltip.SetToolTip($ribBtnAutopilot, (S 'TipAutopilotHash'))

$secHw, $secHwFlow, $secHwLbl        = New-RibbonSection 'RibSecHardware' 190
$ribBtnDiag     = New-RibbonBtn $secHwFlow (S 'BtnDiagnostics')    $script:Actions.Diagnostics 24
$ribBtnDiag.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnDiag.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnDiag.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$ribBtnCpuGpu    = New-RibbonBtn $secHwFlow (S 'BtnCpuGpuDiag')     $script:Actions.CpuGpuDiag 24
$ribBtnHwReport = New-RibbonBtn $secHwFlow (S 'BtnHardwareReport') $script:Actions.HardwareReport 24
$ribBtnExportDrivers = New-RibbonBtn $secHwFlow (S 'BtnExportDrivers') $script:Actions.ExportDrivers 24
# v8.24: девятая кнопка по высоте не помещается — одна строка из двух частей: слева Windows Update + каталог, справа «Из папки»
$ribBtnDriverUpdate = New-RibbonBtn $secHwFlow (S 'BtnDriverUpdate') $script:Actions.DriverUpdate 24
$ribBtnInstallDrivers = New-RibbonBtn $secHwFlow (S 'BtnInstallDriversShort') $script:Actions.InstallDrivers 24
$drvRowIndex = $secHwFlow.Controls.GetChildIndex($ribBtnDriverUpdate)
$drvRow = New-Object System.Windows.Forms.TableLayoutPanel
$drvRow.ColumnCount = 2; $drvRow.RowCount = 1
[void]$drvRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 55)))
[void]$drvRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 45)))
$drvRow.Size = New-Object System.Drawing.Size($ribBtnDriverUpdate.Width, $ribBtnDriverUpdate.Height)
$drvRow.Margin = $ribBtnDriverUpdate.Margin
$drvRow.Padding = New-Object System.Windows.Forms.Padding(0)
$secHwFlow.Controls.Remove($ribBtnDriverUpdate); $secHwFlow.Controls.Remove($ribBtnInstallDrivers)
foreach ($half in @($ribBtnDriverUpdate, $ribBtnInstallDrivers)) { $half.Dock = 'Fill'; $half.Margin = New-Object System.Windows.Forms.Padding(0) }
$drvRow.Controls.Add($ribBtnDriverUpdate, 0, 0); $drvRow.Controls.Add($ribBtnInstallDrivers, 1, 0)
$secHwFlow.Controls.Add($drvRow); $secHwFlow.Controls.SetChildIndex($drvRow, $drvRowIndex)
$ribBtnDriverUpdate.BackColor = [System.Drawing.Color]::FromArgb(26, 74, 42)
$ribBtnDriverUpdate.ForeColor = [System.Drawing.Color]::FromArgb(122, 212, 160)
$ribBtnDriverUpdate.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(42, 138, 80)
$tooltip.SetToolTip($ribBtnDriverUpdate, (S 'TipDriverUpdate'))
$ribBtnStorageCheck = New-RibbonBtn $secHwFlow (S 'BtnStorageCheck') $script:Actions.StorageCheck 24
# v8.25: место освободила DISM-проверка, она теперь в «Инструментах» одной строкой с ремонтом
$ribBtnExpandDisk = New-RibbonBtn $secHwFlow (S 'BtnExpandDisk') $script:Actions.ExpandDisk 24
$ribBtnExpandDisk.BackColor = [System.Drawing.Color]::FromArgb(92, 52, 18)
$ribBtnExpandDisk.ForeColor = [System.Drawing.Color]::FromArgb(250, 190, 120)
$ribBtnExpandDisk.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(170, 100, 40)
$tooltip.SetToolTip($ribBtnExpandDisk, (S 'TipExpandDisk'))
$tooltip.SetToolTip($ribBtnDiag, (S 'TipDiagnostics')); $tooltip.SetToolTip($ribBtnCpuGpu, (S 'TipCpuGpuDiag')); $tooltip.SetToolTip($ribBtnDismHealth, (S 'TipDismHealth')); $tooltip.SetToolTip($ribBtnHwReport, (S 'TipHardwareReport')); $tooltip.SetToolTip($ribBtnExportDrivers, (S 'TipExportDrivers'))
$tooltip.SetToolTip($ribBtnInstallDrivers, (S 'TipInstallDrivers')); $tooltip.SetToolTip($ribBtnStorageCheck, (S 'TipStorageCheck')); $tooltip.SetToolTip($ribBtnTpmSecureBoot, (S 'TipTpmSecureBoot'))

$secPower, $secPowerFlow, $secPowerLbl  = New-RibbonSection 'RibSecSystem' 180
$ribBtnBiosBeep   = New-RibbonBtn $secPowerFlow (S 'BtnBiosBeep')    $script:Actions.BiosBeep    -Height 24
$ribBtnLaptopKeys = New-RibbonBtn $secPowerFlow (S 'BtnLaptopKeys') $script:Actions.LaptopKeys  -Height 24
$ribBtnWindowsErrors = New-RibbonBtn $secPowerFlow (S 'BtnWindowsErrors') $script:Actions.WindowsErrors -Height 24
# v7.99: классические окна Windows
$ribBtnClassic   = New-RibbonBtn $secPowerFlow (S 'BtnClassicTools') { Show-ClassicToolsDialog } -Height 24
# v8.00: выделение цветом (оранжевый)
$ribBtnClassic.BackColor = [System.Drawing.Color]::FromArgb(92, 52, 18)
$ribBtnClassic.ForeColor = [System.Drawing.Color]::FromArgb(250, 190, 120)
$ribBtnClassic.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(170, 100, 40)
$tooltip.SetToolTip($ribBtnClassic, (S 'TipClassicTools'))
$ribBtnReboot     = New-RibbonBtn $secPowerFlow (S 'RibBtnRebootNow')  $script:Actions.RebootNow   -Height 24
$ribBtnShutdown   = New-RibbonBtn $secPowerFlow (S 'RibBtnShutdownNow') $script:Actions.ShutdownNow -Height 24
Join-RibbonBtnRow $secPowerFlow $ribBtnReboot $ribBtnShutdown 50
$ribBtnTechnicianAgent = New-RibbonBtn $secPowerFlow (S 'BtnTechnicianAgent') $script:Actions.TechnicianAgent -Height 24
$ribBtnTechnicianGpt = New-RibbonBtn $secPowerFlow (S 'BtnTechnicianGpt') $script:Actions.TechnicianGpt -Height 24
$ribBtnHandy = New-RibbonBtn $secPowerFlow (S 'BtnHandy') $script:Actions.Handy -Height 24
# Fit both buttons above the section label; preserve the existing button heights.
$ribBtnTechnicianAgent.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 1)
$ribBtnHandy.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 1)
$ribBtnTechnicianAgent.BackColor = [System.Drawing.Color]::FromArgb(14, 62, 54)
$ribBtnTechnicianAgent.ForeColor = [System.Drawing.Color]::FromArgb(110, 240, 205)
$ribBtnTechnicianAgent.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(40, 175, 145)
# Одна кнопка «ИИ-агент» из двух половин: слева Claude (оранжевая), справа GPT (чёрная).
$ribBtnTechnicianAgent.BackColor = [System.Drawing.Color]::FromArgb(150, 70, 20)
$ribBtnTechnicianAgent.ForeColor = [System.Drawing.Color]::FromArgb(255, 225, 195)
$ribBtnTechnicianAgent.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(235, 130, 55)
$ribBtnTechnicianGpt.BackColor = [System.Drawing.Color]::FromArgb(8, 8, 8)
$ribBtnTechnicianGpt.ForeColor = [System.Drawing.Color]::FromArgb(235, 235, 235)
$ribBtnTechnicianGpt.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(120, 120, 120)
$agentRowIndex = $secPowerFlow.Controls.GetChildIndex($ribBtnTechnicianAgent)
$agentRow = New-Object System.Windows.Forms.TableLayoutPanel
$agentRow.ColumnCount = 2; $agentRow.RowCount = 1
[void]$agentRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 50)))
[void]$agentRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 50)))
$agentRow.Size = New-Object System.Drawing.Size($ribBtnTechnicianAgent.Width, $ribBtnTechnicianAgent.Height)
$agentRow.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 1)
$agentRow.Padding = New-Object System.Windows.Forms.Padding(0)
$secPowerFlow.Controls.Remove($ribBtnTechnicianAgent); $secPowerFlow.Controls.Remove($ribBtnTechnicianGpt)
foreach ($half in @($ribBtnTechnicianAgent, $ribBtnTechnicianGpt)) { $half.Dock = 'Fill'; $half.Margin = New-Object System.Windows.Forms.Padding(0) }
$agentRow.Controls.Add($ribBtnTechnicianAgent, 0, 0); $agentRow.Controls.Add($ribBtnTechnicianGpt, 1, 0)
$secPowerFlow.Controls.Add($agentRow); $secPowerFlow.Controls.SetChildIndex($agentRow, $agentRowIndex)
$tooltip.SetToolTip($ribBtnTechnicianGpt, (S 'TipTechnicianGpt'))
$ribBtnHandy.BackColor = [System.Drawing.Color]::FromArgb(66, 30, 52)
$ribBtnHandy.ForeColor = [System.Drawing.Color]::FromArgb(248, 160, 200)
$ribBtnHandy.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(205, 105, 155)
$tooltip.SetToolTip($ribBtnTechnicianAgent, (S 'TipTechnicianAgent'))
$tooltip.SetToolTip($ribBtnHandy, (S 'TipHandy'))
$tooltip.SetToolTip($ribBtnBiosBeep, (S 'TipBiosBeep')); $tooltip.SetToolTip($ribBtnLaptopKeys, (S 'TipLaptopKeys')); $tooltip.SetToolTip($ribBtnWindowsErrors, (S 'TipWindowsErrors')); $tooltip.SetToolTip($ribBtnReboot, (S 'TipRebootNow')); $tooltip.SetToolTip($ribBtnShutdown, (S 'TipShutdownNow')); $tooltip.SetToolTip($ribBtnMas, (S 'TipMas'))

# Авторасчёт ширины формы по реальному содержимому ribbon
$form.Add_Shown({
    [System.Windows.Forms.Application]::DoEvents()
    $ribbonWidth = ($ribbonFlow.Controls | Measure-Object -Property Width -Sum).Sum
    $needed = $ribbonWidth + 20  # +20px запас на border/scrollbar
    if ($form.Width -lt $needed) {
        $form.Width = $needed
        $form.MinimumSize = New-Object System.Drawing.Size($needed, $form.MinimumSize.Height)
    }
})

# ==========================================================================
# Сборка Controls.Add (порядок критичен для Dock layout)
# ==========================================================================
$form.Controls.Add($logContainer)   # Fill — первым = обрабатывается последним
$form.Controls.Add($ribbonPanel)    # Top
$form.Controls.Add($footerPanel)    # Bottom — последним = обрабатывается первым

# ==========================================================================
# Переключение языка
# ==========================================================================
function Update-UILanguage {
    # Футер
    $langBtn.Text       = S 'LangBtn'
    $copyModeCheck.Text = S 'CopyMode'
    $clearBtn.Text      = S 'ClearLog'
    $downloadLogBtn.Text = S 'DownloadLog'
    $screenshotBtn.Text  = S 'BtnScreenshot'
    $exitBtn.Text       = S 'Exit'
    $tooltip.SetToolTip($downloadLogBtn, (S 'TipDownloadLog'))
    $tooltip.SetToolTip($screenshotBtn,  (S 'TipScreenshot'))
    $clientBtn.Text      = S 'BtnClient'
    $tooltip.SetToolTip($clientBtn,  (S 'TipClient'))
    $form.Text          = Get-WindowTitle
    # Уже известный статус при смене языка не теряем
    if ($script:LastBadgeStatus) { Update-StatusBadge $script:LastBadgeStatus } else { $statusBadge.Text = S 'StatusUnknown' }
    # Ribbon — секции
    $secInfoLbl.Text    = S 'RibSecInfo';    $secKeyLbl.Text  = S 'RibSecKey'
    $secEdLbl.Text      = S 'RibSecEdition'; $secActLbl.Text  = S 'RibSecActivation'
    $secSysLbl.Text     = S 'RibSecSysprep'; $secToolsLbl.Text = S 'RibSecTools'
    $secHwLbl.Text = S 'RibSecHardware'; $secPowerLbl.Text = S 'RibSecSystem'
    # Ribbon — кнопки
    $ribBtnStatus.Text   = S 'BtnShowStatus';   $ribBtnShowKey.Text  = S 'BtnShowKey'
    $ribBtnRefresh.Text  = S 'BtnRefreshBadge'; $ribBtnAbout.Text = S 'BtnAbout'; $ribBtnInstall.Text  = S 'BtnInstallKey'
    $ribBtnTroubleshoot.Text = S 'BtnTroubleshootActivation'
    $ribBtnRemove.Text   = S 'BtnRemoveKey';   $ribBtnUpNormal.Text = S 'BtnUpgradeNormal'
    $ribBtnUpAudit.Text  = S 'BtnUpgradeAudit';  $ribBtnUpW11.Text    = S 'BtnUpgradeW11'
    $ribBtnTokens.Text   = S 'BtnResetTokens';   $ribBtnDti.Text      = S 'BtnGetDti'
    $ribBtnPortal.Text   = S 'BtnActivationPortal'; $ribBtnCid.Text      = S 'BtnApplyCid';      $ribBtnSysGui.Text   = S 'BtnSysprepGui'
    $ribBtnSysGen.Text   = S 'BtnSysprepGen';    $ribBtnActServer.Text = S 'BtnCheckActivationServer'
    $ribBtnShareDrive.Text = S 'BtnShareDrive';  $ribBtnConnectDrive.Text = S 'BtnConnectDrive'; $ribBtnShareInfo.Text = S 'BtnShareInfo'
    $ribBtnRestore.Text  = S 'BtnCreateRestorePoint'; $ribBtnBitLocker.Text = S 'BtnBitLocker'
    $ribBtnNetwork.Text  = S 'BtnNetworkTools'
    $ribBtnAppx.Text = S 'BtnAppxCleanup'; $ribBtnOemInfo.Text = S 'BtnOemInfo'; $ribBtnRenameJoin.Text = S 'BtnRenameJoin'; $ribBtnAutopilot.Text = S 'BtnAutopilotHash'
    $ribBtnDiag.Text = S 'BtnDiagnostics'
    $ribBtnCpuGpu.Text = S 'BtnCpuGpuDiag'
    $ribBtnDismHealth.Text = S 'BtnDismHealthShort'; $ribBtnExpandDisk.Text = S 'BtnExpandDisk'
    $tooltip.SetToolTip($ribBtnExpandDisk, (S 'TipExpandDisk'))
    $script:ribBtnDismRestore.Text = S 'BtnDismRestoreShort'
    $ribBtnHwReport.Text = S 'BtnHardwareReport'; $ribBtnExportDrivers.Text = S 'BtnExportDrivers'
    $ribBtnInstallDrivers.Text = S 'BtnInstallDriversShort'; $ribBtnDriverUpdate.Text = S 'BtnDriverUpdate'; $ribBtnStorageCheck.Text = S 'BtnStorageCheck'; $ribBtnTpmSecureBoot.Text = S 'BtnTpmSecureBoot'
    $ribBtnReboot.Text   = S 'RibBtnRebootNow';  $ribBtnShutdown.Text = S 'RibBtnShutdownNow'; $ribBtnMas.Text = S 'RibBtnMas'
    # Tooltips
    @($ribBtnStatus) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipShowStatus')) }
    @($ribBtnShowKey) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipShowKey')) }
    @($ribBtnRefresh) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipRefreshBadge')) }
    @($ribBtnAbout) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipAbout')) }
    @($ribBtnInstall) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipInstallKey')) }
    @($ribBtnRemove) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipRemoveKey')) }
    @($ribBtnUpNormal) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipUpgradeNormal')) }
    @($ribBtnUpAudit) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipUpgradeAudit')) }
    @($ribBtnUpW11) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipUpgradeW11')) }
    @($ribBtnTokens) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipResetTokens')) }
    @($ribBtnDti) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipGetDti')) }
    @($ribBtnPortal) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipActivationPortal')) }
    @($ribBtnCid) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipApplyCid')) }
    @($ribBtnSysGui) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipSysprepGui')) }
    @($ribBtnSysGen) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipSysprepGen')) }
    @($ribBtnShareDrive) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipShareDrive')) }
    @($ribBtnConnectDrive) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipConnectDrive')) }
    @($ribBtnShareInfo) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipShareInfo')) }
    @($ribBtnNetwork) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipNetworkTools')) }
    @($ribBtnActServer) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipCheckActivationServer')) }
    @($ribBtnRestore) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipCreateRestorePoint')) }
    @($ribBtnBitLocker) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipBitLocker')) }
    @($ribBtnAppx) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipAppxCleanup')) }
    @($ribBtnOemInfo) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipOemInfo')) }
    @($ribBtnRenameJoin) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipRenameJoin')) }
    @($ribBtnAutopilot) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipAutopilotHash')) }
    @($ribBtnDiag) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipDiagnostics')) }
    @($ribBtnCpuGpu) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipCpuGpuDiag')) }
    @($ribBtnDismHealth) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipDismHealth')) }
    $tooltip.SetToolTip($script:ribBtnDismRestore, (S 'TipDismRestore'))
    @($ribBtnHwReport) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipHardwareReport')) }
    @($ribBtnExportDrivers) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipExportDrivers')) }
    @($ribBtnInstallDrivers) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipInstallDrivers')) }
    $tooltip.SetToolTip($ribBtnDriverUpdate, (S 'TipDriverUpdate'))
    @($ribBtnStorageCheck) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipStorageCheck')) }
    @($ribBtnTpmSecureBoot) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipTpmSecureBoot')) }
    @($ribBtnReboot) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipRebootNow')) }
    @($ribBtnShutdown) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipShutdownNow')) }
    @($ribBtnMas) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipMas')) }
    $ribBtnMasLocal.Text = S 'BtnMasLocal'
    $tooltip.SetToolTip($ribBtnMasLocal, (S 'TipMasLocal'))
    $ribBtnBiosBeep.Text = S 'BtnBiosBeep'
    @($ribBtnBiosBeep) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipBiosBeep')) }
    $ribBtnLaptopKeys.Text = S 'BtnLaptopKeys'
    @($ribBtnLaptopKeys) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipLaptopKeys')) }
    $ribBtnWindowsErrors.Text = S 'BtnWindowsErrors'
    @($ribBtnWindowsErrors) | ForEach-Object { $tooltip.SetToolTip($_, (S 'TipWindowsErrors')) }
    $ribBtnClassic.Text = S 'BtnClassicTools'
    $ribBtnTechnicianAgent.Text = S 'BtnTechnicianAgent'
    $ribBtnTechnicianGpt.Text = S 'BtnTechnicianGpt'
    $tooltip.SetToolTip($ribBtnTechnicianGpt, (S 'TipTechnicianGpt'))
    $ribBtnHandy.Text = S 'BtnHandy'
    $tooltip.SetToolTip($ribBtnTechnicianAgent, (S 'TipTechnicianAgent'))
    $tooltip.SetToolTip($ribBtnHandy, (S 'TipHandy'))
    $tooltip.SetToolTip($ribBtnClassic, (S 'TipClassicTools'))
    Update-RearmBtnText
    $tooltip.SetToolTip($langBtn, (S 'TipLangBtn')); $tooltip.SetToolTip($copyModeCheck, (S 'TipCopyMode'))
}

$langBtn.Add_Click({
    $script:Lang = if ($script:Lang -eq 'RU') { 'EN' } else { 'RU' }
    Update-UILanguage
})
$tooltip.SetToolTip($langBtn, (S 'TipLangBtn'))

# ==========================================================================
# Обновление через интернет (v8.31)
# Открытый репозиторий хранит готовые версии. latest.json = { payload, signature }: payload — base64 списка файлов
# с SHA256, signature — подпись RSA закрытым ключом, которого нет ни в одном репозитории. Сначала подпись, потом всё
# остальное; файлы проверяются в памяти до записи на диск. Публикует tools\publish-update.ps1.
# ==========================================================================
$script:UpdateRepo = 'pcmaster4u/windows-helper-releases'
$script:UpdateBaseUrl = "https://raw.githubusercontent.com/$script:UpdateRepo/main"
$script:UpdatePublicKey = '<RSAKeyValue><Modulus>l1LSAKdKptQ3xEtG38S1sLxrOnGZUzKMYdG7r/IkGlIfwKfsXkNnWqZail2tciRup9t+fNzopbFqDE3F5BxwG9rDCEGfytpLs0hs6noC2wrqk6+IqVZKQT/I/9K/OgRYFOSV4BII9lWvQXbKS3H+DoBluZy+0UZcVdnYFAE3Lhf2bAVaZZYE74aqKQF2yhuWJBKYjyycQ4XbmSKiBtfhwJ0UFvaeXZDHTDa2ispBHSlu+cIA1xP1wWNiaymLMfxaq7Jj8b7DfM18y61kiUu68hdQWEAxcLLpgeg3TM2Esig2htXc9lxLf8VfAOX+jB02zXJzmFR3AdPuRa6yifshBUP4k4qevMsIUf7W3YI0dg67j3DaZOmAEmJEvO0APXgwni77SUqLH9Zu4KzUH6jPbqy85MeikEbyXPTZwF6sLRjPkGoP5hT2iocFf12PYEwllh/EXLDvGikQFDlekKYjdMU7lAGzP6KNBsQd3rlylGUL+0S+9SkOKBWg9K4l8JBl</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'

function Get-UpdateBytes {
    # Скачивание в память с ограничением размера; перенаправления не нужны и запрещены
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][int]$MaxBytes)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $req = [Net.HttpWebRequest][Net.WebRequest]::Create($Url)
    $req.UserAgent = 'WindowsHelper'; $req.AllowAutoRedirect = $false
    $req.Timeout = 10000; $req.ReadWriteTimeout = 15000
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $req.CachePolicy = New-Object Net.Cache.RequestCachePolicy([Net.Cache.RequestCacheLevel]::NoCacheNoStore)
    $resp = $req.GetResponse()
    try {
        if ([int]$resp.StatusCode -ne 200) { throw "HTTP $([int]$resp.StatusCode)" }
        $stream = $resp.GetResponseStream()
        $mem = New-Object IO.MemoryStream
        $buf = New-Object byte[] 65536
        while (($n = $stream.Read($buf, 0, $buf.Length)) -gt 0) {
            $mem.Write($buf, 0, $n)
            if ($mem.Length -gt $MaxBytes) { throw "Ответ больше $MaxBytes байт: $Url" }
            # ReadWriteTimeout — на каждое чтение; общий предел нужен отдельно
            if ($watch.Elapsed.TotalSeconds -gt 180) { throw "Слишком медленная сеть: $Url" }
        }
        return , $mem.ToArray()
    } finally { $resp.Close() }
}

function Get-UpdateHash {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

function Read-UpdateManifest {
    # Любое отклонение — исключение. Возвращает Version и Files, которым можно верить
    param([Parameter(Mandatory)][byte[]]$Bytes, [Parameter(Mandatory)][string]$PublicKeyXml)
    $box = [Text.Encoding]::UTF8.GetString($Bytes) | ConvertFrom-Json
    $payload = [Convert]::FromBase64String([string]$box.payload)
    $signature = [Convert]::FromBase64String([string]$box.signature)
    $rsa = New-Object Security.Cryptography.RSACryptoServiceProvider
    try {
        $rsa.PersistKeyInCsp = $false
        $rsa.FromXmlString($PublicKeyXml)
        if (-not $rsa.VerifyData($payload, 'SHA256', $signature)) { throw 'Подпись обновления не совпала.' }
    } finally { $rsa.Dispose() }

    $m = [Text.Encoding]::UTF8.GetString($payload) | ConvertFrom-Json
    if ([string]$m.product -cne 'WindowsHelper') { throw 'Это обновление не для Helper.' }
    if ([string]$m.version -notmatch '\A\d{1,4}\.\d{1,4}\z') { throw 'Неверный номер версии в обновлении.' }
    $files = @($m.files)
    $names = @{}
    foreach ($f in $files) {
        # Только имя файла, без папок: обновление не может выйти за пределы папки Helper
        if ([string]$f.name -notmatch '\A[A-Za-z0-9][A-Za-z0-9-]{0,60}\.(ps1|cmd|bat)\z') { throw "Недопустимое имя файла в обновлении: $($f.name)" }
        if ($names.ContainsKey([string]$f.name)) { throw "Файл указан дважды: $($f.name)" }
        $names[[string]$f.name] = $true
        if ([string]$f.sha256 -cnotmatch '\A[0-9a-f]{64}\z') { throw "Нет контрольной суммы: $($f.name)" }
        if ([long]$f.size -lt 1 -or [long]$f.size -gt 20MB) { throw "Недопустимый размер: $($f.name)" }
    }
    if (-not $names.ContainsKey('helper-gui.ps1') -or -not $names.ContainsKey('helper.bat')) { throw 'В обновлении не хватает основных файлов.' }
    return [pscustomobject]@{ Version = [string]$m.version; Files = $files }
}

function Find-HelperUpdate {
    # $null — новее ничего нет. Старая подписанная версия тоже «ничего нет»: откатить Helper через обновление нельзя
    param([Parameter(Mandatory)][string]$BaseUrl, [Parameter(Mandatory)][string]$PublicKeyXml, [Parameter(Mandatory)][string]$CurrentVersion)
    $m = Read-UpdateManifest -Bytes (Get-UpdateBytes -Url "$BaseUrl/latest.json" -MaxBytes 65536) -PublicKeyXml $PublicKeyXml
    if ([version]$m.Version -le [version]($CurrentVersion.TrimStart('v'))) { return $null }
    return $m
}

function Save-HelperUpdate {
    # Скачать изменившиеся файлы, проверить все, и только потом менять
    # $Sync: пока качается, обновление можно отменить; после Replacing = $true окно ждёт конца замены
    param([Parameter(Mandatory)]$Manifest, [Parameter(Mandatory)][string]$BaseUrl, [Parameter(Mandatory)][string]$Dir, [Parameter(Mandatory)][hashtable]$Sync)
    $new = [ordered]@{}
    foreach ($f in $Manifest.Files) {
        $path = Join-Path $Dir $f.name
        if ([IO.File]::Exists($path) -and (Get-UpdateHash ([IO.File]::ReadAllBytes($path))) -ceq $f.sha256) { continue }
        $bytes = Get-UpdateBytes -Url "$BaseUrl/v$($Manifest.Version)/$($f.name)" -MaxBytes ([int]$f.size)
        if ($bytes.Length -ne [long]$f.size -or (Get-UpdateHash $bytes) -cne $f.sha256) { throw "Скачанный файл не совпал с контрольной суммой: $($f.name)" }
        # Иначе Helper после обновления снова предлагал бы ту же версию
        if ($f.name -eq 'helper-gui.ps1' -and [Text.Encoding]::UTF8.GetString($bytes) -notmatch "(?m)^\`$script:ScriptVersion = 'v$([regex]::Escape($Manifest.Version))'") { throw 'Версия внутри helper-gui.ps1 не совпала с обновлением.' }
        $new[[string]$f.name] = $bytes
    }
    [Threading.Monitor]::Enter($Sync.SyncRoot)
    try { if ($Sync.Cancel) { throw 'Обновление отменено.' }; $Sync.Replacing = $true } finally { [Threading.Monitor]::Exit($Sync.SyncRoot) }
    if ($new.Count -gt 0) { Install-UpdateFiles -Dir $Dir -Files $new }
    # Запасные копии, в том числе от прошлой оборванной попытки, больше не нужны
    foreach ($f in $Manifest.Files) { foreach ($x in 'upd-old', 'upd-new') { try { [IO.File]::Delete((Join-Path $Dir "$($f.name).$x")) } catch { } } }
    return $new.Count
}

function Move-UpdateFile {
    # Замена одним переименованием: под именем файла всегда лежит либо прежний, либо новый, даже если выдернуть диск
    param([Parameter(Mandatory)][string]$From, [Parameter(Mandatory)][string]$To)
    if (-not ('HelperUpdateNative' -as [type])) {
        Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class HelperUpdateNative { [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool MoveFileEx(string from, string to, uint flags); }'
    }
    # 1 = заменить существующий, 8 = дождаться записи на диск
    if (-not [HelperUpdateNative]::MoveFileEx($From, $To, 9)) {
        throw "$([IO.Path]::GetFileName($To)): $((New-Object ComponentModel.Win32Exception([Runtime.InteropServices.Marshal]::GetLastWin32Error())).Message)"
    }
}

function Install-UpdateFiles {
    # Все файлы или ни одного: новые пишутся рядом и перечитываются, затем замена; сбой — прежние возвращаются
    param([Parameter(Mandatory)][string]$Dir, [Parameter(Mandatory)][Collections.IDictionary]$Files)
    # helper-gui.ps1 последним: по нему видно версию. Оборвалось раньше — при следующем запуске обновление предложится снова
    $names = @($Files.Keys | Where-Object { $_ -ne 'helper-gui.ps1' }) + @($Files.Keys | Where-Object { $_ -eq 'helper-gui.ps1' })
    $done = New-Object System.Collections.ArrayList
    try {
        foreach ($n in $names) {
            $tmp = Join-Path $Dir "$n.upd-new"
            $fs = New-Object IO.FileStream($tmp, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
            try { $fs.Write($Files[$n], 0, $Files[$n].Length); $fs.Flush($true) } finally { $fs.Dispose() }
            if ((Get-UpdateHash ([IO.File]::ReadAllBytes($tmp))) -cne (Get-UpdateHash $Files[$n])) { throw "Файл записался с ошибкой: $n" }
        }
        foreach ($n in $names) {
            $path = Join-Path $Dir $n; $old = ''
            if ([IO.File]::Exists($path)) {
                $old = "$path.upd-old"
                if ([IO.File]::Exists($old)) { [IO.File]::SetAttributes($old, 'Normal') }
                [IO.File]::SetAttributes($path, 'Normal')
                [IO.File]::Copy($path, $old, $true)
            }
            Move-UpdateFile -From "$path.upd-new" -To $path
            [void]$done.Add(@{ Path = $path; Old = $old })
        }
    } catch {
        $reason = $_.Exception.Message
        $lost = @(); $keep = @()
        for ($i = $done.Count - 1; $i -ge 0; $i--) {
            $d = $done[$i]
            try { if ($d.Old) { Move-UpdateFile -From $d.Old -To $d.Path } else { [IO.File]::Delete($d.Path) } }
            catch { $lost += [IO.Path]::GetFileName($d.Path); $keep += $d.Old }
        }
        foreach ($n in $names) { foreach ($x in "$n.upd-new", "$n.upd-old") { $x = Join-Path $Dir $x; if ($keep -notcontains $x) { try { [IO.File]::Delete($x) } catch { } } } }
        if ($lost.Count) { throw "$reason Не вернулись на место: $($lost -join ', ') — прежние лежат рядом с окончанием .upd-old." }
        throw $reason
    }
}

function Start-UpdateJob {
    # Сеть и диск — в фоне, окно не ждёт
    param([Parameter(Mandatory)][string]$Command, [Parameter(Mandatory)][hashtable]$Parameters)
    $defs = "`$ErrorActionPreference = 'Stop'`n" + (@('Get-UpdateBytes', 'Get-UpdateHash', 'Read-UpdateManifest', 'Find-HelperUpdate', 'Save-HelperUpdate', 'Move-UpdateFile', 'Install-UpdateFiles') |
        ForEach-Object { "function $_ {`n$((Get-Command -Name $_ -CommandType Function -ErrorAction Stop).Definition)`n}`n" } | Out-String)
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($defs + "`n`$p = `$args[1]; & `$args[0] @p").AddArgument($Command).AddArgument($Parameters)
    return @{ PS = $ps; Async = $ps.BeginInvoke() }
}

function Receive-UpdateJob {
    # Ошибка из фона приходит сюда исключением
    param([Parameter(Mandatory)]$Job)
    try { return @($Job.PS.EndInvoke($Job.Async)) | Where-Object { $null -ne $_ } | Select-Object -Last 1 }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; throw $e.Message }
    finally { $Job.PS.Dispose() }
}

function Confirm-HelperUpdate {
    param([Parameter(Mandatory)]$Update)
    $q = "$(T 'Вышла новая версия Helper:' 'A new Helper version is available:') v$($Update.Version)`n$(T 'Сейчас:' 'Current:') $script:ScriptVersion`n`n$(T 'Обновить сейчас? Helper перезапустится сам.' 'Update now? Helper will restart by itself.')"
    return ([System.Windows.Forms.MessageBox]::Show($form, $q, (T 'Обновление Helper' 'Helper update'), [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question) -eq 'Yes')
}

function Start-UpdatedHelper {
    # Не Start-Process: он принимает [ ] в пути за шаблон
    $psi = New-Object System.Diagnostics.ProcessStartInfo (Join-Path $script:HelperDir 'helper.bat')
    $psi.WorkingDirectory = $script:HelperDir; $psi.UseShellExecute = $true
    [void][System.Diagnostics.Process]::Start($psi)
}

function Invoke-HelperUpdate {
    param([Parameter(Mandatory)]$Update)
    foreach ($b in $script:actionButtons) { $b.Enabled = $false }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $sync = [hashtable]::Synchronized(@{ Cancel = $false; Replacing = $false })
    $script:UpdateSync = $sync
    $ok = $false
    try {
        Write-Log "$(T 'Скачиваю обновление Helper' 'Downloading Helper update') v$($Update.Version)..." -Level Step
        $job = Start-UpdateJob -Command 'Save-HelperUpdate' -Parameters @{ Manifest = $Update; BaseUrl = $script:UpdateBaseUrl; Dir = $script:HelperDir; Sync = $sync }
        $script:UpdateJob = $job
        while (-not $job.Async.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50
            if ($sync.Cancel) { return }   # окно закрыли во время скачивания: процесс завершит конец скрипта
        }
        $script:UpdateJob = $null
        [void](Receive-UpdateJob -Job $job)
        $ok = $true
    } catch {
        Write-Log "$(T 'Обновление не установлено, работает прежняя версия:' 'The update was not installed, the current version stays:') $($_.Exception.Message)" -Level Error
    } finally {
        $script:UpdateSync = $null
        foreach ($b in $script:actionButtons) { $b.Enabled = $true }
        Update-DismRepairButton
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
    if (-not $ok) { return }
    try {
        Start-UpdatedHelper
        $form.Close()
    } catch { Write-Log "$(T 'Обновление установлено. Закрой Helper и запусти его заново.' 'The update is installed. Close Helper and start it again.') $($_.Exception.Message)" -Level Warn }
}

function Start-UpdateCheck {
    # Папка проекта (рядом с src лежит .git) обновляется через git, а не отсюда
    $parent = Split-Path -Parent $script:HelperDir
    if ($parent -and (Test-Path -LiteralPath (Join-Path $parent '.git'))) { return }
    $script:UpdateFound = $null
    $script:UpdateJob = Start-UpdateJob -Command 'Find-HelperUpdate' -Parameters @{ BaseUrl = $script:UpdateBaseUrl; PublicKeyXml = $script:UpdatePublicKey; CurrentVersion = $script:ScriptVersion }
    $script:UpdateTimer = New-Object System.Windows.Forms.Timer
    $script:UpdateTimer.Interval = 400
    $script:UpdateTimer.Add_Tick({
        try {
            if ($script:UpdateJob) {
                if (-not $script:UpdateJob.Async.IsCompleted) { return }
                $job = $script:UpdateJob; $script:UpdateJob = $null
                $script:UpdateFound = Receive-UpdateJob -Job $job
                if (-not $script:UpdateFound) { $script:UpdateTimer.Stop(); Write-Log (T 'Обновление Helper: установлена последняя версия.' 'Helper update: this is the latest version.') -Level Muted; return }
            }
            # Не перебивать работу: спрашиваем, когда нет открытых окон и действий
            if ($script:LogPumping -or -not $form.CanFocus -or -not $script:actionButtons[0].Enabled) { return }
            $script:UpdateTimer.Stop()
            if (Confirm-HelperUpdate -Update $script:UpdateFound) { Invoke-HelperUpdate -Update $script:UpdateFound }
            else { Write-Log "$(T 'Обновление отложено до следующего запуска:' 'Update postponed until the next start:') v$($script:UpdateFound.Version)" -Level Muted }
        } catch {
            $script:UpdateTimer.Stop()
            Write-Log "$(T 'Обновление Helper не проверено:' 'Helper update was not checked:') $($_.Exception.Message)" -Level Muted
        }
    })
    $script:UpdateTimer.Start()
}

# ==========================================================================
# Стартовый лог + загрузка макета
# ==========================================================================
Write-Log "Activation and Sysprep Helper $script:ScriptVersion"
Write-Log "$(S 'LogUser') $env:USERNAME    $(S 'LogHost') $env:COMPUTERNAME    $(S 'LogPSVer') $($PSVersionTable.PSVersion)" -Level Muted
Write-Log "$($script:Strings.RU.LogReady) / $($script:Strings.EN.LogReady)"
Write-Log ''

# Обновляем счётчик rearm при старте
$form.Add_Shown({
    Update-RearmBtnText
    $script:screenshotHK = New-Object HelperScreenshotHK
    $script:screenshotHK.Register()
    $script:screenshotHK.add_Triggered({ Take-Screenshot })
    try { Start-UpdateCheck } catch { Write-Log "$(T 'Обновление Helper не проверено:' 'Helper update was not checked:') $($_.Exception.Message)" -Level Muted }
})
# Обновление: пока качается — закрытие его отменяет; пока заменяются файлы (доли секунды) — окно не закрываем
$form.Add_FormClosing({
    param($sender, $e)
    $sync = $script:UpdateSync
    if (-not $sync) { return }
    [Threading.Monitor]::Enter($sync.SyncRoot)
    try { if ($sync.Replacing) { $e.Cancel = $true } else { $sync.Cancel = $true } } finally { [Threading.Monitor]::Exit($sync.SyncRoot) }
})
$form.Add_FormClosed({
    if ($script:UpdateTimer) { $script:UpdateTimer.Stop() }
    if ($script:screenshotHK) { $script:screenshotHK.Unregister() }
})

[void]$form.ShowDialog()
$form.Dispose()
# Сетевой запрос в фоне держал бы консоль открытой до своего тайм-аута
if ($script:UpdateJob -and -not $script:UpdateJob.Async.IsCompleted) { [Environment]::Exit(0) }

