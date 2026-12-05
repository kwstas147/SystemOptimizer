#Requires -Version 5.1
<#
    ULTIMATE SYSTEM OPTIMIZER - v7 (GUI Edition)
    Γραφική έκδοση του optimizer.bat: διαλέγετε με κουτάκια τι θα καθαριστεί.
    Νέο στην v7:
     - Ελληνικά / English (κουμπί στην κεφαλίδα).
     - Σελίδα «Μεγάλα αρχεία & node_modules».
     - Σελίδα «Ιστορικό» με γράφημα του χώρου που ελευθερώθηκε.
     - Νέες κατηγορίες: Discord, Spotify, Teams, NuGet, Yarn, Flutter pub-cache,
       συμπίεση δίσκων WSL/Docker, Windows.old, crash dumps, Prefetch.
     - Σκοτεινό / φωτεινό θέμα.
    Κωδικοποίηση αρχείου: UTF-8 με BOM (απαραίτητο για τα ελληνικά στο PowerShell 5.1).
    Εκκίνηση: διπλό κλικ στο "Start-Optimizer.bat" (ζητά μόνο του δικαιώματα Διαχειριστή).
#>
param(
    [string]$DataDir,    # φάκελος για ρυθμίσεις/ιστορικό/log (το δίνει το .exe)
    [string]$IconPath    # αρχείο για το εικονίδιο του παραθύρου (το .exe)
)

# ============================================================
#  Ανύψωση σε Διαχειριστή / Elevation
# ============================================================
$SelfPath = $PSCommandPath
if (-not $SelfPath) { $SelfPath = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName }

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
    try {
        if ($SelfPath -like '*.ps1') {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$SelfPath`"",
                '-DataDir', "`"$DataDir`"", '-IconPath', "`"$IconPath`"")
        } else {
            Start-Process -FilePath $SelfPath -Verb RunAs
        }
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show("Απαιτούνται δικαιώματα Διαχειριστή.`nAdministrator rights are required.", 'System Optimizer', 'OK', 'Error')
    }
    exit
}

