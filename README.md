<div align="center">

<img src="Cleaner_icon-icons.com_53211.png" alt="Ultimate System Optimizer" width="96">

# Ultimate System Optimizer

**Καθαρισμός Windows για developers, με γραφικό περιβάλλον: διαλέγετε με κουτάκια τι θα καθαριστεί.**

![Version](https://img.shields.io/badge/version-8.0-2ea44f)
![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D6)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)
![Languages](https://img.shields.io/badge/UI-Ελληνικά%20%7C%20English-555)
![License](https://img.shields.io/badge/license-MIT-blue)

**Ελληνικά** · [English](#english)

<img src="docs/screenshot.png" alt="Η κεντρική οθόνη του Ultimate System Optimizer με τις εργασίες καθαρισμού" width="820">

</div>

---

## Γιατί

Τα εργαλεία ανάπτυξης γεμίζουν τον δίσκο χωρίς να το καταλάβετε. Caches του Gradle, φάκελοι build σε Flutter και Android projects, `node_modules` που ξεχάσατε, δίσκοι WSL που μεγαλώνουν και δεν μικραίνουν ποτέ. Το **Ultimate System Optimizer** τα συγκεντρώνει σε ένα παράθυρο, μαζί με τον κλασικό καθαρισμό των Windows. Για κάθε επιλογή εξηγεί τι ακριβώς διαγράφεται και τι μένει ανέγγιχτο.

## Χαρακτηριστικά

- **34 εργασίες καθαρισμού σε 5 ομάδες**, με αναλυτική περιγραφή για καθεμία.
- **Σελίδα Επισκευή**: DISM RestoreHealth, `sfc /scannow`, `chkdsk /scan`, `defrag /O` (TRIM σε SSD, ανασυγκρότηση σε HDD) και επαναφορά δικτύου, με τα αποτελέσματα στο αρχείο καταγραφής.
- **Διαγνωστικά**: υγεία των δίσκων από τα S.M.A.R.T. (φθορά SSD, θερμοκρασία, ώρες λειτουργίας, σφάλματα), αναφορά μπαταρίας και έλεγχος μνήμης RAM.
- **Ανάλυση DISM στη σάρωση**: πόσα πακέτα μπορούν να αφαιρεθούν και αν τα Windows συνιστούν καθαρισμό.
- **Σάρωση μεγέθους**: βλέπετε πόσο χώρο πιάνει κάθε επιλογή πριν διαγράψετε οτιδήποτε.
- **Δικοί σας φάκελοι**: προσθέτετε όποιον φάκελο θέλετε να αδειάζει.
- **Μεγάλα αρχεία & node_modules**: βρίσκει τα μεγαλύτερα αρχεία του δίσκου και ξεχασμένους φακέλους `node_modules`, `venv`, `__pycache__`, `.next` κ.ά. Τα αρχεία μπορούν να πάνε στον Κάδο.
- **Ιστορικό**: γράφημα και λίστα με τον χώρο που ελευθερώθηκε σε κάθε καθαρισμό.
- **Ασφαλής σειρά εκτέλεσης**: ο τερματισμός εφαρμογών τρέχει πρώτος και οι αργές εργασίες (DISM, SFC, WSL, defrag) τελευταίες. Το DISM RestoreHealth τρέχει πριν από το SFC και το defrag στο τέλος. Ο καθαρισμός σταματά οποιαδήποτε στιγμή.
- **Προειδοποιήσεις** πριν από ενέργειες που δεν αναιρούνται (Windows.old, τερματισμός εφαρμογών, DISM, WSL, browsers).
- **Δύο εμφανίσεις**: «Κλασική» (φωτεινή ή σκοτεινή) και «Τερματικό» (πράσινη οθόνη φωσφόρου με γραμμές CRT). Δίγλωσσο περιβάλλον (Ελληνικά / English).
- **Αρχική σελίδα** με ελεύθερο χώρο, εκτίμηση, τελευταίο καθαρισμό και υγεία του δίσκου, πλευρικό μενού, καταγραφή σε συρτάρι (Ctrl+L) και συντομεύσεις πληκτρολογίου.
- **Πρόοδος στη γραμμή εργασιών** και ειδοποίηση των Windows όταν τελειώσει ένας καθαρισμός ενώ δουλεύετε σε άλλο παράθυρο.
- **Αρχείο καταγραφής** με κάθε διαγραφή, για πλήρη διαφάνεια.
- Αποθηκεύει τις επιλογές σας για την επόμενη φορά.

## Τι καθαρίζει

Με ✅ σημειώνονται οι εργασίες που είναι τικαρισμένες από προεπιλογή.

<details>
<summary><b>Windows</b> (12 εργασίες)</summary>

| Εργασία | Προεπ. | Σημείωση |
|---|:---:|---|
| Εκκαθάριση Δίσκου (`cleanmgr /sagerun`) | ✅ | Temp, Windows Update Cleanup, logs, Delivery Optimization, thumbnails κ.ά. |
| Cache Windows Update | ✅ | Σταματά προσωρινά τις υπηρεσίες `wuauserv` / `BITS` |
| `%TEMP%` χρήστη | ✅ | Τα αρχεία που είναι σε χρήση παραλείπονται |
| `Windows\Temp` | ✅ | |
| Κάδος Ανακύκλωσης | ✅ | Οριστική διαγραφή |
| Crash dumps & αναφορές WER | ✅ | |
| Cache DNS | ✅ | Δεν ελευθερώνει χώρο, βοηθά σε προβλήματα σύνδεσης |
| Windows.old | | ⚠️ Μετά δεν γίνεται επιστροφή στην προηγούμενη έκδοση |
| Prefetch | | |
| DISM Component Cleanup | | Αργό (10-20 λεπτά) |
| Event logs (System, Application) | | Χάνεται το ιστορικό σφαλμάτων |
| Απενεργοποίηση αδρανοποίησης (`powercfg /hibernate off`) | | Διαγράφει το `hiberfil.sys` (40-75% της RAM). Χάνεται η γρήγορη εκκίνηση |

</details>

<details>
<summary><b>Επισκευή & Συντήρηση</b> (5 εργασίες, στη σελίδα «Επισκευή»)</summary>

| Εργασία | Προεπ. | Σημείωση |
|---|:---:|---|
| Επισκευή εικόνας Windows (`DISM /Online /Cleanup-Image /RestoreHealth`) | | 10-30 λεπτά, χρειάζεται Internet |
| Έλεγχος αρχείων συστήματος (`sfc /scannow`) | | 10-20 λεπτά, τρέχει μετά το DISM |
| Έλεγχος δίσκου (`chkdsk C: /scan`) | | Online, χωρίς επανεκκίνηση |
| Βελτιστοποίηση δίσκου (`defrag C: /O`) | | TRIM σε SSD, ανασυγκρότηση σε HDD |
| Επαναφορά δικτύου (`netsh winsock reset`, `netsh int ip reset`) | | Θέλει επανεκκίνηση. Τρέχει τελευταίο |

Οι εργασίες αυτές δεν ελευθερώνουν χώρο και δεν διακόπτονται στη μέση.

</details>

<details>
<summary><b>IDE</b> (6 εργασίες)</summary>

| Εργασία | Προεπ. |
|---|:---:|
| Cursor: caches | ✅ |
| VS Code: caches | ✅ |
| Antigravity & Hermes: caches | ✅ |
| JetBrains IDEs: caches | ✅ |
| Παλιές εκδόσεις Android Studio (κρατά μόνο τη νεότερη) | ✅ |
| Dart Analysis Server (`.dartServer`) | ✅ |

</details>

<details>
<summary><b>Ανάπτυξη</b> (10 εργασίες)</summary>

| Εργασία | Προεπ. | Σημείωση |
|---|:---:|---|
| Flutter / Android projects: φάκελοι build | ✅ | Ο πηγαίος κώδικας δεν αγγίζεται |
| Gradle: caches, daemons, wrappers | ✅ | Το επόμενο build ξανακατεβάζει dependencies |
| npm / pnpm cache | ✅ | |
| Yarn cache | ✅ | |
| pip cache | ✅ | |
| Arduino15 staging | ✅ | |
| Android models (`.android\models`) | ✅ | |
| NuGet packages & cache | | |
| Flutter / Dart pub-cache | | Μετά χρειάζεται `flutter pub get` |
| Συμπίεση δίσκων WSL / Docker | | Δεν διαγράφει δεδομένα, αργό |

</details>

<details>
<summary><b>Browsers</b> (2 εργασίες)</summary>

| Εργασία | Προεπ. | Σημείωση |
|---|:---:|---|
| Google Chrome: cache | | Κωδικοί, ιστορικό, σελιδοδείκτες και cookies **δεν** αγγίζονται |
| Microsoft Edge: cache | | Όπως παραπάνω |

</details>

<details>
<summary><b>Εφαρμογές</b> (4 εργασίες)</summary>

| Εργασία | Προεπ. | Σημείωση |
|---|:---:|---|
| Discord: cache (και PTB / Canary) | ✅ | Οι συνομιλίες δεν αγγίζονται |
| Spotify: cache | ✅ | Τα offline τραγούδια δεν αγγίζονται |
| Microsoft Teams: cache | ✅ | |
| Τερματισμός εφαρμογών | | ⚠️ Κλείνουν χωρίς αποθήκευση. Η λίστα ορίζεται στις Ρυθμίσεις |

</details>

## Απαιτήσεις

- Windows 10 ή 11
- Windows PowerShell 5.1 (υπάρχει ήδη στα Windows)
- Δικαιώματα Διαχειριστή (η εφαρμογή τα ζητά μόνη της μέσω UAC)

## Εγκατάσταση και εκκίνηση

**Επιλογή Α: εγκατάσταση (προτείνεται)**
1. Κατεβάστε το `SystemOptimizer-Setup-8.0.exe` από τα [Releases](https://github.com/kwstas147/SystemOptimizer/releases).
2. Τρέξτε το και ακολουθήστε τον οδηγό (ελληνικά ή αγγλικά).

Η εφαρμογή εγκαθίσταται στο `C:\Program Files\Ultimate System Optimizer`, με συντόμευση στο μενού Έναρξη (και προαιρετικά στην επιφάνεια εργασίας). Εμφανίζεται στις **Ρυθμίσεις → Εφαρμογές → Εγκατεστημένες εφαρμογές**, απ' όπου γίνεται και η απεγκατάσταση. Κατά την απεγκατάσταση σας ρωτά αν θέλετε να διαγραφούν και οι ρυθμίσεις και το ιστορικό σας.

**Επιλογή Β: portable εκτελέσιμο**
1. Κατεβάστε το `SystemOptimizer.exe` σε όποιον φάκελο θέλετε.
2. Διπλό κλικ και «Ναι» στο UAC. Το `.exe` περιέχει το script και δεν χρειάζεται άλλα αρχεία ή εγκατάσταση.

**Επιλογή Γ: από τον κώδικα**
1. Κλωνοποιήστε το repo ή κατεβάστε τα `SystemOptimizer.ps1` και `Start-Optimizer.bat` στον ίδιο φάκελο.
2. Διπλό κλικ στο `Start-Optimizer.bat` και «Ναι» στο UAC.

```powershell
git clone https://github.com/kwstas147/SystemOptimizer.git
cd SystemOptimizer
.\Start-Optimizer.bat
```

> Το `SystemOptimizer.ps1` είναι αποθηκευμένο ως **UTF-8 με BOM**. Κρατήστε την κωδικοποίηση αν το επεξεργαστείτε, αλλιώς τα ελληνικά θα εμφανίζονται χαλασμένα στο PowerShell 5.1.

## Χρήση

1. **Αρχική**: ελεύθερος χώρος, εκτίμηση του χώρου που μπορεί να ελευθερωθεί, τελευταίος καθαρισμός, υγεία δίσκου και γρήγορες ενέργειες.
2. **Καθαρισμός**: ενεργοποιήστε τους διακόπτες όσων θέλετε. Το βελάκι κάθε γραμμής δείχνει τι διαγράφεται και ποιοι φάκελοι υπάρχουν. Πατήστε «Σάρωση μεγέθους» για να δείτε τα μεγέθη και μετά ξεκινήστε τον καθαρισμό.
3. **Επισκευή**: έλεγχοι και επισκευές των Windows (SFC, DISM κ.ά.). Εκτελούνται χωριστά από τον καθαρισμό.
4. **Μεγάλα αρχεία & node_modules**: επιλέξτε φάκελο και ελάχιστο μέγεθος, κάντε αναζήτηση, τικάρετε και διαγράψτε.
5. **Ιστορικό**: δείτε πόσο χώρο έχετε κερδίσει συνολικά.
6. **Διαγνωστικά**: υγεία και φθορά των δίσκων, αναφορά μπαταρίας και έλεγχος μνήμης.
7. **Ρυθμίσεις** (κουμπί στη σελίδα Καθαρισμός): ορίστε τον φάκελο των projects και τη λίστα εφαρμογών προς τερματισμό.
8. **Εμφάνιση, γλώσσα, Σχετικά**: κάτω αριστερά στο πλευρικό μενού.
9. **Συντομεύσεις**: Ctrl+1…6 σελίδες, Ctrl+Enter εκτέλεση, F5 σάρωση / αναζήτηση / ανανέωση, Ctrl+L καταγραφή, Esc διακοπή.

## Αρχεία που δημιουργούνται

| Αρχείο | Περιεχόμενο |
|---|---|
| `optimizer_log.txt` | Αναλυτικό log κάθε καθαρισμού |
| `SystemOptimizer.settings.json` | Επιλογές, γλώσσα, εμφάνιση, θέση παραθύρου, ρυθμίσεις |
| `SystemOptimizer.history.json` | Ιστορικό καθαρισμών |

- **Εγκατεστημένη εφαρμογή:** στο `%LOCALAPPDATA%\SystemOptimizer`. Ο φάκελος της εφαρμογής στο Program Files δεν περιέχει ποτέ δεδομένα χρήστη.
- **Portable `.exe` ή script:** δίπλα στο `.exe` ή στο script. Αν ο φάκελος δεν επιτρέπει εγγραφή, το log πηγαίνει στο `%TEMP%` και τα JSON στο `%LOCALAPPDATA%`.

Και τα τρία αρχεία περιέχουν διαδρομές του υπολογιστή σας και εξαιρούνται από το git μέσω του `.gitignore`.

## Ασφάλεια

- Ο πηγαίος κώδικας των projects, οι κωδικοί και τα cookies των browsers, οι συνομιλίες και τα offline δεδομένα των εφαρμογών **δεν αγγίζονται ποτέ**.
- Οι περισσότερες διαγραφές είναι **οριστικές**. Μόνο τα αρχεία της σελίδας «Μεγάλα αρχεία» μπορούν να πάνε στον Κάδο.
- Κλείστε τα IDE, τους browsers και τις εφαρμογές πριν από τον καθαρισμό, για να μη μείνουν κλειδωμένα αρχεία.
- Ο κώδικας είναι ένα ενιαίο, αναγνώσιμο script PowerShell. Μπορείτε να ελέγξετε τι κάνει πριν το εκτελέσετε.

## Δημιουργία του .exe

Το `SystemOptimizer.exe` είναι ένας μικρός launcher σε C# ([src/Launcher.cs](src/Launcher.cs)) που περιέχει το `SystemOptimizer.ps1`. Ζητά δικαιώματα Διαχειριστή και εκτελεί το script με το Windows PowerShell, ακριβώς όπως το `Start-Optimizer.bat`.

Μετά από κάθε αλλαγή στο `.ps1`, διπλό κλικ στο **`build-exe.bat`**. Χρησιμοποιεί τον `csc.exe` του .NET Framework 4, που υπάρχει ήδη στα Windows, οπότε δεν χρειάζεται Visual Studio. Ο φάκελος πρέπει να περιέχει τα:

```text
SystemOptimizer.ps1
SystemOptimizer.ico
build-exe.bat
src\Launcher.cs
```

## Δημιουργία του installer

Διπλό κλικ στο **`build-installer.bat`**. Φτιάχνει πρώτα το `SystemOptimizer.exe` και μετά το `dist\SystemOptimizer-Setup-<έκδοση>.exe`, από το [installer/SystemOptimizer.iss](installer/SystemOptimizer.iss). Χρειάζεται το δωρεάν [Inno Setup 6](https://jrsoftware.org/isinfo.php):

```powershell
winget install JRSoftware.InnoSetup
```

Σε νέα έκδοση, αλλάξτε τον αριθμό σε τρία σημεία: `$AppVersion` στο `SystemOptimizer.ps1`, `AssemblyVersion` / `AssemblyFileVersion` στο `src\Launcher.cs` και `AppVersion` στο `installer\SystemOptimizer.iss`. Το `AppId` του installer δεν αλλάζει ποτέ, ώστε κάθε νέα έκδοση να αναβαθμίζει την παλιά.

## Αποποίηση ευθύνης

Το εργαλείο διαγράφει αρχεία με δικαιώματα Διαχειριστή. Παρέχεται «ως έχει», χωρίς καμία εγγύηση, και η χρήση του γίνεται με δική σας ευθύνη. Ο δημιουργός δεν ευθύνεται για απώλεια δεδομένων ή άλλη ζημιά. Πριν από τον πρώτο καθαρισμό, διαβάστε την περιγραφή κάθε επιλογής και κρατήστε αντίγραφα ασφαλείας των σημαντικών αρχείων σας.

Το project δεν σχετίζεται με τη Microsoft, τη Google, τη JetBrains ή άλλη εταιρεία των οποίων τα προϊόντα αναφέρονται. Τα ονόματα προϊόντων ανήκουν στους κατόχους τους και χρησιμοποιούνται μόνο για να δηλωθεί ποιο λογισμικό καθαρίζεται.

## Άδεια

Ο κώδικας διατίθεται με την άδεια [MIT](LICENSE).

Εικονίδιο: «[Cleaner brom](https://icon-icons.com/icon/cleaner-brom/53211)» από τα **Funline Icons**, με άδεια [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Δεν καλύπτεται από την άδεια MIT. Δείτε το [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

---

<a id="english"></a>

## English

**A Windows clean-up tool for developers, with a GUI: tick what you want cleaned.**

### Why

Development tools quietly fill your disk: Gradle caches, build folders in Flutter and Android projects, forgotten `node_modules`, WSL disks that grow and never shrink. **Ultimate System Optimizer** gathers all of them in one window, next to the classic Windows clean-up. Every option explains exactly what gets deleted and what is left untouched.

### Features

- **34 clean-up tasks in 5 groups** (Windows, IDEs, Development, Browsers, Apps), each with a detailed description.
- **Repair page**: DISM RestoreHealth, `sfc /scannow`, `chkdsk /scan`, `defrag /O` (TRIM on SSDs, defragmentation on HDDs) and network reset, with the results in the log.
- **Diagnostics**: drive health from S.M.A.R.T. (SSD wear, temperature, power-on hours, errors), battery report and RAM test.
- **DISM analysis in the scan**: how many packages can be removed and whether Windows recommends a clean-up.
- **Size scan**: see how much space each option takes before deleting anything.
- **Custom folders**: add any folder you want emptied.
- **Large files & node_modules**: finds the largest files on a drive and forgotten `node_modules`, `venv`, `__pycache__`, `.next` folders and more. Files can optionally go to the Recycle Bin.
- **History**: chart and list of the space freed by each clean-up.
- **Safe execution order**: closing apps runs first and slow tasks (DISM, SFC, WSL, defrag) run last. DISM RestoreHealth runs before SFC and defrag runs at the very end. You can stop at any time.
- **Warnings** before actions that cannot be undone (Windows.old, closing apps, DISM, WSL, browsers).
- **Two looks**: "Classic" (light or dark) and "Terminal" (green phosphor screen with CRT scanlines). Bilingual UI (Ελληνικά / English).
- **Home page** with free space, estimate, last clean-up and drive health, a sidebar, a log drawer (Ctrl+L) and keyboard shortcuts.
- **Taskbar progress** and a Windows notification when a clean-up finishes while you work in another window.
- **Detailed log** of every deletion, and your choices are remembered.

### Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (built into Windows)
- Administrator rights (requested automatically through UAC)

### Getting started

**Option A: installer (recommended).** Download `SystemOptimizer-Setup-8.0.exe` from [Releases](https://github.com/kwstas147/SystemOptimizer/releases) and run it. The app is installed in `C:\Program Files\Ultimate System Optimizer` with a Start menu shortcut (and an optional desktop shortcut). It appears in **Settings → Apps → Installed apps**, where you can uninstall it. The uninstaller asks whether to delete your settings and history as well.

**Option B: portable executable.** Download `SystemOptimizer.exe` to any folder, double-click it and accept the UAC prompt. The `.exe` contains the script and needs no other files or installation.

**Option C: from source.** Put `SystemOptimizer.ps1` and `Start-Optimizer.bat` in the same folder, double-click `Start-Optimizer.bat` and accept the UAC prompt.

```powershell
git clone https://github.com/kwstas147/SystemOptimizer.git
cd SystemOptimizer
.\Start-Optimizer.bat
```

> `SystemOptimizer.ps1` is saved as **UTF-8 with BOM**. Keep that encoding when editing it, or the Greek text will break in PowerShell 5.1.

### Usage

1. **Home**: free space, an estimate of what can be freed, last clean-up, drive health and quick actions.
2. **Clean-up**: switch on the tasks you want. The arrow on each row shows what gets deleted and which folders exist. Press "Scan sizes" to see the sizes, then start the clean-up.
3. **Repair**: Windows checks and repairs (SFC, DISM and more), run separately from the clean-up.
4. **Large files & node_modules**: pick a folder and a minimum size, search, tick and delete.
5. **History**: see how much space you have freed in total.
6. **Diagnostics**: drive health and wear, battery report and memory test.
7. **Settings** (button on the Clean-up page): set the projects folder and the list of apps to close.
8. **Look, language, About**: bottom left of the sidebar.
9. **Shortcuts**: Ctrl+1…6 pages, Ctrl+Enter run, F5 scan / search / refresh, Ctrl+L log, Esc stop.

### Building the .exe

`SystemOptimizer.exe` is a small C# launcher ([src/Launcher.cs](src/Launcher.cs)) with `SystemOptimizer.ps1` embedded. It requests Administrator rights and runs the script with Windows PowerShell, exactly like `Start-Optimizer.bat`. After every change to the `.ps1`, double-click **`build-exe.bat`**. It uses `csc.exe` from .NET Framework 4, which ships with Windows, so no Visual Studio is needed.

### Building the installer

Double-click **`build-installer.bat`**. It builds `SystemOptimizer.exe` first and then `dist\SystemOptimizer-Setup-<version>.exe` from [installer/SystemOptimizer.iss](installer/SystemOptimizer.iss). It needs the free [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`). For a new version, change the number in `SystemOptimizer.ps1` (`$AppVersion`), `src\Launcher.cs` and `installer\SystemOptimizer.iss`. Never change the installer's `AppId`, so that each new version upgrades the previous one.

### Generated files

`optimizer_log.txt`, `SystemOptimizer.settings.json` and `SystemOptimizer.history.json` are written to `%LOCALAPPDATA%\SystemOptimizer` when the app is installed, so the Program Files folder never holds user data. The portable `.exe` and the script write them next to themselves. If that folder is not writable, the log goes to `%TEMP%` and the JSON files go to `%LOCALAPPDATA%`. They contain paths from your machine and are excluded from git through `.gitignore`.

### Safety

- Project source code, browser passwords and cookies, chats and offline app data are **never touched**.
- Most deletions are **permanent**. Only files on the "Large files" page can go to the Recycle Bin.
- Close IDEs, browsers and apps before cleaning so no files stay locked.
- The whole tool is a single, readable PowerShell script, so you can review it before running it.

### Disclaimer

This tool deletes files with Administrator rights. It is provided "as is", without warranty of any kind, and you use it at your own risk. The author is not liable for any data loss or other damage. Read each option's description before your first clean-up and keep backups of important files.

This project is not affiliated with Microsoft, Google, JetBrains or any other company whose products are mentioned. Product names belong to their owners and are used only to identify the software being cleaned.

### License

The source code is released under the [MIT License](LICENSE).

Icon: "[Cleaner brom](https://icon-icons.com/icon/cleaner-brom/53211)" by **Funline Icons**, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). It is not covered by the MIT License. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