$BaseDir = if ($DataDir -and (Test-Path -LiteralPath $DataDir)) { $DataDir.TrimEnd('\') }
           elseif ($PSScriptRoot) { $PSScriptRoot } else { [AppDomain]::CurrentDomain.BaseDirectory.TrimEnd('\') }

# Αρχεία δίπλα στο script, αλλιώς σε %TEMP% / %LOCALAPPDATA%
function Get-WritablePath([string]$name, [string]$fallbackDir) {
    $p = Join-Path $BaseDir $name
    try { [IO.File]::AppendAllText($p, ''); return $p } catch { return (Join-Path $fallbackDir $name) }
}
$LogPath      = Get-WritablePath 'optimizer_log.txt' $env:TEMP
$SettingsPath = Get-WritablePath 'SystemOptimizer.settings.json' $env:LOCALAPPDATA
$HistoryPath  = Get-WritablePath 'SystemOptimizer.history.json' $env:LOCALAPPDATA

function Read-JsonFile([string]$p) {
    try {
        if ((Get-Item -LiteralPath $p -ErrorAction Stop).Length -gt 0) {
            return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json)
        }
    } catch { }
    return $null
}
$Settings = Read-JsonFile $SettingsPath

$InitialLang = if ($Settings -and @('el', 'en') -contains $Settings.Lang) { $Settings.Lang }
               elseif ((Get-Culture).TwoLetterISOLanguageName -eq 'el') { 'el' } else { 'en' }

# --- Κοινή κατάσταση UI <-> worker ---
$sync = [hashtable]::Synchronized(@{
    Queue        = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    Cancel       = $false
    Lang         = $InitialLang
    Mode         = ''
    Items        = @()
    Names        = @{}
    ProjectsRoot = ''
    KillList     = ''
    ScanRoot     = ''
    MinBytes     = [int64]0
    DeleteList   = @()
    UseRecycle   = $true
    LogPath      = $LogPath
    EmptyDir     = (Join-Path $env:LOCALAPPDATA 'SysOptimizer_empty')
})

# ============================================================
#  ΚΕΙΜΕΝΑ / STRINGS (el + en) - κοινά για UI και worker
# ============================================================
$LangCore = @'
$Str = @{
  el = @{
    'grp.win' = 'Windows'; 'grp.repair' = 'Επισκευή & Συντήρηση'; 'grp.ide' = 'IDE & Επεξεργαστές κώδικα'; 'grp.dev' = 'Εργαλεία ανάπτυξης'
    'grp.web' = 'Φυλλομετρητές'; 'grp.app' = 'Εφαρμογές'; 'grp.custom' = 'Δικοί μου φάκελοι'
    'nav.clean' = 'Καθαρισμός'; 'nav.big' = 'Μεγάλα αρχεία & node_modules'; 'nav.hist' = 'Ιστορικό'
    'btn.stop' = 'Διακοπή'; 'btn.log' = 'Αρχείο καταγραφής'; 'btn.all' = 'Όλα'; 'btn.none' = 'Κανένα'
    'btn.defaults' = 'Προεπιλογές'; 'btn.addDir' = '+ Φάκελος...'
    'btn.clean' = 'Καθαρισμός τώρα'; 'btn.scan' = 'Σάρωση μεγέθους'
    'btn.findBig' = 'Βρες μεγάλα αρχεία'; 'btn.findDev' = 'Βρες node_modules / venv'
    'btn.delSel' = 'Διαγραφή επιλεγμένων'; 'btn.openLoc' = 'Άνοιγμα θέσης'; 'btn.histClear' = 'Διαγραφή ιστορικού'
    'box.opt' = 'Ρυθμίσεις'; 'box.log' = 'Καταγραφή'
    'opt.projects' = 'Φάκελος projects:'; 'opt.kill' = 'Εφαρμογές για τερματισμό:'
    'status.ready' = 'Έτοιμο.'
    'lbl.searchIn' = 'Αναζήτηση σε:'; 'lbl.minSize' = 'Ελάχιστο μέγεθος (MB):'
    'big.hint' = 'Τικάρετε ό,τι θέλετε να διαγραφεί. Διπλό κλικ = άνοιγμα της θέσης στην Εξερεύνηση. Κλικ σε στήλη = ταξινόμηση.'
    'chk.recycle' = 'Αρχεία στον Κάδο (ασφαλέστερο)'
    'big.selected' = 'Επιλεγμένα: {0}  -  {1}'
    'col.path' = 'Διαδρομή'; 'col.size' = 'Μέγεθος'; 'col.modified' = 'Τελευταία αλλαγή'; 'col.type' = 'Τύπος'
    'col.date' = 'Ημερομηνία'; 'col.freed' = 'Ελευθερώθηκαν'; 'col.freeAfter' = 'Ελεύθερος χώρος μετά'
    'col.duration' = 'Διάρκεια'; 'col.tasks' = 'Εργασίες'; 'col.note' = 'Σημείωση'
    'tip.kill' = 'Ονόματα .exe χωρισμένα με κενό, κόμμα ή ερωτηματικό'
    'tip.scan' = 'Υπολογίζει πόσο χώρο πιάνει κάθε κατηγορία (δεν διαγράφει τίποτα)'
    'tip.findDev' = 'Βρίσκει node_modules, venv/.venv, __pycache__, .next, .nuxt, .turbo, .parcel-cache, .angular. Ξαναδημιουργούνται με npm install / pip install.'
    'tip.recycle' = 'Τα αρχεία πηγαίνουν στον Κάδο. Οι φάκελοι node_modules / venv διαγράφονται πάντα οριστικά (είναι χιλιάδες μικρά αρχεία).'
    'tip.lang' = 'Switch to English'
    'desc.custom' = 'Δικός σας φάκελος: αδειάζουν ΟΡΙΣΤΙΚΑ όλα τα περιεχόμενά του (όχι στον Κάδο). Ο ίδιος ο φάκελος διατηρείται.'
    'desc.wsl' = 'Εικονικοί δίσκοι που βρέθηκαν ({0}):'
    'desc.found' = 'Φάκελοι που βρέθηκαν ({0} από {1}):'
    'desc.more' = '  ... και {0} ακόμη'
    'desc.none' = '  (κανένας - δεν υπάρχει κάτι για καθάρισμα)'
    'done.summary' = "Ελευθερώθηκαν: {0}`nΕλεύθερος χώρος τώρα: {1}`nΧρόνος: {2}"
    'done.cleanOk' = 'Ο καθαρισμός ολοκληρώθηκε.'; 'done.cleanCancel' = 'Ο καθαρισμός διακόπηκε.'
    'done.delete' = 'Η διαγραφή ολοκληρώθηκε - ελευθερώθηκαν {0}.'
    'done.found' = 'Βρέθηκαν {0} αποτελέσματα.'
    'hist.sum' = 'Συνολικά ελευθερώθηκαν {0} σε {1} καθαρισμούς  -  μέσος όρος {2}'
    'hist.empty' = 'Δεν υπάρχει ακόμη ιστορικό. Μετά από κάθε καθαρισμό θα εμφανίζεται εδώ.'
    'hist.cancelled' = 'Διακόπηκε'
    'hist.clearConfirm' = 'Διαγραφή όλου του ιστορικού καθαρισμών;'; 'hist.title' = 'Ιστορικό'
    'chart.title' = 'Χώρος που ελευθερώθηκε ανά καθαρισμό (τελευταίοι 20)'
    'chart.empty' = 'Δεν υπάρχει ακόμη ιστορικό - κάντε έναν καθαρισμό.'
    'chart.tip' = "{0}`nΕλευθερώθηκαν: {1}`nΕλεύθερος χώρος μετά: {2}`nΔιάρκεια: {3}`nΕργασίες: {4}"
    'msg.protected' = "Ο φάκελος είναι προστατευμένος και δεν μπορεί να προστεθεί:`n{0}"; 'msg.protectedTitle' = 'Προστασία'
    'msg.addDir' = "Όταν είναι τικαρισμένος, ΟΛΑ τα περιεχόμενα του φακέλου θα διαγράφονται οριστικά:`n`n{0}`n`nΠροσθήκη;"
    'msg.addDirTitle' = 'Νέος φάκελος'
    'dlg.addDir' = 'Επιλέξτε φάκελο του οποίου τα περιεχόμενα θα αδειάζουν'
    'dlg.projects' = 'Φάκελος με τα Flutter / Android projects'
    'dlg.root' = 'Πού να γίνει η αναζήτηση;'
    'msg.noTasks' = 'Δεν έχετε επιλέξει καμία εργασία.'
    'msg.rootMissing' = 'Ο φάκελος αναζήτησης δεν υπάρχει.'
    'msg.checkFirst' = 'Τικάρετε πρώτα όσα θέλετε να διαγραφούν.'
    'msg.busy' = 'Εκτελείται εργασία. Για να μη μείνει κάτι μισό, η εφαρμογή κλείνει αφού ολοκληρωθεί το τρέχον βήμα. Το DISM και το SFC μπορεί να χρειαστούν αρκετά λεπτά.'
    'confirm.title' = 'Επιβεβαίωση'
    'warn.kill' = '⚠ Οι εφαρμογές της λίστας θα κλείσουν ΧΩΡΙΣ αποθήκευση.'
    'warn.dism' = '⚠ Το DISM διαρκεί 10-20 λεπτά.'
    'warn.repair' = '⚠ Οι εργασίες επισκευής δεν ελευθερώνουν χώρο. Το DISM RestoreHealth και το SFC διαρκούν έως 30 λεπτά το καθένα και δεν διακόπτονται στη μέση.'
    'warn.hiber' = '⚠ Απενεργοποιούνται η αδρανοποίηση και η γρήγορη εκκίνηση (επαναφορά: powercfg /hibernate on).'
    'warn.net' = '⚠ Η επαναφορά δικτύου θέλει επανεκκίνηση. Χάνονται στατικές IP και χειροκίνητες ρυθμίσεις DNS.'
    'note.dism' = '{0} πακέτα προς αφαίρεση, συνιστάται: {1}'
    'done.restart' = '⚠ Κάντε επανεκκίνηση του υπολογιστή για να ισχύσει η επαναφορά δικτύου.'
    'done.disks' = 'Δίσκοι: {0}.'
    'nav.diag' = 'Διαγνωστικά'
    'nav.repair' = 'Επισκευή'
    'rep.intro' = 'Ελέγχουν και επισκευάζουν τα Windows. Δεν ελευθερώνουν χώρο. Τικάρετε όσα θέλετε: η σειρά εκτέλεσης ρυθμίζεται αυτόματα και τα αποτελέσματα γράφονται στην καταγραφή (Ctrl+L).'
    'btn.repair' = 'Εκτέλεση επισκευών'
    'done.repairOk' = 'Οι εργασίες επισκευής ολοκληρώθηκαν.'
    'done.repairCancel' = 'Οι εργασίες επισκευής διακόπηκαν.'
    'done.repairSummary' = "Διάρκεια: {0}`nΤα αποτελέσματα είναι στην καταγραφή (Ctrl+L) και στο αρχείο καταγραφής."
    'diag.diskHint' = 'Οι τιμές έρχονται από τα S.M.A.R.T. των δίσκων. Φθορά: πόσο από τη ζωή του SSD έχει καταναλωθεί (0% = καινούργιος). «-»: ο δίσκος ή ο driver δεν αναφέρει την τιμή, κάτι συνηθισμένο σε USB δίσκους και RAID. Σφάλματα: μη διορθωμένα σφάλματα ανάγνωσης και εγγραφής.'
    'btn.diskRefresh' = 'Ανανέωση'
    'col.disk' = 'Δίσκος'; 'col.dtype' = 'Τύπος'; 'col.health' = 'Κατάσταση'; 'col.wear' = 'Φθορά'
    'col.temp' = 'Θερμοκρασία'; 'col.hours' = 'Ώρες λειτουργίας'; 'col.errors' = 'Σφάλματα'
    'health.ok' = 'Υγιής'; 'health.warn' = 'Προειδοποίηση'; 'health.bad' = 'Μη υγιής'
    'temp.fmt' = '{0} °C (μέγ. {1} °C)'
    'diag.toolsTitle' = 'Αναφορές & έλεγχοι'
    'diag.toolsHint' = 'Ανοίγουν δικά τους παράθυρα ή αναφορές. Δεν αλλάζουν ρυθμίσεις.'
    'btn.battery' = 'Αναφορά μπαταρίας'; 'btn.memtest' = 'Έλεγχος μνήμης RAM'
    'tip.battery' = 'powercfg /batteryreport: αναφορά HTML με τη χωρητικότητα σχεδιασμού, την τωρινή πλήρη χωρητικότητα (φθορά), τους κύκλους φόρτισης και το ιστορικό χρήσης της μπαταρίας.'
    'tip.memtest' = 'Windows Memory Diagnostic (mdsched): ελέγχει τη RAM κατά την επανεκκίνηση.'
    'msg.noBattery' = 'Δεν βρέθηκε μπαταρία σε αυτόν τον υπολογιστή.'
    'msg.batteryFail' = 'Η αναφορά μπαταρίας δεν δημιουργήθηκε (κωδικός {0}).'
    'msg.memtest' = "Ο έλεγχος της μνήμης γίνεται κατά την επανεκκίνηση και διαρκεί 10-20 λεπτά.`n`nΘα ανοίξει το «Διαγνωστικό μνήμης των Windows», όπου διαλέγετε «Επανεκκίνηση τώρα» (αποθηκεύστε πρώτα τη δουλειά σας) ή «Έλεγχος στην επόμενη εκκίνηση».`n`nΤο αποτέλεσμα εμφανίζεται ως ειδοποίηση μετά τη σύνδεση και στο Event Viewer (Αρχεία καταγραφής Windows > Σύστημα, προέλευση MemoryDiagnostics-Results)."
    'log.battery' = 'Αναφορά μπαταρίας: {0}'
    'warn.wsl' = '⚠ Το WSL θα κλείσει. Κλείστε πρώτα το Docker Desktop.'
    'warn.winold' = '⚠ Μετά τη διαγραφή του Windows.old δεν γίνεται επιστροφή στην προηγούμενη έκδοση Windows.'
    'warn.custom' = '⚠ Τα περιεχόμενα των δικών σας φακέλων διαγράφονται οριστικά.'
    'warn.browsers' = '⚠ Κλείστε τους φυλλομετρητές πριν συνεχίσετε.'
    'del.files' = '{0} αρχεία -> {1}'; 'del.toBin' = 'στον Κάδο Ανακύκλωσης'; 'del.permanent' = 'ΟΡΙΣΤΙΚΗ διαγραφή'
    'del.dirs' = '{0} φάκελοι -> ΟΡΙΣΤΙΚΗ διαγραφή (ξαναδημιουργούνται με npm install / pip install)'
    'del.title' = 'Επιβεβαίωση διαγραφής'
    'log.scanAll' = 'Σάρωση μεγέθους όλων των κατηγοριών...'
    'log.searchIn' = 'Αναζήτηση σε {0}...'
    'log.stop' = 'Ζητήθηκε διακοπή - θα σταματήσει μετά το τρέχον βήμα...'
    'log.ready' = 'Έτοιμο. Τικάρετε ό,τι θέλετε να καθαριστεί και πατήστε «Καθαρισμός τώρα».'
    'status.scanning' = 'Σάρωση... (σε ολόκληρο δίσκο μπορεί να πάρει 1-3 λεπτά)'
    'w.protected' = '  ΑΣΦΑΛΕΙΑ: παραλείφθηκε {0}'; 'w.empty' = '  Άδειασμα: {0}'; 'w.delete' = '  Διαγραφή: {0}'
    'w.noWsl' = '  Δεν βρέθηκαν δίσκοι WSL / Docker.'
    'w.compress' = '  Συμπίεση: {0} ({1})'; 'w.compressed' = '    -> {0} (κέρδος {1})'
    'w.cleanmgr' = '  Εκτελείται cleanmgr /sagerun:{0} (μπορεί να ανοίξει δικό του παράθυρο)...'
    'w.cleanmgrExit' = '  cleanmgr: κωδικός εξόδου {0}'
    'w.dism' = '  DISM /StartComponentCleanup - υπομονή, 10-20 λεπτά...'
    'w.dismCode' = '  ΠΡΟΕΙΔΟΠΟΙΗΣΗ: το DISM επέστρεψε κωδικό {0}'
    'w.stillRunning' = '  ... σε εξέλιξη ({0} λεπτά)'
    'w.toolCode' = '  ΠΡΟΕΙΔΟΠΟΙΗΣΗ: το {0} επέστρεψε κωδικό {1}'
    'w.details' = '  Λεπτομέρειες: {0}'
    'w.dismRestore' = '  DISM /RestoreHealth - υπομονή, 10-30 λεπτά...'
    'w.dismRestoreFail' = '  Ελέγξτε τη σύνδεση στο Internet (χρειάζεται το Windows Update). Λεπτομέρειες: {0}'
    'w.sfc' = '  sfc /scannow - υπομονή, 10-20 λεπτά...'
    'w.chkdsk' = '  chkdsk {0} /scan - online έλεγχος του συστήματος αρχείων...'
    'w.chkdsk0' = '  chkdsk: δεν βρέθηκαν προβλήματα.'
    'w.chkdsk1' = '  chkdsk: βρέθηκαν σφάλματα και διορθώθηκαν.'
    'w.chkdsk3' = '  chkdsk: βρέθηκαν σφάλματα που θέλουν επανεκκίνηση. Από γραμμή εντολών Διαχειριστή: chkdsk {0} /spotfix και μετά επανεκκίνηση.'
    'w.defragMedia' = '  Δίσκος {0}: {1}'
    'w.defrag' = '  defrag {0} /O - βελτιστοποίηση ανάλογα με τον τύπο του δίσκου...'
    'w.defragOk' = '  defrag: η βελτιστοποίηση ολοκληρώθηκε.'
    'w.hiberOff' = '  Η αδρανοποίηση απενεργοποιήθηκε και το hiberfil.sys διαγράφηκε.'
    'w.netRestart' = '  Η επαναφορά δικτύου ολοκληρώθηκε. Κάντε επανεκκίνηση για να ισχύσει.'
    'w.diskScan' = 'Ανάγνωση της υγείας των δίσκων...'
    'w.killed' = '  Τερματίστηκε: {0}'; 'w.notRunning' = '  Δεν εκτελείται: {0}'
    'w.noWinOld' = '  Δεν υπάρχει φάκελος Windows.old.'
    'w.svcStop' = '  Διακοπή υπηρεσιών wuauserv, bits'; 'w.svcStart' = '  Οι υπηρεσίες επανεκκινήθηκαν'
    'w.scanProgress' = 'Σάρωση: {0} φάκελοι, {1} αρχεία - {2}'
    'w.bigFound' = 'Βρέθηκαν {0} αρχεία >= {1} σε {2} φακέλους (εμφανίζονται τα {3} μεγαλύτερα).'
    'w.devProgress' = 'Σάρωση: {0} φάκελοι, βρέθηκαν {1} - {2}'
    'w.devFound' = 'Βρέθηκαν {0} φάκελοι ανάπτυξης, συνολικά {1}.'
    'w.toBin' = '  Στον Κάδο: {0}'; 'w.error' = '  ΣΦΑΛΜΑ: {0}'
    'w.scanItem' = 'Σάρωση: {0}'; 'w.scanDone' = 'Η σάρωση ολοκληρώθηκε.'
    'w.start' = '=== ΕΝΑΡΞΗ ΚΑΘΑΡΙΣΜΟΥ - Ελεύθερος χώρος {0} {1} ==='
    'w.cancelled' = 'Διακοπή από τον χρήστη.'
    'w.end' = '=== ΤΕΛΟΣ - Χρόνος {0} - Ελευθερώθηκαν {1} - Ελεύθερος χώρος {2} ==='
    'w.cleanDone' = 'Ο καθαρισμός ολοκληρώθηκε.'
    'w.fatal' = 'ΣΦΑΛΜΑ: {0}'; 'w.file' = 'αρχείο'
    'btn.about' = 'Σχετικά'; 'tip.about' = 'Έκδοση, άδεια χρήσης και αναφορές'
    'about.title' = 'Σχετικά'; 'about.version' = 'Έκδοση {0}'
    'about.desc' = 'Καθαρισμός Windows για developers: caches εργαλείων ανάπτυξης, φάκελοι build, προσωρινά αρχεία και μεγάλα αρχεία, σε ένα παράθυρο.'
    'about.hLicense' = 'Άδεια χρήσης'
    'about.copyright' = '© 2026 Kwstas (kwstas147). Ο κώδικας διατίθεται με την άδεια MIT.'
    'about.hCredits' = 'Αναφορές'
    'about.icon' = 'Εικονίδιο: «Cleaner brom» από τα Funline Icons (icon-icons.com), με άδεια CC BY 4.0. Το εικονίδιο της εφαρμογής είναι προσαρμογή του.'
    'about.hDisclaimer' = 'Αποποίηση ευθύνης'
    'about.disclaimer' = 'Το λογισμικό παρέχεται «ως έχει», χωρίς καμία εγγύηση. Διαγράφει αρχεία με δικαιώματα Διαχειριστή και η χρήση του γίνεται με δική σας ευθύνη. Δεν σχετίζεται με τη Microsoft, τη Google, τη JetBrains ή άλλη εταιρεία που αναφέρεται. Τα ονόματα προϊόντων ανήκουν στους κατόχους τους.'
    'about.repo' = 'Κώδικας στο GitHub'; 'about.iconPage' = 'Σελίδα εικονιδίου'; 'about.ccby' = 'Άδεια CC BY 4.0'
    'about.license' = 'Άδεια MIT...'; 'about.close' = 'Κλείσιμο'; 'about.licenseTitle' = 'Άδεια χρήσης (MIT)'
    'nav.home' = 'Αρχική'
    'page.home.sub' = 'Η κατάσταση του υπολογιστή με μια ματιά.'
    'page.clean.sub' = 'Επιλέξτε τι θα καθαριστεί. Το βελάκι στο τέλος κάθε γραμμής δείχνει τι ακριβώς διαγράφεται και ποιοι φάκελοι υπάρχουν στον υπολογιστή σας.'
    'stat.free' = 'Ελεύθερος χώρος'; 'stat.freeFoot' = 'από {0} στον δίσκο {1}'
    'stat.est' = 'Μπορεί να ελευθερωθεί'; 'stat.estFoot' = 'Επιλεγμένες εργασίες: {0}'; 'stat.estNone' = 'Πατήστε «Σάρωση μεγέθους» για εκτίμηση'
    'stat.last' = 'Τελευταίος καθαρισμός'; 'stat.lastFoot' = 'Ελευθερώθηκαν {0}'
    'stat.never' = 'Ποτέ'; 'stat.neverFoot' = 'Δεν έχει γίνει ακόμη καθαρισμός'
    'stat.health' = 'Υγεία δίσκου'; 'stat.healthWait' = 'Ανάγνωση...'; 'stat.wear' = 'φθορά {0}%'
    'ago.now' = 'Μόλις τώρα'; 'ago.min1' = 'Πριν από 1 λεπτό'; 'ago.min' = 'Πριν από {0} λεπτά'
    'ago.hour1' = 'Πριν από 1 ώρα'; 'ago.hour' = 'Πριν από {0} ώρες'; 'ago.day1' = 'Χθες'; 'ago.day' = 'Πριν από {0} ημέρες'
    'home.disk' = 'Δίσκος συστήματος {0}'; 'home.diskUse' = 'Χρησιμοποιούνται {0} από {1} ({2}%)'
    'home.actions' = 'Γρήγορες ενέργειες'
    'home.keys' = 'Συντομεύσεις: Ctrl+1…6 σελίδες  ·  Ctrl+Enter εκτέλεση  ·  F5 σάρωση / ανανέωση  ·  Ctrl+L καταγραφή  ·  Esc διακοπή'
    'btn.cleanN' = 'Καθαρισμός τώρα ({0})'; 'btn.goClean' = 'Επιλογή εργασιών'; 'btn.settings' = 'Ρυθμίσεις'
    'foot.sel' = 'Επιλεγμένες εργασίες: {0}  ·  πατήστε «Σάρωση μεγέθους» για εκτίμηση'
    'foot.selEst' = 'Επιλεγμένες εργασίες: {0}  ·  εκτίμηση:'; 'foot.rep' = 'Επιλεγμένες εργασίες: {0}'
    'side.free' = '{0} ελεύθερα'
    'appear.classic' = 'Εμφάνιση: Κλασική'; 'appear.terminal' = 'Εμφάνιση: Τερματικό'
    'tip.appear' = 'Εναλλαγή ανάμεσα στην κλασική εμφάνιση και στο πράσινο τερματικό'
    'tip.theme' = 'Φωτεινό / σκοτεινό θέμα'; 'tip.log' = 'Εμφάνιση ή απόκρυψη της καταγραφής (Ctrl+L)'
    'tip.stop' = 'Διακοπή μετά το τρέχον βήμα (Esc)'; 'tip.clean' = 'Εκτέλεση των επιλεγμένων εργασιών (Ctrl+Enter)'
    'dlg.ok' = 'OK'; 'dlg.cancel' = 'Άκυρο'; 'dlg.continue' = 'Συνέχεια'; 'dlg.delete' = 'Διαγραφή'
    'busy.title' = 'Εργασία σε εξέλιξη'; 'busy.stopClose' = 'Διακοπή και κλείσιμο'; 'busy.keep' = 'Συνέχεια εργασίας'
    'log.closeAfter' = 'Η εφαρμογή θα κλείσει μόλις σταματήσει η εργασία.'
    'lang.short' = 'English'
    'nav.bigShort' = 'Μεγάλα αρχεία'
    'confirm.intro' = 'Θα εκτελεστούν {0} εργασίες:'
    'del.intro' = 'Θα διαγραφούν {0} στοιχεία ({1}):'
  }
  en = @{
    'grp.win' = 'Windows'; 'grp.repair' = 'Repair & maintenance'; 'grp.ide' = 'IDEs & code editors'; 'grp.dev' = 'Developer tools'
    'grp.web' = 'Browsers'; 'grp.app' = 'Apps'; 'grp.custom' = 'My folders'
    'nav.clean' = 'Clean up'; 'nav.big' = 'Large files & node_modules'; 'nav.hist' = 'History'
    'btn.stop' = 'Stop'; 'btn.log' = 'Log file'; 'btn.all' = 'All'; 'btn.none' = 'None'
    'btn.defaults' = 'Defaults'; 'btn.addDir' = '+ Folder...'
    'btn.clean' = 'Clean now'; 'btn.scan' = 'Scan sizes'
    'btn.findBig' = 'Find large files'; 'btn.findDev' = 'Find node_modules / venv'
    'btn.delSel' = 'Delete selected'; 'btn.openLoc' = 'Open location'; 'btn.histClear' = 'Clear history'
    'box.opt' = 'Settings'; 'box.log' = 'Log'
    'opt.projects' = 'Projects folder:'; 'opt.kill' = 'Apps to close:'
    'status.ready' = 'Ready.'
    'lbl.searchIn' = 'Search in:'; 'lbl.minSize' = 'Minimum size (MB):'
    'big.hint' = 'Tick what you want to delete. Double-click = show in Explorer. Click a column = sort.'
    'chk.recycle' = 'Files to Recycle Bin (safer)'
    'big.selected' = 'Selected: {0}  -  {1}'
    'col.path' = 'Path'; 'col.size' = 'Size'; 'col.modified' = 'Last modified'; 'col.type' = 'Type'
    'col.date' = 'Date'; 'col.freed' = 'Freed'; 'col.freeAfter' = 'Free space after'
    'col.duration' = 'Duration'; 'col.tasks' = 'Tasks'; 'col.note' = 'Note'
    'tip.kill' = '.exe names separated by space, comma or semicolon'
    'tip.scan' = 'Calculates how much space each category takes (deletes nothing)'
    'tip.findDev' = 'Finds node_modules, venv/.venv, __pycache__, .next, .nuxt, .turbo, .parcel-cache, .angular. They are recreated by npm install / pip install.'
    'tip.recycle' = 'Files go to the Recycle Bin. node_modules / venv folders are always deleted permanently (thousands of small files).'
    'tip.lang' = 'Αλλαγή σε Ελληνικά'
    'desc.custom' = 'Your own folder: ALL of its contents are deleted PERMANENTLY (not to the Recycle Bin). The folder itself is kept.'
    'desc.wsl' = 'Virtual disks found ({0}):'
    'desc.found' = 'Folders found ({0} of {1}):'
    'desc.more' = '  ... and {0} more'
    'desc.none' = '  (none - nothing to clean)'
    'done.summary' = "Freed: {0}`nFree space now: {1}`nTime: {2}"
    'done.cleanOk' = 'Clean-up finished.'; 'done.cleanCancel' = 'Clean-up was stopped.'
    'done.delete' = 'Deletion finished - freed {0}.'
    'done.found' = '{0} results found.'
    'hist.sum' = 'Freed {0} in total over {1} clean-ups  -  average {2}'
    'hist.empty' = 'No history yet. Each clean-up will appear here.'
    'hist.cancelled' = 'Stopped'
    'hist.clearConfirm' = 'Delete the whole clean-up history?'; 'hist.title' = 'History'
    'chart.title' = 'Space freed per clean-up (last 20)'
    'chart.empty' = 'No history yet - run a clean-up.'
    'chart.tip' = "{0}`nFreed: {1}`nFree space after: {2}`nDuration: {3}`nTasks: {4}"
    'msg.protected' = "This folder is protected and cannot be added:`n{0}"; 'msg.protectedTitle' = 'Protection'
    'msg.addDir' = "While ticked, ALL contents of this folder will be deleted permanently:`n`n{0}`n`nAdd it?"
    'msg.addDirTitle' = 'New folder'
    'dlg.addDir' = 'Choose a folder whose contents will be emptied'
    'dlg.projects' = 'Folder containing your Flutter / Android projects'
    'dlg.root' = 'Where should the search run?'
    'msg.noTasks' = 'No task is selected.'
    'msg.rootMissing' = 'The search folder does not exist.'
    'msg.checkFirst' = 'First tick the items you want to delete.'
    'msg.busy' = 'A task is running. So that nothing is left half-done, the app closes after the current step finishes. DISM and SFC can take several minutes.'
    'confirm.title' = 'Confirm'
    'warn.kill' = '⚠ The listed apps will be closed WITHOUT saving.'
    'warn.dism' = '⚠ DISM takes 10-20 minutes.'
    'warn.repair' = '⚠ Repair tasks do not free space. DISM RestoreHealth and SFC take up to 30 minutes each and cannot be stopped halfway.'
    'warn.hiber' = '⚠ Hibernation and Fast Startup will be turned off (undo: powercfg /hibernate on).'
    'warn.net' = '⚠ The network reset needs a restart. Static IPs and manual DNS settings are lost.'
    'note.dism' = '{0} reclaimable packages, cleanup recommended: {1}'
    'done.restart' = '⚠ Restart the computer for the network reset to take effect.'
    'done.disks' = 'Drives: {0}.'
    'nav.diag' = 'Diagnostics'
    'nav.repair' = 'Repair'
    'rep.intro' = 'They check and repair Windows. They do not free space. Tick what you want: the run order is set automatically and the results go to the log (Ctrl+L).'
    'btn.repair' = 'Run repairs'
    'done.repairOk' = 'The repair tasks are finished.'
    'done.repairCancel' = 'The repair tasks were stopped.'
    'done.repairSummary' = "Duration: {0}`nThe results are in the log (Ctrl+L) and in the log file."
    'diag.diskHint' = 'Values come from the drives'' S.M.A.R.T. data. Wear: how much of the SSD''s life has been used (0% = new). "-": the drive or its driver does not report the value, which is common for USB drives and RAID. Errors: uncorrected read and write errors.'
    'btn.diskRefresh' = 'Refresh'
    'col.disk' = 'Drive'; 'col.dtype' = 'Type'; 'col.health' = 'Status'; 'col.wear' = 'Wear'
    'col.temp' = 'Temperature'; 'col.hours' = 'Power-on hours'; 'col.errors' = 'Errors'
    'health.ok' = 'Healthy'; 'health.warn' = 'Warning'; 'health.bad' = 'Unhealthy'
    'temp.fmt' = '{0} °C (max {1} °C)'
    'diag.toolsTitle' = 'Reports & checks'
    'diag.toolsHint' = 'They open their own windows or reports. No settings are changed.'
    'btn.battery' = 'Battery report'; 'btn.memtest' = 'RAM test'
    'tip.battery' = 'powercfg /batteryreport: HTML report with the design capacity, the current full charge capacity (wear), cycle count and battery usage history.'
    'tip.memtest' = 'Windows Memory Diagnostic (mdsched): tests the RAM during a restart.'
    'msg.noBattery' = 'No battery was found on this computer.'
    'msg.batteryFail' = 'The battery report was not created (code {0}).'
    'msg.memtest' = "The memory test runs during a restart and takes 10-20 minutes.`n`nWindows Memory Diagnostic will open, where you choose ""Restart now"" (save your work first) or ""Check the next time I start"".`n`nThe result is shown as a notification after you sign in, and in Event Viewer (Windows Logs > System, source MemoryDiagnostics-Results)."
    'log.battery' = 'Battery report: {0}'
    'warn.wsl' = '⚠ WSL will be shut down. Quit Docker Desktop first.'
    'warn.winold' = '⚠ After deleting Windows.old you cannot roll back to the previous Windows version.'
    'warn.custom' = '⚠ The contents of your own folders are deleted permanently.'
    'warn.browsers' = '⚠ Close your browsers before continuing.'
    'del.files' = '{0} files -> {1}'; 'del.toBin' = 'to the Recycle Bin'; 'del.permanent' = 'PERMANENT deletion'
    'del.dirs' = '{0} folders -> PERMANENT deletion (recreated by npm install / pip install)'
    'del.title' = 'Confirm deletion'
    'log.scanAll' = 'Scanning the size of all categories...'
    'log.searchIn' = 'Searching in {0}...'
    'log.stop' = 'Stop requested - will stop after the current step...'
    'log.ready' = 'Ready. Tick what you want cleaned and press "Clean now".'
    'status.scanning' = 'Scanning... (a whole drive can take 1-3 minutes)'
    'w.protected' = '  SAFETY: skipped {0}'; 'w.empty' = '  Emptying: {0}'; 'w.delete' = '  Deleting: {0}'
    'w.noWsl' = '  No WSL / Docker disks found.'
    'w.compress' = '  Compacting: {0} ({1})'; 'w.compressed' = '    -> {0} (saved {1})'
    'w.cleanmgr' = '  Running cleanmgr /sagerun:{0} (it may open its own window)...'
    'w.cleanmgrExit' = '  cleanmgr: exit code {0}'
    'w.dism' = '  DISM /StartComponentCleanup - please wait, 10-20 minutes...'
    'w.dismCode' = '  WARNING: DISM returned code {0}'
    'w.stillRunning' = '  ... still running ({0} min)'
    'w.toolCode' = '  WARNING: {0} returned code {1}'
    'w.details' = '  Details: {0}'
    'w.dismRestore' = '  DISM /RestoreHealth - please wait, 10-30 minutes...'
    'w.dismRestoreFail' = '  Check your Internet connection (Windows Update is needed). Details: {0}'
    'w.sfc' = '  sfc /scannow - please wait, 10-20 minutes...'
    'w.chkdsk' = '  chkdsk {0} /scan - online file system check...'
    'w.chkdsk0' = '  chkdsk: no problems found.'
    'w.chkdsk1' = '  chkdsk: errors were found and fixed.'
    'w.chkdsk3' = '  chkdsk: found errors that need a restart. From an Administrator command prompt: chkdsk {0} /spotfix, then restart.'
    'w.defragMedia' = '  Drive {0}: {1}'
    'w.defrag' = '  defrag {0} /O - optimizing for the drive type...'
    'w.defragOk' = '  defrag: optimization completed.'
    'w.hiberOff' = '  Hibernation turned off and hiberfil.sys deleted.'
    'w.netRestart' = '  Network reset completed. Restart for it to take effect.'
    'w.diskScan' = 'Reading drive health...'
    'w.killed' = '  Closed: {0}'; 'w.notRunning' = '  Not running: {0}'
    'w.noWinOld' = '  There is no Windows.old folder.'
    'w.svcStop' = '  Stopping services wuauserv, bits'; 'w.svcStart' = '  Services restarted'
    'w.scanProgress' = 'Scanning: {0} folders, {1} files - {2}'
    'w.bigFound' = 'Found {0} files >= {1} in {2} folders (showing the {3} largest).'
    'w.devProgress' = 'Scanning: {0} folders, found {1} - {2}'
    'w.devFound' = 'Found {0} development folders, {1} in total.'
    'w.toBin' = '  To Recycle Bin: {0}'; 'w.error' = '  ERROR: {0}'
    'w.scanItem' = 'Scanning: {0}'; 'w.scanDone' = 'Scan finished.'
    'w.start' = '=== CLEAN-UP START - Free space {0} {1} ==='
    'w.cancelled' = 'Stopped by the user.'
    'w.end' = '=== END - Time {0} - Freed {1} - Free space {2} ==='
    'w.cleanDone' = 'Clean-up finished.'
    'w.fatal' = 'ERROR: {0}'; 'w.file' = 'file'
    'btn.about' = 'About'; 'tip.about' = 'Version, license and credits'
    'about.title' = 'About'; 'about.version' = 'Version {0}'
    'about.desc' = 'A Windows clean-up tool for developers: developer tool caches, build folders, temporary files and large files, in one window.'
    'about.hLicense' = 'License'
    'about.copyright' = '© 2026 Kwstas (kwstas147). The source code is released under the MIT License.'
    'about.hCredits' = 'Credits'
    'about.icon' = 'Icon: "Cleaner brom" by Funline Icons (icon-icons.com), licensed under CC BY 4.0. The application icon is adapted from it.'
    'about.hDisclaimer' = 'Disclaimer'
    'about.disclaimer' = 'This software is provided "as is", without warranty of any kind. It deletes files with Administrator rights and you use it at your own risk. It is not affiliated with Microsoft, Google, JetBrains or any other company mentioned. Product names belong to their owners.'
    'about.repo' = 'Source code on GitHub'; 'about.iconPage' = 'Icon page'; 'about.ccby' = 'CC BY 4.0 license'
    'about.license' = 'MIT License...'; 'about.close' = 'Close'; 'about.licenseTitle' = 'License (MIT)'
    'nav.home' = 'Home'
    'page.home.sub' = 'Your PC at a glance.'
    'page.clean.sub' = 'Choose what to clean. The arrow at the end of each row shows exactly what gets deleted and which folders exist on this PC.'
    'stat.free' = 'Free space'; 'stat.freeFoot' = 'of {0} on drive {1}'
    'stat.est' = 'Can be freed'; 'stat.estFoot' = 'Selected tasks: {0}'; 'stat.estNone' = 'Press "Scan sizes" for an estimate'
    'stat.last' = 'Last clean-up'; 'stat.lastFoot' = 'Freed {0}'
    'stat.never' = 'Never'; 'stat.neverFoot' = 'No clean-up has run yet'
    'stat.health' = 'Drive health'; 'stat.healthWait' = 'Reading...'; 'stat.wear' = '{0}% wear'
    'ago.now' = 'Just now'; 'ago.min1' = '1 minute ago'; 'ago.min' = '{0} minutes ago'
    'ago.hour1' = '1 hour ago'; 'ago.hour' = '{0} hours ago'; 'ago.day1' = 'Yesterday'; 'ago.day' = '{0} days ago'
    'home.disk' = 'System drive {0}'; 'home.diskUse' = '{0} used of {1} ({2}%)'
    'home.actions' = 'Quick actions'
    'home.keys' = 'Shortcuts: Ctrl+1…6 pages  ·  Ctrl+Enter run  ·  F5 scan / refresh  ·  Ctrl+L log  ·  Esc stop'
    'btn.cleanN' = 'Clean now ({0})'; 'btn.goClean' = 'Choose tasks'; 'btn.settings' = 'Settings'
    'foot.sel' = 'Selected tasks: {0}  ·  press "Scan sizes" for an estimate'
    'foot.selEst' = 'Selected tasks: {0}  ·  estimate:'; 'foot.rep' = 'Selected tasks: {0}'
    'side.free' = '{0} free'
    'appear.classic' = 'Look: Classic'; 'appear.terminal' = 'Look: Terminal'
    'tip.appear' = 'Switch between the classic look and the green terminal'
    'tip.theme' = 'Light / dark theme'; 'tip.log' = 'Show or hide the log (Ctrl+L)'
    'tip.stop' = 'Stop after the current step (Esc)'; 'tip.clean' = 'Run the selected tasks (Ctrl+Enter)'
    'dlg.ok' = 'OK'; 'dlg.cancel' = 'Cancel'; 'dlg.continue' = 'Continue'; 'dlg.delete' = 'Delete'
    'busy.title' = 'Task in progress'; 'busy.stopClose' = 'Stop and close'; 'busy.keep' = 'Keep running'
    'log.closeAfter' = 'The app will close as soon as the task stops.'
    'lang.short' = 'Ελληνικά'
    'nav.bigShort' = 'Large files'
    'confirm.intro' = '{0} tasks will run:'
    'del.intro' = '{0} items ({1}) will be deleted:'
  }
}

function L([string]$k) {
    $t = $Str[$sync.Lang][$k]
    if ($null -eq $t) { $t = $Str['en'][$k] }
    if ($null -eq $t) { return $k }
    if ($args.Count -gt 0) { return ($t -f $args) }
    return $t
}
'@

# ============================================================
#  ΠΥΡΗΝΑΣ - εκτελείται στο παρασκήνιο (ξεχωριστό runspace)
#  ώστε το παράθυρο να μην "παγώνει".
# ============================================================
$WorkerCore = @'
$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName Microsoft.VisualBasic

function Send-Msg($type, $data) { $sync.Queue.Enqueue([pscustomobject]@{ T = $type; D = $data }) }

function Write-Log([string]$m) {
    Send-Msg 'log' $m
    try {
        Add-Content -LiteralPath $sync.LogPath -Encoding UTF8 -Value ('[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m)
    } catch { }
}

function Format-Size([double]$b) {
    if ($b -ge 1GB) { '{0:N2} GB' -f ($b / 1GB) }
    elseif ($b -ge 1MB) { '{0:N1} MB' -f ($b / 1MB) }
    elseif ($b -ge 1KB) { '{0:N0} KB' -f ($b / 1KB) }
    else { '{0:N0} B' -f $b }
}

function Get-FreeBytes {
    try { (New-Object System.IO.DriveInfo $env:SystemDrive).AvailableFreeSpace } catch { [int64]0 }
}

# --- Δικλείδα ασφαλείας: ΠΟΤΕ CrossDevice, ρίζες δίσκων ή βασικοί φάκελοι ---
function Test-Protected([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return $true }
    if ($p -match 'CrossDevice') { return $true }
    try { $full = [IO.Path]::GetFullPath($p).TrimEnd('\') } catch { return $true }
    if ($full.Length -le 3) { return $true }
    $blocked = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData,
                 $env:USERPROFILE, (Join-Path $env:SystemDrive 'Users'), $env:APPDATA, $env:LOCALAPPDATA) |
               Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }
    foreach ($b in $blocked) { if ($full -ieq $b) { return $true } }
    return $false
}

function Test-UnderSystem([string]$p) {
    try { $full = [IO.Path]::GetFullPath($p).TrimEnd('\') + '\' } catch { return $true }
    foreach ($b in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($b -and $full.StartsWith($b.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# Επιπλέον έλεγχος για φακέλους που προσθέτει ο χρήστης
function Test-CustomBlocked([string]$p) { (Test-Protected $p) -or (Test-UnderSystem $p) }

# --- Αδειάζει τα περιεχόμενα φακέλου (robocopy /MIR, 32 νήματα, παρακάμπτει το όριο 260 χαρ.) ---
function Clear-Contents([string]$p, [switch]$Quiet) {
    if (-not (Test-Path -LiteralPath $p)) { return }
    if (Test-Protected $p) { Write-Log (L 'w.protected' $p); return }
    if (-not $Quiet) { Write-Log (L 'w.empty' $p) }
    if (-not (Test-Path -LiteralPath $sync.EmptyDir)) { New-Item -ItemType Directory -Path $sync.EmptyDir -Force | Out-Null }
    & robocopy.exe $sync.EmptyDir $p /MIR /XJ /NFL /NDL /NJH /NJS /NC /NS /NP /MT:32 /R:0 /W:0 2>&1 | Out-Null
}

# --- Διαγράφει ολόκληρο τον φάκελο (ή αρχείο) ---
function Remove-Fast([string]$p) {
    if (-not (Test-Path -LiteralPath $p)) { return }
    if (Test-Protected $p) { Write-Log (L 'w.protected' $p); return }
    Write-Log (L 'w.delete' $p)
    $item = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    if ($item -and -not $item.PSIsContainer) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; return }
    Clear-Contents $p -Quiet
    & cmd.exe /d /c "rd /s /q `"$p`"" 2>&1 | Out-Null
}

# --- Μέγεθος φακέλου (χωρίς να ακολουθεί junctions) ---
function Get-DirSize([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return [int64]0 }
    $it = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($it -and -not $it.PSIsContainer) { return [int64]$it.Length }
    $total = [int64]0
    $stack = New-Object 'System.Collections.Generic.Stack[string]'
    $stack.Push($Path)
    while ($stack.Count -gt 0) {
        if ($sync.Cancel) { break }
        $d = $stack.Pop()
        try {
            $di = New-Object System.IO.DirectoryInfo -ArgumentList $d
            foreach ($f in $di.GetFiles()) { $total += $f.Length }
            foreach ($s in $di.GetDirectories()) {
                if (($s.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) { $stack.Push($s.FullName) }
            }
        } catch { }
    }
    return $total
}

# --- Παλιές εκδόσεις Android Studio: κρατά μόνο τη νεότερη ---
function Get-OldAndroidStudio {
    $res = @()
    foreach ($b in @((Join-Path $env:LOCALAPPDATA 'Google'), (Join-Path $env:APPDATA 'Google'))) {
        if (-not (Test-Path -LiteralPath $b)) { continue }
        $items = @(Get-ChildItem -LiteralPath $b -Directory -Filter 'AndroidStudio*' -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $v = $null
            if ([version]::TryParse(($_.Name -replace '^AndroidStudio', ''), [ref]$v)) {
                [pscustomobject]@{ Path = $_.FullName; Ver = $v }
            }
        })
        if ($items.Count -gt 1) {
            $newest = ($items | Sort-Object Ver -Descending)[0]
            $res += @($items | Where-Object { $_.Path -ne $newest.Path } | ForEach-Object { $_.Path })
        }
    }
    $res
}

# --- Caches εφαρμογών Chromium / WebView2 (Chrome, Edge, νέο Teams) ---
function Get-ChromiumCachePaths([string]$ud) {
    if (-not (Test-Path -LiteralPath $ud)) { return }
    Join-Path $ud 'ShaderCache'
    Join-Path $ud 'GrShaderCache'
    Get-ChildItem -LiteralPath $ud -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -like 'WV2Profile_*' } | ForEach-Object {
            foreach ($s in 'Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage') { Join-Path $_.FullName $s }
        }
}

# --- Εικονικοί δίσκοι WSL / Docker Desktop ---
function Get-WslVhdx {
    $L = $env:LOCALAPPDATA
    $r = @()
    if (Test-Path -LiteralPath "$L\Packages") {
        $r += @(Get-ChildItem -Path "$L\Packages\*\LocalState\ext4.vhdx" -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    }
    foreach ($d in "$L\wsl", "$L\Docker\wsl") {
        if (Test-Path -LiteralPath $d) {
            $r += @(Get-ChildItem -LiteralPath $d -Recurse -Filter '*.vhdx' -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        }
    }
    $r | Select-Object -Unique
}

# --- Ποιοι φάκελοι αντιστοιχούν σε κάθε εργασία ---
function Get-TaskPaths([string]$id) {
    $A = $env:APPDATA; $L = $env:LOCALAPPDATA; $U = $env:USERPROFILE
    $ideSub = 'Cache', 'GPUCache', 'CachedData', 'Code Cache', 'WebStorage', 'Crashpad', 'CachedExtensionVSIXs'
    $r = @(switch -Wildcard ($id) {
        'cursor'        { $ideSub | ForEach-Object { Join-Path "$A\Cursor" $_ } }
        'vscode'        { $ideSub | ForEach-Object { Join-Path "$A\Code" $_ } }
        'antigravity'   { "$L\antigravity\Cache", "$A\Antigravity\Cache", "$A\Antigravity IDE\Cache", "$L\hermes\cache" }
        'jetbrains'     {
            if (Test-Path -LiteralPath "$L\JetBrains") {
                Get-ChildItem -LiteralPath "$L\JetBrains" -Directory -Force -ErrorAction SilentlyContinue |
                    ForEach-Object { Join-Path $_.FullName 'caches' }
            }
        }
        'oldstudio'     { Get-OldAndroidStudio }
        'dart'          { "$L\.dartServer" }
        'hiberoff'      { "$env:SystemDrive\hiberfil.sys" }   # μόνο για το μέγεθος: τη διαγραφή την κάνει το powercfg
        'arduino'       { "$L\Arduino15\staging" }
        'androidmodels' { "$U\.android\models" }
        'gradle'        {
            $g = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { "$U\.gradle" }
            '.tmp', 'daemon', 'caches', 'wrapper\dists' | ForEach-Object { Join-Path $g $_ }
        }
        'flutter'       {
            $root = $sync.ProjectsRoot
            if ($root -and (Test-Path -LiteralPath $root)) {
                Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
                    $pr = $_.FullName
                    'build', '.dart_tool', '.gradle', 'android\.gradle', 'android\build', 'android\app\build',
                    'app\build', 'app\caches', 'app\jdks', 'app\wrapper' | ForEach-Object { Join-Path $pr $_ }
                }
            }
        }
        'npm'           { "$L\npm-cache", "$L\pnpm-cache" }
        'yarn'          { "$L\Yarn\Cache", "$L\Yarn\Berry\cache" }
        'pip'           { "$L\pip\cache" }
        'nuget'         { "$U\.nuget\packages", "$L\NuGet\v3-cache", "$L\NuGet\plugins-cache", "$env:TEMP\NuGetScratch" }
        'pubcache'      { if ($env:PUB_CACHE) { $env:PUB_CACHE } else { "$L\Pub\Cache" } }
        'chrome'        { Get-ChromiumCachePaths "$L\Google\Chrome\User Data" }
        'edge'          { Get-ChromiumCachePaths "$L\Microsoft\Edge\User Data" }
        'discord'       {
            foreach ($d in 'discord', 'discordptb', 'discordcanary') {
                foreach ($s in 'Cache', 'Code Cache', 'GPUCache') { "$A\$d\$s" }
            }
        }
        'spotify'       { "$L\Spotify\Data", "$L\Packages\SpotifyAB.SpotifyMusic_zpdnekdrzrea0\LocalCache\Spotify\Data" }
        'teams'         {
            foreach ($s in 'Cache', 'Code Cache', 'GPUCache', 'blob_storage', 'tmp') { "$A\Microsoft\Teams\$s" }
            Get-ChromiumCachePaths "$L\Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams\EBWebView"
        }
        'winupdate'     { "$env:SystemRoot\SoftwareDistribution\Download" }
        'usertemp'      { $env:TEMP }
        'systemtemp'    { "$env:SystemRoot\Temp" }
        'recycle'       { Join-Path $env:SystemDrive '$Recycle.Bin' }
        'windowsold'    { Join-Path $env:SystemDrive 'Windows.old' }
        'prefetch'      { "$env:SystemRoot\Prefetch" }
        'crashdumps'    {
            "$L\CrashDumps", "$env:SystemRoot\Minidump", "$env:SystemRoot\MEMORY.DMP",
            "$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue",
            "$L\Microsoft\Windows\WER\ReportArchive", "$L\Microsoft\Windows\WER\ReportQueue"
        }
        'custom:*'      { $id.Substring(7) }
    })
    @($r | Where-Object { $_ })
}

function Remove-TaskPaths([string]$id) {
    foreach ($p in (Get-TaskPaths $id)) {
        if ($sync.Cancel) { return }
        Remove-Fast $p
    }
}

# --- cleanmgr με συγκεκριμένο προφίλ (sagerun) και λίστα handlers ---
function Invoke-CleanMgrProfile([int]$num, [string[]]$handlers) {
    $base = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
    $flag = 'StateFlags{0:D4}' -f $num
    Get-ChildItem -Path $base -ErrorAction SilentlyContinue | ForEach-Object {
        Set-ItemProperty -LiteralPath $_.PSPath -Name $flag -Value 0 -Type DWord -ErrorAction SilentlyContinue
    }
    foreach ($k in $handlers) {
        $p = Join-Path $base $k
        if (Test-Path -LiteralPath $p) { Set-ItemProperty -LiteralPath $p -Name $flag -Value 2 -Type DWord -ErrorAction SilentlyContinue }
    }
    Write-Log (L 'w.cleanmgr' $num)
    $pr = Start-Process cleanmgr.exe -ArgumentList "/sagerun:$num" -Wait -PassThru
    Write-Log (L 'w.cleanmgrExit' $pr.ExitCode)
}

function Invoke-Dism {
    Write-Log (L 'w.dism')
    $out = & dism.exe /online /cleanup-image /startcomponentcleanup 2>&1
    $code = $LASTEXITCODE
    $out | ForEach-Object { "$_".Trim() } | Where-Object { $_ -and $_ -notmatch '%' -and $_ -notmatch '^\[' } |
        Select-Object -Last 4 | ForEach-Object { Write-Log "  $_" }
    if ($code -ne 0) { Write-Log (L 'w.dismCode' $code) }
}

# --- Εργαλεία επισκευής & συντήρησης (DISM RestoreHealth, sfc, chkdsk, defrag) ---
# Η έξοδος γράφεται σε προσωρινό αρχείο, ώστε να μην εξαρτάται από την κονσόλα του host.
# Το sfc γράφει UTF-16 και τα υπόλοιπα στην κωδικοσελίδα OEM του συστήματος: η κωδικοποίηση
# ανιχνεύεται από τα bytes. Οι γραμμές προόδου (με %) φιλτράρονται και κρατιούνται οι τελευταίες $tail.
# Τα εργαλεία αυτά δεν διακόπτονται στη μέση (ένα μισοτελειωμένο DISM ή sfc δεν είναι ασφαλές):
# η «Διακοπή» ισχύει από την επόμενη εργασία. Κάθε 2 λεπτά γράφεται ένδειξη ότι η εργασία τρέχει.
function Get-OemEncoding {
    try {
        $cp = [int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -Name OEMCP).OEMCP
        return [Text.Encoding]::GetEncoding($cp)
    } catch { return [Text.Encoding]::Default }
}

function Invoke-SysTool([string]$exe, [string]$argLine, [int]$tail) {
    $out = Join-Path $env:TEMP ('sysopt_{0}.out' -f [guid]::NewGuid().ToString('N'))
    $err = "$out.err"
    Write-Log "  $exe $argLine"
    try {
        $p = Start-Process -FilePath $exe -ArgumentList $argLine -NoNewWindow -PassThru `
                 -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $p.Handle   # χωρίς αυτό το ExitCode μένει κενό (γνωστό θέμα του Start-Process -PassThru)
        $t0 = Get-Date; $next = 2
        while (-not $p.WaitForExit(1000)) {
            $min = [int][math]::Floor(((Get-Date) - $t0).TotalMinutes)
            if ($min -ge $next) { Write-Log (L 'w.stillRunning' $min); $next += 2 }
        }
        $p.WaitForExit()
        $code = [int]$p.ExitCode

        $bytes = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllBytes($out) } else { [byte[]]@() }
        if ($tail -gt 0 -and $bytes.Length -gt 0) {
            $probe = [math]::Min($bytes.Length, 4096); $zeros = 0
            for ($i = 0; $i -lt $probe; $i++) { if ($bytes[$i] -eq 0) { $zeros++ } }
            $enc = if ($zeros -gt $probe / 4) { [Text.Encoding]::Unicode } else { Get-OemEncoding }
            $enc.GetString($bytes) -split '[\r\n]+' | ForEach-Object { ($_ -replace "`0", '').Trim() } |
                Where-Object { $_ -and $_ -notmatch '%' -and $_ -notmatch '^\[' } |
                Select-Object -Last $tail | ForEach-Object { Write-Log "  $_" }
        }
        return $code
    } finally {
        Remove-Item -LiteralPath $out, $err -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-DismRestore {
    Write-Log (L 'w.dismRestore')
    $code = Invoke-SysTool 'dism.exe' '/Online /Cleanup-Image /RestoreHealth' 3
    if ($code -ne 0) {
        Write-Log (L 'w.toolCode' 'DISM' $code)
        Write-Log (L 'w.dismRestoreFail' "$env:SystemRoot\Logs\DISM\dism.log")
    }
}

function Invoke-Sfc {
    Write-Log (L 'w.sfc')
    $code = Invoke-SysTool "$env:SystemRoot\System32\sfc.exe" '/scannow' 3
    if ($code -ne 0) { Write-Log (L 'w.toolCode' 'sfc' $code) }
    Write-Log (L 'w.details' "$env:SystemRoot\Logs\CBS\CBS.log")
}

function Invoke-Chkdsk {
    $drv = $env:SystemDrive
    Write-Log (L 'w.chkdsk' $drv)
    $code = Invoke-SysTool 'chkdsk.exe' "$drv /scan" 0
    # 0: κανένα σφάλμα, 1: σφάλματα διορθώθηκαν, 2: έγινε εκκαθάριση, 3: σφάλματα που θέλουν offline επισκευή
    switch ($code) {
        0       { Write-Log (L 'w.chkdsk0') }
        1       { Write-Log (L 'w.chkdsk1') }
        2       { Write-Log (L 'w.chkdsk0') }
        3       { Write-Log (L 'w.chkdsk3' $drv) }
        default { Write-Log (L 'w.toolCode' 'chkdsk' $code) }
    }
}

function Invoke-Defrag {
    $drv = $env:SystemDrive
    try {
        $disk = Get-Partition -DriveLetter $drv.TrimEnd(':') -ErrorAction Stop | Get-Disk -ErrorAction Stop
        $media = (Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.DeviceId -eq [string]$disk.Number }).MediaType
        if ($media) { Write-Log (L 'w.defragMedia' $drv $media) }
    } catch { }
    Write-Log (L 'w.defrag' $drv)
    $code = Invoke-SysTool 'defrag.exe' "$drv /O" 0
    if ($code -eq 0) { Write-Log (L 'w.defragOk') } else { Write-Log (L 'w.toolCode' 'defrag' $code) }
}

# --- Αδρανοποίηση: το powercfg διαγράφει το hiberfil.sys και απενεργοποιεί τη γρήγορη εκκίνηση ---
function Invoke-HiberOff {
    $code = Invoke-SysTool "$env:SystemRoot\System32\powercfg.exe" '/hibernate off' 2
    if ($code -eq 0) { Write-Log (L 'w.hiberOff') } else { Write-Log (L 'w.toolCode' 'powercfg' $code) }
}

# --- Επαναφορά δικτύου: Winsock και TCP/IP (v4, v6). Οι αλλαγές ισχύουν μετά την επανεκκίνηση. ---
# Το "int ip reset" συχνά επιστρέφει κωδικό 1 επειδή δεν μπορεί να γράψει ένα κλειδί μητρώου
# που προστατεύεται. Αυτό είναι γνωστό και αβλαβές, γι' αυτό δεν γράφεται ως προειδοποίηση.
function Invoke-NetReset {
    $netsh = "$env:SystemRoot\System32\netsh.exe"
    $code = Invoke-SysTool $netsh 'winsock reset' 1
    if ($code -ne 0) { Write-Log (L 'w.toolCode' 'netsh winsock' $code) }
    [void](Invoke-SysTool $netsh 'int ip reset' 0)
    [void](Invoke-SysTool $netsh 'int ipv6 reset' 0)
    $sync.NeedRestart = $true
    Write-Log (L 'w.netRestart')
}

# --- Ανάλυση του component store για τη Σάρωση μεγέθους ---
# Το DISM δεν δίνει τα bytes που θα ελευθερώσει το StartComponentCleanup, μόνο πόσα πακέτα
# μπορούν να αφαιρεθούν και αν συνιστά καθαρισμό. Η έξοδος είναι στη γλώσσα των Windows,
# γι' αυτό διαβάζονται οι τιμές με βάση τη μορφή τους και όχι τις ετικέτες:
# η μοναδική ακέραια τιμή είναι τα πακέτα και η τελευταία τιμή η σύσταση (Yes/No, Ναι/Όχι κ.λπ.).
function Get-ComponentStoreNote {
    $out = & dism.exe /Online /Cleanup-Image /AnalyzeComponentStore 2>&1
    if ($LASTEXITCODE -ne 0) { return $null }
    $vals = @($out | ForEach-Object { "$_" } | Where-Object { $_ -notmatch '%' } |
        ForEach-Object { if ($_ -match '^\s*[^:\[]+?\s:\s*(.+?)\s*$') { $Matches[1] } })
    if ($vals.Count -eq 0) { return $null }
    $pkgs = @($vals | Where-Object { $_ -match '^\d+$' }) | Select-Object -Last 1
    if ($null -eq $pkgs) { return $null }
    return (L 'note.dism' $pkgs $vals[-1])
}

# --- Υγεία φυσικών δίσκων (S.M.A.R.T. μέσω Storage module) ---
# Πεδία που ο δίσκος ή ο driver δεν αναφέρουν μένουν $null και εμφανίζονται ως «-».
function Get-DiskHealth {
    Send-Msg 'progress' @{ V = 0; Max = 0; Text = (L 'w.diskScan') }
    $list = New-Object 'System.Collections.Generic.List[object]'
    # Ο δίσκος των Windows (για την κάρτα «Υγεία δίσκου» της Αρχικής)
    $sysDisk = $null
    try { $sysDisk = [string](Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':') -ErrorAction Stop | Select-Object -First 1).DiskNumber } catch { }
    foreach ($d in @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Sort-Object { [int]$_.DeviceId })) {
        $rc = $null
        try { $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
        $err = $null
        if ($rc -and ($null -ne $rc.ReadErrorsUncorrected -or $null -ne $rc.WriteErrorsUncorrected)) {
            $err = [int64]$rc.ReadErrorsUncorrected + [int64]$rc.WriteErrorsUncorrected
        }
        $list.Add([pscustomobject]@{
            Name    = [string]$d.FriendlyName
            Media   = [string]$d.MediaType
            Bus     = [string]$d.BusType
            Bytes   = [int64]$d.Size
            Health  = [string]$d.HealthStatus
            Wear    = $(if ($rc -and $null -ne $rc.Wear) { [int]$rc.Wear } else { $null })
            Temp    = $(if ($rc -and $rc.Temperature) { [int]$rc.Temperature } else { $null })
            TempMax = $(if ($rc -and $rc.TemperatureMax) { [int]$rc.TemperatureMax } else { $null })
            Hours   = $(if ($rc -and $null -ne $rc.PowerOnHours) { [int64]$rc.PowerOnHours } else { $null })
            Errors  = $err
            IsSystem = ($null -ne $sysDisk -and [string]$d.DeviceId -eq $sysDisk)
        })
    }
    Send-Msg 'disks' $list.ToArray()
}

function Invoke-WslCompact {
    $files = @(Get-WslVhdx)
    if ($files.Count -eq 0) { Write-Log (L 'w.noWsl'); return }
    if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
        Write-Log '  wsl --shutdown'
        & wsl.exe --shutdown 2>&1 | Out-Null
        Start-Sleep -Seconds 3
    }
    $fso = New-Object -ComObject Scripting.FileSystemObject
    foreach ($f in $files) {
        if ($sync.Cancel) { return }
        $before = (Get-Item -LiteralPath $f -Force).Length
        # Το diskpart διαβάζει το script σε ASCII: για ελληνικά ονόματα χρησιμοποιείται η σύντομη (8.3) διαδρομή
        $dp = $f
        if ($dp -match '[^\x00-\x7F]') { try { $dp = $fso.GetFile($f).ShortPath } catch { } }
        $dpFile = Join-Path $env:TEMP 'sysopt_diskpart.txt'
        Set-Content -LiteralPath $dpFile -Encoding ASCII -Value @(
            "select vdisk file=`"$dp`"", 'attach vdisk readonly', 'compact vdisk', 'detach vdisk')
        Write-Log (L 'w.compress' $f (Format-Size $before))
        & diskpart.exe /s $dpFile 2>&1 | Out-Null
        Remove-Item -LiteralPath $dpFile -Force -ErrorAction SilentlyContinue
        $after = (Get-Item -LiteralPath $f -Force).Length
        Write-Log (L 'w.compressed' (Format-Size $after) (Format-Size ([math]::Max(0, $before - $after))))
    }
}

function Stop-Apps {
    $names = @($sync.KillList -split '[\s,;]+' | Where-Object { $_ })
    foreach ($n in $names) {
        $exe = if ($n -like '*.exe') { $n } else { "$n.exe" }
        if (Get-Process -Name ($exe -replace '\.exe$', '') -ErrorAction SilentlyContinue) {
            & taskkill.exe /F /IM $exe /T 2>&1 | Out-Null
            Write-Log (L 'w.killed' $exe)
        } else {
            Write-Log (L 'w.notRunning' $exe)
        }
    }
}

function Invoke-Tool([string]$cmd, [string[]]$toolArgs) {
    $c = Get-Command $cmd -ErrorAction SilentlyContinue
    if ($c) { Write-Log "  $cmd $($toolArgs -join ' ')"; & $c.Source @toolArgs 2>&1 | Out-Null }
}

function Invoke-Task([string]$id) {
    switch -Wildcard ($id) {
        'cleanmgr'   {
            Invoke-CleanMgrProfile 65535 @('Active Setup Temp Folders', 'D3D Shader Cache', 'Update Cleanup',
                'Windows Upgrade Log Files', 'Delivery Optimization Files', 'Thumbnail Cache', 'Windows Defender',
                'Internet Temporary Files', 'DirectX Shader Cache', 'Setup Log Files', 'Temporary Files', 'Device Driver Packages')
            break
        }
        'windowsold' {
            if (Test-Path -LiteralPath "$env:SystemDrive\Windows.old") { Invoke-CleanMgrProfile 65534 @('Previous Installations') }
            else { Write-Log (L 'w.noWinOld') }
            break
        }
        'winupdate'  {
            Write-Log (L 'w.svcStop')
            Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
            Clear-Contents "$env:SystemRoot\SoftwareDistribution\Download"
            Start-Service -Name wuauserv, bits -ErrorAction SilentlyContinue
            Write-Log (L 'w.svcStart')
            break
        }
        'usertemp'   { Clear-Contents $env:TEMP; break }
        'systemtemp' { Clear-Contents "$env:SystemRoot\Temp"; break }
        'prefetch'   { Clear-Contents "$env:SystemRoot\Prefetch"; break }
        'recycle'    { Clear-RecycleBin -Force -ErrorAction SilentlyContinue; break }
        'dns'        { & ipconfig.exe /flushdns 2>&1 | Out-Null; break }
        'dism'       { Invoke-Dism; break }
        'dismrestore' { Invoke-DismRestore; break }
        'sfc'        { Invoke-Sfc; break }
        'chkdsk'     { Invoke-Chkdsk; break }
        'defrag'     { Invoke-Defrag; break }
        'hiberoff'   { Invoke-HiberOff; break }
        'netreset'   { Invoke-NetReset; break }
        'wsl'        { Invoke-WslCompact; break }
        'eventlogs'  {
            foreach ($l in 'System', 'Application') { & wevtutil.exe cl $l 2>&1 | Out-Null; Write-Log "  Event log: $l" }
            break
        }
        'killapps'   { Stop-Apps; break }
        'npm'        { Remove-TaskPaths $id; Invoke-Tool 'npm.cmd' @('cache', 'clean', '--force'); break }
        'yarn'       { Remove-TaskPaths $id; Invoke-Tool 'yarn.cmd' @('cache', 'clean'); break }
        'pip'        { Remove-TaskPaths $id; Invoke-Tool 'pip.exe' @('cache', 'purge'); break }
        'nuget'      { Invoke-Tool 'dotnet.exe' @('nuget', 'locals', 'all', '--clear'); Remove-TaskPaths $id; break }
        'custom:*'   { Clear-Contents $id.Substring(7); break }
        default      { Remove-TaskPaths $id }
    }
}

# --- Αναζήτηση μεγάλων αρχείων ---
function Find-LargeFiles {
    $min = [int64]$sync.MinBytes
    $found = New-Object 'System.Collections.Generic.List[object]'
    $stack = New-Object 'System.Collections.Generic.Stack[string]'
    $stack.Push($sync.ScanRoot)
    $dirs = 0
    $hs = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System
    $noExt = L 'w.file'
    while ($stack.Count -gt 0) {
        if ($sync.Cancel) { break }
        $d = $stack.Pop(); $dirs++
        if ($dirs % 300 -eq 0) { Send-Msg 'progress' @{ V = 0; Max = 0; Text = (L 'w.scanProgress' $dirs $found.Count $d) } }
        try {
            $di = New-Object System.IO.DirectoryInfo -ArgumentList $d
            foreach ($f in $di.GetFiles()) {
                if ($f.Length -ge $min -and (($f.Attributes -band $hs) -ne $hs)) {
                    $found.Add([pscustomobject]@{ Path = $f.FullName; Bytes = $f.Length; Modified = $f.LastWriteTime
                                                  Kind = $(if ($f.Extension) { $f.Extension.ToLower() } else { $noExt }); IsDir = $false })
                }
            }
            foreach ($s in $di.GetDirectories()) {
                if ($s.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                $n = $s.Name
                if ($n -eq 'System Volume Information' -or $n -eq '$Recycle.Bin' -or $n -match 'CrossDevice') { continue }
                if ($s.FullName -ieq $env:SystemRoot) { continue }
                $stack.Push($s.FullName)
            }
        } catch { }
    }
    $top = @($found | Sort-Object Bytes -Descending | Select-Object -First 300)
    Write-Log (L 'w.bigFound' $found.Count (Format-Size $min) $dirs $top.Count)
    Send-Msg 'found' $top
}

# --- Αναζήτηση node_modules / venv / caches μέσα σε projects ---
function Find-DevDirs {
    $names = 'node_modules', '.venv', 'venv', '__pycache__', '.next', '.nuxt', '.turbo', '.parcel-cache', '.angular'
    $skip = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, "$env:APPDATA\npm") |
            Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') + '\' }
    $found = New-Object 'System.Collections.Generic.List[object]'
    $stack = New-Object 'System.Collections.Generic.Stack[string]'
    $stack.Push($sync.ScanRoot)
    $dirs = 0
    while ($stack.Count -gt 0) {
        if ($sync.Cancel) { break }
        $d = $stack.Pop(); $dirs++
        if ($dirs % 300 -eq 0) { Send-Msg 'progress' @{ V = 0; Max = 0; Text = (L 'w.devProgress' $dirs $found.Count $d) } }
        try {
            $di = New-Object System.IO.DirectoryInfo -ArgumentList $d
            foreach ($s in $di.GetDirectories()) {
                if ($s.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                $n = $s.Name
                if ($n -eq 'System Volume Information' -or $n -eq '$Recycle.Bin' -or $n -match 'CrossDevice') { continue }
                $full = $s.FullName + '\'
                $skipIt = $false
                foreach ($k in $skip) { if ($full.StartsWith($k, [StringComparison]::OrdinalIgnoreCase)) { $skipIt = $true; break } }
                if ($skipIt) { continue }
                $isHit = $names -contains $n
                if ($isHit -and ($n -eq 'venv' -or $n -eq '.venv') -and -not (Test-Path -LiteralPath (Join-Path $s.FullName 'pyvenv.cfg'))) { $isHit = $false }
                if ($isHit) {
                    $found.Add([pscustomobject]@{ Path = $s.FullName; Bytes = (Get-DirSize $s.FullName); Modified = $s.LastWriteTime
                                                  Kind = $n; IsDir = $true })
                } else {
                    $stack.Push($s.FullName)
                }
            }
        } catch { }
    }
    $top = @($found | Sort-Object Bytes -Descending | Select-Object -First 500)
    $sum = [int64]0; foreach ($f in $found) { $sum += $f.Bytes }
    Write-Log (L 'w.devFound' $found.Count (Format-Size $sum))
    Send-Msg 'found' $top
}

# --- Διαγραφή επιλεγμένων από τη σελίδα «Μεγάλα αρχεία» ---
function Remove-SelectedItems {
    foreach ($it in @($sync.DeleteList)) {
        if ($sync.Cancel) { break }
        $p = $it.Path; $ok = $false
        if ((Test-Protected $p) -or (Test-UnderSystem $p)) {
            Write-Log (L 'w.protected' $p)
        } elseif ($it.IsDir) {
            Remove-Fast $p
            $ok = -not (Test-Path -LiteralPath $p)
        } else {
            try {
                if ($sync.UseRecycle) {
                    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($p,
                        [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
                        [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)
                    Write-Log (L 'w.toBin' $p)
                } else {
                    [IO.File]::Delete($p)
                    Write-Log (L 'w.delete' $p)
                }
            } catch { Write-Log (L 'w.error' "$p - $($_.Exception.Message)") }
            $ok = -not (Test-Path -LiteralPath $p)
        }
        Send-Msg 'deleted' @{ Path = $p; Ok = $ok }
    }
}

function Start-Main {
    $ids = @($sync.Items)
    $n = $ids.Count
    try {
        switch ($sync.Mode) {
            'bigfiles' { Find-LargeFiles; Send-Msg 'done' @{ Mode = 'bigfiles' }; return }
            'devdirs'  { Find-DevDirs; Send-Msg 'done' @{ Mode = 'devdirs' }; return }
            'disks'    { Get-DiskHealth; Send-Msg 'done' @{ Mode = 'disks' }; return }
            'delete'   {
                $f0 = Get-FreeBytes
                Remove-SelectedItems
                Send-Msg 'done' @{ Mode = 'delete'; Freed = [math]::Max([int64]0, [int64]((Get-FreeBytes) - $f0)) }
                return
            }
        }

        if ($sync.Mode -eq 'scan') {
            for ($i = 0; $i -lt $n; $i++) {
                if ($sync.Cancel) { break }
                $id = $ids[$i]
                Send-Msg 'progress' @{ V = $i; Max = $n; Text = (L 'w.scanItem' $sync.Names[$id]) }
                Send-Msg 'taskstart' $id
                $paths = @(Get-TaskPaths $id)
                $bytes = [int64]-1
                if ($paths.Count -gt 0) { $bytes = [int64]0; foreach ($p in $paths) { $bytes += Get-DirSize $p } }
                Send-Msg 'size' @{ Id = $id; Bytes = $bytes }
                if ($id -eq 'dism') {
                    $note = Get-ComponentStoreNote
                    if ($note) { Send-Msg 'note' @{ Id = $id; Text = $note } }
                }
            }
            Send-Msg 'progress' @{ V = $n; Max = $n; Text = (L 'w.scanDone') }
            Send-Msg 'done' @{ Mode = 'scan' }
            return
        }

        # Σειρά: πρώτα τερματισμός εφαρμογών (ξεκλειδώνει αρχεία), αργές εργασίες στο τέλος.
        # Το DISM RestoreHealth πριν από το sfc (σύσταση Microsoft: το sfc επισκευάζει από την εικόνα
        # που διορθώνει το DISM) και το defrag τελευταίο, ώστε το TRIM να καλύψει τον χώρο που ελευθερώθηκε.
        # Η επαναφορά δικτύου στο τέλος, ώστε να μην επηρεάσει το DISM RestoreHealth που θέλει Internet.
        $slow = 'dismrestore', 'sfc', 'wsl', 'dism', 'chkdsk', 'defrag', 'netreset'
        $ids = @($ids | Where-Object { $_ -eq 'killapps' }) +
               @($ids | Where-Object { $_ -ne 'killapps' -and $slow -notcontains $_ }) +
               @($slow | Where-Object { $ids -contains $_ })

        $free0 = Get-FreeBytes
        $t0 = Get-Date
        Write-Log (L 'w.start' $env:SystemDrive (Format-Size $free0))
        $cancelled = $false
        for ($i = 0; $i -lt $n; $i++) {
            if ($sync.Cancel) { $cancelled = $true; Write-Log (L 'w.cancelled'); break }
            $id = $ids[$i]
            $name = $sync.Names[$id]; if (-not $name) { $name = $id }
            Send-Msg 'progress' @{ V = $i; Max = $n; Text = "[$($i + 1)/$n] $name" }
            Write-Log "> $name"
            Send-Msg 'taskstart' $id
            try { Invoke-Task $id } catch { Write-Log (L 'w.error' $_.Exception.Message) }
            Send-Msg 'taskdone' $id
        }
        $free1 = Get-FreeBytes
        $elapsed = (Get-Date) - $t0
        $freed = [math]::Max([int64]0, [int64]($free1 - $free0))
        Write-Log (L 'w.end' ('{0:hh\:mm\:ss}' -f $elapsed) (Format-Size $freed) (Format-Size $free1))
        Send-Msg 'progress' @{ V = $n; Max = $n; Text = (L 'w.cleanDone') }
        Send-Msg 'done' @{ Mode = $sync.Mode; Freed = $freed; Free = $free1; Elapsed = $elapsed; Cancelled = $cancelled; Tasks = $n }
    } catch {
        Write-Log (L 'w.fatal' $_.Exception.Message)
        Send-Msg 'done' @{ Mode = $sync.Mode; Error = $true }
    }
}
'@

# Φόρτωση κειμένων και βοηθητικών συναρτήσεων και στο UI
. ([scriptblock]::Create($LangCore))
. ([scriptblock]::Create($WorkerCore))

# ============================================================
#  ΟΡΙΣΜΟΣ ΕΡΓΑΣΙΩΝ (ό,τι εμφανίζεται ως κουτάκι)
#  Id, ομάδα, προεπιλογή, όνομα/περιγραφή σε el και en
# ============================================================
# Οι εργασίες της ομάδας 'repair' δεν μπαίνουν στο δέντρο του Καθαρισμού: έχουν δική τους σελίδα
$GroupKeys = 'win', 'ide', 'dev', 'web', 'app', 'custom'

function T($id, $group, $default, $nameEl, $descEl, $nameEn, $descEn) {
    [pscustomobject]@{ Id = $id; Group = $group; Default = $default
                       Name = @{ el = $nameEl; en = $nameEn }; Desc = @{ el = $descEl; en = $descEn } }
}

$TaskMeta = @(
    T 'cleanmgr' 'win' $true `
        'Εκκαθάριση Δίσκου Windows (cleanmgr)' 'Εκτελεί την Εκκαθάριση Δίσκου των Windows (cleanmgr /sagerun) για: προσωρινά αρχεία, Windows Update Cleanup, αρχεία καταγραφής εγκατάστασης/αναβάθμισης, Delivery Optimization, μικρογραφίες, DirectX shader cache, παλιά πακέτα οδηγών κ.ά. Ο Κάδος Ανακύκλωσης και το Windows.old ΔΕΝ περιλαμβάνονται εδώ (έχουν δικές τους επιλογές).' `
        'Windows Disk Cleanup (cleanmgr)' 'Runs Windows Disk Cleanup (cleanmgr /sagerun) for: temporary files, Windows Update Cleanup, setup/upgrade logs, Delivery Optimization, thumbnails, DirectX shader cache, old driver packages and more. The Recycle Bin and Windows.old are NOT included here (they have their own options).'
    T 'winupdate' 'win' $true `
        'Cache Windows Update' 'Σταματά τις υπηρεσίες wuauserv και BITS, αδειάζει το SoftwareDistribution\Download και τις ξεκινά ξανά. Τα Windows θα ξανακατεβάσουν ό,τι χρειαστούν.' `
        'Windows Update cache' 'Stops the wuauserv and BITS services, empties SoftwareDistribution\Download and starts them again. Windows will re-download whatever it needs.'
    T 'usertemp' 'win' $true `
        'Προσωρινά αρχεία χρήστη (%TEMP%)' 'Αδειάζει τον φάκελο %TEMP% του χρήστη. Αρχεία που χρησιμοποιούνται αυτή τη στιγμή παραλείπονται αυτόματα.' `
        'User temporary files (%TEMP%)' 'Empties the user %TEMP% folder. Files currently in use are skipped automatically.'
    T 'systemtemp' 'win' $true `
        'Προσωρινά αρχεία συστήματος (Windows\Temp)' 'Αδειάζει τον φάκελο C:\Windows\Temp.' `
        'System temporary files (Windows\Temp)' 'Empties C:\Windows\Temp.'
    T 'recycle' 'win' $true `
        'Κάδος Ανακύκλωσης' 'Αδειάζει ΟΡΙΣΤΙΚΑ τον Κάδο Ανακύκλωσης σε όλους τους δίσκους.' `
        'Recycle Bin' 'PERMANENTLY empties the Recycle Bin on all drives.'
    T 'crashdumps' 'win' $true `
        'Crash dumps & αναφορές σφαλμάτων (WER)' 'Αρχεία που γράφονται όταν «κρασάρει» μια εφαρμογή ή τα Windows: CrashDumps, Minidump, MEMORY.DMP και οι αναφορές του Windows Error Reporting. Χρειάζονται μόνο αν ψάχνετε την αιτία ενός σφάλματος.' `
        'Crash dumps & error reports (WER)' 'Files written when an app or Windows crashes: CrashDumps, Minidump, MEMORY.DMP and Windows Error Reporting reports. Only needed if you are investigating a crash.'
    T 'dns' 'win' $true `
        'Cache DNS (ipconfig /flushdns)' 'Καθαρίζει την cache DNS. Δεν ελευθερώνει χώρο - βοηθά σε προβλήματα σύνδεσης/ιστοσελίδων.' `
        'DNS cache (ipconfig /flushdns)' 'Clears the DNS cache. Frees no space - helps with connection/website problems.'
    T 'windowsold' 'win' $false `
        'Παλιά εγκατάσταση Windows (Windows.old)' 'Διαγράφει τον φάκελο Windows.old που μένει μετά από μεγάλη αναβάθμιση των Windows (συχνά 10-30 GB) μέσω της Εκκαθάρισης Δίσκου. ΠΡΟΣΟΧΗ: μετά δεν μπορείτε να επιστρέψετε στην προηγούμενη έκδοση των Windows.' `
        'Previous Windows installation (Windows.old)' 'Deletes the Windows.old folder left after a major Windows upgrade (often 10-30 GB) through Disk Cleanup. WARNING: afterwards you cannot roll back to the previous Windows version.'
    T 'prefetch' 'win' $false `
        'Prefetch' 'Αδειάζει το C:\Windows\Prefetch. Ελευθερώνει λίγο χώρο· οι πρώτες εκκινήσεις εφαρμογών μετά θα είναι λίγο πιο αργές μέχρι να ξαναχτιστεί. Χρήσιμο κυρίως για αντιμετώπιση προβλημάτων.' `
        'Prefetch' 'Empties C:\Windows\Prefetch. Frees a little space; the first app launches afterwards are slightly slower until it is rebuilt. Mostly useful for troubleshooting.'
    T 'dism' 'win' $false `
        'DISM Component Cleanup (αργό, 10-20 λεπτά)' 'DISM /Online /Cleanup-Image /StartComponentCleanup: αφαιρεί παλιές εκδόσεις στοιχείων από το WinSxS. Διαρκεί 10-20 λεπτά και εκτελείται πάντα στο τέλος.' `
        'DISM Component Cleanup (slow, 10-20 min)' 'DISM /Online /Cleanup-Image /StartComponentCleanup: removes superseded component versions from WinSxS. Takes 10-20 minutes and always runs last.'
    T 'eventlogs' 'win' $false `
        'Αρχεία καταγραφής συμβάντων (System, Application)' 'Διαγράφει τα logs System και Application του Event Viewer. Χάνεται το ιστορικό σφαλμάτων.' `
        'Event logs (System, Application)' 'Clears the System and Application logs in Event Viewer. The error history is lost.'
    T 'hiberoff' 'win' $false `
        'Απενεργοποίηση αδρανοποίησης (hiberfil.sys)' 'powercfg /hibernate off: διαγράφει το C:\hiberfil.sys, που πιάνει συνήθως 40-75% της RAM (σε 32 GB RAM, 12-24 GB). Μαζί απενεργοποιούνται η αδρανοποίηση και η γρήγορη εκκίνηση (Fast Startup), οπότε η εκκίνηση από πλήρη τερματισμό μπορεί να αργεί λίγα δευτερόλεπτα. Η αναστολή λειτουργίας (sleep) ΔΕΝ επηρεάζεται. Επαναφορά: powercfg /hibernate on από γραμμή εντολών Διαχειριστή.' `
        'Turn off hibernation (hiberfil.sys)' 'powercfg /hibernate off: deletes C:\hiberfil.sys, which usually takes 40-75% of RAM (12-24 GB with 32 GB of RAM). Hibernation and Fast Startup are turned off with it, so booting from a full shutdown may take a few seconds longer. Sleep is NOT affected. To undo: powercfg /hibernate on from an Administrator command prompt.'

    T 'dismrestore' 'repair' $false `
        'Επισκευή εικόνας Windows (DISM RestoreHealth)' 'DISM /Online /Cleanup-Image /RestoreHealth: ελέγχει την εικόνα του συστήματος (component store) και αντικαθιστά τα κατεστραμμένα στοιχεία με υγιή από το Windows Update. Χρειάζεται σύνδεση στο Internet. Διαρκεί 10-30 λεπτά και εκτελείται πριν από το SFC, όπως συνιστά η Microsoft. Δεν ελευθερώνει χώρο.' `
        'Repair Windows image (DISM RestoreHealth)' 'DISM /Online /Cleanup-Image /RestoreHealth: checks the system image (component store) and replaces corrupted components with healthy ones from Windows Update. Needs an Internet connection. Takes 10-30 minutes and runs before SFC, as Microsoft recommends. Does not free space.'
    T 'sfc' 'repair' $false `
        'Έλεγχος αρχείων συστήματος (sfc /scannow)' 'Ελέγχει όλα τα προστατευμένα αρχεία των Windows και επαναφέρει όσα είναι κατεστραμμένα ή τροποποιημένα. Διαρκεί 10-20 λεπτά. Αναλυτικά αποτελέσματα στο %windir%\Logs\CBS\CBS.log. Αν αναφέρει αρχεία που δεν μπόρεσε να επιδιορθώσει, τικάρετε και το DISM RestoreHealth: η σειρά ρυθμίζεται αυτόματα.' `
        'System file check (sfc /scannow)' 'Checks all protected Windows files and restores those that are corrupted or modified. Takes 10-20 minutes. Full results in %windir%\Logs\CBS\CBS.log. If it reports files it could not repair, also tick DISM RestoreHealth: the order is set automatically.'
    T 'chkdsk' 'repair' $false `
        'Έλεγχος δίσκου για σφάλματα (chkdsk /scan)' 'chkdsk C: /scan: ελέγχει το σύστημα αρχείων NTFS του δίσκου των Windows ενώ αυτός χρησιμοποιείται, χωρίς επανεκκίνηση, και διορθώνει εν κινήσει όσα μπορεί. Αν βρει σφάλματα που θέλουν επανεκκίνηση, το αρχείο καταγραφής λέει τι να κάνετε. Διαρκεί λίγα λεπτά.' `
        'Check disk for errors (chkdsk /scan)' 'chkdsk C: /scan: checks the NTFS file system of the Windows drive while it is in use, without a restart, and fixes on the fly what it can. If it finds errors that need a restart, the log tells you what to do. Takes a few minutes.'
    T 'defrag' 'repair' $false `
        'Βελτιστοποίηση δίσκου για SSD ή HDD (defrag /O)' 'defrag C: /O: εφαρμόζει τη σωστή βελτιστοποίηση για τον τύπο του δίσκου, TRIM σε SSD και ανασυγκρότηση σε HDD. Εκτελείται τελευταίο, ώστε να καλύψει τον χώρο που ελευθερώθηκε από τον καθαρισμό. Σε SSD διαρκεί δευτερόλεπτα, σε HDD μπορεί και πάνω από ώρα.' `
        'Optimize drive for SSD or HDD (defrag /O)' 'defrag C: /O: applies the right optimization for the drive type, TRIM on SSDs and defragmentation on HDDs. Runs last, so it covers the space freed by the clean-up. Takes seconds on an SSD and can take over an hour on an HDD.'
    T 'netreset' 'repair' $false `
        'Επαναφορά δικτύου (Winsock & TCP/IP)' 'netsh winsock reset και netsh int ip reset (IPv4 και IPv6): επαναφέρει τις ρυθμίσεις δικτύου των Windows στις προεπιλογές. Βοηθά όταν το Internet δεν δουλεύει ενώ το Wi-Fi ή το καλώδιο φαίνεται συνδεδεμένο, ή μετά από VPN και προγράμματα που αλλάζουν το δίκτυο. Χάνονται τυχόν στατικές IP και ρυθμίσεις DNS που ορίσατε χειροκίνητα. Θέλει επανεκκίνηση και εκτελείται τελευταίο.' `
        'Network reset (Winsock & TCP/IP)' 'netsh winsock reset and netsh int ip reset (IPv4 and IPv6): resets the Windows network settings to their defaults. Helps when the Internet does not work although Wi-Fi or the cable shows as connected, or after VPNs and programs that change networking. Any static IPs and DNS servers you set by hand are lost. Needs a restart and runs last.'

    T 'cursor' 'ide' $true `
        'Cursor - caches' 'Cache, GPUCache, CachedData, Code Cache, WebStorage, Crashpad, CachedExtensionVSIXs του Cursor. Κλείστε το Cursor πριν τον καθαρισμό.' `
        'Cursor - caches' 'Cursor Cache, GPUCache, CachedData, Code Cache, WebStorage, Crashpad, CachedExtensionVSIXs. Close Cursor before cleaning.'
    T 'vscode' 'ide' $true `
        'VS Code - caches' 'Cache, GPUCache, CachedData, Code Cache, WebStorage, Crashpad, CachedExtensionVSIXs του VS Code. Κλείστε το VS Code πριν τον καθαρισμό.' `
        'VS Code - caches' 'VS Code Cache, GPUCache, CachedData, Code Cache, WebStorage, Crashpad, CachedExtensionVSIXs. Close VS Code before cleaning.'
    T 'antigravity' 'ide' $true `
        'Antigravity & Hermes - caches' 'Cache του Antigravity / Antigravity IDE και του Hermes.' `
        'Antigravity & Hermes - caches' 'Cache of Antigravity / Antigravity IDE and Hermes.'
    T 'jetbrains' 'ide' $true `
        'JetBrains IDEs - caches' 'Οι φάκελοι caches όλων των JetBrains IDE (IntelliJ, PyCharm, κ.λπ.). Ξαναδημιουργούνται με το επόμενο indexing.' `
        'JetBrains IDEs - caches' 'The caches folders of all JetBrains IDEs (IntelliJ, PyCharm, etc.). Rebuilt on the next indexing.'
    T 'oldstudio' 'ide' $true `
        'Παλιές εκδόσεις Android Studio' 'Ρυθμίσεις/caches παλαιότερων εκδόσεων Android Studio (AppData\Local και Roaming\Google\AndroidStudio*). Κρατά αυτόματα ΜΟΝΟ τη νεότερη έκδοση που βρίσκει.' `
        'Old Android Studio versions' 'Settings/caches of older Android Studio versions (AppData\Local and Roaming\Google\AndroidStudio*). Automatically keeps ONLY the newest version it finds.'
    T 'dart' 'ide' $true `
        'Dart Analysis Server (.dartServer)' 'Cache του Dart Analysis Server. Ξαναχτίζεται αυτόματα με το άνοιγμα του project.' `
        'Dart Analysis Server (.dartServer)' 'Dart Analysis Server cache. Rebuilt automatically when you open a project.'

    T 'flutter' 'dev' $true `
        'Flutter/Android projects - build αρχεία' 'Για κάθε project στον φάκελο projects (βλ. Ρυθμίσεις): build, .dart_tool, .gradle, android\.gradle, android\build, android\app\build, app\build, app\caches, app\jdks, app\wrapper. Ο πηγαίος κώδικας ΔΕΝ αγγίζεται.' `
        'Flutter/Android projects - build output' 'For every project in the projects folder (see Settings): build, .dart_tool, .gradle, android\.gradle, android\build, android\app\build, app\build, app\caches, app\jdks, app\wrapper. Source code is NOT touched.'
    T 'gradle' 'dev' $true `
        'Gradle - caches, daemons, wrappers' 'Gradle caches, daemon, .tmp και κατεβασμένες διανομές wrapper (%USERPROFILE%\.gradle ή GRADLE_USER_HOME). Το επόμενο build θα ξανακατεβάσει dependencies - θα αργήσει και θέλει internet.' `
        'Gradle - caches, daemons, wrappers' 'Gradle caches, daemon, .tmp and downloaded wrapper distributions (%USERPROFILE%\.gradle or GRADLE_USER_HOME). The next build re-downloads dependencies - slower and needs internet.'
    T 'npm' 'dev' $true `
        'npm / pnpm cache' 'Φάκελοι npm-cache, pnpm-cache και εντολή npm cache clean --force.' `
        'npm / pnpm cache' 'The npm-cache and pnpm-cache folders plus npm cache clean --force.'
    T 'yarn' 'dev' $true `
        'Yarn cache' 'Φάκελοι Yarn\Cache και Yarn\Berry\cache και εντολή yarn cache clean.' `
        'Yarn cache' 'The Yarn\Cache and Yarn\Berry\cache folders plus yarn cache clean.'
    T 'pip' 'dev' $true `
        'pip cache' 'Φάκελος pip\cache και εντολή pip cache purge.' `
        'pip cache' 'The pip\cache folder plus pip cache purge.'
    T 'nuget' 'dev' $false `
        'NuGet (.NET) packages & cache' 'Φάκελοι .nuget\packages, NuGet\v3-cache, plugins-cache, NuGetScratch και εντολή dotnet nuget locals all --clear. Το επόμενο build .NET θα ξανακατεβάσει τα πακέτα.' `
        'NuGet (.NET) packages & cache' 'The .nuget\packages, NuGet\v3-cache, plugins-cache and NuGetScratch folders plus dotnet nuget locals all --clear. The next .NET build re-downloads the packages.'
    T 'pubcache' 'dev' $false `
        'Flutter / Dart pub-cache' 'Ο φάκελος Pub\Cache (ή PUB_CACHE) με ΟΛΑ τα κατεβασμένα πακέτα Dart/Flutter. Μετά χρειάζεται «flutter pub get» σε κάθε project και διαγράφονται τα global εργαλεία (dart pub global).' `
        'Flutter / Dart pub-cache' 'The Pub\Cache folder (or PUB_CACHE) with ALL downloaded Dart/Flutter packages. Afterwards every project needs "flutter pub get", and global tools (dart pub global) are removed.'
    T 'arduino' 'dev' $true `
        'Arduino15 staging' 'Arduino15\staging - κατεβασμένα αρχεία εγκατάστασης πλακετών και βιβλιοθηκών.' `
        'Arduino15 staging' 'Arduino15\staging - downloaded board and library installers.'
    T 'androidmodels' 'dev' $true `
        'Android models (.android\models)' 'Ο φάκελος %USERPROFILE%\.android\models.' `
        'Android models (.android\models)' 'The %USERPROFILE%\.android\models folder.'
    T 'wsl' 'dev' $false `
        'Συμπίεση δίσκων WSL / Docker (αργό)' 'Κλείνει το WSL (wsl --shutdown) και συμπιέζει τους εικονικούς δίσκους ext4.vhdx / Docker με το diskpart, ώστε να επιστραφεί στα Windows ο χώρος που ελευθερώθηκε μέσα στο Linux. Δεν διαγράφει δεδομένα. Κλείστε πρώτα το Docker Desktop. Μπορεί να διαρκέσει αρκετά λεπτά.' `
        'Compact WSL / Docker disks (slow)' 'Shuts down WSL (wsl --shutdown) and compacts the ext4.vhdx / Docker virtual disks with diskpart, giving back to Windows the space freed inside Linux. No data is deleted. Quit Docker Desktop first. Can take several minutes.'

    T 'chrome' 'web' $false `
        'Google Chrome - cache' 'Cache, Code Cache, GPUCache, Service Worker cache και shader caches όλων των προφίλ. Κωδικοί, ιστορικό, σελιδοδείκτες και cookies ΔΕΝ αγγίζονται. Κλείστε το Chrome πριν.' `
        'Google Chrome - cache' 'Cache, Code Cache, GPUCache, Service Worker cache and shader caches of all profiles. Passwords, history, bookmarks and cookies are NOT touched. Close Chrome first.'
    T 'edge' 'web' $false `
        'Microsoft Edge - cache' 'Cache, Code Cache, GPUCache, Service Worker cache και shader caches όλων των προφίλ. Κωδικοί, ιστορικό, σελιδοδείκτες και cookies ΔΕΝ αγγίζονται. Κλείστε το Edge πριν.' `
        'Microsoft Edge - cache' 'Cache, Code Cache, GPUCache, Service Worker cache and shader caches of all profiles. Passwords, history, bookmarks and cookies are NOT touched. Close Edge first.'

    T 'discord' 'app' $true `
        'Discord - cache' 'Cache, Code Cache και GPUCache του Discord (και PTB / Canary). Οι συνομιλίες και ο λογαριασμός ΔΕΝ αγγίζονται. Κλείστε το Discord πριν (ή τικάρετε και τον τερματισμό εφαρμογών).' `
        'Discord - cache' 'Discord (and PTB / Canary) Cache, Code Cache and GPUCache. Chats and your account are NOT touched. Close Discord first (or also tick "Close apps").'
    T 'spotify' 'app' $true `
        'Spotify - cache' 'Ο φάκελος Spotify\Data (προσωρινή μνήμη τραγουδιών). Τα τραγούδια που έχετε κατεβάσει για offline ακρόαση ΔΕΝ αγγίζονται.' `
        'Spotify - cache' 'The Spotify\Data folder (streaming cache). Songs downloaded for offline listening are NOT touched.'
    T 'teams' 'app' $true `
        'Microsoft Teams - cache' 'Cache του κλασικού και του νέου Teams. Οι συνομιλίες είναι στο cloud και δεν χάνονται. Κλείστε το Teams πριν.' `
        'Microsoft Teams - cache' 'Cache of classic and new Teams. Chats live in the cloud and are not lost. Close Teams first.'
    T 'killapps' 'app' $false `
        'Τερματισμός εφαρμογών (Discord, Spotify, Steam...)' 'Τερματίζει (taskkill /F /T) τις εφαρμογές της λίστας στις Ρυθμίσεις. Εκτελείται ΠΡΩΤΟ ώστε να ξεκλειδώσουν τα αρχεία τους. Θα κλείσουν ΧΩΡΙΣ αποθήκευση!' `
        'Close apps (Discord, Spotify, Steam...)' 'Closes (taskkill /F /T) the apps listed in Settings. Runs FIRST so their files get unlocked. They close WITHOUT saving!'
)

# Εργασίες που υπήρχαν ήδη στη v6 (για σωστή μεταφορά των αποθηκευμένων επιλογών)
$V6Ids = 'cleanmgr', 'winupdate', 'usertemp', 'systemtemp', 'recycle', 'dns', 'dism', 'eventlogs', 'cursor', 'vscode',
         'antigravity', 'jetbrains', 'oldstudio', 'dart', 'flutter', 'gradle', 'npm', 'pip', 'arduino', 'androidmodels',
         'chrome', 'edge', 'killapps'

$DefaultKillList = 'discord.exe slack.exe Teams.exe ms-teams.exe Spotify.exe Steam.exe EpicGamesLauncher.exe WhatsApp.exe PowerToys.exe'
$DefaultProjects = Join-Path $env:USERPROFILE 'AndroidStudioProjects'

$MetaById  = @{}
$TaskNames = @{}
foreach ($t in $TaskMeta) { $MetaById[$t.Id] = $t }
function Update-TaskNames {
    foreach ($t in $TaskMeta) { $TaskNames[$t.Id] = $t.Name[$sync.Lang] }
}
Update-TaskNames
function Get-TaskDesc([string]$id) {
    if ($id -like 'custom:*') { return (L 'desc.custom') }
    return $MetaById[$id].Desc[$sync.Lang]
}

$SizeById = @{}
$NoteById = @{}   # σημείωση αντί για μέγεθος (π.χ. η ανάλυση του DISM)

$History = New-Object 'System.Collections.Generic.List[object]'
$h = Read-JsonFile $HistoryPath
if ($h) { foreach ($e in $h) { $History.Add($e) } }

# ============================================================
#  ΓΡΑΦΙΚΟ ΠΕΡΙΒΑΛΛΟΝ: βάση, controls, θέματα
# ============================================================
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
try {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SysOptNative {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern uint PrivateExtractIcons(string file, int index, int cx, int cy, IntPtr[] icons, uint[] ids, uint count, uint flags);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
}
'@
    [void][SysOptNative]::SetProcessDPIAware()
    # Δικό μας AppUserModelID: χωρίς αυτό η γραμμή εργασιών ομαδοποιεί το παράθυρο με το
    # powershell.exe και δείχνει το εικονίδιο του PowerShell αντί για το δικό μας.
    [void][SysOptNative]::SetCurrentProcessExplicitAppUserModelID('Kwstas147.UltimateSystemOptimizer')
} catch { }
[Windows.Forms.Application]::EnableVisualStyles()

# Controls ζωγραφισμένα με το χέρι (namespace SysOpt): κουμπιά, πλευρικό μενού, γραμμές εργασιών,
# κάρτες, μετρητές. Ο κώδικας C# μένει μέσα στο script, ώστε η εφαρμογή να είναι ένα αρχείο, και
# μεταγλωττίζεται στη μνήμη σε κάθε εκκίνηση (κάτω από 1 s). Δεν κρατάμε cache σε DLL: ένα αρχείο
# στο %LOCALAPPDATA% μπορεί να το αντικαταστήσει πρόγραμμα χωρίς δικαιώματα Διαχειριστή και να
# φορτωθεί έτσι μέσα σε εφαρμογή που τρέχει ως Διαχειριστής.
$UiSource = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

// Controls της εφαρμογής, ζωγραφισμένα με το χέρι ώστε να ακολουθούν τις δύο εμφανίσεις
// (Κλασική / Τερματικό). Όλα διαβάζουν χρώματα και γραμματοσειρές από την Pal, που τη γεμίζει
// το PowerShell (Set-Theme). Το BackColor κάθε control είναι «ambient»: το κληρονομεί από τον γονέα.
namespace SysOpt
{
    public static class Pal
    {
        public static bool Terminal, Dark;
        public static Color Bg, Side, Surface, Raised, Border, Text, Muted, Accent, AccentText, AccentFg, Good, Warn, Danger;
        public static float Scale = 1f;
        public static Font Ui, UiBold, Small, Title, Big, Mono, MonoSmall, Icon;

        // Αναδίπλωση μόνο στα κενά (το WordBreak των Windows σπάει ελληνικές λέξεις στη μέση).
        // Λέξη μεγαλύτερη από τη γραμμή μένει ολόκληρη και κόβεται με αποσιωπητικά κατά τη σχεδίαση.
        public const TextFormatFlags LineFlags = TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.Left | TextFormatFlags.Top;
        public static List<string> WrapLines(string text, Font font, int width) { return WrapLines(text, font, width, width, 0); }
        // Οι πρώτες narrowCount γραμμές έχουν πλάτος narrowWidth (π.χ. δίπλα σε άλλα στοιχεία)
        public static List<string> WrapLines(string text, Font font, int width, int narrowWidth, int narrowCount)
        {
            var lines = new List<string>();
            foreach (string para in (text ?? "").Replace("\r\n", "\n").Split('\n'))
            {
                // Κρεμαστή εσοχή: οι συνέχειες ενός στοιχείου λίστας («- », «• ») στοιχίζονται κάτω από το κείμενο
                string hang = "";
                var m = System.Text.RegularExpressions.Regex.Match(para, @"^\s*(?:[-•*]\s+|\d+[.)]\s+)?");
                if (m.Length > 0)
                {
                    // Μέτρηση ανάμεσα σε «|», ώστε να μετρούν και τα κενά στις άκρες
                    int bars = TextRenderer.MeasureText("||", font, Size.Empty, LineFlags).Width;
                    int pw = TextRenderer.MeasureText("|" + m.Value + "|", font, Size.Empty, LineFlags).Width - bars;
                    while (hang.Length < 24 && TextRenderer.MeasureText("|" + hang + " |", font, Size.Empty, LineFlags).Width - bars <= pw) hang += " ";
                }
                string cur = "";
                foreach (string word in para.Split(' '))
                {
                    string next = cur.Length == 0 ? word : cur + " " + word;
                    int w = lines.Count < narrowCount ? narrowWidth : width;
                    if (cur.Trim().Length > 0 && TextRenderer.MeasureText(next, font, Size.Empty, LineFlags).Width > w) { lines.Add(cur); cur = hang + word; }
                    else cur = next;
                }
                lines.Add(cur);
            }
            return lines;
        }
        public static int LineHeight(Font font) { return TextRenderer.MeasureText("Ág", font, Size.Empty, LineFlags).Height; }
        public static void DrawLines(Graphics g, List<string> lines, Font font, int x, int y, int width, Color color) { DrawLines(g, lines, font, x, y, width, width, 0, color, false); }
        // padded: με το εσωτερικό περιθώριο του TextRenderer, ώστε να στοιχίζεται με κείμενο που σχεδιάζεται χωρίς NoPadding
        public static void DrawLines(Graphics g, List<string> lines, Font font, int x, int y, int width, int narrowWidth, int narrowCount, Color color, bool padded)
        {
            int lh = LineHeight(font);
            var flags = (padded ? LineFlags & ~TextFormatFlags.NoPadding : LineFlags) | TextFormatFlags.PathEllipsis;
            for (int i = 0; i < lines.Count; i++)
                TextRenderer.DrawText(g, lines[i], font, new Rectangle(x, y + i * lh, i < narrowCount ? narrowWidth : width, lh), color, flags);
        }

        public static int S(double n) { return (int)Math.Round(n * Scale); }
        public static int Radius { get { return Terminal ? 0 : S(8); } }

        // t = 0 δίνει το a, t = 1 το b
        public static Color Blend(Color a, Color b, double t)
        {
            return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
        }

        public static string FormatSize(double b)
        {
            if (b >= 1073741824) return string.Format("{0:N2} GB", b / 1073741824);
            if (b >= 1048576) return string.Format("{0:N1} MB", b / 1048576);
            if (b >= 1024) return string.Format("{0:N0} KB", b / 1024);
            return string.Format("{0:N0} B", b);
        }

        // Κεφαλαία χωρίς τόνους (στα ελληνικά τα κεφαλαία δεν τονίζονται)
        public static string Caps(string s)
        {
            if (string.IsNullOrEmpty(s)) return s;
            string d = s.ToUpper(CultureInfo.CurrentCulture).Normalize(NormalizationForm.FormD);
            var sb = new StringBuilder(d.Length);
            foreach (char c in d) if (c != '́') sb.Append(c);
            return sb.ToString().Normalize(NormalizationForm.FormC);
        }

        // Στο Τερματικό οι τίτλοι γράφονται με κεφαλαία
        public static string T(string s) { return Terminal ? Caps(s) : s; }

        public static GraphicsPath RoundRect(RectangleF r, float rad)
        {
            var p = new GraphicsPath();
            if (rad < 1f) { p.AddRectangle(r); return p; }
            float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height));
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public static void FillRound(Graphics g, Color c, Rectangle r, int rad)
        {
            if (r.Width <= 0 || r.Height <= 0) return;
            using (var b = new SolidBrush(c))
            {
                if (rad <= 0) { g.FillRectangle(b, r); return; }
                var old = g.SmoothingMode; g.SmoothingMode = SmoothingMode.AntiAlias;
                using (var p = RoundRect(r, rad)) g.FillPath(b, p);
                g.SmoothingMode = old;
            }
        }

        public static void DrawRound(Graphics g, Color c, Rectangle r, int rad)
        {
            if (r.Width <= 1 || r.Height <= 1) return;
            using (var pen = new Pen(c, 1f))
            {
                if (rad <= 0) { g.DrawRectangle(pen, r.X, r.Y, r.Width - 1, r.Height - 1); return; }
                var old = g.SmoothingMode; g.SmoothingMode = SmoothingMode.AntiAlias;
                using (var p = RoundRect(new RectangleF(r.X + 0.5f, r.Y + 0.5f, r.Width - 1f, r.Height - 1f), rad)) g.DrawPath(pen, p);
                g.SmoothingMode = old;
            }
        }

        // Γραμμές οθόνης CRT, πάνω από το περιεχόμενο (μόνο στο Τερματικό)
        public static void Scanlines(Graphics g, Rectangle r)
        {
            if (!Terminal) return;
            var old = g.SmoothingMode; g.SmoothingMode = SmoothingMode.None;
            using (var pen = new Pen(Color.FromArgb(46, 0, 0, 0)))
            {
                int step = Math.Max(3, S(3));
                for (int y = r.Top + 1; y < r.Bottom; y += step) g.DrawLine(pen, r.Left, y, r.Right, y);
            }
            g.SmoothingMode = old;
        }

        // Κείμενο. Στο Τερματικό, με προαιρετική «λάμψη» φωσφόρου γύρω από τα γράμματα.
        public static void Txt(Graphics g, string t, Font f, Rectangle r, Color c, Color bg, TextFormatFlags fl, bool glow)
        {
            fl |= TextFormatFlags.NoPrefix;
            if (Terminal && glow)
            {
                Color gc = Blend(bg, c, 0.30);
                TextRenderer.DrawText(g, t, f, new Rectangle(r.X - 1, r.Y, r.Width, r.Height), gc, fl);
                TextRenderer.DrawText(g, t, f, new Rectangle(r.X + 1, r.Y, r.Width, r.Height), gc, fl);
                TextRenderer.DrawText(g, t, f, new Rectangle(r.X, r.Y - 1, r.Width, r.Height), gc, fl);
            }
            TextRenderer.DrawText(g, t, f, r, c, fl);
        }

        public static void Glyph(Graphics g, string glyph, Rectangle r, Color c)
        {
            TextRenderer.DrawText(g, glyph, Icon, r, c, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix);
        }
    }

    // Βασική κλάση: double buffering, χωρίς τρεμόπαιγμα, ροδέλα που περνά στη λίστα-γονέα
    public class SoBase : Control
    {
        public SoBase()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        }
        protected override void OnMouseWheel(MouseEventArgs e)
        {
            var list = Parent as SoList;
            if (list != null) list.Wheel(e.Delta); else base.OnMouseWheel(e);
        }
    }

    // ------------------------------------------------------------------
    //  Κουμπί: primary / secondary / danger / ghost
    // ------------------------------------------------------------------
    public class SoButton : SoBase, IButtonControl
    {
        bool hover, down;
        string kind = "secondary", glyph = "";
        public string Kind { get { return kind; } set { kind = value; Invalidate(); } }
        public string Glyph { get { return glyph; } set { glyph = value ?? ""; Refit(); } }
        public bool IconOnly;
        public DialogResult DialogResult { get; set; }

        public SoButton()
        {
            SetStyle(ControlStyles.Selectable | ControlStyles.StandardClick, true);
            SetStyle(ControlStyles.StandardDoubleClick, false);
            Cursor = Cursors.Hand; TabStop = true;
            Margin = new Padding(0, 0, Pal.S(8), 0);
            Size = new Size(Pal.S(100), Pal.S(34));
        }

        public void NotifyDefault(bool value) { }
        public void PerformClick() { if (Enabled) OnClick(EventArgs.Empty); }

        string Label
        {
            get
            {
                if (IconOnly && !Pal.Terminal) return "";
                return Pal.Terminal ? "[ " + Pal.Caps(Text) + " ]" : Text;
            }
        }
        Font F { get { return Pal.Terminal ? Pal.Mono : (kind == "primary" ? Pal.UiBold : Pal.Ui); } }
        bool ShowGlyph { get { return glyph.Length > 0 && !Pal.Terminal; } }

        public override Size GetPreferredSize(Size proposed)
        {
            string l = Label;
            int tw = l.Length > 0 ? TextRenderer.MeasureText(l, F, Size.Empty, TextFormatFlags.NoPrefix).Width : 0;
            int w = tw + (ShowGlyph ? Pal.S(22) : 0) + Pal.S(Pal.Terminal ? 14 : (l.Length > 0 ? 28 : 18));
            return new Size(Math.Max(w, Pal.S(36)), Pal.S(34));
        }

        public void Refit() { if (AutoSize) Size = GetPreferredSize(Size.Empty); Invalidate(); }

        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); Refit(); }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { down = true; Invalidate(); } base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { PerformClick(); e.Handled = true; }
            base.OnKeyDown(e);
        }
        protected override void OnClick(EventArgs e)
        {
            var f = FindForm();
            if (f != null && DialogResult != DialogResult.None) f.DialogResult = DialogResult;
            base.OnClick(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            bool en = Enabled;
            Color fill = Color.Empty, fg, border = Color.Empty;
            if (Pal.Terminal)
            {
                Color main = kind == "danger" ? Pal.Danger : Pal.Text;
                if (!en) { fg = Pal.Blend(bg, Pal.Muted, 0.6); border = Pal.Blend(bg, Pal.Muted, 0.4); }
                else if (hover || down || (kind == "primary" && Focused)) { fill = down ? Pal.Blend(main, bg, 0.25) : main; fg = bg; }
                else { fg = kind == "ghost" ? Pal.Muted : main; border = kind == "primary" || kind == "danger" ? main : Pal.Blend(bg, main, 0.45); }
                if (kind == "ghost" && !hover && !down) border = Color.Empty;
            }
            else
            {
                switch (kind)
                {
                    case "primary": fill = Pal.Accent; fg = Pal.AccentText; break;
                    case "danger": fill = Pal.Danger; fg = Color.White; break;
                    case "ghost": fill = Color.Empty; fg = Pal.AccentFg; break;
                    default: fill = Pal.Raised; fg = Pal.Text; border = Pal.Border; break;
                }
                if (en && hover)
                {
                    if (kind == "ghost") fill = Pal.Raised;
                    else fill = Pal.Blend(fill, Pal.Dark || kind != "secondary" ? Color.White : Color.Black, kind == "secondary" ? 0.05 : 0.12);
                }
                if (en && down && fill != Color.Empty) fill = Pal.Blend(fill, Color.Black, 0.15);
                if (!en)
                {
                    if (fill != Color.Empty) fill = Pal.Blend(fill, bg, 0.55);
                    fg = Pal.Blend(fg, bg, 0.5);
                }
            }
            int rad = Pal.Terminal ? 0 : Pal.S(6);
            if (fill != Color.Empty) Pal.FillRound(g, fill, r, rad);
            if (border != Color.Empty) Pal.DrawRound(g, border, r, rad);

            string l = Label;
            var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix;
            if (ShowGlyph)
            {
                int gw = Pal.S(16), gap = l.Length > 0 ? Pal.S(6) : 0;
                int tw = l.Length > 0 ? TextRenderer.MeasureText(l, F, Size.Empty, TextFormatFlags.NoPrefix).Width : 0;
                int x = (r.Width - (gw + gap + tw)) / 2;
                Pal.Glyph(g, glyph, new Rectangle(x, 0, gw, r.Height), fg);
                if (l.Length > 0) TextRenderer.DrawText(g, l, F, new Rectangle(x + gw + gap, 0, tw + Pal.S(4), r.Height), fg, flags | TextFormatFlags.Left);
            }
            else
            {
                Pal.Txt(g, l, F, r, fg, fill == Color.Empty ? bg : fill, flags | TextFormatFlags.HorizontalCenter, false);
            }
            if (Focused && ShowFocusCues)
            {
                var fr = Rectangle.Inflate(r, -Pal.S(3), -Pal.S(3));
                using (var pen = new Pen(fill != Color.Empty ? fg : Pal.AccentFg) { DashStyle = DashStyle.Dot })
                    g.DrawRectangle(pen, fr.X, fr.Y, fr.Width - 1, fr.Height - 1);
            }
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Στοιχείο πλευρικού μενού
    // ------------------------------------------------------------------
    public class SoNav : SoBase
    {
        bool hover, sel;
        public string Glyph = "";
        public bool Selected { get { return sel; } set { sel = value; Invalidate(); } }

        public SoNav()
        {
            SetStyle(ControlStyles.StandardClick, true);
            Cursor = Cursors.Hand;
            Height = Pal.S(40);
            Margin = new Padding(0, 0, 0, Pal.S(2));
        }
        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); Invalidate(); }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
            if (Pal.Terminal)
            {
                Color fg = Pal.Muted, fill = Color.Empty;
                if (sel) { fill = Pal.Text; fg = bg; }
                else if (hover) { fill = Pal.Raised; fg = Pal.Text; }
                if (fill != Color.Empty) using (var fb = new SolidBrush(fill)) g.FillRectangle(fb, r);
                string t = (sel ? "> " : "  ") + Pal.Caps(Text);
                Pal.Txt(g, t, Pal.Mono, new Rectangle(Pal.S(8), 0, r.Width - Pal.S(10), r.Height), fg, fill == Color.Empty ? bg : fill, flags, sel);
            }
            else
            {
                var box = new Rectangle(0, Pal.S(2), r.Width, r.Height - Pal.S(4));
                if (sel) Pal.FillRound(g, Pal.Raised, box, Pal.S(6));
                else if (hover) Pal.FillRound(g, Pal.Blend(bg, Pal.Raised, 0.6), box, Pal.S(6));
                if (sel) Pal.FillRound(g, Pal.AccentFg, new Rectangle(0, r.Height / 2 - Pal.S(8), Pal.S(3), Pal.S(16)), Pal.S(2));
                Pal.Glyph(g, Glyph, new Rectangle(Pal.S(12), 0, Pal.S(20), r.Height), sel ? Pal.AccentFg : Pal.Muted);
                TextRenderer.DrawText(g, Text, sel ? Pal.UiBold : Pal.Ui, new Rectangle(Pal.S(42), 0, r.Width - Pal.S(46), r.Height),
                    Pal.Text, flags | TextFormatFlags.NoPrefix);
            }
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Γραμμή εργασίας: διακόπτης, όνομα, περιγραφή, μέγεθος, κατάσταση, λεπτομέρειες
    // ------------------------------------------------------------------
    public class SoRow : SoBase
    {
        public string Id = "";
        string title = "", desc = "", detail = "", size = "", warn = "";
        bool chk, expanded, removable, locked, hover;
        int status, indent, lastWidth;
        Rectangle rToggle, rChevron, rRemove;
        static readonly List<SoRow> running = new List<SoRow>();
        static Timer spin;
        static int frame;

        public event EventHandler CheckedChanged, ExpandChanged, RemoveClicked;

        public SoRow()
        {
            SetStyle(ControlStyles.Selectable, true);
            TabStop = true; Cursor = Cursors.Hand;
            Height = Pal.S(56);
        }

        public string Title { get { return title; } set { title = value ?? ""; Invalidate(); } }
        public string Desc { get { return desc; } set { desc = value ?? ""; Invalidate(); } }
        public string Detail { get { return detail; } set { detail = value ?? ""; Relayout(); } }
        public string SizeText { get { return size; } set { size = value ?? ""; Changed(); } }
        public string WarnText { get { return warn; } set { warn = value ?? ""; Invalidate(); } }
        public bool Removable { get { return removable; } set { removable = value; Changed(); } }
        public bool Locked { get { return locked; } set { locked = value; Cursor = value ? Cursors.Default : Cursors.Hand; Invalidate(); } }
        public int Indent { get { return indent; } set { indent = value; Invalidate(); } }
        public bool Checked { get { return chk; } set { chk = value; Invalidate(); } }
        public bool Expanded { get { return expanded; } set { expanded = value; Relayout(); } }

        // 0: τίποτα, 1: σε αναμονή, 2: εκτελείται, 3: ολοκληρώθηκε
        public int Status
        {
            get { return status; }
            set
            {
                status = value;
                if (value == 2) { if (!running.Contains(this)) running.Add(this); StartSpin(); }
                else running.Remove(this);
                Changed();
            }
        }

        static void StartSpin()
        {
            if (spin == null)
            {
                spin = new Timer { Interval = 120 };
                spin.Tick += delegate { frame++; foreach (var r in running.ToArray()) r.Invalidate(); if (running.Count == 0) spin.Stop(); };
            }
            spin.Start();
        }

        int Collapsed { get { return Pal.S(56); } }
        int TextX { get { return Pal.S(16) + indent + Pal.S(Pal.Terminal ? 34 : 38) + Pal.S(14); } }
        List<string> detailLines = new List<string>();
        int narrowCount, narrowWidth;
        // Η δεξιά άκρη του κειμένου της κεφαλής: ό,τι μένει αριστερά από βελάκι, αφαίρεση, κατάσταση, μέγεθος
        // (ίδια αριθμητική με το OnPaint)
        int TextRight(int width)
        {
            int right = width - Pal.S(10) - Pal.S(34);
            if (removable) right -= Pal.S(34);
            if (status >= 1 && status <= 3) right -= Pal.S(40);
            if (size.Length > 0) right -= Math.Min(Pal.S(260), TextRenderer.MeasureText(size, Pal.Mono, Size.Empty, TextFormatFlags.NoPrefix).Width + Pal.S(8)) + Pal.S(8);
            return right;
        }
        void Changed() { if (expanded && detail.Length > 0) Relayout(); else Invalidate(); }
        int DetailTop { get { return Pal.S(31); } }
        int DetailWidth { get { return Math.Max(Pal.S(100), Width - TextX - Pal.S(24)); } }

        public void Relayout()
        {
            int h = Collapsed;
            if (expanded && detail.Length > 0)
            {
                // Οι γραμμές που πέφτουν δίπλα στο μέγεθος/κατάσταση/βελάκι είναι στενότερες
                int lh = Pal.LineHeight(Pal.Small);
                narrowCount = Math.Max(0, (Collapsed - DetailTop + lh - 1) / lh);
                narrowWidth = Math.Max(Pal.S(40), TextRight(Width) - TextX);
                // Το περιθώριο του TextRenderer (padded) τρώει λίγο πλάτος: η αναδίπλωση γίνεται λίγο νωρίτερα
                detailLines = Pal.WrapLines(detail, Pal.Small, DetailWidth - Pal.S(8), narrowWidth - Pal.S(8), narrowCount);
                h = Math.Max(Collapsed, DetailTop + detailLines.Count * Pal.LineHeight(Pal.Small) + Pal.S(12));
            }
            if (Height != h) Height = h;
            Invalidate();
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (expanded && Width != lastWidth) { lastWidth = Width; Relayout(); }
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        void Toggle()
        {
            if (locked) return;
            chk = !chk; Invalidate();
            if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty);
        }
        void Expand()
        {
            expanded = !expanded;
            if (ExpandChanged != null) ExpandChanged(this, EventArgs.Empty);
            Relayout();
        }

        protected override void OnMouseClick(MouseEventArgs e)
        {
            base.OnMouseClick(e);
            if (e.Button != MouseButtons.Left) return;
            Focus();
            if (rChevron.Contains(e.Location)) Expand();
            else if (removable && rRemove.Contains(e.Location)) { if (!locked && RemoveClicked != null) RemoveClicked(this, EventArgs.Empty); }
            else Toggle();
        }

        protected override bool IsInputKey(Keys k) { return k == Keys.Up || k == Keys.Down || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space) { Toggle(); e.Handled = true; }
            else if (e.KeyCode == Keys.Enter) { Expand(); e.Handled = true; }
            else if (e.KeyCode == Keys.Up || e.KeyCode == Keys.Down) { MoveFocus(e.KeyCode == Keys.Down); e.Handled = true; }
            base.OnKeyDown(e);
        }

        // Εστίαση στην προηγούμενη/επόμενη ορατή γραμμή ή ομάδα της λίστας
        void MoveFocus(bool down)
        {
            if (Parent == null) return;
            Control best = null;
            foreach (Control c in Parent.Controls)
            {
                if (c == this || !c.Visible || !(c is SoRow || c is SoGroup)) continue;
                if (down && c.Top > Top && (best == null || c.Top < best.Top)) best = c;
                if (!down && c.Top < Top && (best == null || c.Top > best.Top)) best = c;
            }
            if (best != null)
            {
                best.Focus();
                var list = Parent as ScrollableControl;
                if (list != null) list.ScrollControlIntoView(best);
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            Color rowBg = bg;
            if (hover && !locked) rowBg = Pal.Terminal ? Pal.Raised : Pal.Blend(bg, Pal.Raised, 0.75);
            g.Clear(rowBg);
            int H = Collapsed, x0 = Pal.S(16) + indent;
            var one = TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter | TextFormatFlags.Left;

            if (status == 2) using (var sb = new SolidBrush(Pal.AccentFg)) g.FillRectangle(sb, 0, 0, Pal.S(3), r.Height);

            // Διακόπτης
            if (Pal.Terminal)
            {
                rToggle = new Rectangle(x0, 0, Pal.S(34), H);
                Color c = locked ? Pal.Muted : (chk ? Pal.Text : Pal.Muted);
                Pal.Txt(g, chk ? "[■]" : "[ ]", Pal.Mono, rToggle, c, rowBg, one, chk);
            }
            else
            {
                rToggle = new Rectangle(x0, (H - Pal.S(20)) / 2, Pal.S(38), Pal.S(20));
                Color track = chk ? Pal.Accent : rowBg;
                Color knob = chk ? Color.White : Pal.Muted;
                if (locked) { track = Pal.Blend(track, rowBg, 0.5); knob = Pal.Blend(knob, rowBg, 0.5); }
                Pal.FillRound(g, track, rToggle, rToggle.Height / 2);
                if (!chk) Pal.DrawRound(g, locked ? Pal.Blend(Pal.Muted, rowBg, 0.5) : Pal.Muted, rToggle, rToggle.Height / 2);
                int k = Pal.S(12), ky = rToggle.Y + (rToggle.Height - k) / 2;
                int kx = chk ? rToggle.Right - k - Pal.S(4) : rToggle.X + Pal.S(4);
                Pal.FillRound(g, knob, new Rectangle(kx, ky, k, k), k / 2);
            }

            // Δεξιά: λεπτομέρειες, αφαίρεση, κατάσταση, μέγεθος
            int right = r.Width - Pal.S(10);
            rChevron = new Rectangle(right - Pal.S(30), (H - Pal.S(30)) / 2, Pal.S(30), Pal.S(30));
            right = rChevron.X - Pal.S(4);
            if (Pal.Terminal) Pal.Txt(g, expanded ? "[-]" : "[+]", Pal.Mono, rChevron, Pal.Muted, rowBg, one | TextFormatFlags.HorizontalCenter, false);
            else Pal.Glyph(g, expanded ? "" : "", rChevron, Pal.Muted);

            if (removable)
            {
                rRemove = new Rectangle(right - Pal.S(30), rChevron.Y, Pal.S(30), Pal.S(30));
                right = rRemove.X - Pal.S(4);
                if (Pal.Terminal) Pal.Txt(g, "[x]", Pal.Mono, rRemove, Pal.Danger, rowBg, one | TextFormatFlags.HorizontalCenter, false);
                else Pal.Glyph(g, "", rRemove, Pal.Danger);
            }
            else rRemove = Rectangle.Empty;

            string st = ""; Color stc = Pal.Muted;
            if (Pal.Terminal)
            {
                if (status == 1) st = "[..]";
                else if (status == 2) { st = "[" + "|/-\\"[frame % 4] + "]"; stc = Pal.Text; }
                else if (status == 3) { st = "[OK]"; stc = Pal.Good; }
            }
            else
            {
                if (status == 1) st = "○";
                else if (status == 2) { st = "◐◓◑◒".Substring(frame % 4, 1); stc = Pal.AccentFg; }
                else if (status == 3) { st = "✓"; stc = Pal.Good; }
            }
            if (st.Length > 0)
            {
                var rs = new Rectangle(right - Pal.S(40), 0, Pal.S(40), H);
                TextRenderer.DrawText(g, st, Pal.Terminal ? Pal.Mono : Pal.UiBold, rs, stc, one | TextFormatFlags.HorizontalCenter);
                right = rs.X;
            }
            if (size.Length > 0)
            {
                int sw = Math.Min(Pal.S(260), TextRenderer.MeasureText(size, Pal.Mono, Size.Empty, TextFormatFlags.NoPrefix).Width + Pal.S(8));
                var rz = new Rectangle(right - sw, 0, sw, H);
                TextRenderer.DrawText(g, size, Pal.Mono, rz, Pal.Text, one | TextFormatFlags.Right);
                right = rz.X - Pal.S(8);
            }

            // Όνομα (+ σήμα προειδοποίησης) και περιγραφή μίας γραμμής
            int tx = TextX, tw = Math.Max(Pal.S(40), right - tx);
            Font tf = Pal.Terminal ? Pal.Mono : Pal.Ui;
            int titleW = Math.Min(tw, TextRenderer.MeasureText(title, tf, Size.Empty, TextFormatFlags.NoPrefix).Width);
            var rt = new Rectangle(tx, Pal.S(8), tw, Pal.S(22));
            TextRenderer.DrawText(g, title, tf, rt, locked && !chk ? Pal.Muted : Pal.Text, one);
            if (warn.Length > 0 && titleW + Pal.S(24) < tw)
            {
                var rw = new Rectangle(tx + titleW + Pal.S(2), rt.Y, Pal.S(22), rt.Height);
                if (Pal.Terminal) TextRenderer.DrawText(g, "!", Pal.Mono, rw, Pal.Warn, one | TextFormatFlags.HorizontalCenter);
                else Pal.Glyph(g, "", rw, Pal.Warn);
            }
            // Ανοιγμένη γραμμή: οι λεπτομέρειες (πλήρης περιγραφή, προειδοποίηση, φάκελοι) παίρνουν
            // τη θέση της περιγραφής μίας γραμμής, ώστε να μη φαίνεται το ίδιο κείμενο δύο φορές.
            if (expanded && detail.Length > 0)
                Pal.DrawLines(g, detailLines, Pal.Small, tx, DetailTop, DetailWidth, narrowWidth, narrowCount, Pal.Blend(Pal.Text, rowBg, 0.15), true);
            else
                TextRenderer.DrawText(g, desc, Pal.Small, new Rectangle(tx, Pal.S(29), tw, Pal.S(20)), Pal.Muted, one);

            using (var pen = new Pen(Pal.Blend(Pal.Border, bg, 0.35))) g.DrawLine(pen, x0, r.Height - 1, r.Width - Pal.S(10), r.Height - 1);
            if (Focused && ShowFocusCues)
                using (var pen = new Pen(Pal.AccentFg) { DashStyle = DashStyle.Dot }) g.DrawRectangle(pen, 1, 1, r.Width - 3, r.Height - 3);
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Επικεφαλίδα ομάδας: άνοιγμα/κλείσιμο, επιλογή όλων, πλήθος, σύνολο
    // ------------------------------------------------------------------
    public class SoGroup : SoBase
    {
        public string Key = "";
        string title = "", info = "", total = "";
        int state;
        bool expanded = true, hover, locked;
        Rectangle rBox;
        public event EventHandler ToggleAll, ExpandChanged;

        public SoGroup()
        {
            SetStyle(ControlStyles.Selectable, true);
            TabStop = true; Cursor = Cursors.Hand;
            Height = Pal.S(46);
        }
        public string Title { get { return title; } set { title = value ?? ""; Invalidate(); } }
        public string Info { get { return info; } set { info = value ?? ""; Invalidate(); } }
        public string TotalText { get { return total; } set { total = value ?? ""; Invalidate(); } }
        // 0: καμία, 1: όλες, 2: μερικές
        public int State { get { return state; } set { state = value; Invalidate(); } }
        public bool Expanded { get { return expanded; } set { expanded = value; Invalidate(); } }
        public bool Locked { get { return locked; } set { locked = value; Invalidate(); } }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        void DoToggleAll() { if (!locked && ToggleAll != null) ToggleAll(this, EventArgs.Empty); }
        void DoExpand() { expanded = !expanded; Invalidate(); if (ExpandChanged != null) ExpandChanged(this, EventArgs.Empty); }

        protected override void OnMouseClick(MouseEventArgs e)
        {
            base.OnMouseClick(e);
            if (e.Button != MouseButtons.Left) return;
            Focus();
            if (rBox.Contains(e.Location)) DoToggleAll(); else DoExpand();
        }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space) { DoToggleAll(); e.Handled = true; }
            else if (e.KeyCode == Keys.Enter) { DoExpand(); e.Handled = true; }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            Color head = Pal.Terminal ? (hover ? Pal.Raised : bg) : Pal.Blend(bg, Pal.Raised, hover ? 0.9 : 0.55);
            g.Clear(head);
            var one = TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter | TextFormatFlags.Left;
            var rc = new Rectangle(Pal.S(8), 0, Pal.S(24), r.Height);
            rBox = new Rectangle(Pal.S(36), 0, Pal.S(Pal.Terminal ? 34 : 24), r.Height);
            int tx;
            if (Pal.Terminal)
            {
                TextRenderer.DrawText(g, expanded ? "v" : ">", Pal.Mono, rc, Pal.Muted, one | TextFormatFlags.HorizontalCenter);
                string b = state == 1 ? "[■]" : state == 2 ? "[-]" : "[ ]";
                Pal.Txt(g, b, Pal.Mono, rBox, locked ? Pal.Muted : Pal.Text, head, one, state == 1);
                tx = rBox.Right + Pal.S(8);
                Pal.Txt(g, Pal.Caps(title), Pal.UiBold, new Rectangle(tx, 0, r.Width - tx - Pal.S(200), r.Height), Pal.Text, head, one, true);
            }
            else
            {
                Pal.Glyph(g, expanded ? "" : "", rc, Pal.Muted);
                int bs = Pal.S(16);
                var box = new Rectangle(rBox.X + (rBox.Width - bs) / 2, (r.Height - bs) / 2, bs, bs);
                Color acc = locked ? Pal.Blend(Pal.Accent, head, 0.5) : Pal.Accent;
                if (state == 0) Pal.DrawRound(g, Pal.Muted, box, Pal.S(4));
                else
                {
                    Pal.FillRound(g, acc, box, Pal.S(4));
                    if (state == 1) Pal.Glyph(g, "", box, Color.White);
                    else g.FillRectangle(Brushes.White, box.X + Pal.S(4), box.Y + bs / 2 - 1, bs - Pal.S(8), Math.Max(2, Pal.S(2)));
                }
                tx = rBox.Right + Pal.S(10);
                TextRenderer.DrawText(g, title, Pal.UiBold, new Rectangle(tx, 0, r.Width - tx - Pal.S(200), r.Height), Pal.Text, one);
            }
            int titleW = TextRenderer.MeasureText(Pal.T(title), Pal.UiBold, Size.Empty, TextFormatFlags.NoPrefix).Width;
            TextRenderer.DrawText(g, info, Pal.Small, new Rectangle(tx + titleW + Pal.S(10), 0, Pal.S(80), r.Height), Pal.Muted, one);
            TextRenderer.DrawText(g, total, Pal.Mono, new Rectangle(r.Width - Pal.S(200), 0, Pal.S(200) - Pal.S(56), r.Height), Pal.Text, one | TextFormatFlags.Right);
            if (Focused && ShowFocusCues)
                using (var pen = new Pen(Pal.AccentFg) { DashStyle = DashStyle.Dot }) g.DrawRectangle(pen, 1, 1, r.Width - 3, r.Height - 3);
            using (var pen = new Pen(Pal.Border)) g.DrawLine(pen, 0, r.Height - 1, r.Width, r.Height - 1);
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Λίστα με κύλιση για ομάδες/γραμμές (στοιβάζονται με Dock = Top)
    // ------------------------------------------------------------------
    public class SoList : Panel
    {
        public SoList()
        {
            AutoScroll = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        }
        public void SetItems(Control[] items)
        {
            SuspendLayout();
            Controls.Clear();
            for (int i = items.Length - 1; i >= 0; i--) { items[i].Dock = DockStyle.Top; Controls.Add(items[i]); }
            ResumeLayout(true);
        }
        public void Wheel(int delta)
        {
            int y = -AutoScrollPosition.Y - delta / 120 * Pal.S(56);
            AutoScrollPosition = new Point(0, Math.Max(0, y));
        }
        protected override void OnPaintBackground(PaintEventArgs e) { base.OnPaintBackground(e); Pal.Scanlines(e.Graphics, ClientRectangle); }
    }

    // Επιφάνεια σελίδας / πλευρικού μενού (στο Τερματικό με γραμμές CRT)
    public class SoPage : Panel
    {
        public SoPage() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); }
        protected override void OnPaintBackground(PaintEventArgs e) { base.OnPaintBackground(e); Pal.Scanlines(e.Graphics, ClientRectangle); }
    }

    // Κάρτα: στρογγυλεμένη επιφάνεια με περίγραμμα. Στο Τερματικό, πλαίσιο με τίτλο πάνω στη γραμμή.
    public class SoCard : Panel
    {
        string caption = "";
        public string Caption { get { return caption; } set { caption = value ?? ""; Invalidate(); } }
        public SoCard()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.UserPaint, true);
            Padding = new Padding(Pal.S(16));
        }
        protected override void OnPaintBackground(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle;
            g.Clear(Parent != null ? Parent.BackColor : Pal.Bg);
            var flags = TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding;
            string t = null; Size sz = Size.Empty; var frame = r;
            if (Pal.Terminal && caption.Length > 0)
            {
                // Το πλαίσιο ξεκινά στη μέση του τίτλου, ώστε ο τίτλος να «κόβει» τη γραμμή του
                t = " " + Pal.Caps(caption) + " ";
                sz = TextRenderer.MeasureText(t, Pal.MonoSmall, Size.Empty, flags);
                frame = new Rectangle(0, sz.Height / 2, r.Width, r.Height - sz.Height / 2);
            }
            Pal.FillRound(g, BackColor, frame, Pal.Radius);
            Pal.DrawRound(g, Pal.Terminal ? Pal.Blend(Pal.Bg, Pal.Text, 0.55) : Pal.Border, frame, Pal.Radius);
            if (t != null)
            {
                var rc = new Rectangle(Pal.S(12), 0, sz.Width, sz.Height);
                using (var cb = new SolidBrush(BackColor)) g.FillRectangle(cb, rc.X, frame.Y, rc.Width, rc.Bottom - frame.Y);
                TextRenderer.DrawText(g, t, Pal.MonoSmall, rc, Pal.Text, flags);
            }
            Pal.Scanlines(g, frame);
        }
    }

    // ------------------------------------------------------------------
    //  Τίτλος σελίδας. Στο Τερματικό: "> ΤΙΤΛΟΣ" με κέρσορα που αναβοσβήνει.
    // ------------------------------------------------------------------
    public class SoTitle : SoBase
    {
        readonly Timer tm = new Timer { Interval = 530 };
        bool caret = true;
        public SoTitle()
        {
            Height = Pal.S(40);
            tm.Tick += delegate { caret = !caret; if (Pal.Terminal && Visible) Invalidate(); };
            tm.Start();
        }
        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); Invalidate(); }
        protected override void Dispose(bool disposing) { if (disposing) tm.Dispose(); base.Dispose(disposing); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            string t = Pal.Terminal ? "> " + Pal.Caps(Text) + (caret ? "█" : " ") : Text;
            Pal.Txt(g, t, Pal.Title, r, Pal.Text, bg, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis, true);
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Αριθμός που «μετράει» μέχρι τη νέα τιμή (bytes) ή απλό κείμενο
    // ------------------------------------------------------------------
    public class SoValue : SoBase
    {
        double shown, target, from;
        string plain = "";
        Timer tm;
        DateTime t0;
        Color valueColor = Color.Empty;
        public bool BigFont = true;
        public Color ValueColor { get { return valueColor; } set { valueColor = value; Invalidate(); } }

        public SoValue() { Height = Pal.S(40); }

        public void SetBytes(double b, bool animate)
        {
            plain = null; target = b;
            if (!animate) { shown = b; if (tm != null) tm.Stop(); Refit(); Invalidate(); return; }
            from = shown; t0 = DateTime.Now;
            if (tm == null) { tm = new Timer { Interval = 16 }; tm.Tick += Step; }
            tm.Start();
        }
        public void SetText(string s) { plain = s ?? ""; if (tm != null) tm.Stop(); Refit(); Invalidate(); }

        void Step(object sender, EventArgs e)
        {
            double k = Math.Min(1.0, (DateTime.Now - t0).TotalMilliseconds / 700.0);
            double ease = 1 - Math.Pow(1 - k, 3);
            shown = from + (target - from) * ease;
            if (k >= 1) { shown = target; tm.Stop(); }
            Refit(); Invalidate();
        }

        string Display { get { return plain ?? Pal.FormatSize(shown); } }
        Font F { get { return BigFont ? Pal.Big : Pal.UiBold; } }

        // Γραμματοσειρά που χωράει στο πλάτος (μόνο όταν το πλάτος είναι σταθερό)
        Font fit, fitBase; string fitText; int fitWidth;
        Font FitFont(string s, int w)
        {
            Font f = F;
            if (AutoSize || w <= 0) return f;
            int tw = TextRenderer.MeasureText(s, f, Size.Empty, TextFormatFlags.NoPrefix).Width;
            if (tw <= w) return f;
            if (fit != null && fitText == s && fitWidth == w && fitBase == f) return fit;
            if (fit != null) fit.Dispose();
            float size = Math.Max(8f, f.SizeInPoints * (float)w / tw * 0.96f);
            fit = new Font(f.FontFamily, size, f.Style, GraphicsUnit.Point);
            fitText = s; fitWidth = w; fitBase = f;
            return fit;
        }

        public override Size GetPreferredSize(Size proposed)
        {
            var sz = TextRenderer.MeasureText(Display, F, Size.Empty, TextFormatFlags.NoPrefix);
            return new Size(sz.Width + Pal.S(6), Math.Max(Height, sz.Height));
        }
        public void Refit() { if (AutoSize) { var p = GetPreferredSize(Size.Empty); if (p.Width != Width) Width = p.Width; } }
        protected override void Dispose(bool disposing)
        {
            if (disposing) { if (tm != null) tm.Dispose(); if (fit != null) fit.Dispose(); }
            base.Dispose(disposing);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            Color c = valueColor.IsEmpty ? Pal.Text : valueColor;
            string s = Display;
            Pal.Txt(g, s, FitFont(s, r.Width - Pal.S(4)), r, c, bg, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine, BigFont);
            Pal.Scanlines(g, r);
        }
    }

    // ------------------------------------------------------------------
    //  Κείμενο πολλών γραμμών (υπότιτλοι σελίδων). Το ύψος ακολουθεί το πλάτος και το κείμενο.
    //  Αναδίπλωση μόνο σε κενά: η Label σπάει λέξεις στη μέση στο τέλος της γραμμής.
    // ------------------------------------------------------------------
    public class SoText : SoBase
    {
        readonly List<string> lines = new List<string>();
        int lastWidth = -1, lineH;
        public SoText() { TabStop = false; }

        void Wrap(int w)
        {
            lines.Clear();
            lines.AddRange(Pal.WrapLines(Text, Font, w));
            lineH = Pal.LineHeight(Font);
        }

        public void Fit()
        {
            int w = Width - Padding.Horizontal;
            if (w <= 0) return;
            Wrap(w);
            int h = lines.Count * lineH + Padding.Vertical;
            if (Height != h) Height = h;
            Invalidate();
        }
        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); Fit(); }
        protected override void OnFontChanged(EventArgs e) { base.OnFontChanged(e); Fit(); }
        protected override void OnPaddingChanged(EventArgs e) { base.OnPaddingChanged(e); Fit(); }
        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (Width != lastWidth) { lastWidth = Width; Fit(); }
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(BackColor);
            Pal.DrawLines(g, lines, Font, Padding.Left, Padding.Top, Width - Padding.Horizontal, ForeColor);
            Pal.Scanlines(g, ClientRectangle);
        }
    }

    // Μπάρα χρήσης δίσκου. Στο Τερματικό: τετραγωνάκια.
    public class SoMeter : SoBase
    {
        double v;
        public double Value { get { return v; } set { v = Math.Max(0, Math.Min(1, value)); Invalidate(); } }
        public SoMeter() { Height = Pal.S(8); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            Color fill = v > 0.95 ? Pal.Danger : v > 0.85 ? Pal.Warn : Pal.AccentFg;
            if (Pal.Terminal)
            {
                int bw = Pal.S(7), gap = Pal.S(3);
                int n = Math.Max(1, (r.Width + gap) / (bw + gap));
                int on = (int)Math.Round(n * v);
                using (var bOn = new SolidBrush(fill)) using (var bOff = new SolidBrush(Pal.Blend(bg, Pal.Text, 0.16)))
                    for (int i = 0; i < n; i++) g.FillRectangle(i < on ? bOn : bOff, i * (bw + gap), 0, bw, r.Height);
            }
            else
            {
                int rad = r.Height / 2;
                Pal.FillRound(g, Pal.Blend(bg, Pal.Text, Pal.Dark ? 0.16 : 0.10), r, rad);
                int w = (int)Math.Round(r.Width * v);
                if (w > 0) Pal.FillRound(g, fill, new Rectangle(0, 0, Math.Max(w, r.Height), r.Height), rad);
            }
            Pal.Scanlines(g, r);
        }
    }

    // Μπάρα προόδου (με κίνηση όταν η διάρκεια είναι άγνωστη)
    public class SoProgress : SoBase
    {
        int val, max = 100, phase;
        bool marquee;
        readonly Timer tm = new Timer { Interval = 40 };
        public SoProgress()
        {
            Height = Pal.S(6);
            tm.Tick += delegate { phase = (phase + 1) % 1000; Invalidate(); };
        }
        public int Value { get { return val; } set { val = Math.Max(0, value); Invalidate(); } }
        public int Maximum { get { return max; } set { max = Math.Max(1, value); Invalidate(); } }
        public bool Marquee { get { return marquee; } set { marquee = value; if (value) tm.Start(); else tm.Stop(); Invalidate(); } }
        protected override void Dispose(bool disposing) { if (disposing) tm.Dispose(); base.Dispose(disposing); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; var r = ClientRectangle; Color bg = BackColor;
            g.Clear(bg);
            double f = Math.Min(1.0, (double)val / max);
            if (Pal.Terminal)
            {
                int bw = Pal.S(8), gap = Pal.S(3);
                int n = Math.Max(1, (r.Width + gap) / (bw + gap));
                int on = (int)Math.Round(n * f), m0 = (phase / 2) % (n + 6) - 6;
                using (var bOn = new SolidBrush(Pal.Text)) using (var bOff = new SolidBrush(Pal.Blend(bg, Pal.Text, 0.12)))
                    for (int i = 0; i < n; i++)
                    {
                        bool lit = marquee ? (i >= m0 && i < m0 + 6) : i < on;
                        g.FillRectangle(lit ? bOn : bOff, i * (bw + gap), 0, bw, r.Height);
                    }
            }
            else
            {
                int rad = r.Height / 2;
                Pal.FillRound(g, Pal.Blend(bg, Pal.Text, Pal.Dark ? 0.14 : 0.08), r, rad);
                if (marquee)
                {
                    int w = r.Width / 4, x = (int)((phase * Pal.S(6)) % (r.Width + w)) - w;
                    var seg = Rectangle.Intersect(r, new Rectangle(x, 0, w, r.Height));
                    if (seg.Width > 0) Pal.FillRound(g, Pal.AccentFg, seg, rad);
                }
                else
                {
                    int w = (int)Math.Round(r.Width * f);
                    if (w > 0) Pal.FillRound(g, Pal.AccentFg, new Rectangle(0, 0, Math.Max(w, r.Height), r.Height), rad);
                }
            }
        }
    }

    // ------------------------------------------------------------------
    //  ListView: ζωγραφισμένα κελιά, κεφαλίδες και κουτάκια σύμφωνα με το θέμα
    // ------------------------------------------------------------------
    public static class SoLv
    {
        public static void Attach(ListView lv)
        {
            lv.OwnerDraw = true;
            lv.BorderStyle = BorderStyle.None;
            // Ψηλότερες γραμμές: το ύψος ορίζεται από τη λίστα εικόνων
            lv.SmallImageList = new ImageList { ImageSize = new Size(1, Pal.S(28)) };
            lv.DrawColumnHeader += DrawHeader;
            lv.DrawItem += delegate (object s, DrawListViewItemEventArgs e) { };
            lv.DrawSubItem += DrawSub;
            lv.Resize += delegate { FillLastColumn(lv); };
            lv.ColumnWidthChanged += delegate (object s, ColumnWidthChangedEventArgs e) { if (e.ColumnIndex != lv.Columns.Count - 1) FillLastColumn(lv); };
        }

        // Η τελευταία στήλη γεμίζει το υπόλοιπο πλάτος (αλλιώς μένει λευκό κενό στην κεφαλίδα)
        public static void FillLastColumn(ListView lv)
        {
            int n = lv.Columns.Count;
            if (n == 0) return;
            int used = 0;
            for (int i = 0; i < n - 1; i++) used += lv.Columns[i].Width;
            int w = lv.ClientSize.Width - used;
            if (w > Pal.S(60) && lv.Columns[n - 1].Width != w) lv.Columns[n - 1].Width = w;
        }

        static void DrawHeader(object s, DrawListViewColumnHeaderEventArgs e)
        {
            var lv = (ListView)s; var g = e.Graphics;
            Color bg = Pal.Terminal ? lv.BackColor : Pal.Blend(lv.BackColor, Pal.Raised, 0.8);
            using (var b = new SolidBrush(bg)) g.FillRectangle(b, e.Bounds);
            using (var pen = new Pen(Pal.Terminal ? Pal.Blend(Pal.Bg, Pal.Text, 0.55) : Pal.Border))
            {
                g.DrawLine(pen, e.Bounds.Left, e.Bounds.Bottom - 1, e.Bounds.Right, e.Bounds.Bottom - 1);
                g.DrawLine(pen, e.Bounds.Right - 1, e.Bounds.Top + Pal.S(6), e.Bounds.Right - 1, e.Bounds.Bottom - Pal.S(6));
            }
            var r = new Rectangle(e.Bounds.X + Pal.S(8), e.Bounds.Y, e.Bounds.Width - Pal.S(10), e.Bounds.Height);
            TextRenderer.DrawText(g, Pal.T(e.Header.Text), Pal.Terminal ? Pal.MonoSmall : Pal.UiBold, r, Pal.Terminal ? Pal.Text : Pal.Muted,
                TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
        }

        static void DrawSub(object s, DrawListViewSubItemEventArgs e)
        {
            var lv = (ListView)s; var g = e.Graphics;
            bool sel = e.Item.Selected;
            Color bg = lv.BackColor;
            if (sel) bg = Pal.Terminal ? Pal.Text : Pal.Blend(lv.BackColor, Pal.Accent, Pal.Dark ? 0.35 : 0.16);
            Color fg = e.SubItem.ForeColor;
            if (e.Item.UseItemStyleForSubItems || fg.IsEmpty || fg.ToArgb() == lv.ForeColor.ToArgb()) fg = Pal.Text;
            if (sel && Pal.Terminal) fg = Pal.Bg;
            using (var b = new SolidBrush(bg)) g.FillRectangle(b, e.Bounds);
            var tr = e.Bounds;
            if (e.ColumnIndex == 0 && lv.CheckBoxes)
            {
                int slot = SystemInformation.SmallIconSize.Width + Pal.S(6);
                int bs = Pal.S(14);
                var box = new Rectangle(e.Bounds.X + Pal.S(3) + (SystemInformation.SmallIconSize.Width - bs) / 2, e.Bounds.Y + (e.Bounds.Height - bs) / 2, bs, bs);
                if (Pal.Terminal)
                    TextRenderer.DrawText(g, e.Item.Checked ? "[■]" : "[ ]", lv.Font, new Rectangle(e.Bounds.X, e.Bounds.Y, slot + Pal.S(6), e.Bounds.Height), fg,
                        TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.NoPrefix);
                else if (e.Item.Checked)
                {
                    Pal.FillRound(g, Pal.Accent, box, Pal.S(3));
                    Pal.Glyph(g, "", box, Color.White);
                }
                else Pal.DrawRound(g, sel ? fg : Pal.Muted, box, Pal.S(3));
                tr = new Rectangle(e.Bounds.X + slot + Pal.S(Pal.Terminal ? 10 : 2), e.Bounds.Y, e.Bounds.Width - slot, e.Bounds.Height);
            }
            var rt = new Rectangle(tr.X + Pal.S(6), tr.Y, tr.Width - Pal.S(10), tr.Height);
            TextRenderer.DrawText(g, e.SubItem.Text, lv.Font, rt, fg,
                TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
        }
    }

    // ------------------------------------------------------------------
    //  Windows: σκοτεινές μπάρες κύλισης, χρώμα γραμμής τίτλου, αναλαμπή, πρόοδος στη γραμμή εργασιών
    // ------------------------------------------------------------------
    public static class Native
    {
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string id);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
        [DllImport("user32.dll")] static extern bool FlashWindowEx(ref FLASHWINFO fi);
        [StructLayout(LayoutKind.Sequential)]
        struct FLASHWINFO { public uint cbSize; public IntPtr hwnd; public uint dwFlags; public uint uCount; public uint dwTimeout; }

        public static void ScrollTheme(Control c, bool dark)
        {
            try { SetWindowTheme(c.Handle, dark ? "DarkMode_Explorer" : "Explorer", null); } catch { }
        }

        // dark: σκοτεινή γραμμή τίτλου. custom: δικό μας χρώμα (Windows 11, αλλιώς αγνοείται)
        public static void TitleBar(Form f, bool dark, bool custom, Color caption, Color text)
        {
            try
            {
                int v = dark ? 1 : 0;
                DwmSetWindowAttribute(f.Handle, 20, ref v, 4);
                int def = unchecked((int)0xFFFFFFFF);
                int cc = custom ? ColorTranslator.ToWin32(caption) : def;
                int tc = custom ? ColorTranslator.ToWin32(text) : def;
                DwmSetWindowAttribute(f.Handle, 35, ref cc, 4);
                DwmSetWindowAttribute(f.Handle, 36, ref tc, 4);
                DwmSetWindowAttribute(f.Handle, 34, ref tc, 4);
            }
            catch { }
        }

        // Αναλαμπή του κουμπιού στη γραμμή εργασιών μέχρι να έρθει το παράθυρο μπροστά
        public static void Flash(Form f)
        {
            try
            {
                var fi = new FLASHWINFO();
                fi.cbSize = (uint)Marshal.SizeOf(fi); fi.hwnd = f.Handle; fi.dwFlags = 3 | 12;
                FlashWindowEx(ref fi);
            }
            catch { }
        }
    }

    [ComImport, Guid("ea1afb91-9e28-4b86-90e9-9e9f8a5eefaf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITaskbarList3
    {
        void HrInit();
        void AddTab(IntPtr hwnd);
        void DeleteTab(IntPtr hwnd);
        void ActivateTab(IntPtr hwnd);
        void SetActiveAlt(IntPtr hwnd);
        void MarkFullscreenWindow(IntPtr hwnd, [MarshalAs(UnmanagedType.Bool)] bool fullscreen);
        void SetProgressValue(IntPtr hwnd, ulong completed, ulong total);
        void SetProgressState(IntPtr hwnd, int flags);
    }

    [ComImport, Guid("56FDF344-FD6D-11d0-958A-006097C9A090"), ClassInterface(ClassInterfaceType.None)]
    class TaskbarInstance { }

    // Πρόοδος πάνω στο εικονίδιο της γραμμής εργασιών. Κατάσταση: 0 καμία, 1 άγνωστη διάρκεια, 2 κανονική
    public static class Taskbar
    {
        static ITaskbarList3 inst;
        static bool failed;
        public static void Set(IntPtr hwnd, int state, int value, int max)
        {
            if (failed) return;
            try
            {
                if (inst == null) { inst = (ITaskbarList3)new TaskbarInstance(); inst.HrInit(); }
                inst.SetProgressState(hwnd, state);
                if (state == 2) inst.SetProgressValue(hwnd, (ulong)Math.Max(0, value), (ulong)Math.Max(1, max));
            }
            catch { failed = true; }
        }
    }
}
'@
try {
    Add-Type -TypeDefinition $UiSource -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop
} catch {
    [void][Windows.Forms.MessageBox]::Show("UI: $($_.Exception.Message)", 'System Optimizer', 'OK', 'Error')
    exit 1
}

$gfx = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $S = $gfx.DpiX / 96.0; $gfx.Dispose()
# $script:S ρητά: οι handlers έχουν param($s, ...) και οι μεταβλητές του PowerShell δεν κάνουν
# διάκριση πεζών/κεφαλαίων, οπότε ένα σκέτο $S θα έπαιρνε τον sender αντί για την κλίμακα DPI.
function P([double]$n) { [int][math]::Round($n * $script:S) }
[SysOpt.Pal]::Scale = [single]$S

# --- Θέματα: «Κλασική» εμφάνιση (φωτεινή / σκοτεινή) και «Τερματικό» (πράσινος φώσφορος) ---
function C([int]$r, [int]$g, [int]$b) { [Drawing.Color]::FromArgb($r, $g, $b) }
$White = [Drawing.Color]::White
$Themes = @{
    Light    = @{ Bg = (C 243 243 243); Side = (C 233 236 240); Surface = $White; Raised = (C 240 242 245); Border = (C 214 218 224)
                  Text = (C 28 28 28); Muted = (C 96 96 96); Accent = (C 0 95 184); AccentText = $White; AccentFg = (C 0 95 184)
                  Good = (C 16 124 16); Warn = (C 186 110 0); Danger = (C 196 43 28); Grid = (C 232 232 232)
                  Bar = (C 0 95 184); BarHover = (C 0 66 130); LogBg = (C 250 251 252); LogText = (C 40 40 40) }
    Dark     = @{ Bg = (C 32 32 32); Side = (C 24 24 24); Surface = (C 43 43 43); Raised = (C 55 55 55); Border = (C 70 70 70)
                  Text = (C 232 232 232); Muted = (C 160 160 160); Accent = (C 0 103 192); AccentText = $White; AccentFg = (C 96 170 255)
                  Good = (C 108 203 95); Warn = (C 240 170 40); Danger = (C 232 72 56); Grid = (C 58 58 58)
                  Bar = (C 77 160 255); BarHover = (C 150 200 255); LogBg = (C 26 26 26); LogText = (C 220 220 220) }
    Terminal = @{ Bg = (C 5 10 6); Side = (C 7 14 8); Surface = (C 8 17 10); Raised = (C 14 32 18); Border = (C 28 92 44)
                  Text = (C 51 255 119); Muted = (C 34 150 74); Accent = (C 51 255 119); AccentText = (C 5 10 6); AccentFg = (C 51 255 119)
                  Good = (C 140 255 170); Warn = (C 255 191 0); Danger = (C 255 85 60); Grid = (C 16 48 24)
                  Bar = (C 51 255 119); BarHover = (C 170 255 200); LogBg = (C 4 8 5); LogText = (C 51 255 119) }
}
$script:ThemeName = if ($Settings -and @('Light', 'Dark', 'Terminal') -contains $Settings.Theme) { [string]$Settings.Theme } else { 'Light' }
# Η κλασική εκδοχή (φωτεινή/σκοτεινή) στην οποία επιστρέφει το κουμπί «Εμφάνιση»
$script:ClassicTheme = if ($Settings -and @('Light', 'Dark') -contains $Settings.ClassicTheme) { [string]$Settings.ClassicTheme }
                       elseif ($script:ThemeName -ne 'Terminal') { $script:ThemeName } else { 'Dark' }
$script:Theme = $Themes[$script:ThemeName]

# --- Γραμματοσειρές: δύο έτοιμα σετ που απλώς ανταλλάσσονται ---
$InstalledFonts = @((New-Object Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name })
function Find-Font([string[]]$names) {
    foreach ($n in $names) { if ($InstalledFonts -contains $n) { return $n } }
    return $names[-1]
}
function New-Font([string]$name, [double]$size, [string]$style = 'Regular') {
    New-Object Drawing.Font($name, [single]$size, [Drawing.FontStyle]$style)
}
$MonoName = Find-Font @('Cascadia Mono', 'Consolas')
$IconName = Find-Font @('Segoe Fluent Icons', 'Segoe MDL2 Assets')
$FontsClassic = @{
    Ui = (New-Font 'Segoe UI' 9.5); UiBold = (New-Font 'Segoe UI Semibold' 9.5); Small = (New-Font 'Segoe UI' 8.5)
    Title = (New-Font 'Segoe UI Semibold' 17); Big = (New-Font 'Segoe UI Semibold' 19)
    Mono = (New-Font $MonoName 9.5); MonoSmall = (New-Font $MonoName 8.5); Icon = (New-Font $IconName 11)
}
$FontsTerm = @{
    Ui = $FontsClassic.Mono; UiBold = (New-Font $MonoName 9.5 'Bold'); Small = $FontsClassic.MonoSmall
    Title = (New-Font $MonoName 16 'Bold'); Big = (New-Font $MonoName 19 'Bold')
    Mono = $FontsClassic.Mono; MonoSmall = $FontsClassic.MonoSmall; Icon = $FontsClassic.Icon
}

# Περνά χρώματα και γραμματοσειρές στην Pal, από όπου τα διαβάζουν όλα τα controls
function Set-Pal([string]$name) {
    $T = $Themes[$name]
    $fs = if ($name -eq 'Terminal') { $FontsTerm } else { $FontsClassic }
    [SysOpt.Pal]::Terminal = ($name -eq 'Terminal'); [SysOpt.Pal]::Dark = ($name -ne 'Light')
    [SysOpt.Pal]::Bg = $T.Bg; [SysOpt.Pal]::Side = $T.Side; [SysOpt.Pal]::Surface = $T.Surface
    [SysOpt.Pal]::Raised = $T.Raised; [SysOpt.Pal]::Border = $T.Border; [SysOpt.Pal]::Text = $T.Text
    [SysOpt.Pal]::Muted = $T.Muted; [SysOpt.Pal]::Accent = $T.Accent; [SysOpt.Pal]::AccentText = $T.AccentText
    [SysOpt.Pal]::AccentFg = $T.AccentFg; [SysOpt.Pal]::Good = $T.Good; [SysOpt.Pal]::Warn = $T.Warn
    [SysOpt.Pal]::Danger = $T.Danger
    [SysOpt.Pal]::Ui = $fs.Ui; [SysOpt.Pal]::UiBold = $fs.UiBold; [SysOpt.Pal]::Small = $fs.Small
    [SysOpt.Pal]::Title = $fs.Title; [SysOpt.Pal]::Big = $fs.Big; [SysOpt.Pal]::Mono = $fs.Mono
    [SysOpt.Pal]::MonoSmall = $fs.MonoSmall; [SysOpt.Pal]::Icon = $fs.Icon
}
Set-Pal $script:ThemeName   # πριν δημιουργηθεί οποιοδήποτε control: τα κουμπιά μετρούν το κείμενό τους

# Γλυφές (Segoe Fluent Icons / Segoe MDL2 Assets)
function G([int]$code) { [string][char]$code }
$Gl = @{
    Home = G 0xE80F; Clean = G 0xE74D; Repair = G 0xE90F; Folder = G 0xE8B7; History = G 0xE81C; Diag = G 0xE9D9
    Moon = G 0xE708; Sun = G 0xE706; Info = G 0xE946; Stop = G 0xE71A; Log = G 0xE8A5; Search = G 0xE721
    Add = G 0xE8F4; Settings = G 0xE713; All = G 0xE8B3; None = G 0xE8E6; Undo = G 0xE7A7; Refresh = G 0xE72C
    Close = G 0xE711; Open = G 0xE838; Appear = G 0xE790; Play = G 0xE768; Tasks = G 0xE762
}

# ============================================================
#  ΒΟΗΘΗΤΙΚΑ ΓΙΑ ΤΗΝ ΚΑΤΑΣΚΕΥΗ
#  Ρόλοι στο Tag των τυπικών controls: 'f:<γραμματοσειρά> <χρώμα>', π.χ. 'f:small muted'.
#  Τα χρώματα και οι γραμματοσειρές εφαρμόζονται στο Apply-ThemeTo, ώστε να αλλάζουν με το θέμα.
# ============================================================
function New-SoBtn([string]$kind = 'secondary', [string]$glyph = '') {
    $b = New-Object SysOpt.SoButton
    $b.Kind = $kind; $b.AutoSize = $true
    if ($glyph) { $b.Glyph = $glyph }
    $b
}
function New-Lbl([string]$role = 'f:ui', [switch]$Auto) {
    $l = New-Object Windows.Forms.Label
    $l.UseMnemonic = $false; $l.UseCompatibleTextRendering = $false
    $l.Tag = $role; $l.AutoSize = [bool]$Auto
    $l
}
# Κείμενο πολλών γραμμών: το ύψος του ακολουθεί το πλάτος και το κείμενο (SoText)
function New-WrapLbl([string]$role) {
    $l = New-Object SysOpt.SoText
    $l.Tag = $role; $l.Dock = 'Top'
    $l
}
# Κείμενο σταθερού πλάτους που αναδιπλώνεται στα κενά (για διαλόγους μέσα σε FlowLayoutPanel)
function New-FixedText([string]$role, [int]$width, [string]$text) {
    $l = New-Object SysOpt.SoText
    $l.Tag = $role; $l.Width = $width; $l.Text = $text
    $l
}
function New-Flow([string]$dock, [string]$dir) {
    $f = New-Object Windows.Forms.FlowLayoutPanel
    $f.Dock = $dock; $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    if ($dir) { $f.FlowDirection = $dir }
    $f
}
function New-Gap([int]$h, [string]$dock = 'Top') {
    $p = New-Object Windows.Forms.Panel
    $p.Dock = $dock; $p.Height = P $h
    $p
}
function New-Line([string]$dock = 'Top') {
    $p = New-Object Windows.Forms.Panel
    $p.Dock = $dock; $p.Height = [math]::Max(1, [int]$script:S); $p.Tag = 'line'
    $p
}
# Πεδίο κειμένου: TextBox χωρίς περίγραμμα μέσα σε κάρτα (περίγραμμα και στρογγυλές γωνίες)
function New-InputHost($inner, [int]$width) {
    $h = New-Object SysOpt.SoCard
    $h.Tag = 'input'; $h.Height = P 32
    $h.Padding = New-Object Windows.Forms.Padding((P 8), (P 7), (P 6), (P 4))
    $h.Margin = New-Object Windows.Forms.Padding(0, 0, (P 8), (P 8))
    if ($width -gt 0) { $h.Width = P $width }
    $inner.Dock = 'Fill'; $inner.BorderStyle = 'None'
    $h.Controls.Add($inner)
    $h
}
function New-ListView([int[]]$widths) {
    $lv = New-Object Windows.Forms.ListView
    $lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.HideSelection = $false
    foreach ($w in $widths) { [void]$lv.Columns.Add('', (P $w)) }
    [SysOpt.SoLv]::Attach($lv)
    $lv
}
function New-Page {
    $p = New-Object SysOpt.SoPage
    $p.Dock = 'Fill'; $p.Visible = $false
    $p.Padding = New-Object Windows.Forms.Padding((P 28), (P 18), (P 28), (P 16))
    $p
}
# Τίτλος και υπότιτλος σελίδας. Καλείται ΜΕΤΑ το σώμα της σελίδας: όποιο control με Dock = Top
# προστεθεί τελευταίο μπαίνει πιο ψηλά.
function Add-PageHead($page) {
    $sub = New-WrapLbl 'f:ui muted'
    $sub.Padding = New-Object Windows.Forms.Padding(0, (P 2), 0, (P 14))
    $title = New-Object SysOpt.SoTitle
    $title.Dock = 'Top'
    $page.Controls.Add($sub); $page.Controls.Add($title)
    @{ Title = $title; Sub = $sub }
}
# Κάρτες με τίτλο: στην κλασική εμφάνιση ο τίτλος είναι ετικέτα μέσα στην κάρτα,
# στο Τερματικό γράφεται πάνω στη γραμμή του πλαισίου.
$TitledCards = New-Object 'System.Collections.Generic.List[object]'
function New-Card {
    $c = New-Object SysOpt.SoCard
    $c
}
# Κάρτες με ύψος ίσο με το περιεχόμενό τους (Dock Top/Bottom παιδιά + padding).
# Το ύψος ξαναϋπολογίζεται όταν το κείμενο αναδιπλωθεί αλλιώς (αλλαγή πλάτους, γλώσσας ή γραμματοσειράς).
$FitCards = New-Object 'System.Collections.Generic.List[object]'
function Fit-Card($card) {
    $h = $card.Padding.Vertical
    $term = [SysOpt.Pal]::Terminal
    # Όχι $ch.Visible: σε κρυφή σελίδα είναι πάντα $false. Ο τίτλος κρύβεται μόνο στο Τερματικό.
    foreach ($ch in $card.Controls) {
        if ($ch.Dock -ne 'Top' -and $ch.Dock -ne 'Bottom') { continue }
        if ($term -and $ch.Name -eq 'cardTitle') { continue }
        $h += $ch.Height
    }
    if ($card.Height -ne $h) { $card.Height = $h }
}
function Register-FitCard($card, $text) {
    $FitCards.Add($card)
    $text.add_SizeChanged({ param($s, $e) Fit-Card $s.Parent })
}
function Add-CardTitle($card, [string]$key) {
    $t = New-Lbl 'f:bold'
    $t.Dock = 'Top'; $t.Height = P 30; $t.TextAlign = 'TopLeft'; $t.Name = 'cardTitle'
    $card.Controls.Add($t)   # τελευταίο: μπαίνει πάνω από τα υπόλοιπα
    $TitledCards.Add(@{ Card = $card; Label = $t; Key = $key })
    $t
}

# ============================================================
#  ΠΑΡΑΘΥΡΟ
# ============================================================
$AppVersion = '8.1'
$form = New-Object Windows.Forms.Form
$form.Text = 'Ultimate System Optimizer'
$form.AutoScaleMode = 'None'
$form.Font = [SysOpt.Pal]::Ui
$form.KeyPreview = $true
$form.Size = New-Object Drawing.Size((P 1200), (P 800))
$form.MinimumSize = New-Object Drawing.Size((P 1000), (P 660))
$form.StartPosition = 'CenterScreen'
# Θέση και μέγεθος από την προηγούμενη φορά, αν χωράνε ακόμη σε κάποια οθόνη
if ($Settings -and $Settings.Window) {
    try {
        $wb = New-Object Drawing.Rectangle([int]$Settings.Window.X, [int]$Settings.Window.Y, [int]$Settings.Window.W, [int]$Settings.Window.H)
        $onScreen = $false
        foreach ($scr in [Windows.Forms.Screen]::AllScreens) {
            $vis = [Drawing.Rectangle]::Intersect($scr.WorkingArea, $wb)
            if ($vis.Width -ge (P 200) -and $vis.Height -ge (P 120)) { $onScreen = $true }
        }
        if ($onScreen -and $wb.Width -ge $form.MinimumSize.Width -and $wb.Height -ge $form.MinimumSize.Height) {
            $form.StartPosition = 'Manual'; $form.Bounds = $wb
            if ($Settings.Window.Max) { $form.WindowState = 'Maximized' }
        }
    } catch { }
}
# Εικονίδιο: από το .exe, αλλιώς SystemOptimizer.ico δίπλα στο script, αλλιώς του cleanmgr
foreach ($ic in @($IconPath, (Join-Path $BaseDir 'SystemOptimizer.ico'), "$env:SystemRoot\System32\cleanmgr.exe")) {
    if (-not $ic -or -not (Test-Path -LiteralPath $ic)) { continue }
    try {
        $form.Icon = if ($ic -like '*.ico') { New-Object Drawing.Icon($ic) } else { [Drawing.Icon]::ExtractAssociatedIcon($ic) }
        $script:IconFile = $ic
        break
    } catch { }
}

# Εικονίδιο σε μεγάλο μέγεθος. Τα frames του .ico είναι συμπιεσμένα PNG, που το Drawing.Icon
# του .NET 4 δεν μετατρέπει σωστά, οπότε το διαβάζουν τα Windows (από .ico ή από .exe).
function Get-AppIconImage([int]$size) {
    $px = P $size
    if ($script:IconFile) {
        $h = New-Object IntPtr[] 1; $ids = New-Object uint32[] 1
        try {
            if ([SysOptNative]::PrivateExtractIcons($script:IconFile, 0, $px, $px, $h, $ids, 1, 0) -eq 1 -and $h[0] -ne [IntPtr]::Zero) {
                $bmp = [Drawing.Icon]::FromHandle($h[0]).ToBitmap()
                [void][SysOptNative]::DestroyIcon($h[0])
                return $bmp
            }
        } catch { }
    }
    if ($form.Icon) { return $form.Icon.ToBitmap() }
    return $null
}

$tip = New-Object Windows.Forms.ToolTip
$notify = New-Object Windows.Forms.NotifyIcon

# ------------------------------------------------------------
#  ΠΛΕΥΡΙΚΟ ΜΕΝΟΥ: όνομα, σελίδες, δίσκος, εμφάνιση, γλώσσα, θέμα, σχετικά
# ------------------------------------------------------------
$side = New-Object SysOpt.SoPage
$side.Tag = 'side'; $side.Dock = 'Left'; $side.Width = P 232
$side.Padding = New-Object Windows.Forms.Padding((P 12), (P 12), (P 12), (P 14))

$brand = New-Object Windows.Forms.Panel
$brand.Dock = 'Top'; $brand.Height = P 66
$picBrand = New-Object Windows.Forms.PictureBox
$picBrand.Size = New-Object Drawing.Size((P 32), (P 32)); $picBrand.SizeMode = 'Zoom'
$picBrand.Location = New-Object Drawing.Point((P 6), (P 10))
$picBrand.Image = Get-AppIconImage 32
$lblBrand = New-Lbl 'f:bold' -Auto
$lblBrand.Text = 'System Optimizer'
$lblVer = New-Lbl 'f:small muted' -Auto
$lblVer.Text = "Ultimate · v$AppVersion"
$brand.Controls.AddRange(@($picBrand, $lblBrand, $lblVer))

$navHost = New-Object Windows.Forms.Panel
$navHost.Dock = 'Top'; $navHost.Height = 6 * (P 42) + (P 8)
$NavItems = @()
foreach ($navGlyph in @($Gl.Home, $Gl.Clean, $Gl.Repair, $Gl.Folder, $Gl.History, $Gl.Diag)) {
    $n = New-Object SysOpt.SoNav
    $n.Glyph = $navGlyph; $n.Dock = 'Top'
    $NavItems += $n
}
for ($i = $NavItems.Count - 1; $i -ge 0; $i--) { $navHost.Controls.Add($NavItems[$i]) }

$sideBottom = New-Object Windows.Forms.Panel
$sideBottom.Dock = 'Bottom'; $sideBottom.Height = P 150
$lblSideDisk = New-Lbl 'f:small muted'
$lblSideDisk.Dock = 'Top'; $lblSideDisk.Height = P 22; $lblSideDisk.AutoEllipsis = $true
$sideMeter = New-Object SysOpt.SoMeter
$sideMeter.Dock = 'Top'; $sideMeter.Height = P 8
$btnAppear = New-SoBtn 'secondary' $Gl.Appear
$btnAppear.AutoSize = $false; $btnAppear.Dock = 'Top'; $btnAppear.Height = P 34
$sideRow = New-Object Windows.Forms.FlowLayoutPanel
$sideRow.Dock = 'Top'; $sideRow.Height = P 36; $sideRow.WrapContents = $false
$btnLang  = New-SoBtn 'ghost'
$btnTheme = New-SoBtn 'ghost' $Gl.Moon; $btnTheme.IconOnly = $true
$btnAbout = New-SoBtn 'ghost' $Gl.Info; $btnAbout.IconOnly = $true
$sideRow.Controls.AddRange(@($btnLang, $btnTheme, $btnAbout))
$sideBottom.Controls.Add($sideRow); $sideBottom.Controls.Add((New-Gap 8)); $sideBottom.Controls.Add($btnAppear)
$sideBottom.Controls.Add((New-Gap 18)); $sideBottom.Controls.Add($sideMeter); $sideBottom.Controls.Add($lblSideDisk)

$side.Controls.Add($sideBottom); $side.Controls.Add($navHost); $side.Controls.Add($brand)

# ------------------------------------------------------------
#  ΚΥΡΙΑ ΠΕΡΙΟΧΗ: σελίδες, συρτάρι καταγραφής, μπάρα κατάστασης
# ------------------------------------------------------------
$main = New-Object Windows.Forms.Panel
$main.Dock = 'Fill'

# --- Μπάρα κατάστασης: πρόοδος, μήνυμα, καταγραφή, διακοπή ---
$statusBar = New-Object SysOpt.SoPage
$statusBar.Tag = 'side'; $statusBar.Dock = 'Bottom'; $statusBar.Height = P 52
$statusBar.Padding = New-Object Windows.Forms.Padding((P 20), 0, (P 12), 0)
$pb = New-Object SysOpt.SoProgress
$pb.Dock = 'Top'; $pb.Height = P 4
$statusBtns = New-Flow 'Right' 'RightToLeft'
$statusBtns.WrapContents = $false; $statusBtns.Padding = New-Object Windows.Forms.Padding(0, (P 8), 0, 0)
# Το «Διακοπή» φαίνεται μόνο όσο τρέχει κάποια εργασία (Set-Busy)
$btnStop = New-SoBtn 'secondary' $Gl.Stop; $btnStop.Visible = $false
$btnLogToggle = New-SoBtn 'ghost' $Gl.Log
$statusBtns.Controls.AddRange(@($btnStop, $btnLogToggle))
$lblStatus = New-Lbl 'f:ui muted'
$lblStatus.Dock = 'Fill'; $lblStatus.TextAlign = 'MiddleLeft'; $lblStatus.AutoEllipsis = $true
$statusBar.Controls.Add($lblStatus); $statusBar.Controls.Add($statusBtns); $statusBar.Controls.Add($pb)
$statusBar.Controls.Add((New-Line 'Top'))

# --- Συρτάρι καταγραφής (Ctrl+L) ---
$drawer = New-Object SysOpt.SoPage
$drawer.Tag = 'side'; $drawer.Dock = 'Bottom'; $drawer.Height = P 230; $drawer.Visible = $false
$drawer.Padding = New-Object Windows.Forms.Padding((P 20), 0, (P 12), (P 10))
$drawerHead = New-Object Windows.Forms.Panel
$drawerHead.Dock = 'Top'; $drawerHead.Height = P 44
$lblDrawer = New-Lbl 'f:bold'
$lblDrawer.Dock = 'Fill'; $lblDrawer.TextAlign = 'MiddleLeft'
$drawerBtns = New-Flow 'Right' 'RightToLeft'
$drawerBtns.WrapContents = $false; $drawerBtns.Padding = New-Object Windows.Forms.Padding(0, (P 5), 0, 0)
$btnLogClose = New-SoBtn 'ghost' $Gl.Close; $btnLogClose.IconOnly = $true
$btnLogFile = New-SoBtn 'ghost' $Gl.Open
$drawerBtns.Controls.AddRange(@($btnLogClose, $btnLogFile))
$drawerHead.Controls.Add($lblDrawer); $drawerHead.Controls.Add($drawerBtns)
$tbLog = New-Object Windows.Forms.TextBox
$tbLog.Multiline = $true; $tbLog.ReadOnly = $true; $tbLog.ScrollBars = 'Vertical'; $tbLog.Tag = 'log'
$logHost = New-InputHost $tbLog 0
$logHost.Tag = 'log'; $logHost.Dock = 'Fill'; $logHost.Margin = New-Object Windows.Forms.Padding(0)
$logHost.Padding = New-Object Windows.Forms.Padding((P 10), (P 8), (P 4), (P 6))
# Λαβή στο πάνω άκρο: σύρσιμο προς τα πάνω/κάτω αλλάζει το ύψος της καταγραφής
$drawerGrip = New-Object Windows.Forms.Panel
$drawerGrip.Dock = 'Top'; $drawerGrip.Height = P 8; $drawerGrip.Tag = 'grip'; $drawerGrip.Cursor = [Windows.Forms.Cursors]::SizeNS
$script:gripDrag = $null; $script:gripHover = $false
$drawerGrip.add_Paint({
    param($s, $e)
    $T = $script:Theme
    $g = $e.Graphics
    $c = if ($script:gripHover -or $script:gripDrag) { $T.AccentFg } else { $T.Border }
    $pen = New-Object Drawing.Pen($c, [math]::Max(1, [int]$script:S))
    $g.DrawLine($pen, 0, 0, $s.Width, 0)
    # Τρεις κουκκίδες στη μέση: δείχνουν ότι η γραμμή σύρεται
    $br = New-Object Drawing.SolidBrush($(if ($script:gripHover -or $script:gripDrag) { $T.AccentFg } else { $T.Muted }))
    $d = [math]::Max(2, (P 3)); $cx = [int]($s.Width / 2); $cy = [int](($s.Height - $d) / 2) + 1
    foreach ($k in -1..1) { $g.FillEllipse($br, $cx + $k * (P 8) - [int]($d / 2), $cy, $d, $d) }
    $br.Dispose(); $pen.Dispose()
})
$drawerGrip.add_MouseEnter({ $script:gripHover = $true; $drawerGrip.Invalidate() })
$drawerGrip.add_MouseLeave({ $script:gripHover = $false; $drawerGrip.Invalidate() })
$drawerGrip.add_MouseDown({
    param($s, $e)
    if ($e.Button -eq 'Left') { $script:gripDrag = @{ Y = [Windows.Forms.Cursor]::Position.Y; H = $drawer.Height }; $drawerGrip.Invalidate() }
})
$drawerGrip.add_MouseMove({
    if (-not $script:gripDrag) { return }
    Set-DrawerHeight ($script:gripDrag.H + $script:gripDrag.Y - [Windows.Forms.Cursor]::Position.Y)
})
$drawerGrip.add_MouseUp({ $script:gripDrag = $null; $drawerGrip.Invalidate() })
$drawer.Controls.Add($logHost); $drawer.Controls.Add($drawerHead); $drawer.Controls.Add($drawerGrip)

# Ύψος καταγραφής: τουλάχιστον λίγες γραμμές, και πάντα μένει χώρος για τη σελίδα από πάνω
function Set-DrawerHeight([int]$h) {
    $max = $main.ClientSize.Height - $statusBar.Height - (P 200)
    $h = [math]::Max((P 130), [math]::Min($h, $max))
    if ($drawer.Height -ne $h) { $drawer.Height = $h }
}

$pagesHost = New-Object Windows.Forms.Panel
$pagesHost.Dock = 'Fill'

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 0: Αρχική
# ------------------------------------------------------------
$pageHome = New-Page

# Τέσσερις κάρτες με τους βασικούς αριθμούς. Το πλάτος τους ακολουθεί το παράθυρο (Layout-HomeStats).
$homeStats = New-Object Windows.Forms.Panel
$homeStats.Dock = 'Top'; $homeStats.Height = P 112
function New-StatCard {
    $c = New-Card
    $cap = New-Lbl 'f:small muted'
    $cap.Dock = 'Top'; $cap.Height = P 20; $cap.AutoEllipsis = $true
    $val = New-Object SysOpt.SoValue
    $val.Dock = 'Top'; $val.Height = P 40
    $foot = New-Lbl 'f:small muted'
    $foot.Dock = 'Top'; $foot.Height = P 20; $foot.AutoEllipsis = $true
    $c.Controls.Add($foot); $c.Controls.Add($val); $c.Controls.Add($cap)
    $homeStats.Controls.Add($c)
    @{ Card = $c; Cap = $cap; Val = $val; Foot = $foot }
}
$StatFree   = New-StatCard
$StatEst    = New-StatCard
$StatLast   = New-StatCard
$StatHealth = New-StatCard
$StatCards  = @($StatFree, $StatEst, $StatLast, $StatHealth)

function Layout-HomeStats {
    $gap = P 16
    $W = $homeStats.ClientSize.Width
    if ($W -le 0) { return }
    $min = P 200
    $cols = if ($W -ge 4 * $min + 3 * $gap) { 4 } elseif ($W -ge 2 * $min + $gap) { 2 } else { 1 }
    $cw = [int][math]::Floor(($W - ($cols - 1) * $gap) / $cols)
    $ch = P 112
    $rows = [int][math]::Ceiling($StatCards.Count / $cols)
    $h = $rows * $ch + ($rows - 1) * $gap
    if ($homeStats.Height -ne $h) { $homeStats.Height = $h }
    for ($i = 0; $i -lt $StatCards.Count; $i++) {
        $x = ($i % $cols) * ($cw + $gap); $y = [int][math]::Floor($i / $cols) * ($ch + $gap)
        $StatCards[$i].Card.SetBounds($x, $y, $cw, $ch)
    }
}
$homeStats.add_Resize({ Layout-HomeStats })

# Δίσκος συστήματος
$cardDisk = New-Card
$cardDisk.Dock = 'Top'; $cardDisk.Height = P 104
$lblHomeUse = New-Lbl 'f:ui muted'
$lblHomeUse.Dock = 'Top'; $lblHomeUse.Height = P 26
$homeMeter = New-Object SysOpt.SoMeter
$homeMeter.Dock = 'Top'; $homeMeter.Height = P 10
$cardDisk.Controls.Add($homeMeter); $cardDisk.Controls.Add($lblHomeUse)
$lblHomeDisk = Add-CardTitle $cardDisk 'home.disk'

# Γρήγορες ενέργειες
$cardActions = New-Card
$cardActions.Dock = 'Top'; $cardActions.Height = P 128
$actFlow = New-Object Windows.Forms.FlowLayoutPanel
$actFlow.Dock = 'Top'; $actFlow.Height = P 42; $actFlow.WrapContents = $false
$btnHomeClean = New-SoBtn 'primary' $Gl.Clean
$btnHomeScan  = New-SoBtn 'secondary' $Gl.Search
$btnHomeTasks = New-SoBtn 'ghost' $Gl.Tasks
$actFlow.Controls.AddRange(@($btnHomeClean, $btnHomeScan, $btnHomeTasks))
$lblKeys = New-WrapLbl 'f:small muted'
$lblKeys.Padding = New-Object Windows.Forms.Padding(0, (P 4), 0, 0)
$cardActions.Controls.Add($lblKeys); $cardActions.Controls.Add($actFlow)
[void](Add-CardTitle $cardActions 'home.actions')
Register-FitCard $cardActions $lblKeys

$pageHome.Controls.Add($cardActions); $pageHome.Controls.Add((New-Gap 16)); $pageHome.Controls.Add($cardDisk)
$pageHome.Controls.Add((New-Gap 16)); $pageHome.Controls.Add($homeStats)
$HeadHome = Add-PageHead $pageHome

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 1: Καθαρισμός
# ------------------------------------------------------------
$pageClean = New-Page

$cleanTools = New-Flow 'Top' ''
$cleanTools.Padding = New-Object Windows.Forms.Padding(0, 0, 0, (P 12))
$btnAll      = New-SoBtn 'secondary' $Gl.All
$btnNone     = New-SoBtn 'secondary' $Gl.None
$btnDefault  = New-SoBtn 'secondary' $Gl.Undo
$btnAddDir   = New-SoBtn 'secondary' $Gl.Add
$btnSettings = New-SoBtn 'ghost' $Gl.Settings
$cleanTools.Controls.AddRange(@($btnAll, $btnNone, $btnDefault, $btnAddDir, $btnSettings))

# Ρυθμίσεις (ανοιγοκλείνουν με το κουμπί «Ρυθμίσεις»)
$cardOpt = New-Card
$cardOpt.Dock = 'Top'; $cardOpt.Height = P 138; $cardOpt.Visible = $false
$tl = New-Object Windows.Forms.TableLayoutPanel
$tl.Dock = 'Fill'; $tl.ColumnCount = 3; $tl.RowCount = 2
[void]$tl.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$tl.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
[void]$tl.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$tl.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
[void]$tl.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
$lblProj = New-Lbl 'f:ui' -Auto
$lblProj.Margin = New-Object Windows.Forms.Padding(0, (P 7), (P 12), 0)
$tbProj = New-Object Windows.Forms.TextBox
$hostProj = New-InputHost $tbProj 0; $hostProj.Dock = 'Fill'
$btnProj = New-SoBtn 'secondary' $Gl.Open; $btnProj.IconOnly = $true; $btnProj.Text = '...'
$btnProj.Margin = New-Object Windows.Forms.Padding(0)
$lblKill = New-Lbl 'f:ui' -Auto
$lblKill.Margin = New-Object Windows.Forms.Padding(0, (P 7), (P 12), 0)
$tbKill = New-Object Windows.Forms.TextBox
$hostKill = New-InputHost $tbKill 0; $hostKill.Dock = 'Fill'; $hostKill.Margin = New-Object Windows.Forms.Padding(0)
$tl.Controls.Add($lblProj, 0, 0); $tl.Controls.Add($hostProj, 1, 0); $tl.Controls.Add($btnProj, 2, 0)
$tl.Controls.Add($lblKill, 0, 1); $tl.Controls.Add($hostKill, 1, 1); $tl.SetColumnSpan($hostKill, 2)
$cardOpt.Controls.Add($tl)
[void](Add-CardTitle $cardOpt 'box.opt')
$optGap = New-Gap 12; $optGap.Visible = $false

# Λίστα εργασιών
$cardClean = New-Card
$cardClean.Dock = 'Fill'
$cardClean.Padding = New-Object Windows.Forms.Padding((P 2), (P 6), (P 2), (P 6))
$listClean = New-Object SysOpt.SoList
$listClean.Dock = 'Fill'
$cardClean.Controls.Add($listClean)

# Υποσέλιδο: πλήθος, εκτίμηση χώρου, σάρωση, καθαρισμός
$cleanFoot = New-Object Windows.Forms.Panel
$cleanFoot.Dock = 'Bottom'; $cleanFoot.Height = P 62
$cleanFootBtns = New-Flow 'Right' 'RightToLeft'
$cleanFootBtns.WrapContents = $false; $cleanFootBtns.Padding = New-Object Windows.Forms.Padding(0, (P 16), 0, 0)
$btnClean = New-SoBtn 'primary' $Gl.Clean
$btnScan  = New-SoBtn 'secondary' $Gl.Search
$cleanFootBtns.Controls.AddRange(@($btnClean, $btnScan))
$cleanFootInfo = New-Object Windows.Forms.FlowLayoutPanel
$cleanFootInfo.Dock = 'Fill'; $cleanFootInfo.WrapContents = $false
$cleanFootInfo.Padding = New-Object Windows.Forms.Padding(0, (P 12), 0, 0)
$lblSel = New-Lbl 'f:ui muted' -Auto
$lblSel.Margin = New-Object Windows.Forms.Padding(0, (P 12), (P 8), 0)
$valEst = New-Object SysOpt.SoValue
$valEst.AutoSize = $true; $valEst.Height = P 40; $valEst.Margin = New-Object Windows.Forms.Padding(0)
$cleanFootInfo.Controls.AddRange(@($lblSel, $valEst))
$cleanFoot.Controls.Add($cleanFootInfo); $cleanFoot.Controls.Add($cleanFootBtns)

$pageClean.Controls.Add($cardClean); $pageClean.Controls.Add($cleanFoot)
$pageClean.Controls.Add($optGap); $pageClean.Controls.Add($cardOpt); $pageClean.Controls.Add($cleanTools)
$HeadClean = Add-PageHead $pageClean

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 2: Επισκευή & Συντήρηση (DISM, SFC, chkdsk, defrag, δίκτυο)
#  Χωριστά από τον Καθαρισμό: δεν ελευθερώνουν χώρο και θέλουν άλλη προσοχή.
# ------------------------------------------------------------
$pageRep = New-Page
$cardRep = New-Card
$cardRep.Dock = 'Fill'
$cardRep.Padding = New-Object Windows.Forms.Padding((P 2), (P 6), (P 2), (P 6))
$listRep = New-Object SysOpt.SoList
$listRep.Dock = 'Fill'
$cardRep.Controls.Add($listRep)
$repFoot = New-Object Windows.Forms.Panel
$repFoot.Dock = 'Bottom'; $repFoot.Height = P 62
$repFootBtns = New-Flow 'Right' 'RightToLeft'
$repFootBtns.WrapContents = $false; $repFootBtns.Padding = New-Object Windows.Forms.Padding(0, (P 16), 0, 0)
$btnRepair = New-SoBtn 'primary' $Gl.Repair
$repFootBtns.Controls.Add($btnRepair)
$lblRepSel = New-Lbl 'f:ui muted'
$lblRepSel.Dock = 'Fill'; $lblRepSel.TextAlign = 'MiddleLeft'
$lblRepSel.Padding = New-Object Windows.Forms.Padding(0, (P 12), 0, 0)
$repFoot.Controls.Add($lblRepSel); $repFoot.Controls.Add($repFootBtns)
$pageRep.Controls.Add($cardRep); $pageRep.Controls.Add($repFoot)
$HeadRep = Add-PageHead $pageRep

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 3: Μεγάλα αρχεία & node_modules
# ------------------------------------------------------------
$pageBig = New-Page
$bigTools = New-Flow 'Top' ''
$bigTools.Padding = New-Object Windows.Forms.Padding(0, 0, 0, (P 4))
$lblSearchIn = New-Lbl 'f:ui' -Auto
$lblSearchIn.Margin = New-Object Windows.Forms.Padding(0, (P 8), (P 8), 0)
$tbRoot = New-Object Windows.Forms.TextBox
$hostRoot = New-InputHost $tbRoot 280
$btnRoot = New-SoBtn 'secondary' $Gl.Open; $btnRoot.IconOnly = $true; $btnRoot.Text = '...'
$btnRoot.Margin = New-Object Windows.Forms.Padding(0, 0, (P 20), (P 8))
$lblMinSize = New-Lbl 'f:ui' -Auto
$lblMinSize.Margin = New-Object Windows.Forms.Padding(0, (P 8), (P 8), 0)
$numMin = New-Object Windows.Forms.NumericUpDown
$numMin.Minimum = 1; $numMin.Maximum = 100000; $numMin.Increment = 50
$hostMin = New-InputHost $numMin 96
$hostMin.Margin = New-Object Windows.Forms.Padding(0, 0, (P 20), (P 8))
$btnFindBig = New-SoBtn 'primary' $Gl.Search
$btnFindDev = New-SoBtn 'secondary' $Gl.Folder
foreach ($b in @($btnFindBig, $btnFindDev)) { $b.Margin = New-Object Windows.Forms.Padding(0, 0, (P 8), (P 8)) }
$bigTools.Controls.AddRange(@($lblSearchIn, $hostRoot, $btnRoot, $lblMinSize, $hostMin, $btnFindBig, $btnFindDev))
$bigTools.SetFlowBreak($hostMin, $true)   # τα κουμπιά αναζήτησης σε δική τους σειρά

$cardBig = New-Card
$cardBig.Dock = 'Fill'; $cardBig.Padding = New-Object Windows.Forms.Padding((P 4))
$lvBig = New-ListView @(520, 100, 140, 120)
$lvBig.CheckBoxes = $true
$cardBig.Controls.Add($lvBig)

$bigFoot = New-Object Windows.Forms.Panel
$bigFoot.Dock = 'Bottom'; $bigFoot.Height = P 62
$bigFootBtns = New-Flow 'Right' 'RightToLeft'
$bigFootBtns.WrapContents = $false; $bigFootBtns.Padding = New-Object Windows.Forms.Padding(0, (P 16), 0, 0)
$btnDelSel  = New-SoBtn 'danger' $Gl.Clean
$btnOpenLoc = New-SoBtn 'secondary' $Gl.Open
$btnBigNone = New-SoBtn 'ghost' $Gl.None; $btnBigNone.IconOnly = $true
$btnBigAll  = New-SoBtn 'ghost' $Gl.All; $btnBigAll.IconOnly = $true
$bigFootBtns.Controls.AddRange(@($btnDelSel, $btnOpenLoc, $btnBigNone, $btnBigAll))
$bigFootInfo = New-Object Windows.Forms.FlowLayoutPanel
$bigFootInfo.Dock = 'Fill'; $bigFootInfo.WrapContents = $false
$bigFootInfo.Padding = New-Object Windows.Forms.Padding(0, (P 22), 0, 0)
$lblBigTotal = New-Lbl 'f:bold' -Auto
$lblBigTotal.Margin = New-Object Windows.Forms.Padding(0, (P 2), (P 20), 0)
$chkRecycle = New-Object Windows.Forms.CheckBox
$chkRecycle.AutoSize = $true; $chkRecycle.Tag = 'f:ui'; $chkRecycle.UseMnemonic = $false
$chkRecycle.Margin = New-Object Windows.Forms.Padding(0)
$bigFootInfo.Controls.AddRange(@($lblBigTotal, $chkRecycle))
$bigFoot.Controls.Add($bigFootInfo); $bigFoot.Controls.Add($bigFootBtns)

$pageBig.Controls.Add($cardBig); $pageBig.Controls.Add($bigFoot); $pageBig.Controls.Add((New-Gap 4)); $pageBig.Controls.Add($bigTools)
$HeadBig = Add-PageHead $pageBig

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 4: Ιστορικό
# ------------------------------------------------------------
$pageHist = New-Page
$cardChart = New-Card
$cardChart.Dock = 'Top'; $cardChart.Height = P 270
$chart = New-Object Windows.Forms.Panel
$chart.Dock = 'Fill'; $chart.Tag = 'chart'
$chart.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic, Instance').SetValue($chart, $true, $null)
$cardChart.Controls.Add($chart)
[void](Add-CardTitle $cardChart 'chart.title')
$chartTip = New-Object Windows.Forms.ToolTip

$cardHist = New-Card
$cardHist.Dock = 'Fill'; $cardHist.Padding = New-Object Windows.Forms.Padding((P 4))
$lvHist = New-ListView @(160, 130, 170, 100, 90, 140)
$cardHist.Controls.Add($lvHist)
$histFoot = New-Flow 'Bottom' 'RightToLeft'
$histFoot.Padding = New-Object Windows.Forms.Padding(0, (P 14), 0, 0)
$btnHistClear = New-SoBtn 'secondary' $Gl.Clean
$histFoot.Controls.Add($btnHistClear)

$pageHist.Controls.Add($cardHist); $pageHist.Controls.Add($histFoot); $pageHist.Controls.Add((New-Gap 16)); $pageHist.Controls.Add($cardChart)
$HeadHist = Add-PageHead $pageHist

# ------------------------------------------------------------
#  ΣΕΛΙΔΑ 5: Διαγνωστικά (υγεία δίσκων, αναφορά μπαταρίας, έλεγχος RAM)
# ------------------------------------------------------------
$pageDiag = New-Page
$diagTools = New-Flow 'Top' ''
$diagTools.Padding = New-Object Windows.Forms.Padding(0, 0, 0, (P 12))
$btnDiskRefresh = New-SoBtn 'primary' $Gl.Refresh
$diagTools.Controls.Add($btnDiskRefresh)

$cardDisks = New-Card
$cardDisks.Dock = 'Fill'; $cardDisks.Padding = New-Object Windows.Forms.Padding((P 4))
$lvDisk = New-ListView @(210, 100, 90, 100, 60, 125, 120, 100)
$cardDisks.Controls.Add($lvDisk)

$cardTools = New-Card
$cardTools.Dock = 'Bottom'; $cardTools.Height = P 132
$toolsRow = New-Object Windows.Forms.FlowLayoutPanel
$toolsRow.Dock = 'Top'; $toolsRow.Height = P 40; $toolsRow.WrapContents = $false
$btnBattery = New-SoBtn 'secondary'
$btnMemTest = New-SoBtn 'secondary'
$toolsRow.Controls.AddRange(@($btnBattery, $btnMemTest))
$lblToolsHint = New-WrapLbl 'f:small muted'
$lblToolsHint.Padding = New-Object Windows.Forms.Padding(0, 0, 0, (P 6))
$cardTools.Controls.Add($toolsRow); $cardTools.Controls.Add($lblToolsHint)
[void](Add-CardTitle $cardTools 'diag.toolsTitle')
Register-FitCard $cardTools $lblToolsHint

$pageDiag.Controls.Add($cardDisks); $pageDiag.Controls.Add((New-Gap 16 'Bottom')); $pageDiag.Controls.Add($cardTools)
$pageDiag.Controls.Add($diagTools)
$HeadDiag = Add-PageHead $pageDiag

# Σειρά = αριθμός σελίδας = θέση στο πλευρικό μενού
$Pages = @($pageHome, $pageClean, $pageRep, $pageBig, $pageHist, $pageDiag)
$Heads = @($HeadHome, $HeadClean, $HeadRep, $HeadBig, $HeadHist, $HeadDiag)
$NavKeys   = 'nav.home', 'nav.clean', 'nav.repair', 'nav.bigShort', 'nav.hist', 'nav.diag'
$TitleKeys = 'nav.home', 'nav.clean', 'nav.repair', 'nav.big', 'nav.hist', 'nav.diag'
$pagesHost.Controls.AddRange($Pages)

$main.Controls.Add($pagesHost); $main.Controls.Add($drawer); $main.Controls.Add($statusBar)
# Όταν το παράθυρο μικραίνει, η καταγραφή δεν «τρώει» τη σελίδα
$main.add_Resize({ if ($drawer.Visible) { Set-DrawerHeight $drawer.Height } })
$form.Controls.Add($main); $form.Controls.Add($side)

# ============================================================
#  ΚΑΤΑΣΤΑΣΗ UI
# ============================================================
$script:busy = $false
$script:ps = $null
$script:handle = $null
$script:lastDone = $null
$script:page = 0
$script:hoverIdx = -1
$script:chartGeom = $null
$script:bigSortCol = 1
$script:bigSortDesc = $true
$script:fillingBig = $false
$script:lastDisks = $null
$script:estBytes = [int64]-1
$script:selCount = 0
$GroupRow    = @{}   # κλειδί ομάδας -> SoGroup
$RowsByGroup = @{}   # κλειδί ομάδας -> λίστα SoRow
$RowById     = @{}   # id εργασίας -> SoRow (Καθαρισμός και Επισκευή)
$RepairRows  = New-Object 'System.Collections.Generic.List[object]'
$BigItemByPath = @{}

# Προειδοποιήσεις ανά εργασία: σήμα δίπλα στο όνομα, στις λεπτομέρειες και στην επιβεβαίωση
$WarnKeys = @{
    killapps = 'warn.kill'; dism = 'warn.dism'; hiberoff = 'warn.hiber'; wsl = 'warn.wsl'; windowsold = 'warn.winold'
    chrome = 'warn.browsers'; edge = 'warn.browsers'; netreset = 'warn.net'; dismrestore = 'warn.repair'; sfc = 'warn.repair'
}
function Get-WarnKey([string]$id) {
    if ($id -like 'custom:*') { return 'warn.custom' }
    return $WarnKeys[$id]
}

# ============================================================
#  ΒΟΗΘΗΤΙΚΕΣ ΣΥΝΑΡΤΗΣΕΙΣ UI
# ============================================================
function Add-LogLine([string]$s) {
    $tbLog.AppendText(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $s) + "`r`n")
}

function Get-CleanRows { foreach ($k in $GroupKeys) { foreach ($r in $RowsByGroup[$k]) { $r } } }
function Get-RepairRows { foreach ($r in $RepairRows) { $r } }
function Get-AllRows { @(Get-CleanRows) + @(Get-RepairRows) }

# Λεπτομέρειες γραμμής: περιγραφή, προειδοποίηση, φάκελοι που υπάρχουν στον υπολογιστή
function Get-RowDetail([string]$id) {
    $sync.ProjectsRoot = $tbProj.Text
    $text = Get-TaskDesc $id
    $wk = Get-WarnKey $id
    if ($wk) { $text += "`r`n`r`n" + (L $wk) }
    if ($id -eq 'wsl') {
        $v = @(Get-WslVhdx)
        $text += "`r`n`r`n" + (L 'desc.wsl' $v.Count)
        foreach ($f in $v) { $text += "`r`n  • $f  ($(Format-Size (Get-Item -LiteralPath $f -Force).Length))" }
    }
    $paths = @(Get-TaskPaths $id)
    if ($paths.Count -gt 0) {
        $exist = @($paths | Where-Object { Test-Path -LiteralPath $_ })
        $text += "`r`n`r`n" + (L 'desc.found' $exist.Count $paths.Count)
        foreach ($p in ($exist | Select-Object -First 40)) { $text += "`r`n  • $p" }
        if ($exist.Count -gt 40) { $text += "`r`n" + (L 'desc.more' ($exist.Count - 40)) }
        if ($exist.Count -eq 0) { $text += "`r`n" + (L 'desc.none') }
    }
    return $text
}

function Update-RowText([string]$id) {
    $r = $RowById[$id]
    if (-not $r) { return }
    $r.Title = $TaskNames[$id]
    $r.Desc = Get-TaskDesc $id
    $r.SizeText = if ($SizeById.ContainsKey($id) -and $SizeById[$id] -ge 0) { Format-Size $SizeById[$id] }
                  elseif ($NoteById.ContainsKey($id)) { $NoteById[$id] } else { '' }
    $wk = Get-WarnKey $id
    $r.WarnText = if ($wk) { L $wk } else { '' }
}

function Update-GroupState([string]$key) {
    $g = $GroupRow[$key]
    $all = 0; $on = 0; $sum = [int64]0; $known = $false
    foreach ($r in $RowsByGroup[$key]) {
        $all++
        if (-not $r.Checked) { continue }
        $on++
        if ($SizeById.ContainsKey($r.Id) -and $SizeById[$r.Id] -ge 0) { $sum += $SizeById[$r.Id]; $known = $true }
    }
    $g.State = if ($on -eq 0) { 0 } elseif ($on -eq $all) { 1 } else { 2 }
    $g.Info = '{0}/{1}' -f $on, $all
    $g.TotalText = if ($known) { Format-Size $sum } else { '' }
}

function Update-SelectedTotal {
    $count = 0; $sum = [int64]0; $known = $false
    foreach ($r in (Get-CleanRows)) {
        if (-not $r.Checked) { continue }
        $count++
        if ($SizeById.ContainsKey($r.Id) -and $SizeById[$r.Id] -ge 0) { $sum += $SizeById[$r.Id]; $known = $true }
    }
    foreach ($k in $GroupKeys) { Update-GroupState $k }
    $script:selCount = $count
    $script:estBytes = if ($known) { $sum } else { [int64]-1 }
    if ($known) {
        $lblSel.Text = L 'foot.selEst' $count
        $valEst.Visible = $true; $valEst.SetBytes($sum, $true)
    } else {
        $lblSel.Text = L 'foot.sel' $count
        $valEst.Visible = $false
    }
    $nRep = @(Get-RepairRows | Where-Object { $_.Checked }).Count
    $lblRepSel.Text = L 'foot.rep' $nRep
    $btnHomeClean.Text = L 'btn.cleanN' $count
    Update-Home
}

# Σχετική ημερομηνία («Πριν από 3 ημέρες») για την Αρχική
function Get-Ago([string]$s) {
    $dt = $null
    foreach ($c in @([Globalization.CultureInfo]::CurrentCulture, [Globalization.CultureInfo]::InvariantCulture)) {
        try { $dt = [datetime]::ParseExact($s, 'yyyy-MM-dd HH:mm', $c); break } catch { }
    }
    if (-not $dt) { return $s }
    $span = (Get-Date) - $dt
    if ($span.TotalMinutes -lt 1) { return (L 'ago.now') }
    if ($span.TotalHours -lt 1) { $n = [int][math]::Floor($span.TotalMinutes); return $(if ($n -eq 1) { L 'ago.min1' } else { L 'ago.min' $n }) }
    if ($span.TotalDays -lt 1) { $n = [int][math]::Floor($span.TotalHours); return $(if ($n -eq 1) { L 'ago.hour1' } else { L 'ago.hour' $n }) }
    $n = [int][math]::Floor($span.TotalDays)
    if ($n -eq 1) { return (L 'ago.day1') }
    return (L 'ago.day' $n)
}

function Get-HealthKey([string]$h) {
    switch ($h) { 'Healthy' { 'health.ok' } 'Warning' { 'health.warn' } 'Unhealthy' { 'health.bad' } default { $null } }
}

# Αρχική και πλευρικό μενού: ελεύθερος χώρος, εκτίμηση, τελευταίος καθαρισμός, υγεία δίσκου
function Update-Home {
    $T = $script:Theme
    $free = [int64](Get-FreeBytes); $total = [int64]0
    try { $total = (New-Object System.IO.DriveInfo $env:SystemDrive).TotalSize } catch { }
    $used = [math]::Max([int64]0, $total - $free)
    $frac = if ($total -gt 0) { $used / $total } else { 0 }

    $StatFree.Val.SetBytes($free, $true)
    $StatFree.Foot.Text = L 'stat.freeFoot' (Format-Size $total) $env:SystemDrive

    if ($script:estBytes -ge 0) {
        $StatEst.Val.SetBytes($script:estBytes, $true)
        $StatEst.Foot.Text = L 'stat.estFoot' $script:selCount
    } else {
        $StatEst.Val.SetText('—')
        $StatEst.Foot.Text = L 'stat.estNone'
    }

    if ($History.Count -gt 0) {
        $last = $History[$History.Count - 1]
        $StatLast.Val.SetText((Get-Ago ([string]$last.Date)))
        $StatLast.Foot.Text = L 'stat.lastFoot' (Format-Size $last.Freed)
    } else {
        $StatLast.Val.SetText((L 'stat.never'))
        $StatLast.Foot.Text = L 'stat.neverFoot'
    }

    $disk = $null
    if ($null -ne $script:lastDisks) {
        $disk = @($script:lastDisks | Where-Object { $_.IsSystem }) | Select-Object -First 1
        if (-not $disk) { $disk = @($script:lastDisks) | Select-Object -First 1 }
    }
    if ($disk) {
        $hk = Get-HealthKey ([string]$disk.Health)
        $StatHealth.Val.SetText($(if ($hk) { L $hk } else { '-' }))
        $StatHealth.Val.ValueColor = switch ($hk) { 'health.ok' { $T.Good } 'health.warn' { $T.Warn } 'health.bad' { $T.Danger } default { $T.Text } }
        $foot = [string]$disk.Name
        if ($null -ne $disk.Wear) { $foot += ' · ' + (L 'stat.wear' $disk.Wear) }
        $StatHealth.Foot.Text = $foot
    } else {
        $StatHealth.Val.SetText('—'); $StatHealth.Val.ValueColor = [Drawing.Color]::Empty
        $StatHealth.Foot.Text = L 'stat.healthWait'
    }

    $lblHomeDisk.Text = L 'home.disk' $env:SystemDrive
    $lblHomeUse.Text = L 'home.diskUse' (Format-Size $used) (Format-Size $total) ([int][math]::Round($frac * 100))
    $homeMeter.Value = $frac
    $lblSideDisk.Text = '{0}  {1}' -f $env:SystemDrive, (L 'side.free' (Format-Size $free))
    $sideMeter.Value = $frac
    Update-CardCaptions
}

# --- Διαγνωστικά: λίστα δίσκων ---
# Κατάσταση και φθορά χρωματίζονται: πράσινο υγιής, πορτοκαλί προειδοποίηση (ή φθορά >= 70%),
# κόκκινο μη υγιής, φθορά >= 90% ή μη διορθωμένα σφάλματα.
function Show-DiskHealth($disks) {
    $script:lastDisks = @($disks)
    $T = $script:Theme
    $lvDisk.BeginUpdate()
    $lvDisk.Items.Clear()
    foreach ($d in $script:lastDisks) {
        $li = New-Object Windows.Forms.ListViewItem([string]$d.Name)
        $li.UseItemStyleForSubItems = $false
        $type = @(@($d.Media, $d.Bus) | Where-Object { $_ -and $_ -ne 'Unspecified' -and $_ -ne 'Unknown' }) -join ' / '
        [void]$li.SubItems.Add($(if ($type) { $type } else { '-' }))
        [void]$li.SubItems.Add((Format-Size $d.Bytes))

        $hk = Get-HealthKey ([string]$d.Health)
        $sh = $li.SubItems.Add($(if ($hk) { L $hk } else { '-' }))
        $sh.ForeColor = switch ($hk) { 'health.ok' { $T.Good } 'health.warn' { $T.Warn } 'health.bad' { $T.Danger } default { $T.Text } }

        $sw = $li.SubItems.Add($(if ($null -ne $d.Wear) { '{0} %' -f $d.Wear } else { '-' }))
        $sw.ForeColor = if ($null -eq $d.Wear) { $T.Text } elseif ($d.Wear -ge 90) { $T.Danger } elseif ($d.Wear -ge 70) { $T.Warn } else { $T.Text }

        $temp = if ($null -eq $d.Temp) { '-' } elseif ($d.TempMax) { L 'temp.fmt' $d.Temp $d.TempMax } else { '{0} °C' -f $d.Temp }
        [void]$li.SubItems.Add($temp)
        [void]$li.SubItems.Add($(if ($null -ne $d.Hours) { '{0:N0}' -f $d.Hours } else { '-' }))

        $se = $li.SubItems.Add($(if ($null -ne $d.Errors) { '{0:N0}' -f $d.Errors } else { '-' }))
        $se.ForeColor = if ($d.Errors -gt 0) { $T.Danger } else { $T.Text }
        [void]$lvDisk.Items.Add($li)
    }
    $lvDisk.EndUpdate()
    Update-Home
}

# --- Γραμμές εργασιών ---
function New-TaskRow([string]$id, [bool]$checked) {
    $r = New-Object SysOpt.SoRow
    $r.Id = $id; $r.Checked = $checked
    $r.Removable = ($id -like 'custom:*')
    $r.add_CheckedChanged({ param($s, $e) Update-SelectedTotal })
    $r.add_ExpandChanged({ param($s, $e) if ($s.Expanded) { $s.Detail = Get-RowDetail $s.Id } })
    $r.add_RemoveClicked({ param($s, $e) Remove-CustomRow $s })
    $RowById[$id] = $r
    Update-RowText $id
    $r
}

function New-GroupHeader([string]$key) {
    $g = New-Object SysOpt.SoGroup
    $g.Key = $key
    $g.add_ToggleAll({
        param($s, $e)
        $to = $s.State -ne 1
        foreach ($r in $RowsByGroup[$s.Key]) { $r.Checked = $to }
        Update-SelectedTotal
    })
    $g.add_ExpandChanged({
        param($s, $e)
        $listClean.SuspendLayout()
        foreach ($r in $RowsByGroup[$s.Key]) { $r.Visible = $s.Expanded }
        $listClean.ResumeLayout($true)
    })
    $g
}

# Ξαναστήνει τη λίστα του Καθαρισμού (ομάδες και γραμμές με τη σειρά τους)
function Update-CleanList {
    $items = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Control]'
    foreach ($k in $GroupKeys) {
        $items.Add($GroupRow[$k])
        foreach ($r in $RowsByGroup[$k]) { $r.Visible = $GroupRow[$k].Expanded; $items.Add($r) }
    }
    $listClean.SetItems($items.ToArray())
}

function Remove-CustomRow($row) {
    if ($script:busy) { return }
    $id = [string]$row.Id
    [void]$RowsByGroup['custom'].Remove($row)
    $RowById.Remove($id); $TaskNames.Remove($id); [void]$SizeById.Remove($id)
    $listClean.Controls.Remove($row); $row.Dispose()
    Update-SelectedTotal
    Save-Settings
}

function Set-Busy([bool]$b) {
    $script:busy = $b
    foreach ($c in @($btnClean, $btnScan, $btnHomeClean, $btnHomeScan, $btnAll, $btnNone, $btnDefault, $btnAddDir,
                     $hostProj, $btnProj, $hostKill, $btnFindBig, $btnFindDev, $btnDelSel, $hostRoot, $btnRoot, $hostMin,
                     $btnHistClear, $btnLang, $btnDiskRefresh, $btnRepair)) {
        $c.Enabled = -not $b
    }
    foreach ($r in (Get-AllRows)) { $r.Locked = $b }
    foreach ($g in $GroupRow.Values) { $g.Locked = $b }
    $btnStop.Enabled = $b; $btnStop.Visible = $b
}

function Save-Settings {
    try {
        $wb = if ($form.WindowState -eq 'Normal') { $form.Bounds } else { $form.RestoreBounds }
        $data = [ordered]@{
            Lang         = $sync.Lang
            Theme        = $script:ThemeName
            ClassicTheme = $script:ClassicTheme
            Known        = @($TaskMeta | ForEach-Object { $_.Id })
            Checked      = @(Get-AllRows | Where-Object { $_.Checked } | ForEach-Object { [string]$_.Id })
            Custom       = @($RowsByGroup['custom'] | ForEach-Object { ([string]$_.Id).Substring(7) })
            ProjectsRoot = $tbProj.Text
            KillList     = $tbKill.Text
            ScanRoot     = $tbRoot.Text
            MinMB        = [int]$numMin.Value
            Recycle      = $chkRecycle.Checked
            LogOpen      = $drawer.Visible
            LogHeight    = [int]($drawer.Height / $script:S)
            Window       = [ordered]@{ X = $wb.X; Y = $wb.Y; W = $wb.Width; H = $wb.Height; Max = ($form.WindowState -eq 'Maximized') }
        }
        $data | ConvertTo-Json | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
    } catch { }
}

function Start-Worker([string]$mode, [string[]]$ids) {
    $sync.Mode = $mode
    $sync.Items = $ids
    # Ενέργειες του χρήστη ανοίγουν την καταγραφή. Η ανάγνωση δίσκων (εκκίνηση/Διαγνωστικά) όχι.
    if ($mode -ne 'disks') { Set-LogOpen $true }
    $sync.Cancel = $false
    $sync.ProjectsRoot = $tbProj.Text
    $sync.KillList = $tbKill.Text
    $sync.ScanRoot = $tbRoot.Text
    $sync.MinBytes = [int64]$numMin.Value * 1MB
    $sync.UseRecycle = $chkRecycle.Checked
    $sync.Names = $TaskNames.Clone()
    $sync.NeedRestart = $false
    $script:lastDone = $null
    $marquee = @('bigfiles', 'devdirs', 'delete', 'disks') -contains $mode
    $pb.Marquee = $marquee; $pb.Value = 0
    [SysOpt.Taskbar]::Set($form.Handle, $(if ($marquee) { 1 } else { 2 }), 0, 1)

    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $script:ps = [powershell]::Create()
    $script:ps.Runspace = $rs
    [void]$script:ps.AddScript($LangCore + "`r`n" + $WorkerCore + "`r`nStart-Main")
    Set-Busy $true
    $script:handle = $script:ps.BeginInvoke()
    $timer.Start()
}

# Όταν το παράθυρο δεν είναι μπροστά: αναλαμπή στη γραμμή εργασιών και ειδοποίηση των Windows
function Send-DoneNotice([string]$head, [string]$text) {
    if ([Windows.Forms.Form]::ActiveForm -eq $form) { return }
    [SysOpt.Native]::Flash($form)
    try {
        if ($form.Icon) { $notify.Icon = $form.Icon } else { $notify.Icon = [Drawing.SystemIcons]::Information }
        $notify.Text = 'System Optimizer'
        $notify.Visible = $true
        $notify.ShowBalloonTip(8000, $head, $text, [Windows.Forms.ToolTipIcon]::Info)
    } catch { }
}

function Complete-Worker {
    try { [void]$script:ps.EndInvoke($script:handle) } catch { Add-LogLine (L 'w.fatal' $_.Exception.Message) }
    try { $script:ps.Runspace.Dispose(); $script:ps.Dispose() } catch { }
    $script:handle = $null
    $timer.Stop()
    $pb.Marquee = $false
    [SysOpt.Taskbar]::Set($form.Handle, 0, 0, 1)
    # Εργασίες που έμειναν «σε αναμονή» ή «σε εξέλιξη» (διακοπή ή σφάλμα) επιστρέφουν στο κανονικό
    foreach ($r in (Get-AllRows)) { if ($r.Status -eq 1 -or $r.Status -eq 2) { $r.Status = 0 } }
    Set-Busy $false
    Update-SelectedTotal
    $d = $script:lastDone
    if (-not $d -or $d.Error) { $pb.Value = 0; return }
    switch ($d.Mode) {
        'clean' {
            Add-HistoryEntry $d
            Invoke-DoneSound
            $msg = L 'done.summary' (Format-Size $d.Freed) (Format-Size $d.Free) ('{0:hh\:mm\:ss}' -f $d.Elapsed)
            $head = if ($d.Cancelled) { L 'done.cleanCancel' } else { L 'done.cleanOk' }
            if (-not $script:closeAfter) { Send-DoneNotice $head (L 'stat.lastFoot' (Format-Size $d.Freed)) }
            $warn = @(); if ($sync.NeedRestart) { $warn += L 'done.restart' }
            # «Διακοπή και κλείσιμο»: χωρίς σύνοψη, εκτός αν χρειάζεται επανεκκίνηση (δεν πρέπει να χαθεί)
            if (-not $script:closeAfter -or $warn.Count -gt 0) { [void](Show-SoDialog -Title $head -Message $msg -Warnings $warn) }
        }
        'delete' {
            $lblStatus.Text = L 'done.delete' (Format-Size $d.Freed)
            Update-BigTotal
        }
        { $_ -eq 'bigfiles' -or $_ -eq 'devdirs' } {
            $lblStatus.Text = L 'done.found' $lvBig.Items.Count
            Send-DoneNotice $lblStatus.Text $tbRoot.Text
        }
        'disks' {
            $lblStatus.Text = L 'done.disks' $lvDisk.Items.Count
        }
        # Οι επισκευές δεν ελευθερώνουν χώρο: χωρίς εγγραφή στο Ιστορικό, μόνο διάρκεια και υπενθυμίσεις
        'repair' {
            Invoke-DoneSound
            $msg = L 'done.repairSummary' ('{0:hh\:mm\:ss}' -f $d.Elapsed)
            $head = if ($d.Cancelled) { L 'done.repairCancel' } else { L 'done.repairOk' }
            if (-not $script:closeAfter) { Send-DoneNotice $head ('{0:hh\:mm\:ss}' -f $d.Elapsed) }
            $warn = @(); if ($sync.NeedRestart) { $warn += L 'done.restart' }
            # «Διακοπή και κλείσιμο»: χωρίς σύνοψη, εκτός αν χρειάζεται επανεκκίνηση (δεν πρέπει να χαθεί)
            if (-not $script:closeAfter -or $warn.Count -gt 0) { [void](Show-SoDialog -Title $head -Message $msg -Warnings $warn) }
        }
    }
}

# --- Ήχος ολοκλήρωσης (tada των Windows, αλλιώς ο ήχος συστήματος) ---
function Invoke-DoneSound {
    try {
        $wav = "$env:SystemRoot\Media\tada.wav"
        if (Test-Path -LiteralPath $wav) { (New-Object Media.SoundPlayer $wav).Play() }
        else { [Media.SystemSounds]::Asterisk.Play() }
    } catch { }
}

# --- Μεγάλα αρχεία: λίστα, ταξινόμηση, σύνολα ---
function Add-BigResults($items) {
    $script:fillingBig = $true
    $lvBig.BeginUpdate()
    $lvBig.Items.Clear(); $BigItemByPath.Clear()
    foreach ($o in @($items)) {
        $li = New-Object Windows.Forms.ListViewItem([string]$o.Path)
        [void]$li.SubItems.Add((Format-Size $o.Bytes))
        [void]$li.SubItems.Add(([datetime]$o.Modified).ToString('yyyy-MM-dd HH:mm'))
        [void]$li.SubItems.Add([string]$o.Kind)
        $li.Tag = $o
        [void]$lvBig.Items.Add($li)
        $BigItemByPath[[string]$o.Path] = $li
    }
    $lvBig.EndUpdate()
    $script:fillingBig = $false
    Update-BigTotal
}

function Update-BigTotal {
    $c = 0; $sum = [int64]0
    foreach ($li in $lvBig.CheckedItems) { $c++; $sum += [int64]$li.Tag.Bytes }
    $lblBigTotal.Text = L 'big.selected' $c (Format-Size $sum)
}

function Sort-BigList {
    $items = @($lvBig.Items | ForEach-Object { $_ })
    if ($items.Count -eq 0) { return }
    $key = switch ($script:bigSortCol) {
        0 { { [string]$_.Tag.Path } }
        1 { { [int64]$_.Tag.Bytes } }
        2 { { [datetime]$_.Tag.Modified } }
        default { { [string]$_.Tag.Kind } }
    }
    $sorted = @($items | Sort-Object -Property $key -Descending:$script:bigSortDesc)
    $script:fillingBig = $true
    $lvBig.BeginUpdate(); $lvBig.Items.Clear(); $lvBig.Items.AddRange([Windows.Forms.ListViewItem[]]$sorted); $lvBig.EndUpdate()
    $script:fillingBig = $false
}

# --- Ιστορικό ---
function Save-History {
    try { ConvertTo-Json -InputObject @($History.ToArray()) | Set-Content -LiteralPath $HistoryPath -Encoding UTF8 } catch { }
}

function Add-HistoryEntry($d) {
    $History.Add([pscustomobject]@{
        Date      = (Get-Date).ToString('yyyy-MM-dd HH:mm')
        Freed     = [int64]$d.Freed
        Free      = [int64]$d.Free
        Seconds   = [int]$d.Elapsed.TotalSeconds
        Tasks     = [int]$d.Tasks
        Cancelled = [bool]$d.Cancelled
    })
    Save-History
    Update-History
}

function Update-History {
    $lvHist.BeginUpdate(); $lvHist.Items.Clear()
    for ($i = $History.Count - 1; $i -ge 0; $i--) {
        $r = $History[$i]
        $li = New-Object Windows.Forms.ListViewItem([string]$r.Date)
        [void]$li.SubItems.Add((Format-Size $r.Freed))
        [void]$li.SubItems.Add((Format-Size $r.Free))
        [void]$li.SubItems.Add(('{0:hh\:mm\:ss}' -f [TimeSpan]::FromSeconds([int]$r.Seconds)))
        [void]$li.SubItems.Add([string]$r.Tasks)
        [void]$li.SubItems.Add($(if ($r.Cancelled) { L 'hist.cancelled' } else { '' }))
        [void]$lvHist.Items.Add($li)
    }
    $lvHist.EndUpdate()
    if ($History.Count -gt 0) {
        $sum = [int64]0; foreach ($r in $History) { $sum += [int64]$r.Freed }
        $HeadHist.Sub.Text = L 'hist.sum' (Format-Size $sum) $History.Count (Format-Size ($sum / $History.Count))
    } else {
        $HeadHist.Sub.Text = L 'hist.empty'
    }
    $chart.Invalidate()
    Update-Home
}

function Get-NiceMax([double]$v) {
    if ($v -le 0) { return 1.0 }
    $exp = [math]::Pow(10, [math]::Floor([math]::Log10($v)))
    foreach ($m in 1, 2, 4, 5, 10) { if ($m * $exp -ge $v) { return $m * $exp } }
    return 10 * $exp
}

function New-TopRoundedPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    if ($r -lt 1) { $p.AddRectangle((New-Object Drawing.RectangleF($x, $y, $w, $h))); return $p }
    [single]$d = $r * 2
    $p.AddArc($x, $y, $d, $d, [single]180, [single]90)
    $p.AddArc([single]($x + $w - $d), $y, $d, $d, [single]270, [single]90)
    $p.AddLine([single]($x + $w), [single]($y + $r), [single]($x + $w), [single]($y + $h))
    $p.AddLine([single]($x + $w), [single]($y + $h), $x, [single]($y + $h))
    $p.CloseFigure()
    return $p
}

# ============================================================
#  ΠΑΡΑΘΥΡΑ ΔΙΑΛΟΓΟΥ: ίδια εμφάνιση με την εφαρμογή (αντί για MessageBox)
# ============================================================
function Set-TitleBar($f) {
    $T = $script:Theme
    [SysOpt.Native]::TitleBar($f, [SysOpt.Pal]::Dark, [SysOpt.Pal]::Terminal, $T.Bg, $T.Text)
}

function New-DialogForm([string]$title) {
    $d = New-Object Windows.Forms.Form
    $d.Text = $title; $d.Font = [SysOpt.Pal]::Ui; $d.AutoScaleMode = 'None'
    $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.ShowInTaskbar = $false; $d.StartPosition = 'CenterParent'; $d.Icon = $form.Icon
    $d.BackColor = $script:Theme.Bg; $d.ForeColor = $script:Theme.Text
    $d.add_HandleCreated({ param($s, $e) Set-TitleBar $s })
    $d
}

# Επιβεβαίωση ή μήνυμα. Επιστρέφει $true όταν πατηθεί το κύριο κουμπί.
#   Items: λίστα (π.χ. οι εργασίες που θα εκτελεστούν), Warnings: προειδοποιήσεις με πορτοκαλί,
#   Kind: 'info' ή 'danger' (κόκκινο κύριο κουμπί), CancelText: κενό = μόνο ένα κουμπί.
function Show-SoDialog {
    param([string]$Title, [string]$Message, [string[]]$Items = @(), [string[]]$Warnings = @(),
          [string]$OkText = '', [string]$CancelText = '', [string]$Kind = 'info')
    if (-not $OkText) { $OkText = L 'dlg.ok' }
    $w = P 470
    $d = New-DialogForm 'System Optimizer'
    $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'

    $body = New-Object SysOpt.SoPage
    $body.AutoSize = $true; $body.AutoSizeMode = 'GrowAndShrink'
    $flow = New-Object Windows.Forms.FlowLayoutPanel
    $flow.FlowDirection = 'TopDown'; $flow.WrapContents = $false
    $flow.AutoSize = $true; $flow.AutoSizeMode = 'GrowAndShrink'
    $flow.Padding = New-Object Windows.Forms.Padding((P 24), (P 16), (P 24), (P 18))

    $head = New-Object SysOpt.SoTitle
    $head.Size = New-Object Drawing.Size($w, (P 40)); $head.Text = $Title
    $head.Margin = New-Object Windows.Forms.Padding(0, 0, 0, (P 6))
    $flow.Controls.Add($head)
    if ($Message) {
        $m = New-FixedText 'f:ui' $w $Message
        $m.Margin = New-Object Windows.Forms.Padding(0, 0, 0, (P 10))
        $flow.Controls.Add($m)
    }
    if (@($Items).Count -gt 0) {
        $max = 12
        $lines = @($Items | Select-Object -First $max | ForEach-Object { $(if ([SysOpt.Pal]::Terminal) { '- ' } else { '•  ' }) + $_ })
        if (@($Items).Count -gt $max) { $lines += (L 'desc.more' (@($Items).Count - $max)).Trim() }
        $card = New-Card
        $card.Padding = New-Object Windows.Forms.Padding((P 14), (P 10), (P 14), (P 10))
        $card.Width = $w
        $card.Margin = New-Object Windows.Forms.Padding(0, 0, 0, (P 10))
        $li = New-FixedText 'f:ui' ($w - (P 28)) ($lines -join "`r`n")
        $li.Location = New-Object Drawing.Point((P 14), (P 10))
        $card.Controls.Add($li)
        # Το ύψος της κάρτας ακολουθεί το κείμενο (το SoText αλλάζει ύψος όταν αλλάξει η γραμματοσειρά)
        $li.add_SizeChanged({ param($s, $e) $s.Parent.Height = $s.Height + (P 20) })
        $card.Height = $li.Height + (P 20)
        $flow.Controls.Add($card)
    }
    foreach ($wt in @($Warnings | Where-Object { $_ })) {
        $lw = New-FixedText 'f:ui warn' $w $wt
        $lw.Margin = New-Object Windows.Forms.Padding(0, 0, 0, (P 6))
        $flow.Controls.Add($lw)
    }
    $row = New-Object Windows.Forms.FlowLayoutPanel
    $row.FlowDirection = 'RightToLeft'; $row.WrapContents = $false
    $row.Size = New-Object Drawing.Size($w, (P 40)); $row.Margin = New-Object Windows.Forms.Padding(0, (P 12), 0, 0)
    $ok = New-SoBtn $(if ($Kind -eq 'danger') { 'danger' } else { 'primary' })
    $ok.Text = $OkText; $ok.DialogResult = 'OK'; $ok.Margin = New-Object Windows.Forms.Padding(0)
    $row.Controls.Add($ok)
    $cancel = $null
    if ($CancelText) {
        $cancel = New-SoBtn 'secondary'
        $cancel.Text = $CancelText; $cancel.DialogResult = 'Cancel'; $cancel.Margin = New-Object Windows.Forms.Padding(0, 0, (P 8), 0)
        $row.Controls.Add($cancel)
    }
    $flow.Controls.Add($row)
    $body.Controls.Add($flow)
    $d.Controls.Add($body)
    Apply-ThemeTo $d
    $d.AcceptButton = $ok
    $d.CancelButton = if ($cancel) { $cancel } else { $ok }
    # Σε επικίνδυνες ενέργειες η εστίαση ξεκινά από το «Άκυρο»: ένα Enter δεν διαγράφει τίποτα
    $d.ActiveControl = if ($Kind -eq 'danger' -and $cancel) { $cancel } else { $ok }
    $r = $d.ShowDialog($form)
    $d.Dispose()
    return ($r -eq 'OK')
}

function Show-SoMessage([string]$text, [string]$title = 'System Optimizer') {
    [void](Show-SoDialog -Title $title -Message $text)
}

# ============================================================
#  ΘΕΜΑ ΚΑΙ ΓΛΩΣΣΑ
# ============================================================
# Ρόλος από το Tag: 'f:<γραμματοσειρά> <χρώμα>'
function Set-RoleStyle($c) {
    $T = $script:Theme
    $parts = (([string]$c.Tag) -replace '^f:', '') -split ' '
    $c.Font = switch ($parts[0]) {
        'bold'  { [SysOpt.Pal]::UiBold } 'small' { [SysOpt.Pal]::Small } 'title' { [SysOpt.Pal]::Title }
        'big'   { [SysOpt.Pal]::Big } 'mono' { [SysOpt.Pal]::Mono } default { [SysOpt.Pal]::Ui }
    }
    $col = if ($parts.Count -gt 1) { $parts[1] } else { 'text' }
    $c.ForeColor = switch ($col) {
        'muted' { $T.Muted } 'warn' { $T.Warn } 'danger' { $T.Danger } 'good' { $T.Good } 'accent' { $T.AccentFg } default { $T.Text }
    }
    if ($c -is [Windows.Forms.CheckBox]) {
        $c.FlatStyle = 'Flat'
        $c.FlatAppearance.BorderColor = $T.Muted
        $c.FlatAppearance.CheckedBackColor = $T.Raised
        $c.FlatAppearance.MouseOverBackColor = $T.Raised
    }
}

function Apply-ThemeTo($parent) {
    $T = $script:Theme
    $dark = [SysOpt.Pal]::Dark
    foreach ($ch in $parent.Controls) {
        $tag = [string]$ch.Tag
        if ($ch -is [SysOpt.SoButton]) { $ch.Refit(); continue }
        if ($ch -is [SysOpt.SoRow]) { $ch.Relayout(); continue }
        if ($ch -is [SysOpt.SoText]) { Set-RoleStyle $ch; continue }
        if ($ch -is [SysOpt.SoBase]) { $ch.Invalidate(); continue }
        if ($ch -is [SysOpt.SoList]) {
            $ch.BackColor = $T.Surface; [SysOpt.Native]::ScrollTheme($ch, $dark)
            Apply-ThemeTo $ch; $ch.Invalidate(); continue
        }
        if ($ch -is [SysOpt.SoCard]) {
            # Πεδία: λευκά στο φωτεινό θέμα (το «Raised» δεν ξεχωρίζει από το φόντο), αλλιώς «Raised»
            $ch.BackColor = switch ($tag) {
                'input' { if ($script:ThemeName -eq 'Light') { $T.Surface } else { $T.Raised } }
                'log'   { $T.LogBg }
                default { $T.Surface }
            }
            Apply-ThemeTo $ch; $ch.Invalidate(); continue
        }
        if ($ch -is [SysOpt.SoPage]) {
            $ch.BackColor = if ($tag -eq 'side') { $T.Side } else { $T.Bg }
            Apply-ThemeTo $ch; $ch.Invalidate(); continue
        }
        if ($ch -is [Windows.Forms.ListView]) {
            $ch.BackColor = $T.Surface; $ch.ForeColor = $T.Text; $ch.Font = [SysOpt.Pal]::Ui
            [SysOpt.Native]::ScrollTheme($ch, $dark); $ch.Invalidate(); continue
        }
        if ($ch -is [Windows.Forms.TextBox] -or $ch -is [Windows.Forms.NumericUpDown]) {
            if ($tag -eq 'log') {
                $ch.BackColor = $T.LogBg; $ch.ForeColor = $T.LogText; $ch.Font = [SysOpt.Pal]::Mono
                [SysOpt.Native]::ScrollTheme($ch, $dark)
            } else {
                $ch.BackColor = $ch.Parent.BackColor; $ch.ForeColor = $T.Text; $ch.Font = [SysOpt.Pal]::Ui
            }
            continue
        }
        if ($ch -is [Windows.Forms.LinkLabel]) {
            $ch.Font = [SysOpt.Pal]::Ui
            $ch.LinkColor = $T.AccentFg; $ch.ActiveLinkColor = $T.AccentFg; $ch.VisitedLinkColor = $T.AccentFg
            continue
        }
        if ($ch -is [Windows.Forms.Label] -or $ch -is [Windows.Forms.CheckBox]) { Set-RoleStyle $ch; continue }
        if ($ch -is [Windows.Forms.PictureBox]) { continue }
        switch ($tag) {
            'input' { $ch.BackColor = $T.Raised }
            'log'   { $ch.BackColor = $T.LogBg }
            'line'  { $ch.BackColor = $T.Border }
            'chart' { $ch.BackColor = $T.Surface; $ch.Invalidate() }
            'grip'  { $ch.Invalidate() }
        }
        Apply-ThemeTo $ch
    }
}

# Τίτλοι καρτών: ετικέτα στην κλασική εμφάνιση, πάνω στο πλαίσιο στο Τερματικό
function Update-CardCaptions {
    $term = [SysOpt.Pal]::Terminal
    foreach ($tc in $TitledCards) {
        $tc.Card.Caption = if ($term) { $tc.Label.Text } else { '' }
        $tc.Label.Visible = -not $term
        if ($FitCards.Contains($tc.Card)) { Fit-Card $tc.Card; continue }
        if ($tc.Card.Dock -ne 'Fill') {
            if (-not $tc.ContainsKey('H')) { $tc.H = $tc.Card.Height }
            $tc.Card.Height = if ($term) { $tc.H - (P 20) } else { $tc.H }
        }
    }
}

function Update-ThemeButtons {
    $term = [SysOpt.Pal]::Terminal
    $btnAppear.Text = if ($term) { L 'appear.terminal' } else { L 'appear.classic' }
    $btnTheme.Visible = -not $term
    $btnTheme.Glyph = if ($script:ThemeName -eq 'Dark') { $Gl.Sun } else { $Gl.Moon }
    $btnTheme.Text = L 'tip.theme'
}

function Set-Theme([string]$name) {
    if (-not $Themes.ContainsKey($name)) { $name = 'Light' }
    $script:ThemeName = $name
    $script:Theme = $Themes[$name]
    if ($name -ne 'Terminal') { $script:ClassicTheme = $name }
    Set-Pal $name
    $T = $script:Theme
    $term = [SysOpt.Pal]::Terminal
    $form.SuspendLayout()
    $form.BackColor = $T.Bg; $form.ForeColor = $T.Text; $form.Font = [SysOpt.Pal]::Ui
    Apply-ThemeTo $form
    # Όνομα εφαρμογής: με εικονίδιο στην κλασική εμφάνιση, σκέτο κείμενο στο Τερματικό
    $picBrand.Visible = -not $term
    $bx = if ($term) { P 6 } else { P 46 }
    $lblBrand.Location = New-Object Drawing.Point($bx, (P 10)); $lblVer.Location = New-Object Drawing.Point($bx, (P 32))
    $lblBrand.Text = [SysOpt.Pal]::T('System Optimizer')
    Update-ThemeButtons
    Update-CardCaptions
    $form.ResumeLayout($true)
    Set-TitleBar $form
    Layout-HomeStats
    if ($null -ne $script:lastDisks) { Show-DiskHealth $script:lastDisks }   # τα χρώματα των γραμμών ακολουθούν το θέμα
    Update-Home
    $chart.Invalidate()
    $form.Invalidate($true)
}

# --- Γλώσσα: όλα τα κείμενα του παραθύρου ---
function Set-Language([string]$lang) {
    $sync.Lang = $lang
    Update-TaskNames
    foreach ($id in @($RowById.Keys)) { if ($id -like 'custom:*') { $TaskNames[$id] = $id.Substring(7) } }
    for ($i = 0; $i -lt $NavItems.Count; $i++) {
        $NavItems[$i].Text = L $NavKeys[$i]
        $Heads[$i].Title.Text = L $TitleKeys[$i]
    }
    $HeadHome.Sub.Text = L 'page.home.sub'; $HeadClean.Sub.Text = L 'page.clean.sub'; $HeadRep.Sub.Text = L 'rep.intro'
    $HeadBig.Sub.Text = L 'big.hint'; $HeadDiag.Sub.Text = L 'diag.diskHint'
    foreach ($tc in $TitledCards) { $tc.Label.Text = L $tc.Key }

    # Πλευρικό μενού, μπάρα κατάστασης, καταγραφή
    $btnLang.Text = L 'lang.short'; $btnAbout.Text = L 'btn.about'
    $btnStop.Text = L 'btn.stop'; $btnLogToggle.Text = L 'box.log'
    $lblDrawer.Text = L 'box.log'; $btnLogFile.Text = L 'btn.log'; $btnLogClose.Text = L 'about.close'
    Update-ThemeButtons

    # Αρχική
    $StatFree.Cap.Text = L 'stat.free'; $StatEst.Cap.Text = L 'stat.est'
    $StatLast.Cap.Text = L 'stat.last'; $StatHealth.Cap.Text = L 'stat.health'
    $btnHomeScan.Text = L 'btn.scan'; $btnHomeTasks.Text = L 'btn.goClean'; $lblKeys.Text = L 'home.keys'

    # Καθαρισμός και Επισκευή
    $btnAll.Text = L 'btn.all'; $btnNone.Text = L 'btn.none'; $btnDefault.Text = L 'btn.defaults'
    $btnAddDir.Text = L 'btn.addDir'; $btnSettings.Text = L 'btn.settings'
    $lblProj.Text = L 'opt.projects'; $lblKill.Text = L 'opt.kill'
    $btnClean.Text = L 'btn.clean'; $btnScan.Text = L 'btn.scan'; $btnRepair.Text = L 'btn.repair'
    foreach ($k in $GroupKeys) { $GroupRow[$k].Title = L "grp.$k" }
    foreach ($r in (Get-AllRows)) {
        Update-RowText $r.Id
        if ($r.Expanded) { $r.Detail = Get-RowDetail $r.Id }
    }

    # Μεγάλα αρχεία
    $lblSearchIn.Text = L 'lbl.searchIn'; $lblMinSize.Text = L 'lbl.minSize'
    $btnFindBig.Text = L 'btn.findBig'; $btnFindDev.Text = L 'btn.findDev'
    $chkRecycle.Text = L 'chk.recycle'
    $btnBigAll.Text = L 'btn.all'; $btnBigNone.Text = L 'btn.none'
    $btnOpenLoc.Text = L 'btn.openLoc'; $btnDelSel.Text = L 'btn.delSel'
    $cols = 'col.path', 'col.size', 'col.modified', 'col.type'
    for ($i = 0; $i -lt $cols.Count; $i++) { $lvBig.Columns[$i].Text = L $cols[$i] }

    # Ιστορικό
    $btnHistClear.Text = L 'btn.histClear'
    $cols = 'col.date', 'col.freed', 'col.freeAfter', 'col.duration', 'col.tasks', 'col.note'
    for ($i = 0; $i -lt $cols.Count; $i++) { $lvHist.Columns[$i].Text = L $cols[$i] }

    # Διαγνωστικά
    $btnDiskRefresh.Text = L 'btn.diskRefresh'; $lblToolsHint.Text = L 'diag.toolsHint'
    $btnBattery.Text = L 'btn.battery'; $btnMemTest.Text = L 'btn.memtest'
    $cols = 'col.disk', 'col.dtype', 'col.size', 'col.health', 'col.wear', 'col.temp', 'col.hours', 'col.errors'
    for ($i = 0; $i -lt $cols.Count; $i++) { $lvDisk.Columns[$i].Text = L $cols[$i] }
    if ($null -ne $script:lastDisks) { Show-DiskHealth $script:lastDisks }

    # Συμβουλές
    $tip.SetToolTip($btnAppear, (L 'tip.appear')); $tip.SetToolTip($btnTheme, (L 'tip.theme'))
    $tip.SetToolTip($btnLang, (L 'tip.lang')); $tip.SetToolTip($btnAbout, (L 'tip.about'))
    $tip.SetToolTip($btnLogToggle, (L 'tip.log')); $tip.SetToolTip($btnStop, (L 'tip.stop'))
    $tip.SetToolTip($btnClean, (L 'tip.clean')); $tip.SetToolTip($btnHomeClean, (L 'tip.clean'))
    $tip.SetToolTip($btnScan, (L 'tip.scan')); $tip.SetToolTip($btnHomeScan, (L 'tip.scan'))
    $tip.SetToolTip($tbKill, (L 'tip.kill')); $tip.SetToolTip($btnFindDev, (L 'tip.findDev'))
    $tip.SetToolTip($chkRecycle, (L 'tip.recycle'))
    $tip.SetToolTip($btnBigAll, (L 'btn.all')); $tip.SetToolTip($btnBigNone, (L 'btn.none'))
    $tip.SetToolTip($btnBattery, (L 'tip.battery')); $tip.SetToolTip($btnMemTest, (L 'tip.memtest'))

    if (-not $script:busy) { $lblStatus.Text = L 'status.ready' }
    Update-SelectedTotal; Update-BigTotal; Update-History
    $lvBig.Invalidate(); $lvHist.Invalidate(); $lvDisk.Invalidate()
}

function Show-Page([int]$i) {
    $script:page = $i
    $pagesHost.SuspendLayout()
    for ($k = 0; $k -lt $Pages.Count; $k++) { $Pages[$k].Visible = ($k -eq $i); $NavItems[$k].Selected = ($k -eq $i) }
    $pagesHost.ResumeLayout($true)
    # Πρώτη επίσκεψη στα Διαγνωστικά, αν η ανάγνωση της εκκίνησης δεν έγινε: υγεία δίσκων
    if ($i -eq 5 -and $null -eq $script:lastDisks -and -not $script:busy) { Start-Worker 'disks' @() }
}

function Set-LogOpen([bool]$open) {
    if ($open) { Set-DrawerHeight $drawer.Height }
    $drawer.Visible = $open
    if ($open) { $tbLog.SelectionStart = $tbLog.TextLength; $tbLog.ScrollToCaret() }
}

# ============================================================
#  ΣΧΕΤΙΚΑ / ABOUT: έκδοση, άδεια χρήσης, αναφορές
#  Το κείμενο της άδειας είναι ενσωματωμένο, ώστε να συνοδεύει
#  και το αυτόνομο .exe (απαίτηση της MIT και της CC BY 4.0).
# ============================================================
$RepoUrl    = 'https://github.com/kwstas147/SystemOptimizer'
$IconUrl    = 'https://icon-icons.com/icon/cleaner-brom/53211'
$CcByUrl    = 'https://creativecommons.org/licenses/by/4.0/'
$LicenseText = @'
MIT License

Copyright (c) 2026 Kwstas (kwstas147)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

---------------------------------------------------------------------------

Application icon: "Cleaner brom" by Funline Icons
https://icon-icons.com/icon/cleaner-brom/53211
Licensed under CC BY 4.0: https://creativecommons.org/licenses/by/4.0/
The application icon is adapted (redrawn) from the original.
The icon is NOT covered by the MIT License above.
'@

function New-AboutText([string]$text, [int]$width, [bool]$bold, [bool]$muted) {
    $role = if ($bold) { 'f:bold' } elseif ($muted) { 'f:ui muted' } else { 'f:ui' }
    $l = New-FixedText $role $width $text
    if ($bold) { $l.Margin = New-Object Windows.Forms.Padding(0, (P 12), 0, (P 2)) }
    else { $l.Margin = New-Object Windows.Forms.Padding(0, (P 2), 0, (P 2)) }
    $l
}

function New-AboutLink([string]$text, [string]$url) {
    $l = New-Object Windows.Forms.LinkLabel
    $l.AutoSize = $true; $l.Text = $text; $l.Tag = $url; $l.UseMnemonic = $false
    $l.Margin = New-Object Windows.Forms.Padding(0, (P 4), (P 18), 0)
    $l.add_LinkClicked({
        param($s, $e)
        try { Start-Process ([string]$s.Tag) } catch { }
    })
    $l
}

function Show-License($owner) {
    $d = New-DialogForm (L 'about.licenseTitle')
    $d.ClientSize = New-Object Drawing.Size((P 660), (P 480))
    $body = New-Object SysOpt.SoPage
    $body.Dock = 'Fill'; $body.Padding = New-Object Windows.Forms.Padding((P 16))
    $tb = New-Object Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Vertical'; $tb.Tag = 'log'
    $tb.Text = $LicenseText -replace "`r?`n", "`r`n"
    $hostTb = New-InputHost $tb 0
    $hostTb.Tag = 'log'; $hostTb.Dock = 'Fill'; $hostTb.Padding = New-Object Windows.Forms.Padding((P 10))
    $bar = New-Flow 'Bottom' 'RightToLeft'
    $bar.Padding = New-Object Windows.Forms.Padding(0, (P 12), 0, 0)
    $ok = New-SoBtn 'primary'; $ok.Text = L 'about.close'; $ok.DialogResult = 'OK'
    $bar.Controls.Add($ok)
    $body.Controls.Add($hostTb); $body.Controls.Add($bar)
    $d.Controls.Add($body)
    Apply-ThemeTo $d
    $d.AcceptButton = $ok; $d.CancelButton = $ok; $d.ActiveControl = $ok
    [void]$d.ShowDialog($owner)
    $d.Dispose()
}

function Show-About {
    $w = P 520
    $d = New-DialogForm (L 'about.title')
    $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'
    $page = New-Object SysOpt.SoPage
    $page.AutoSize = $true; $page.AutoSizeMode = 'GrowAndShrink'

    $body = New-Object Windows.Forms.FlowLayoutPanel
    $body.FlowDirection = 'TopDown'; $body.WrapContents = $false
    $body.AutoSize = $true; $body.AutoSizeMode = 'GrowAndShrink'
    $body.Padding = New-Object Windows.Forms.Padding((P 24), (P 18), (P 24), (P 16))

    # Εικονίδιο, όνομα, έκδοση
    $top = New-Object Windows.Forms.FlowLayoutPanel
    $top.AutoSize = $true; $top.WrapContents = $false; $top.Margin = New-Object Windows.Forms.Padding(0, 0, 0, (P 6))
    $pic = New-Object Windows.Forms.PictureBox
    $pic.Size = New-Object Drawing.Size((P 64), (P 64)); $pic.SizeMode = 'Zoom'
    $pic.Image = Get-AppIconImage 64
    $names = New-Object Windows.Forms.FlowLayoutPanel
    $names.FlowDirection = 'TopDown'; $names.AutoSize = $true; $names.WrapContents = $false
    $names.Margin = New-Object Windows.Forms.Padding((P 12), (P 4), 0, 0)
    $lblName = New-Lbl 'f:title' -Auto
    $lblName.Text = [SysOpt.Pal]::T('Ultimate System Optimizer')
    $lblVerA = New-Lbl 'f:ui muted' -Auto
    $lblVerA.Text = L 'about.version' $AppVersion
    $names.Controls.AddRange(@($lblName, $lblVerA))
    $top.Controls.AddRange(@($pic, $names))

    $lnkRepo = New-AboutLink (L 'about.repo') $RepoUrl
    $lnkIcon = New-AboutLink (L 'about.iconPage') $IconUrl
    $lnkCcBy = New-AboutLink (L 'about.ccby') $CcByUrl
    $creditLinks = New-Object Windows.Forms.FlowLayoutPanel
    $creditLinks.AutoSize = $true; $creditLinks.WrapContents = $false; $creditLinks.Margin = New-Object Windows.Forms.Padding(0)
    $creditLinks.Controls.AddRange(@($lnkIcon, $lnkCcBy))

    # Κουμπιά, στοιχισμένα δεξιά
    $btnRow = New-Object Windows.Forms.FlowLayoutPanel
    $btnRow.FlowDirection = 'RightToLeft'; $btnRow.WrapContents = $false
    $btnRow.Size = New-Object Drawing.Size($w, (P 44)); $btnRow.Margin = New-Object Windows.Forms.Padding(0, (P 16), 0, 0)
    $btnClose = New-SoBtn 'primary'; $btnClose.Text = L 'about.close'; $btnClose.DialogResult = 'OK'
    $btnLicense = New-SoBtn 'secondary'; $btnLicense.Text = L 'about.license'
    $btnLicense.add_Click({ param($s, $e) Show-License $s.FindForm() })
    $btnRow.Controls.AddRange(@($btnClose, $btnLicense))

    $body.Controls.AddRange(@(
        $top,
        (New-AboutText (L 'about.desc') $w $false $false),
        (New-AboutText (L 'about.hLicense') $w $true $false),
        (New-AboutText (L 'about.copyright') $w $false $false),
        $lnkRepo,
        (New-AboutText (L 'about.hCredits') $w $true $false),
        (New-AboutText (L 'about.icon') $w $false $false),
        $creditLinks,
        (New-AboutText (L 'about.hDisclaimer') $w $true $false),
        (New-AboutText (L 'about.disclaimer') $w $false $true),
        $btnRow))
    $page.Controls.Add($body)
    $d.Controls.Add($page)
    Apply-ThemeTo $d
    $d.AcceptButton = $btnClose; $d.CancelButton = $btnClose
    [void]$d.ShowDialog($form)
    $d.Dispose()
}

# ============================================================
#  ΓΕΜΙΣΜΑ ΛΙΣΤΩΝ & ΡΥΘΜΙΣΕΩΝ
# ============================================================
foreach ($k in $GroupKeys) {
    $GroupRow[$k] = New-GroupHeader $k
    $RowsByGroup[$k] = New-Object 'System.Collections.Generic.List[object]'
}
$checkedSaved = if ($Settings -and $null -ne $Settings.Checked) { @($Settings.Checked) } else { $null }
$knownSaved = if ($Settings -and $Settings.Known) { @($Settings.Known) } else { $V6Ids }
foreach ($t in $TaskMeta) {
    # Εργασίες που δεν υπήρχαν όταν αποθηκεύτηκαν οι ρυθμίσεις παίρνουν την προεπιλογή τους
    $isChecked = if ($null -ne $checkedSaved -and $knownSaved -contains $t.Id) { $checkedSaved -contains $t.Id } else { [bool]$t.Default }
    $row = New-TaskRow $t.Id $isChecked
    if ($t.Group -eq 'repair') { $RepairRows.Add($row) } else { $RowsByGroup[$t.Group].Add($row) }
}
if ($Settings -and $Settings.Custom) {
    foreach ($c in @($Settings.Custom)) {
        if (-not $c) { continue }
        $id = "custom:$c"
        if ($RowById.ContainsKey($id)) { continue }
        $TaskNames[$id] = $c
        $isChecked = if ($null -ne $checkedSaved) { $checkedSaved -contains $id } else { $true }
        $RowsByGroup['custom'].Add((New-TaskRow $id $isChecked))
    }
}
Update-CleanList
$listRep.SetItems([Windows.Forms.Control[]]@($RepairRows.ToArray()))

$tbProj.Text = if ($Settings -and $Settings.ProjectsRoot) { $Settings.ProjectsRoot } else { $DefaultProjects }
$tbKill.Text = if ($Settings -and $Settings.KillList) { $Settings.KillList } else { $DefaultKillList }
$tbRoot.Text = if ($Settings -and $Settings.ScanRoot) { $Settings.ScanRoot } else { "$env:SystemDrive\" }
$numMin.Value = if ($Settings -and $Settings.MinMB) { [math]::Min(100000, [math]::Max(1, [int]$Settings.MinMB)) } else { 200 }
$chkRecycle.Checked = if ($Settings -and $null -ne $Settings.Recycle) { [bool]$Settings.Recycle } else { $true }

# ============================================================
#  ΣΥΜΒΑΝΤΑ
# ============================================================
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 150
$timer.add_Tick({
    $m = $null; $count = 0
    while ($count -lt 500 -and $sync.Queue.TryDequeue([ref]$m)) {
        $count++
        switch ($m.T) {
            'log'      { Add-LogLine $m.D }
            'progress' {
                if (-not $pb.Marquee) {
                    $pb.Maximum = [math]::Max(1, [int]$m.D.Max)
                    $pb.Value = [math]::Min([int]$m.D.V, $pb.Maximum)
                    [SysOpt.Taskbar]::Set($form.Handle, 2, $pb.Value, $pb.Maximum)
                }
                $lblStatus.Text = $m.D.Text
            }
            'taskstart' {
                $r = $RowById[[string]$m.D]
                if ($r) { $r.Status = 2 }
            }
            'size'     {
                $id = [string]$m.D.Id
                $SizeById[$id] = [int64]$m.D.Bytes
                $r = $RowById[$id]
                if ($r) { $r.Status = 0; Update-RowText $id }
                Update-SelectedTotal
            }
            'note'     {
                $NoteById[$m.D.Id] = [string]$m.D.Text
                Update-RowText ([string]$m.D.Id)
            }
            'disks'    { Show-DiskHealth $m.D }
            'taskdone' {
                $id = [string]$m.D
                [void]$SizeById.Remove($id); [void]$NoteById.Remove($id)
                $r = $RowById[$id]
                if ($r) { $r.Status = 3; Update-RowText $id }
            }
            'found'    { Add-BigResults $m.D }
            'deleted'  {
                $li = $BigItemByPath[[string]$m.D.Path]
                if ($li -and $m.D.Ok) { $lvBig.Items.Remove($li); $BigItemByPath.Remove([string]$m.D.Path) }
            }
            'done'     { $script:lastDone = $m.D }
        }
    }
    if ($script:handle -and $script:handle.IsCompleted -and $sync.Queue.IsEmpty) {
        Complete-Worker
        # Ο χρήστης ζήτησε «Διακοπή και κλείσιμο»: κλείσιμο τώρα που η εργασία σταμάτησε
        if ($script:closeAfter -and -not $script:busy) { $form.Close() }
    }
})

# --- Πλοήγηση, εμφάνιση, γλώσσα, καταγραφή ---
for ($i = 0; $i -lt $NavItems.Count; $i++) {
    $NavItems[$i].Tag = $i
    $NavItems[$i].add_Click({ param($s, $e) Show-Page ([int]$s.Tag) })
}
$btnAppear.add_Click({
    if ($script:ThemeName -eq 'Terminal') { Set-Theme $script:ClassicTheme } else { Set-Theme 'Terminal' }
    Save-Settings
})
$btnTheme.add_Click({
    if ($script:ThemeName -eq 'Dark') { Set-Theme 'Light' } else { Set-Theme 'Dark' }
    Save-Settings
})
$btnLang.add_Click({
    if ($sync.Lang -eq 'el') { Set-Language 'en' } else { Set-Language 'el' }
    Save-Settings
})
$btnAbout.add_Click({ Show-About })
$btnLogToggle.add_Click({ Set-LogOpen (-not $drawer.Visible) })
$btnLogClose.add_Click({ Set-LogOpen $false })
$btnLogFile.add_Click({
    if (Test-Path -LiteralPath $LogPath) { Start-Process notepad.exe -ArgumentList "`"$LogPath`"" }
})
$btnStop.add_Click({
    $sync.Cancel = $true
    $btnStop.Enabled = $false
    Add-LogLine (L 'log.stop')
})

# --- Αρχική ---
$btnHomeTasks.add_Click({ Show-Page 1 })
$btnHomeScan.add_Click({ $btnScan.PerformClick() })
$btnHomeClean.add_Click({ $btnClean.PerformClick() })

# --- Σελίδα Καθαρισμός ---
function Set-AllChecked([scriptblock]$rule) {
    foreach ($r in (Get-CleanRows)) { $r.Checked = [bool](& $rule $r) }
    Update-SelectedTotal
}
$btnAll.add_Click({ Set-AllChecked { $true } })
$btnNone.add_Click({ Set-AllChecked { $false } })
$btnDefault.add_Click({
    $defaults = @($TaskMeta | Where-Object { $_.Default } | ForEach-Object { $_.Id })
    Set-AllChecked { param($r) $id = [string]$r.Id; ($defaults -contains $id) -or ($id -like 'custom:*') }
})
$btnSettings.add_Click({
    $show = -not $cardOpt.Visible
    $cardOpt.Visible = $show; $optGap.Visible = $show
    $btnSettings.Kind = if ($show) { 'secondary' } else { 'ghost' }
})

$btnAddDir.add_Click({
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = L 'dlg.addDir'
    if ($dlg.ShowDialog($form) -ne 'OK') { return }
    $p = $dlg.SelectedPath.TrimEnd('\')
    if (Test-CustomBlocked $p) { Show-SoMessage (L 'msg.protected' $p) (L 'msg.protectedTitle'); return }
    $id = "custom:$p"
    if ($RowById.ContainsKey($id)) { return }
    if (-not (Show-SoDialog -Title (L 'msg.addDirTitle') -Message (L 'msg.addDir' $p) -OkText (L 'dlg.continue') -CancelText (L 'dlg.cancel'))) { return }
    $TaskNames[$id] = $p
    $row = New-TaskRow $id $true
    $RowsByGroup['custom'].Add($row)
    $GroupRow['custom'].Expanded = $true
    Update-CleanList
    Apply-ThemeTo $listClean
    $listClean.ScrollControlIntoView($row); $row.Focus()
    Update-SelectedTotal
    Save-Settings
})

$btnProj.add_Click({
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = L 'dlg.projects'
    if (Test-Path -LiteralPath $tbProj.Text) { $dlg.SelectedPath = $tbProj.Text }
    if ($dlg.ShowDialog($form) -eq 'OK') { $tbProj.Text = $dlg.SelectedPath }
})

$btnScan.add_Click({
    if ($script:busy) { return }
    # Η ανάλυση του DISM διαρκεί 1-3 λεπτά: γίνεται μόνο όταν το DISM είναι τικαρισμένο
    $ids = @(Get-CleanRows | Where-Object { $_.Id -ne 'dism' -or $_.Checked } | ForEach-Object { [string]$_.Id })
    foreach ($r in (Get-CleanRows)) { $r.Status = 0 }
    Add-LogLine (L 'log.scanAll')
    Start-Worker 'scan' $ids
})

$btnClean.add_Click({
    if ($script:busy) { return }
    $ids = @(Get-CleanRows | Where-Object { $_.Checked } | ForEach-Object { [string]$_.Id })
    if ($ids.Count -eq 0) { Show-SoMessage (L 'msg.noTasks'); return }
    $warn = @($ids | ForEach-Object { Get-WarnKey $_ } | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { L $_ })
    $ok = Show-SoDialog -Title (L 'confirm.title') -Message (L 'confirm.intro' $ids.Count) -Items @($ids | ForEach-Object { $TaskNames[$_] }) `
                        -Warnings $warn -OkText (L 'btn.clean') -CancelText (L 'dlg.cancel')
    if (-not $ok) { return }
    Save-Settings
    foreach ($r in (Get-CleanRows)) { $r.Status = if ($r.Checked) { 1 } else { 0 } }
    Start-Worker 'clean' $ids
})

# --- Σελίδα Επισκευή & Συντήρηση ---
$btnRepair.add_Click({
    if ($script:busy) { return }
    $ids = @(Get-RepairRows | Where-Object { $_.Checked } | ForEach-Object { [string]$_.Id })
    if ($ids.Count -eq 0) { Show-SoMessage (L 'msg.noTasks'); return }
    $warn = @(@('warn.repair') + @($ids | ForEach-Object { Get-WarnKey $_ } | Where-Object { $_ }) | Select-Object -Unique | ForEach-Object { L $_ })
    $ok = Show-SoDialog -Title (L 'confirm.title') -Message (L 'confirm.intro' $ids.Count) -Items @($ids | ForEach-Object { $TaskNames[$_] }) `
                        -Warnings $warn -OkText (L 'btn.repair') -CancelText (L 'dlg.cancel')
    if (-not $ok) { return }
    Save-Settings
    foreach ($r in (Get-RepairRows)) { $r.Status = if ($r.Checked) { 1 } else { 0 } }
    Start-Worker 'repair' $ids
})

# --- Σελίδα Μεγάλα αρχεία ---
$btnRoot.add_Click({
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = L 'dlg.root'
    if (Test-Path -LiteralPath $tbRoot.Text) { $dlg.SelectedPath = $tbRoot.Text }
    if ($dlg.ShowDialog($form) -eq 'OK') { $tbRoot.Text = $dlg.SelectedPath }
})

function Start-BigScan([string]$mode) {
    if ($script:busy) { return }
    if (-not (Test-Path -LiteralPath $tbRoot.Text)) { Show-SoMessage (L 'msg.rootMissing'); return }
    Add-BigResults @()
    $script:bigSortCol = 1; $script:bigSortDesc = $true
    Add-LogLine (L 'log.searchIn' $tbRoot.Text)
    $lblStatus.Text = L 'status.scanning'
    Save-Settings
    Start-Worker $mode @()
}
$btnFindBig.add_Click({ Start-BigScan 'bigfiles' })
$btnFindDev.add_Click({ Start-BigScan 'devdirs' })

$lvBig.add_ItemChecked({ if (-not $script:fillingBig) { Update-BigTotal } })
$lvBig.add_ColumnClick({
    param($s, $e)
    if ($script:bigSortCol -eq $e.Column) { $script:bigSortDesc = -not $script:bigSortDesc }
    else { $script:bigSortCol = $e.Column; $script:bigSortDesc = ($e.Column -eq 1 -or $e.Column -eq 2) }
    Sort-BigList
})
function Open-BigLocation {
    $li = if ($lvBig.SelectedItems.Count) { $lvBig.SelectedItems[0] } else { $null }
    if (-not $li) { return }
    Start-Process explorer.exe -ArgumentList "/select,`"$($li.Tag.Path)`""
}
$lvBig.add_DoubleClick({ Open-BigLocation })
$btnOpenLoc.add_Click({ Open-BigLocation })
$btnBigAll.add_Click({
    $script:fillingBig = $true; foreach ($li in $lvBig.Items) { $li.Checked = $true }; $script:fillingBig = $false; Update-BigTotal
})
$btnBigNone.add_Click({
    $script:fillingBig = $true; foreach ($li in $lvBig.Items) { $li.Checked = $false }; $script:fillingBig = $false; Update-BigTotal
})
$btnDelSel.add_Click({
    if ($script:busy) { return }
    $sel = @($lvBig.CheckedItems | ForEach-Object { $_.Tag })
    if ($sel.Count -eq 0) { Show-SoMessage (L 'msg.checkFirst'); return }
    $sum = [int64]0; foreach ($o in $sel) { $sum += [int64]$o.Bytes }
    $nDirs = @($sel | Where-Object { $_.IsDir }).Count
    $nFiles = $sel.Count - $nDirs
    $how = @()
    if ($nFiles) { $how += L 'del.files' $nFiles $(if ($chkRecycle.Checked) { L 'del.toBin' } else { L 'del.permanent' }) }
    if ($nDirs) { $how += L 'del.dirs' $nDirs }
    $ok = Show-SoDialog -Title (L 'del.title') -Message (L 'del.intro' $sel.Count (Format-Size $sum)) -Items $how `
                        -OkText (L 'dlg.delete') -CancelText (L 'dlg.cancel') -Kind 'danger'
    if (-not $ok) { return }
    $sync.DeleteList = $sel
    Start-Worker 'delete' @()
})

# --- Σελίδα Ιστορικό: γράφημα ---
$chart.add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $g.SmoothingMode = 'AntiAlias'
    $T = $script:Theme
    $term = [SysOpt.Pal]::Terminal
    $small = [SysOpt.Pal]::Small
    $g.Clear($T.Surface)
    $w = $s.ClientSize.Width; $h = $s.ClientSize.Height

    $runs = @($History | Select-Object -Last 20)
    $script:chartGeom = $null
    if ($runs.Count -eq 0) {
        [Windows.Forms.TextRenderer]::DrawText($g, (L 'chart.empty'), [SysOpt.Pal]::Ui,
            (New-Object Drawing.Rectangle(0, 0, $w, $h)), $T.Muted, [Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter')
        return
    }
    $max = [double]0; $maxIdx = 0
    for ($i = 0; $i -lt $runs.Count; $i++) { if ([double]$runs[$i].Freed -gt $max) { $max = [double]$runs[$i].Freed; $maxIdx = $i } }
    if ($max -ge 1GB) { $div = 1GB; $unit = 'GB' } else { $div = 1MB; $unit = 'MB' }
    $top = Get-NiceMax ($max / $div)

    $L = P 64; $R = P 8; $Tp = P 22; $B = P 26
    $plotW = $w - $L - $R; $plotH = $h - $Tp - $B
    if ($plotW -lt 20 -or $plotH -lt 20) { return }

    # Πλέγμα & άξονας (διακριτικά)
    $gridPen = New-Object Drawing.Pen($T.Grid)
    if ($term) { $gridPen.DashStyle = 'Dot' }
    $axisPen = New-Object Drawing.Pen($T.Border)
    for ($k = 0; $k -le 4; $k++) {
        $y = [int]($Tp + $plotH - $plotH * $k / 4)
        if ($k -gt 0) { $g.DrawLine($gridPen, $L, $y, $w - $R, $y) }
        $lbl = ('{0:0.##} ' -f ($top * $k / 4)) + $unit
        [Windows.Forms.TextRenderer]::DrawText($g, $lbl, $small, (New-Object Drawing.Rectangle(0, ($y - (P 8)), ($L - (P 8)), (P 16))),
            $T.Muted, [Windows.Forms.TextFormatFlags]'Right, VerticalCenter')
    }
    $g.DrawLine($axisPen, $L, $Tp + $plotH, $w - $R, $Tp + $plotH)
    $gridPen.Dispose(); $axisPen.Dispose()

    $n = $runs.Count
    $slot = $plotW / $n
    $bw = [math]::Min((P 40), $slot * 0.6)
    $labelStep = [math]::Max(1, [math]::Ceiling((P 44) / $slot))
    for ($i = 0; $i -lt $n; $i++) {
        $v = [double]$runs[$i].Freed / $div
        $bh = $plotH * ($v / $top)
        if ($v -gt 0 -and $bh -lt 2) { $bh = 2 }
        $x = $L + $slot * $i + ($slot - $bw) / 2
        $y = $Tp + $plotH - $bh
        if ($bh -gt 0) {
            $col = if ($i -eq $script:hoverIdx) { $T.BarHover } else { $T.Bar }
            $br = New-Object Drawing.SolidBrush($col)
            $rad = if ($term) { 0 } else { [math]::Min((P 4), [math]::Min($bh, $bw / 2)) }
            $path = New-TopRoundedPath $x $y $bw $bh $rad
            $g.FillPath($br, $path); $path.Dispose(); $br.Dispose()
        }
        $cx = [int]($L + $slot * $i + $slot / 2)
        if (($i % $labelStep) -eq 0 -or $i -eq $n - 1) {
            $dt = ([string]$runs[$i].Date).Substring(5, 5) -replace '(\d\d)-(\d\d)', '$2/$1'
            [Windows.Forms.TextRenderer]::DrawText($g, $dt, $small,
                (New-Object Drawing.Rectangle(($cx - (P 30)), ($Tp + $plotH + (P 6)), (P 60), (P 16))), $T.Muted,
                [Windows.Forms.TextFormatFlags]'HorizontalCenter, Top')
        }
        # Άμεσες ετικέτες μόνο στη μέγιστη και στην τελευταία μπάρα
        if ($i -eq $maxIdx -or $i -eq $n - 1) {
            [Windows.Forms.TextRenderer]::DrawText($g, (Format-Size $runs[$i].Freed), $small,
                (New-Object Drawing.Rectangle(($cx - (P 45)), [int]($y - (P 18)), (P 90), (P 16))), $T.Text,
                [Windows.Forms.TextFormatFlags]'HorizontalCenter, Bottom')
        }
    }
    [SysOpt.Pal]::Scanlines($g, $s.ClientRectangle)
    $script:chartGeom = @{ L = $L; Slot = $slot; N = $n; Tp = $Tp; PlotH = $plotH; Runs = $runs }
})

$chart.add_MouseMove({
    param($s, $e)
    $gm = $script:chartGeom
    $i = -1
    if ($gm -and $e.X -ge $gm.L -and $e.Y -ge $gm.Tp -and $e.Y -le ($gm.Tp + $gm.PlotH + (P 24))) {
        $i = [int][math]::Floor(($e.X - $gm.L) / $gm.Slot)
        if ($i -ge $gm.N) { $i = -1 }
    }
    if ($i -ne $script:hoverIdx) {
        $script:hoverIdx = $i
        $s.Invalidate()
        if ($i -ge 0) {
            $r = $gm.Runs[$i]
            $txt = L 'chart.tip' $r.Date (Format-Size $r.Freed) (Format-Size $r.Free) ('{0:hh\:mm\:ss}' -f [TimeSpan]::FromSeconds([int]$r.Seconds)) $r.Tasks
            $chartTip.Show($txt, $s, $e.X + (P 14), $e.Y + (P 14))
        } else {
            $chartTip.Hide($s)
        }
    }
})
$chart.add_MouseLeave({ $script:hoverIdx = -1; $chartTip.Hide($chart); $chart.Invalidate() })
$chart.add_Resize({ $chart.Invalidate() })

$btnHistClear.add_Click({
    if ($History.Count -eq 0) { return }
    $ok = Show-SoDialog -Title (L 'hist.title') -Message (L 'hist.clearConfirm') -OkText (L 'dlg.delete') -CancelText (L 'dlg.cancel') -Kind 'danger'
    if (-not $ok) { return }
    $History.Clear(); Save-History; Update-History
})

# --- Σελίδα Διαγνωστικά ---
$btnDiskRefresh.add_Click({ if (-not $script:busy) { Start-Worker 'disks' @() } })

# Η αναφορά ανοίγει μέσω explorer.exe: έτσι ο browser ξεκινά με τα δικαιώματα του χρήστη
# και όχι ως Διαχειριστής (η εφαρμογή τρέχει elevated).
$btnBattery.add_Click({
    if (-not @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue).Count) {
        Show-SoMessage (L 'msg.noBattery') (L 'btn.battery')
        return
    }
    $f = Join-Path $env:TEMP 'SystemOptimizer-battery-report.html'
    $form.UseWaitCursor = $true
    try {
        Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
        $p = Start-Process -FilePath "$env:SystemRoot\System32\powercfg.exe" -ArgumentList "/batteryreport /output `"$f`"" `
                 -WindowStyle Hidden -Wait -PassThru
        if ($p.ExitCode -eq 0 -and (Test-Path -LiteralPath $f)) {
            Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$f`""
            Add-LogLine (L 'log.battery' $f)
        } else {
            Show-SoMessage (L 'msg.batteryFail' $p.ExitCode) (L 'btn.battery')
        }
    } finally { $form.UseWaitCursor = $false }
})

$btnMemTest.add_Click({
    if (-not (Show-SoDialog -Title (L 'btn.memtest') -Message (L 'msg.memtest') -OkText (L 'dlg.continue') -CancelText (L 'dlg.cancel'))) { return }
    Start-Process -FilePath "$env:SystemRoot\System32\MdSched.exe"
})

# --- Συντομεύσεις πληκτρολογίου ---
#   Ctrl+1..6 σελίδες, Ctrl+L καταγραφή, Ctrl+Enter εκτέλεση, F5 σάρωση / αναζήτηση / ανανέωση, Esc διακοπή
$form.add_KeyDown({
    param($s, $e)
    $handled = $true
    if ($e.Control -and -not $e.Alt) {
        $digit = -1
        if ($e.KeyCode -ge [Windows.Forms.Keys]::D1 -and $e.KeyCode -le [Windows.Forms.Keys]::D6) { $digit = [int]$e.KeyCode - [int][Windows.Forms.Keys]::D1 }
        elseif ($e.KeyCode -ge [Windows.Forms.Keys]::NumPad1 -and $e.KeyCode -le [Windows.Forms.Keys]::NumPad6) { $digit = [int]$e.KeyCode - [int][Windows.Forms.Keys]::NumPad1 }
        if ($digit -ge 0) { Show-Page $digit }
        elseif ($e.KeyCode -eq 'L') { Set-LogOpen (-not $drawer.Visible) }
        elseif ($e.KeyCode -eq 'Return') {
            switch ($script:page) { 2 { $btnRepair.PerformClick() } default { if ($script:page -le 1) { $btnClean.PerformClick() } else { $handled = $false } } }
        }
        else { $handled = $false }
    }
    elseif ($e.KeyCode -eq 'F5' -and -not $script:busy) {
        switch ($script:page) { 3 { $btnFindBig.PerformClick() } 5 { $btnDiskRefresh.PerformClick() } default { if ($script:page -le 1) { $btnScan.PerformClick() } else { $handled = $false } } }
    }
    elseif ($e.KeyCode -eq 'Escape' -and $script:busy -and -not $sync.Cancel) { $btnStop.PerformClick() }
    else { $handled = $false }
    if ($handled) { $e.Handled = $true; $e.SuppressKeyPress = $true }
})

$notify.add_BalloonTipClicked({ $notify.Visible = $false; $form.Activate() })
$notify.add_BalloonTipClosed({ $notify.Visible = $false })
$form.add_Activated({ if ($notify.Visible) { $notify.Visible = $false } })

$form.add_Shown({
    if ($Settings -and $Settings.LogHeight) { Set-DrawerHeight (P ([int]$Settings.LogHeight)) }
    Set-LogOpen ([bool]($Settings -and $Settings.LogOpen))
    Add-LogLine (L 'log.ready')
    # Υγεία δίσκων για την κάρτα της Αρχικής (διαρκεί 1-2 δευτερόλεπτα)
    Start-Worker 'disks' @()
})

$form.add_FormClosing({
    param($s, $e)
    if ($script:busy) {
        # Ποτέ κλείσιμο στη μέση βήματος (π.χ. DISM/SFC). Προσφέρεται διακοπή και αυτόματο κλείσιμο μετά.
        $e.Cancel = $true
        if ($script:closeAfter) { return }
        # Ανάγνωση χωρίς αλλαγές (δίσκοι, σάρωση, αναζήτηση): διακοπή και κλείσιμο χωρίς ερώτηση
        if (@('disks', 'scan', 'bigfiles', 'devdirs') -contains $sync.Mode) {
            $script:closeAfter = $true
            $sync.Cancel = $true
            return
        }
        $stop = Show-SoDialog -Title (L 'busy.title') -Message (L 'msg.busy') -OkText (L 'busy.stopClose') -CancelText (L 'busy.keep') -Kind 'danger'
        if ($stop -and $script:busy) {
            $script:closeAfter = $true
            if (-not $sync.Cancel) { $btnStop.PerformClick() }
            Add-LogLine (L 'log.closeAfter')
        }
        return
    }
    Save-Settings
})

Set-Language $sync.Lang
Set-Theme $script:ThemeName
Show-Page 0
[void]$form.ShowDialog()
$notify.Dispose()
if (Test-Path -LiteralPath $sync.EmptyDir) { Remove-Item -LiteralPath $sync.EmptyDir -Recurse -Force -ErrorAction SilentlyContinue }
