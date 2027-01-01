[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# FINAL FANTASY IX — Jump Rope

A Python automation tool for the **Hail to the King** trophy in FINAL FANTASY IX. It calculates when to jump in Vivi's jump-rope minigame using rules extracted from the Steam edition and sends commands through the official PS Remote Play app on Android.

The project does not modify the game, read PS5/PS4 memory, install a mod on the console, or analyze video during a run.

## Contents

- [Getting started](#getting-started)
- [Usage](#usage)
- [Why Android Remote Play?](#why-android-remote-play)
- [Data mining and source scripts](#data-mining-and-source-scripts)
- [The deterministic model](#the-deterministic-model)
  - [Absolute scheduling and CSV reference](#absolute-scheduling)
- [Comparison with Septomor and QueueTip](#comparison-with-septomor-and-queuetip)
  - [Historical development and experiments](#historical-development-and-experiments)
  - [Latency reports and mathematical comparison](#latency-reports-and-mathematical-comparison)
- [Adapting the algorithm to another input method](#adapting-the-algorithm-to-another-input-method)
- [Limitations and troubleshooting](#limitations-and-troubleshooting)
- [Acknowledgments and references](#acknowledgments-and-references)

## Getting started

### Requirements

- A PS5 or PS4 with FINAL FANTASY IX installed and Remote Play enabled. This project's tests were performed on PS5.
- A Windows PC with Python 3.11 or newer.
- An Android phone or tablet with the official [PS Remote Play app](https://www.playstation.com/en-us/support/games/playstation-remote-play-on-mobile-devices/).
- A USB data cable between the Android device and the PC, and a stable network connection between the Android device and the console. A wired network connection for the console is recommended.
- [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools), which provide `adb`.

Open PowerShell in the repository directory:

```powershell
python --version
```

The script uses only the Python standard library; no packages need to be installed with pip. The **ADB executable must be installed separately**.

### Set up Android and ADB

#### 1. Install ADB on Windows

ADB is included in **SDK Platform-Tools**; you do not need to install Android Studio.

**Recommended: automated installation**

Open PowerShell in the repository folder and run [install-adb.ps1](install-adb.ps1):

```powershell
.\install-adb.ps1
```

The installer supports **Windows PowerShell 5.1 and PowerShell 7**, without administrator privileges. If ADB already works on PATH, it exits without making changes. Otherwise, it reuses a working installation in `%LOCALAPPDATA%\Android\platform-tools` or downloads the latest package directly from Google. Before downloading, it displays a link to the [Google license terms](https://developer.android.com/studio/terms) and asks you to accept them by entering `y`.

It installs the complete package, adds its directory to your user PATH while preserving other entries and avoiding duplicates, and updates the current PowerShell session. It also validates `adb version` and removes temporary files. **It does not enable USB debugging or install phone manufacturer drivers**; continue with the Android setup below. If Windows blocks script execution, use the manual alternative.

<details>
<summary>Alternative: manual installation</summary>

1. Open the [official Platform-Tools download page](https://developer.android.com/tools/releases/platform-tools), select **Download SDK Platform-Tools for Windows**, and follow the download instructions.
2. Right-click the downloaded ZIP file and select **Extract All**. In File Explorer, enter `%LOCALAPPDATA%` in the address bar, create an `Android` folder if needed, and move the entire extracted `platform-tools` folder into it. Confirm that `adb.exe` is at `%LOCALAPPDATA%\Android\platform-tools\adb.exe`. Keep all the files together.
3. In the Windows Start menu, search for **Edit environment variables for your account**. Under your user variables, select **Path → Edit → New** and add `%LOCALAPPDATA%\Android\platform-tools` if it is not already listed. Add the directory, not `adb.exe`, and keep the existing entries. If you chose another installation directory, add that directory instead.
4. Confirm the dialogs, then close and reopen PowerShell.

PATH is the list of directories Windows searches when you enter a command. This configuration lets you use `adb` directly in the commands below.

</details>

After either method, check:

```powershell
adb version
```

The output should include `Android Debug Bridge version` and version information. This confirms that ADB runs on the PC; the phone does not need to be connected yet.

#### 2. Enable USB debugging on Android

1. Open **Settings → About phone** and find **Build number**, sometimes under **Software information**.
2. Tap **Build number seven times** and enter the phone's unlock code if requested.
3. Return to Settings, find **Developer options**, and enable **USB debugging**.

Menu names and locations vary by manufacturer. See the [official Developer options guide](https://developer.android.com/studio/debug/dev-options) if you cannot find them.

#### 3. Connect and authorize the phone

1. Connect the unlocked phone to the PC using a **USB data cable**. For this initial setup, leave only the intended Android device connected and close any Android emulators.
2. In PowerShell, run:

   ```powershell
   adb devices
   ```

3. On the phone, accept the **Allow USB debugging?** prompt for your PC. On your own trusted computer, you can also select **Always allow from this computer**. Then run the same command again. The [ADB documentation](https://developer.android.com/tools/adb) explains this authorization and the device states.
4. Confirm that the phone's serial number is followed by **`device`**:

   ```text
   List of devices attached
   YOUR_DEVICE_SERIAL    device
   ```

`YOUR_DEVICE_SERIAL` is a placeholder: the actual output shows your device's identifier. Once it appears as `device`, install or open the official PS Remote Play app on Android, sign in, connect to the console, and check that its on-screen controls work.

#### If ADB does not detect or authorize the phone

| What you see | What to check |
| --- | --- |
| PowerShell cannot find `adb` | Run `install-adb.ps1` or check that the directory containing `adb.exe` is in your user PATH. After changing PATH manually, reopen PowerShell. |
| Only `List of devices attached`, with no device below it | Unlock the phone, confirm USB debugging is enabled, and try another data cable or USB port. If necessary, install the [manufacturer's USB driver](https://developer.android.com/studio/run/oem-usb). |
| `unauthorized` | Accept the debugging prompt on the phone. If it does not appear, reconnect the USB cable with the screen unlocked. |
| `offline` | Reconnect the phone and restart the ADB server using the commands below. |
| More than one device or emulator | Disconnect the extra devices and close emulators before continuing. |

If the connection remains `offline` or ADB stops responding, stop any running jump-rope attempt and restart the server:

```powershell
adb kill-server
adb start-server
adb devices
```

Wait until the phone appears as **`device`** before testing the jump-rope script.

ADB uses the USB cable to connect the PC to the phone. The Remote Play session between the phone and the console uses the network. No rooted phone, emulated DualSense, or third-party Remote Play client is needed.

<p align="center">
  <a href="Images/architecture.svg">
    <img src="Images/architecture.svg" alt="Command path from Python through ADB, Android and PS Remote Play to the PS5" width="100%">
  </a>
  <br>
  <em>Input architecture. USB connects the PC to Android; the network connects Remote Play to the console. Video is viewed manually and does not feed the scheduler. An ADB return confirms local completion, not acceptance by the game.</em>
</p>

### Find the virtual Cross button coordinates

The script touches the virtual Cross (X) button on the Android screen. Coordinates depend on the Android device, orientation, screen resolution and control layout.

A convenient way to find them is to temporarily enable **Pointer location** in Android Developer options. Touch the center of the virtual Cross button and record the screen-space X and Y values. Disable the pointer overlay afterward and keep the same orientation and control layout while running the script.

The default coordinates, `811, 1664`, are from the original test phone. They are not universal. Check them on your device before starting.

Validate that one press works while you are at a safe screen in the game, such as the jump-rope starting position:

```powershell
adb shell input swipe 811 1664 811 1664 133
```

Replace both coordinate pairs with your own values. This is a stationary touch held for **133 ms**, not a sliding gesture. The PS Remote Play app converts it into a controller button press. If this does not trigger the expected action, solve the coordinate or input issue before testing the algorithm. After this test, restore the minigame to its starting position with the counter at zero before running the script.

## Usage

1. Bring Vivi to the jump-rope girls in Alexandria.
2. Accept the challenge and advance the dialogue manually until the counter says **0** and the exclamation bubble above Vivi indicates that the game is ready for its first jump.
3. Leave the official PS Remote Play app in the foreground on the phone, with its virtual Cross button visible.
4. In PowerShell, open the repository directory (the folder containing `rope_jumper.py`) and run the script with your button coordinates:

   ```powershell
   python rope_jumper.py --x 811 --y 1664
   ```

5. Press Enter in the terminal to start a five-second countdown. Do not press Cross yourself or interact with the phone during the attempt.
6. Watch the game. If Vivi trips, a dialogue opens, or you reach the desired score, request a stop using **F9**, **Q**, **Esc** (focused Windows terminal), or **Ctrl+C**. F9/Q/Esc are polled between ADB sends; a send already in progress may finish before the stop is processed. Wait for the `END` message before resetting the minigame. The script does not automatically detect the trophy or the end of a round.
7. Reset the minigame manually using the phone. Return to the zero-counter starting position and press Enter in the script's prompt to try again, or Q to exit.

The ADB server stays active between attempts. When you exit the program (Q or Ctrl+C at the prompt), the script runs `adb kill-server` and displays a warning if it fails. On the next launch, the initial `adb devices` command starts the server automatically.

A normal 1,000-jump sequence takes about **6 minutes and 55 seconds** from the first command, called **X0**.

### Command-line options

| Option | Default | Purpose |
| --- | --- | --- |
| `--x` | `811` | X coordinate of the virtual Cross button |
| `--y` | `1664` | Y coordinate of the virtual Cross button |
| `--delay` | `5` | Countdown before the first command, in seconds |
| `--adb` | `adb` | ADB executable name or full path |
| `--serial` | Automatically selects the sole authorized device | Select a particular Android device |

For example:

```powershell
python rope_jumper.py --x 811 --y 1664 --delay 10
python rope_jumper.py --serial YOUR_DEVICE_SERIAL --x 811 --y 1664
python rope_jumper.py --help
```

## Why Android Remote Play?

### Official PS Remote Play on PC

The project began by trying Septomor's and QueueTip's AutoHotkey scripts on Windows. They did not work reliably in my setup: the official PC Remote Play application crashed while being used with AutoHotkey. In later tests, Python-generated keyboard events also failed to trigger Cross in the application, even though physical keyboard input worked.

The same keyboard events were recognized by other Windows applications, such as Notepad. This indicated that the commands were being generated but were not accepted by Remote Play. An anti-automation mechanism is a plausible explanation, but the exact cause was not confirmed.

### Chiaki and direct Python integration

I then tried [Chiaki-ng](https://github.com/chiaki-ng/chiaki-ng), initially through the desktop application and subsequently through the native Python bindings provided by [chiaki-lib](https://github.com/Rothen/chiaki-lib).

I developed several experimental versions with screen capture through MSS and DXcam, exclamation-bubble and shadow detection, adaptive interval searches, and individual-jump optimization.

Some runs reached well over 100 jumps, yet apparently identical configurations could fail within the first few jumps. This persisted with a wired PC-to-PS5 connection and the more precise timing model.

After understanding the minigame's logic by extracting and analyzing its scripts (*data mining*), I developed a mathematical model that calculates each authorization window and targets its center. With the correct starting state, a validated clock and consistent command delivery, I expected to reach 1,000 jumps on the first attempt: the sequence is deterministic from the first accepted command, with no need to search for new timing values on every run.

I had also tested the latency of my wired connections. The measurements were very consistent, with variations much smaller than the available margin in the authorization windows. Since a constant delay cancels in timing relative to the first command, the observed network stability did not seem to explain the failures that continued to occur with Chiaki.

This combination led me to suspect that the command delivery path through Chiaki did not provide the reliability needed in my setup. I shifted the investigation toward command delivery to the console rather than continuing to change the model's parameters. The network tests did not measure the entire path through to the game recognizing the button, so this is an inference from the results, not the identification of a specific defect in Chiaki. A single late or unrecognized command is enough to end the challenge.

For illustration, if Chiaki delivers each command to the PS5 at the correct time with a probability of 99%, the chance of reaching 1,000 jumps is only about 0.0043%, assuming failures are independent between commands.

### The successful experiment

The official Android PS Remote Play app accepted stationary touches sent through ADB. This removed the problematic PC keyboard injection and the third-party Remote Play transport from the experiment.

| Input method | Observed result |
| --- | --- |
| Chiaki-based attempts | Highly variable; occasionally over 100 jumps |
| Official Android Remote Play | More than 3,000 consecutive jumps, directly observed by the author; run stopped manually |

I directly observed the in-game counter exceed 3,000 consecutive jumps and stopped the run manually, without a failure. The program does not read or automatically record the game's score. This result was considered sufficient to validate the model in the tested setup.

## Data mining and source scripts

### Finding the actual game logic

After many unsuccessful test versions, I decided to investigate the minigame's logic directly. I used **[Hades Workshop](https://github.com/Tirlititi/Hades-Workshop)**, created by **Tirlititi**, to extract the field event scripts from the Steam edition of FINAL FANTASY IX. This let me study the game's rules instead of continuing to estimate intervals from videos.

In Hades Workshop, open the Steam game, select **Environment → Fields**, inspect Alexandria/Square (field ID 103), and use the field-script export feature. The exported text files contain a header identifying the actual field ID.

The relevant scripts in the exported archive were:

| Exported file | Field ID / location | Functions of interest |
| --- | --- | --- |
| `scripts_25.txt` | 103 — Alexandria/Square | `Alexandrian_GirlB_SpeakBTN`, `Jump_Rope_Init`, `Jump_Rope_Loop`, `Vivi_12` |
| `scripts_662.txt` | 2456 — Alexandria/Steeple | `Alexandrian_GirlB_SpeakBTN`, `Jump_Rope_Init`, `Jump_Rope_Loop`, `Vivi_15`, `Eiko_15` |

The Square script is the primary source for the opening minigame. The Steeple script provides a useful cross-check of the same underlying rules at the later location. The exported filenames may differ with the tool or export configuration; identify the fields by their ID and the functions by their names.

The relevant global variables in those exports are:

| Meaning | Alexandria/Square | Alexandria/Steeple |
| --- | --- | --- |
| Current rope phase | `VAR_GlobInt16_37` | `VAR_GlobInt16_53` |
| Previous rope phase | `VAR_GlobInt16_39` | `VAR_GlobInt16_55` |
| Minigame state | `VAR_GlobUInt8_41` | `VAR_GlobUInt8_57` |
| Jump authorization flag | `VAR_GlobUInt8_42` | `VAR_GlobUInt8_58` |
| Jump counter | `VAR_GlobInt24_43` | `VAR_GlobInt24_59` |
| Phase increment | `VAR_GlobUInt8_46` | `VAR_GlobUInt8_62` |
| Jump animation duration parameter | `VAR_GlobUInt8_47` | `VAR_GlobUInt8_63` |
| Alternating speed flag | `VAR_GlobUInt8_48` | `VAR_GlobUInt8_64` |

`Assembly-CSharp.dll` was also obtained from the Steam installation during the investigation of input handling and engine timing. The final schedule, however, comes from the field-script logic plus experimental clock validation.

The repository publishes only the independently written automation and a description of the findings. It does not include the game scripts, DLL, game assets, or the extracted game itself. You do not need to own the Steam edition to run the PS5 automation.

## The deterministic model

### Rope phase and authorization

The key discovery was that the minigame is a discrete state machine, not a timer that must be estimated from the height of the rope or the appearance of the exclamation bubble.

The field scripts maintain a phase counter that represents the rope's position in its cycle. It advances by an integer amount at each logical update, called a **tick**, and resets to zero when it reaches or exceeds 160. The score increases when the phase crosses 88, provided the jump has been authorized. That crossing consumes the authorization.

During the minigame, a confirm-button event can authorize the next jump while the phase is below 80. Because the script checks the existing authorization, an extra press at the wrong moment can cancel it. The exclamation bubble and character animation are useful indicators, but they do not directly reveal the game's internal state.

In particular:

- The player must initiate the sequence with one confirm press, called **X0**.
- Once the first jump is counted, simulate every subsequent cycle and identify the ticks at which a new jump may be authorized.
- Use only one intentional button-down/up action per window; avoid repeated blind presses.
- Aim at the midpoint of the valid ticks, maximizing the margin to either edge of the window.

For a regular cycle with a fixed phase increment `Δ`, the number of ticks between resets is `ceil(160 / Δ)`. The diagram below illustrates the **initial speed: 8 phase units per tick while the current score is 0–19**. The example excludes startup at X0 and the cycle that counts the 20th jump, because that cycle changes speed before it ends. A regular cycle at this speed takes **20 ticks**. At the model's clock rate of **30000/1001 Hz**, each tick lasts **1001/30000 second**, so this cycle lasts **667.333… ms**.

<p align="center">
  <a href="Images/rope-phase-cycle.svg">
    <img src="Images/rope-phase-cycle.svg" alt="Initial-speed example for current score 0 to 19, excluding startup and speed transitions: 20 ticks with increment 8, X authorization at ticks 0 through 9, target at tick 4.5 and reset at tick 20, using the 30000/1001 Hz model clock" width="100%">
  </a>
  <br>
  <em>Regular cycle at the initial speed, excluding startup and speed transitions. Green dots mark eligible ticks with phase below 80; the blue diamond marks their center, at local tick 4.5 (150.150 ms after the reset). Phase 80 closes the window, and reaching 160 resets the phase to zero. A new accepted X sets the authorization flag; the score crossing consumes it.</em>
</p>

Here, **local tick 0 is a cycle reset, not X0**, and the attempt is assumed to be ongoing and valid. Phase values are shown after each simulated update. The phase reaches 88 at local tick 11; because `command_windows()` checks the score crossing before the next phase advance, it counts that jump at the start of tick 12. The phase counter and authorization flag are distinct variables: in Alexandria/Square, they are `VAR_GlobInt16_37` and `VAR_GlobUInt8_42`, respectively.

**When the 20th jump is counted, the increment changes to 10**, and subsequent regular cycles take **16 ticks (533.866… ms)**. The cycle containing that transition is not represented by the fixed-increment example above. Later speed ranges change the cycle length and eligible ticks again; the model's clock remains **30000/1001 Hz** throughout.

### Phase increments and changes in speed

| Current successful score | Phase increment per tick | Regular cycle length | Cycle duration at 30000/1001 Hz |
| --- | ---: | ---: | ---: |
| 0–19 | 8 | 20 ticks | 667.333… ms |
| 20–49 | 10 | 16 ticks | 533.866… ms |
| 50–99 | 12 | 14 ticks | 467.133… ms |
| 100–199 | 13 | 13 ticks | 433.766… ms |
| 200–299 | Alternating 13 and 17 | Alternating 13 and 10 ticks | 433.766… / 333.666… ms |
| 300 onward | 14 | 12 ticks | 400.4 ms |

The regular cycle lengths follow from the number of integer phase advances needed to reach the reset threshold. During the alternating section, the increment changes at the cycle boundary according to the score parity.

**Cycle lengths are not always equal to intervals between the centers of consecutive input windows.** At a speed transition the new window may move within the cycle. The alternating section, for example, has center-to-center intervals of 367.033… and 400.4 ms rather than the raw 333.666… and 433.766… ms cycle lengths.

The simulator accounts for these effects instead of using one constant interval per score range. This is why simply changing the rhythm when the displayed score reaches 20, 50, 100, 200 or 300 is not quite equivalent to simulating the game.

<p align="center">
  <a href="Images/authorization-windows.svg">
    <img src="Images/authorization-windows.svg" alt="Eligible ticks and scheduled centers around speed transitions and the alternating section" width="100%">
  </a>
  <br>
  <em>Model prediction: authorization windows and their centers. Each row has its own time origin and uses the same scale. Scores refer to the count before the next input; the arrows measure center-to-center intervals, not full rope cycles.</em>
</p>

### The 29.97 Hz clock

Each logical update corresponds to **exactly 1001/30000 second** (33.366666… ms) in the model. The calculation uses the rational frequency 30000/1001 Hz without rounding it to 29.97.

#### Where did 30000/1001 come from?

Two independent investigations led to the model: the Steam game's event engine established the nominal tick-based logic, while measurements from the PS5 video established a candidate real-time frequency.

- **Engine inspection (Steam `Assembly-CSharp.dll`):** the event interpreter's `EBin` WAIT operation with argument 1 yields to the next logical event tick, and `ETb.KeyOn` detects newly pressed button bits (current state AND NOT previous state). The Hades Workshop scripts supplied the phase rules, score transitions and authorization window. A renewed inspection of the original managed assembly established the following clock configuration directly from the IL:

  | Method / metadata token | Verified finding |
  |---|---|
  | `SceneDirector.SetTargetFrameRateForCurrentScene` / `0x060007A5` | The field-scene branch requests `Application.targetFrameRate = 30` (IL_0070–0072). |
  | `HonoBehaviorSystem..cctor` / `0x06000ACA` | Initializes `TargetFrameTime` to the single-precision value 0.03333333507180214 s, i.e. nominal 1/30 s. |
  | `FieldMap.HonoAwake` / `0x06000B34` | Sets the same nominal frame time and disables frame skipping by default (IL_00CE–00E4); the special maps 3009–3011 enable it. |
  | `HonoluluFieldMain.HonoUpdate` / `0x06000C05` | Sets `frameTime = 1 / (30 * FastForwardFactor)` in normal field gameplay; accumulates `UnityEngine.Time.deltaTime`, tests against the threshold, subtracts one frame time and performs at most one field update per invocation (IL_0001–0018, IL_004C–0090, IL_012E–0144). There is no catch-up while loop in this method. |
  | `HonoluluFieldMain.FF9FieldLocationMain` / `0x06000C06` and `FF9FieldMapMain` / `0x06000C07` | The field update reaches the event engine via `EventEngine.ServiceEvents` (IL_00E9 of FF9FieldMapMain), which executes map event scripts. |

  The nominal logical frequency defined in the Steam version's code is **30 Hz**, equivalent to one tick every **33.333333… ms**. However, because the field update function executes at most one logical tick per call, its effective frequency may be limited by the Unity engine's update cadence. The function uses an `if`, without a `while` loop to execute additional ticks and recover accumulated delay within the same call.

  If calls occur at **30000/1001 Hz** (approximately 29.97 Hz), one every **33.366667 ms**, and there are no additional catch-up calls, the minigame's logic will follow this lower frequency despite its nominal 30 Hz configuration. This is a conditional explanation based on the Steam code; the internal call cadence on PS5 was not measured directly.
- **Visual timing (PS5):** before the DLL investigation, experimental versions with optimizers already pointed to a logical tick of 1001/30000 second. The optimizer logs document a fit of **29.969964 Hz**, calculated from 237 selected balloon-appearance events. This is very close to the exact rational frequency of 30000/1001 Hz. The measurement uses received video timestamps, not a direct read of the PS5's clock.
- **End-to-end validation:** the run exceeding 3,000 jumps, which I observed directly and stopped manually, used a frequency of 30000/1001 Hz. Attempts with the fixed 30 Hz version fell short of 300 jumps.

<p align="center">
  <a href="Images/clock-accuracy.svg">
    <img src="Images/clock-accuracy.svg" alt="Comparison of the nominal 30 Hz frequency, the 30000/1001 Hz model and the reported fit of 29.969964 Hz from 237 video observations" width="100%">
  </a>
  <br>
  <em>Frequency comparison: the nominal Steam setting of 30 Hz, the model's exact rate of 30000/1001 Hz (approximately 29.970029970 Hz), and the reported experimental fit of 29.969964 Hz from 237 selected balloon-appearance events. The frequency axis starts at 29.965 Hz to show their proximity.</em>
</p>

The reported fit is approximately **0.000065970 Hz below** the model's frequency.

The fractional frequency is **a scheduling rate supported by tests** in this setup. The value 30000/1001 was not found as a literal constant in the Steam DLL; its use is supported by the measurements and the successful run.

The 30 Hz schedule runs too early relative to the successful model: about 52.8 ms by score 100, 134.4 ms by score 300, 414 ms by the command that authorizes jump 1,000, and 814 ms by the command that authorizes jump 2,000. That difference is sufficient to leave a valid input window.

<p align="center">
  <a href="Images/accumulated-error.svg">
    <img src="Images/accumulated-error.svg" alt="Predicted advance of a 30 Hz schedule relative to the 30000/1001 Hz model over 2000 jumps" width="100%">
  </a>
  <br>
  <em>Calculated clock drift, not measured delivery jitter. Both schedules share X0 and the same logical ticks. The horizontal axis identifies the jump being authorized (current score + 1): about 134 ms at jump 300, 414 ms at jump 1,000 and 814 ms at jump 2,000. This explains the indexing difference from score 300 in the text above.</em>
</p>

### Absolute scheduling

Set tick zero at X0. The model normalizes the initial rope phase to 128 with an increment of 8. Its score crossing is evaluated before advancing the rope in each simulated tick; this accounts for the order in which the crossing and authorization are observed by the field events.

For a window that includes both the first and last valid ticks:

```text
center_tick = (first_tick + last_tick) / 2
target_ns = round(center_tick * 1,000,000,000 * 1001 / 30000)
local_deadline_ns = origin_ns + target_ns
```

The calculation uses Python's `Fraction` until the final conversion to integer nanoseconds, at the exact rational frequency **30000/1001 Hz**. Here, `origin_ns` is the local clock reading immediately before launching the first ADB command, not when the PS5 actually recognizes it. It is not stored in the CSV: `target_ns` is the deterministic absolute time since X0, not an interval to add after the previous command. Changing the launch time does not change that reference value.

The file **[reference_windows.csv](reference_windows.csv)** contains **3,000 consecutive authorization windows**, generated by the project's deterministic algorithm, with `score` values from 1 through 3000. It provides a mathematical reference for validating implementations in other languages, such as **C, C++, Rust and JavaScript**, independently of the command delivery method.

X0 initiates the game and has no row in the CSV. The `score` column is the predicted score before the next command; the last row, `score = 3000`, describes the command for authorizing jump 3001.

| Column | Meaning |
| --- | --- |
| `score` | Predicted game score **before issuing the next command**. For example, `score = 1` describes the window for authorizing jump 2. |
| `first_tick` | First eligible logical tick of the authorization window, inclusive, counted from X0. |
| `last_tick` | Last eligible logical tick of the authorization window, inclusive, counted from X0. |
| `center_tick` | Exact midpoint `(first_tick + last_tick) / 2`, which can be an integer or a half tick. This is the scheduled target. |
| `target_ns` | Absolute target time **in nanoseconds since X0**, calculated from `center_tick` at the exact rational frequency **30000/1001 Hz**, with a single final rounding to an integer. |

The table below brings the scheduling examples and CSV reference together. Its first five columns reproduce the file's values exactly, retaining its decimal point and ungrouped numbers. The additional **Time since X0 (ms)** column converts `target_ns` to milliseconds, rounded to three decimal places for readability; it is not a CSV field. The examples cover the first windows, the speed transitions, the alternating section and the later constant-speed range.

| `score` | `first_tick` | `last_tick` | `center_tick` | `target_ns` | Time since X0 (ms) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 23 | 32 | 27.5 | 917583333 | 917.583 |
| 2 | 43 | 52 | 47.5 | 1584916667 | 1,584.917 |
| 19 | 383 | 392 | 387.5 | 12929583333 | 12,929.583 |
| 20 | 402 | 409 | 405.5 | 13530183333 | 13,530.183 |
| 50 | 881 | 887 | 884 | 29496133333 | 29,496.133 |
| 100 | 1580 | 1586 | 1583 | 52819433333 | 52,819.433 |
| 200 | 2880 | 2884 | 2882 | 96162733333 | 96,162.733 |
| 201 | 2890 | 2896 | 2893 | 96529766667 | 96,529.767 |
| 300 | 4029 | 4034 | 4031.5 | 134517716667 | 134,517.717 |
| 301 | 4041 | 4046 | 4043.5 | 134918116667 | 134,918.117 |
| 999 | 12417 | 12422 | 12419.5 | 414397316667 | 414,397.317 |
| 3000 | 36429 | 36434 | 36431.5 | 1215597716667 | 1,215,597.717 |

The model predicts jump 1,000 being counted at tick 12,425, approximately 414.581 seconds after X0.

The central design decision is to calculate every command's target time from the same origin. If one command is delayed by 5 ms, that delay is not added to the next command's target time.

The calculation does not accumulate rounding errors: mathematical error is at most half a nanosecond per absolute timestamp. This does not mean execution has that precision. Actual scheduling, ADB process creation, Android input injection and network delivery are **not** nanosecond-accurate.

The game logic does not depend on a visual correction every jump, and the program continues generating future windows after 1,000. The final speed remains constant in the model.

#### Golden Master Testing

In **[Golden Master Testing](https://www.codurance.com/publications/2012/11/11/testing-legacy-code-with-golden-master)**, the CSV serves as the reference output against which a new implementation's results are compared. As long as the model and its initial conditions are preserved, **the reference values will be numerically identical on every run**. An exact reproduction matches all five fields in all 3,000 rows; a port with coarser time resolution can instead use the practical tolerance below.

To validate a port, initialize it with the same state as `command_windows()` and generate the 3,000 windows without sending commands. Compare them row by row using these criteria:

- **Window structure:** the scores, `first_tick`, `last_tick` and `center_tick` must match. Decimal formatting alone, such as `884` versus `884.0`, does not change the numeric value.
- **Calculated target time:** for practical compatibility, allow an absolute difference of **at most 2 ms (2,000,000 ns) in `target_ns` for each command**. This is a per-row limit, not an average across the sequence. For exact mathematical reproduction, the difference remains zero.

Keep the rational frequency **30000/1001 Hz** and calculate every target from X0, rounding only the final time to the precision needed by the port. Exact integer/rational arithmetic and the rounding used by `ns()` reproduce the reference; coarser time units can introduce small differences. Absolute scheduling avoids carrying one command's timing error into the next, but does not eliminate drift from an incorrect frequency or accumulated rounded intervals.

Across these 3,000 windows, the smallest distance from the center to either eligible endpoint is **66.733… ms**; the corresponding endpoint-to-endpoint span is **133.466… ms**. A 2 ms difference in the calculated target uses only a small part of that margin. This is an allowance for the port's time representation, not a change to the published model or a measured allowance for command delivery.

**This CSV validates reproduction of the mathematical model**, either exactly or within the stated target-time tolerance. It does not validate the timing precision of physical execution, the reliability of command transmission to the console, or whether the game actually accepted an input. Passing the comparison is not an experimental record of 3,000 successful jumps.

## Comparison with Septomor and QueueTip

The [original FF9 Jump Rope Script](https://github.com/septomor/FF9-Jump-Rope-Script) was created by **Septomor**, and later incorporated **QueueTip's** implementation. Both can be found in [Jump.ahk](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk), in the `SeptS` and `QueueTipS` routines.

The nominal button-press times, deltas and synchronization range are calculated from `Jump.ahk` at [commit 2e4099a](https://github.com/septomor/FF9-Jump-Rope-Script/commit/2e4099a64d7c7598bebff220a62fe6a8a9d16b82), dated December 14, 2020. The code and history links are pinned to that revision to keep the calculations reproducible.

I initially tried these community solutions without success. In the Chiaki tests, the most likely cause of failure was command delivery to the console. The official PC app presented a different problem: it did not recognize software-generated input.

The combined version used in this comparison approximates the rhythm with integer-millisecond intervals, uses an adjustable initial wait, and shares a balancing routine to correct measured execution-time deviations. QueueTip uses a pixel change for initial synchronization; Septomor uses a fixed startup wait. Both also use visual failure detection to restart attempts. This version must be distinguished from the earlier implementations described below.

Septomor's and QueueTip's original posts from September and October 2017 document **extensive experimental development**. Septomor directly investigated command acceptance windows; QueueTip tested timing, press duration, visual recognition and compensation for accumulated errors. Although the origin of every individual constant cannot be reconstructed, the experimental nature of their work is documented by the authors themselves. The historical sources and results are detailed below.

RopeJumpFF9 takes a different approach: it derives intervals and authorization windows directly from the minigame's internal logic, extracted through data mining, and uses experiments to validate the effective clock and command delivery reliability.

| Feature | Septomor / QueueTip (combined implementation) | RopeJumpFF9 |
| --- | --- | --- |
| Timing calculation | Constants determined and refined experimentally | Windows derived by simulating the game's state machine |
| Regular intervals | 667, 532, 467, 433, 383, 400/401 ms | Exact logical ticks converted at 30000/1001 Hz |
| Alternating section | 383 ms average, plus a one-off correction | Explicitly modeled alternating phases and window centers |
| Speed transitions | Change the interval at specific counters | Simulate the phase change and calculate the new window |
| Error correction | Elapsed-time balancer, reset at selected transitions | Absolute deadlines relative to X0 |
| Visual synchronization | Fixed startup delay (Septomor) or initial pixel detection (QueueTip) | No automatic image-based synchronization |
| Recovery | Visual failure detection and restart | Manual stop and restart |
| Input transport | AutoHotkey / PC Remote Play pathway | ADB / official Android Remote Play pathway |

### Historical development and experiments

The [repository](https://github.com/septomor/FF9-Jump-Rope-Script), its [commit history](https://github.com/septomor/FF9-Jump-Rope-Script/commits/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/) and the developers' posts document several generations of the algorithms:

| Date | Event |
| --- | --- |
| 2017-09-24 | Development of Septomor's original implementation. |
| September 2017 | QueueTip develops an implementation with timing-error balancing and visual recognition. |
| 2017-09-30 | Septomor publishes a revision with experimental results exceeding 1,200 jumps. |
| 2017-10-03 | Septomor presents an experimental C++ executable. |
| 2017-10-04 | Septomor states his intention to use absolute frame numbers. |
| 2020-06-07 | Septomor incorporates QueueTip's timing logic into his repository. |
| 2020-10-27 | Septomor publishes an update for Remote Play changes, with a default `latency` of 710 ms. |

The June 2020 integration is recorded in [commit 36dd323](https://github.com/septomor/FF9-Jump-Rope-Script/commit/36dd3230277d7ed3a839d81081b01463a1f42751). **The combined version analyzed here is not mathematically equivalent to the original 2017 implementation.**

A [known 2017 revision](https://github.com/septomor/FF9-Jump-Rope-Script/pull/2/files) used an initial 50 ms press, an initial 850 ms wait, alternating waits of 593 and 588 ms during the early jumps, alternating waits of 460 and 440 ms in the next range, and several corrections at specific points in the sequence. These values are **programmed waits**, not necessarily complete intervals between the starts of button presses.

The [combined version analyzed here](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk) instead uses a nominal initial 100 ms press, default `latency = 710`, intervals of 667, 532, 467, 433, 383 and 400/401 ms, an elapsed-time balancer, and a timing routine shared by the Septomor and QueueTip modes. **Values of `latency` from different generations are therefore not directly interchangeable.**

#### Septomor: measuring acceptance windows

On September 28, 2017, Septomor described numerous tests to identify when the game accepted a new command and published the following estimates for jumps 2 through 19. The RopeJumpFF9 column is a mathematical comparison with regular cycles at the initial speed, excluding startup and speed transitions. [Source: developer's post](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/4/).

| Parameter | Septomor's reported estimate | RopeJumpFF9 |
| --- | ---: | ---: |
| Authorization window | 310 ± 15 ms | 300.300 ms between the eligible endpoint ticks |
| Interval without authorization | 333 ms | 10 ineligible ticks, corresponding to 333.667 ms |
| Complete cycle | 643 ± 15 ms | 667.333 ms |

Our model identifies ten consecutive eligible ticks, numbered locally from 0 to 9. The distance from the first to the last is **nine ticks**, or **300.300 ms** at 30000/1001 Hz. Septomor's estimate of 310 ± 15 ms is close to that result, but the exact convention he used to measure the temporal endpoints is unknown.

The ten eligible tick positions and ten ineligible tick positions form a 20-tick cycle. The eligible endpoint span covers only nine intervals; adding it to ten ineligible tick periods does not cover the whole cycle. Likewise, the experimental total of **643 ± 15 ms must not be equated with the model's 667.333 ms cycle**.

#### Septomor: results reported on September 30, 2017

Septomor published the results of the last four attempts made with a revision of his algorithm:

| Attempt | Reported jumps |
| ---: | ---: |
| 1 | 1,264 |
| 2 | 1,299 |
| 3 | 1,299 |
| 4 | 1,268 |

The mean is **1,282.5 jumps**. [Source: developer's results](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/8/).

#### Septomor: C++ and absolute frames

On October 3, 2017, Septomor presented **Vivi Jumps.exe**, an experimental C++ executable. His reported experiments included:

| BPM | Jumps |
| ---: | ---: |
| 68 | 352 |
| 67.69 | 476 |

On October 4, he reported consistently reaching 200 jumps and said he intended to incorporate absolute frame numbers to improve precision and remove dependence on luck. This proposal is conceptually similar to RopeJumpFF9's absolute scheduling, but **the available sources do not confirm that he completed it**. Sources: [C++ discussion](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/11/), [timing experiments](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/12/) and [absolute-frame proposal](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/13/).

#### QueueTip: timing experiments and error balancing

QueueTip's observations survive both in his replies and in reproductions of his post by other participants. Sources: [early discussion](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/4/) and [preserved development account](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/14/).

| Investigated aspect | Reported result |
| --- | --- |
| Press duration | Presses lasting 70–100 ms produced better results. |
| Faster ranges | A 70 ms press worked better in his tests. |
| AutoHotkey | Timing deviations of approximately 10–20 ms. |
| Visual detection | Frame-rate variations could delay commands. |
| Remote Play | He considered latency relatively unimportant with a stable wired connection. |
| Replaying human inputs | He tried recording his presses while following a video of 1,000 jumps, without success. |
| Timing | He adopted constant intervals within each speed range. |
| Compensation | He developed a balancer to recover timing errors from previous iterations. |
| Additional adjustments | He introduced empirical realignments to reach 1,000 jumps. |

The balancer corrects execution deviations relative to the programmed periods; it does not determine whether those periods exactly represent the game's logical clock. For example, if a planned 400 ms interval takes 410 ms, the balancer tries to compensate for the extra 10 ms in the next interval. RopeJumpFF9 instead calculates every deadline directly from X0.

QueueTip's original version included an empirical 50 ms correction at `i = 201`. In the [combined implementation](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk), that correction is commented out, while the 20 ms correction at `i = 260` remains active. The nominal comparisons below include only the active correction.

### Comparison of button-press times

The table compares the start of each button press for the combined implementation at selected milestones from the window table. It does not reconstruct the 2017 revisions. The predicted score is our model's score before the next command: row 999 corresponds to the command authorizing jump 1,000.

**Nominal times in milliseconds since X0, using `latency = 710` in Septomor and QueueTip.** In the QueueTip column, **D** is the time from X0 until the pixel change is detected; this depends on the received video and is not determined by the `latency` variable.

| Predicted score | Septomor (ms) | QueueTip (ms) | Our model (ms) | Delta Septomor − model (ms) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 810.000 | D + 490.000 | 917.583 | −107.583 |
| 2 | 1,477.000 | D + 1,157.000 | 1,584.917 | −107.917 |
| 19 | 12,816.000 | D + 12,496.000 | 12,929.583 | −113.583 |
| 20 | 13,483.000 | D + 13,163.000 | 13,530.183 | −47.183 |
| 50 | 29,443.000 | D + 29,123.000 | 29,496.133 | −53.133 |
| 100 | 52,793.000 | D + 52,473.000 | 52,819.433 | −26.433 |
| 200 | 96,093.000 | D + 95,773.000 | 96,162.733 | −69.733 |
| 201 | 96,476.000 | D + 96,156.000 | 96,529.767 | −53.767 |
| 300 | 134,413.000 | D + 134,093.000 | 134,517.717 | −104.717 |
| 999 | 414,213.000 | D + 413,893.000 | 414,397.317 | −184.317 |

Delta is Septomor minus our model: negative values indicate presses earlier than the window center; positive values indicate later presses. It is calculated before rounding the displayed times.

Septomor and QueueTip share the `timings` routine in the [compared code](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk), but have different starting references. The simulation includes interval changes, the 20 ms correction at `i = 260`, and the 401 ms sections, with ideal execution and no extra delays. Values are rounded only for display.

At the final command for 1,000 jumps, Septomor is approximately **184.317 ms early** relative to the center predicted by the model. For QueueTip, the difference is **D − 504.317 ms**; without measuring D, there is no single absolute value. These times are nominal projections of the sequence, not a claim that each attempt would reach the indicated score.

The difference varies at speed transitions because the older algorithms use interval constants rather than calculating the exact window centers in our model. This comparison excludes actual Windows timer resolution, transport latency, local execution errors and user tuning. It therefore does not represent a measured error rate for the older scripts.

In particular, the newer approach is more precise **mathematically**, not merely because it uses Python rather than AutoHotkey. An alternative language with a high-resolution monotonic clock and absolute deadlines could implement the same model. The authors' work was an important benchmark and demonstrated years ago that deterministic automation was feasible.

### `latency` reports and mathematical comparison

Community reports describe attempts to align the scripts with the game by changing `latency`. The tables separate results before and after the June 2020 integration.

#### Reports before the June 2020 integration

| Date | `latency` | Reported outcome |
| --- | ---: | --- |
| 2017-09-28 | 835 ms | 1,020 jumps. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/4/). |
| 2018-07-03 | 822 and 842 ms | Between 770 and 860 jumps; no trophy with Septomor. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/24/). |
| 2020-03-31 | 840 ms | More than 200 jumps. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/27/). |
| 2020-03-31 | 838 ms | Trophy earned. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/27/). |

The participant who reported 822 and 842 ms later earned the trophy with a modified QueueTip version, not Septomor.

#### Reports after the integration

| Date | `latency` | Reported outcome | Platform |
| --- | ---: | --- | --- |
| 2021-02-25 | 680 ms | Trophy earned. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/31/). | PS4 |
| 2021-09-22 | 710 ms | Trophy earned using the default settings. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/31/). | PS5 |
| 2021-10-11 | 680 ms | More than 1,100 jumps using the October 2020 update. [Source](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4/page/31/). | PS4 |
| September 2026 | 630 ms | More than 1,000 jumps using the Septomor option in the combined interface. [Source](https://fuzzfinger.com/ff9-jump-rope-script-1000-jumps-ps4-ps5/). | PS4/PS5 guide |

The Fuzzfinger guide does not identify the exact commit used. A separate [Japanese success report at 640 ms](https://note.com/tentowa211026/n/nff8ac66afc6e) used a variant whose default was 650 ms. Its revision is unidentified, so it is not automatically equivalent to the combined implementation analyzed here.

#### What `latency` controls

In the [combined code](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk), `latency` is a programmed wait: Septomor applies it after releasing X0 and before the next press; QueueTip waits `latency - 220` after detecting a pixel change. In Septomor, the nominal interval from the start of X0 to the next press is `100 + latency` ms. It is neither an internet measurement nor the time until the first visible jump: X0 already starts the minigame. These formulas describe the combined version, not every historical revision.

The variable's name invites an ambiguous interpretation. Some community guidance associates it with connection quality, such as the [guide recommending a reduction from 710 to 640 or 630](https://fuzzfinger.com/ff9-jump-rope-script-1000-jumps-ps4-ps5/). The network can affect command delivery; however, the value entered in `latency` controls a local pause, rather than measuring ping or automatically correcting the connection.

**The imprecision lies in alignment and timing approximations, not in the minigame's rules.** From the first command accepted in the correct starting state, the extracted logic is entirely deterministic: as long as jumps remain authorized, the phase, speed changes and authorization windows follow the same sequence of ticks. What can vary is execution on the PC and command delivery to the console.

The model explains how an alignment adjustment can help in principle: **a command needs to arrive within its authorization window, not exactly at its center**. For each command, the logical condition is:

```text
first_tick[n] <= observed_tick[n] <= last_tick[n]
```

Here, `observed_tick[n]` is the tick when the game recognizes the command, and the endpoints are the valid ticks calculated by `command_windows()`. The condition assumes an attempt that is still valid and a new button event, as described in the authorization rules.

For example, at score 200, the model allows ticks **2880 through 2884**, centered on **2882**. A command recognized at tick 2881 or 2883 is also valid: it is about **33.367 ms** before or after the center. The distance from the center to either endpoint is **66.733 ms**. These are positions on the model's logical timeline, not a guarantee of equivalent tolerance at the local ADB or Remote Play call.

#### Nominal deltas for the combined Septomor implementation

**Only Septomor's `latency` variable changes in this comparison. RopeJumpFF9 remains fixed**, targeting the centers calculated at 30000/1001 Hz. We use the combined code and the same intervals as in the button-press table, with ideal execution and no extra delays. The values 630, 680 and 710 ms appear in post-integration reports. **834 ms is the integer setting that maximizes the smallest nominal margin across the 999 commands.**

All values below are in **milliseconds**. The first row shows the distance from the center to each eligible endpoint; the remaining rows show deltas relative to the center. Negative values mean early; positive values mean late. RopeJumpFF9's zero delta means it targets its own calculated center, not that physical delivery has zero error. **Bold** values exceed the eligible endpoints in this nominal comparison.

| Reference | Score 1 | Score 100 | Score 200 | Score 300 | Score 999 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Margin to eligible endpoints | ±150.150 | ±100.100 | ±66.733 | ±83.417 | ±83.417 |
| RopeJumpFF9 | 0.000 | 0.000 | 0.000 | 0.000 | 0.000 |
| Septomor 630 ms | **−187.583** | **−106.433** | **−149.733** | **−184.717** | **−264.317** |
| Septomor 680 ms | −137.583 | −56.433 | **−99.733** | **−134.717** | **−214.317** |
| Septomor 710 ms | −107.583 | −26.433 | **−69.733** | **−104.717** | **−184.317** |
| Septomor 834 ms — nominal integer optimum | +16.417 | +97.567 | +54.267 | +19.283 | −60.317 |

At score 200, the **−69.733 ms** delta with `710` is already **3.000 ms before** the first valid tick, which is 66.733 ms from the center. At score 300, the early press exceeds that endpoint by **21.300 ms**; at 999, by **100.900 ms**. Thus, the default does not merely approach the limits: in this ideal projection, it exceeds them. These are instants on the model's logical timeline; actual recognition depends on button sampling and delivery. The table projects the sequence even beyond a possible failure and does not check every jump between milestones.

**Reducing Septomor's `latency` moves commands earlier; increasing it moves them later.** A reduction can help a command near the late edge, but worsens a command that is already too early. More than one setting could work if every command is recognized on an eligible tick. This explains the general effect of alignment changes, not the cause of a particular historical success.

**The reported post-integration successes at 630, 680 and 710 ms are not reproduced by this idealized simulation of the combined implementation. This is an unresolved discrepancy.** Reducing 710 to 630 moves the sequence another 80 ms earlier and worsens its negative deltas under the same assumptions. The pre-integration successes at 835 and 838 ms cannot validate the combined version's prediction either.

Possible factors include differences between revisions, timer resolution, delays introduced by AutoHotkey execution, balancer resets, the initial time reference, and how the game recognizes commands. There are insufficient measurements to establish which factors, if any, explain the reported outcomes. A constant transport delay shared by all commands cancels relative to X0 and is not, by itself, an explanation.

A fixed initial shift can partly offset accumulated differences over a finite sequence, but cannot correct the clock frequency, transition-specific differences, or variable delivery delays. The model demonstrates the window constraints; it does not reconstruct the execution conditions of these reports.

#### Nominal synchronization range across all windows

<p align="center">
  <a href="Images/latency-range.svg">
    <img src="Images/latency-range.svg" alt="Septomor latency: pre-June-2020 reports at 822, 835, 838, 840 and 842 ms separated from later reports at 630, 680 and 710 ms; conditional mathematical range of 830.900–836.533 ms for the combined version" width="100%">
  </a>
  <br>
  <em>The two report groups belong to different algorithm generations. The green band is a mathematical prediction for the combined version under the simulation assumptions: 830.900–836.533 ms across all 999 post-X0 commands. Historical successes at 835 and 838 ms do not validate that prediction; later successes at 630, 680 and 710 ms remain unexplained by the idealized simulation.</em>
</p>

The range uses the same combined Septomor sequence as the tables, including its initial 100 ms button hold, the intervals of 667, 532, 467, 433, 383 and 400/401 ms, the active 20 ms correction, and the first and last eligible ticks from `command_windows()`. For each score from 1 through 999, subtract the elapsed Septomor intervals and the initial 100 ms from both window endpoints. The largest lower bound (score 799) and smallest upper bound (score 100) define the exact intersection:

**`8309/10 ms ≤ latency ≤ 12548/15 ms`**, or **830.9 to 836.533333… ms**, including both endpoints.

Its exact width is `169/30 ms` (**5.633333… ms**). This is the shared allowance for a single fixed startup setting, not the width of an individual jump window. Keeping Septomor's intervals and corrections unchanged, the midpoint of this intersection gives the **continuous mathematical optimum: `50023/60 ms`, or 833.716666… ms**.

The whole-millisecond restriction comes from the wait calls used by the AutoHotkey implementation: the [`Sleep` command](https://github.com/AutoHotkey/AutoHotkey/blob/v1.1/source/script.cpp#L15882) converts the duration to an integer, and `DllCall("Sleep", "UInt", ...)` calls the [Windows `Sleep` function](https://learn.microsoft.com/en-us/windows/win32/api/synchapi/nf-synchapi-sleep), which also takes integer milliseconds. These calls therefore cannot directly request the fractional optimum. This argument granularity does not guarantee execution accurate to 1 ms.

Among the integer settings within the range (**831 through 836 ms**), **834 ms** maximizes the smallest margin to an eligible endpoint across the 999 commands. RopeJumpFF9 calculates the center of each window individually.

| Metric | Septomor | RopeJumpFF9 |
| --- | ---: | ---: |
| Optimal initial setting in whole milliseconds | 834 ms | Unnecessary in the ideal model |
| Smallest nominal margin for early or late input | 2.533 ms | 66.733 ms |
| Relative margin | 1× | 26.3× |

With `latency = 834`, Septomor's nominal margin is **3.100 ms for early input** and **2.533… ms for late input**; the smaller one defines the minimum margin across the sequence. RopeJumpFF9's margin is the smallest distance between a center and its eligible endpoints: **66.733… ms**. The ratio of these margins, calculated before rounding, is approximately **26.3×**. These are mathematical margins under ideal conditions; variations in command execution and delivery consume part of the available margin.

The graph separates reports before and after the June 2020 integration and shows the green range as a **conditional mathematical prediction**, not an experimentally established optimum. The **834 ms** setting is the integer optimum of this prediction. The historical reports at 835 ms (2017) and 838 ms (2020) predate integration and do not directly validate the combined version. The range is not a recommended replacement parameter or a guarantee of success.

### Why prioritize command delivery over adjusting `latency`?

The windows are short. In the score-200 example, there are only about 66.733 ms between the center and either modeled endpoint. **Targeting the center directly maximizes the margin for early and late inputs.** With a validated clock and calculated windows, searching for a `latency` value through trial and error is counterproductive: shifting commands toward one side reduces the margin on the other and may simply mask inconsistent delivery.

The first command also provides the timing reference for subsequent commands. If all commands experience the same transport delay, that delay cancels when measuring times relative to the first command accepted by the game. For example, a constant 40 ms delay shifts both the start and subsequent commands by 40 ms, preserving their intervals. What matters is the difference in delay between each command and the first.

Small variations are absorbed by the window's margin, provided they do not exceed it. This is not active latency correction: the script does not measure or recover late commands. A delay spike, a lost command or an unusually delayed first command can still invalidate the attempt.

**If the published configuration fails on the first attempt, prioritize checking the starting state and improving command delivery reliability while keeping the timing parameters unchanged.** Check the coordinates, button recognition, USB connection, network stability, and PC and Android load. A single failure does not justify changing the 30000/1001 Hz frequency, the 133 ms hold duration or the calculated target times. Reassess the model only if reproducible measurements indicate different behavior in the game build.

**What Septomor and QueueTip achieved through empirical investigation is impressive.** Through observation, timing measurements and repeated tests, they identified fundamental properties of the minigame and developed solutions capable of reaching 1,000 jumps, despite the limitations of the available tools.

RopeJumpFF9 derives periods, transitions and authorization windows from the game's internal rules, without empirical approximations of the jump intervals. Experiments remain necessary to validate the effective frequency and command transport. Absolute deadlines calculated from X0 avoid accumulated rounding, and targeting window centers maximizes the mathematical margin for early and late inputs. Reliable command delivery remains indispensable.

## Adapting the algorithm to another input method

The core model is deliberately independent of Android. If a new Remote Play client, supported controller macro device, or other reliable input mechanism becomes available, use the following design:

1. **Build the deterministic model.** Track the current and previous integer rope phase, score, speed increment and alternating-speed mode. Initialize the model at the first accepted Cross input.
2. **Generate input windows.** Follow the phase reset, score crossing and authorization rules. For each score, emit the inclusive valid-tick range. Include speed changes and the alternating section, not just nominal intervals.
3. **Compute absolute deadlines.** Convert each window's midpoint using the exact 30000/1001 Hz model and a monotonic high-resolution clock. Never sum delays rounded individually.
4. **Choose a reliable input backend.** It must issue one distinct press and release per window. The 133 ms stationary touch is specific to the successfully tested Android route; a different controller transport may need a different hold duration.
5. **Align the origin.** Use the first command accepted by the game as the reference and keep the same delivery path for subsequent commands. A transport delay shared by all commands cancels in relative timing; variations consume the windows' margin. When implementing a new input method, measure any systematic difference between the first command and subsequent commands before considering an origin correction.
6. **Measure execution, not just calculations.** Record scheduled deadlines, actual local send times, message completion and errors. A successful API return is not confirmation that the console received or the game accepted the input.

In the Python file, the model and scheduler are separate from command delivery:

| Function | Responsibility |
| --- | --- |
| `command_windows()` | Generate logical input windows |
| `ns()` | Convert ticks to nanoseconds with exact precision until the final rounding |
| `wait_until_ns()` | Wait for each command's absolute target time |
| `adb_base()` and `send_touch()` | Prepare and send commands through Android |

To use another input method, replace the Android-specific functions and retain an equivalent scheduler, with a suitable origin measurement in `run_attempt()`.

Before testing command delivery, validate the port against the 3,000 windows documented under [absolute scheduling and CSV reference](#absolute-scheduling), using Golden Master Testing.

The model represents both the rules of each jump and the systematic difference between the nominal 30 Hz clock and the effective frequency observed in testing. It uses **exactly 30000/1001 Hz**, approximately **29.97002997 Hz**, to convert ticks into time. This difference is not a random fluctuation the script tries to guess: it is a fractional cadence incorporated into the calculation. The PS5's internal clock implementation was not measured directly, but this scheduling rate was supported by the tests.

The precision of the mathematical model made it possible to perform **more than 3,000 consecutive jumps**, even while sending commands through ADB and the official Remote Play app on a smartphone. I directly observed the game's counter and stopped the run manually, without a failure.

If an even more reliable way to send commands to the console becomes available, now or in the future, **the same mathematical logic can be ported to it**. Adapt the delivery layer, preserve absolute target times and verify the first command's timing reference. There is no need to rediscover the minigame's rhythm or search for new intervals through trial and error.

### What does `local deadline outside the predicted window` mean?

```text
END | local deadline outside the predicted window | 560 ADB commands returned
```

This message means **the script itself stopped the attempt because it missed the local deadline for sending the next command**. It is not a visual detection that Vivi tripped. The number 560 counts ADB commands that returned without a detected error, including X0; it does not confirm 560 jumps or that the game received all those commands.

In `run_attempt()`, the script targets the center of each window and sets a safety deadline half a tick before the last valid tick:

```python
target = origin + ns(w.center)
latest = origin + ns(w.last - Fraction(1, 2))
```

After waiting for the scheduled time, it checks `time.perf_counter_ns()`. If the local clock has already passed `latest`, it stops the attempt **before sending the next Cross press**. This safeguard avoids deliberately sending a command past the predicted local deadline; it does not measure when the console would receive it.

From 300 jumps onward, windows contain six eligible ticks. The center is 2.5 ticks before the last tick, and the safety deadline removes another half tick. The script therefore allows approximately **66.73 ms of local delay** relative to the scheduled time: two ticks of 1001/30000 second. This is the script's sending deadline, not the game's entire acceptance margin.

Possible causes of this interruption:

- A previous ADB command took unusually long to return, preventing the script from preparing the next send in time.
- Windows delayed execution of the Python process.
- USB communication with the smartphone briefly stalled.
- A background process interfered with scheduling.

The message alone does not identify which cause occurred. Check PC and smartphone load, the USB connection, and the consistency of ADB return times. Then manually restore the minigame's starting state and try again, keeping the timing parameters unchanged. Extending the deadline or shifting the jumps does not make delivery more reliable.

## Limitations and troubleshooting

- **The program does not see your game.** Its internal predicted score is valid only while every previous jump has succeeded. The console's score is authoritative.
- **A late local command is not retried.** If the safety deadline predicted by the model has already passed, the script stops the attempt. Even a successful local call can arrive late at the console.
- **A failure does not call for parameter adjustments.** Keep the published parameters and first investigate the starting state and command delivery reliability. The model already targets each window's center; shifting the sequence through trial and error reduces the available margin on one side.
- If the virtual Cross button is not responding, verify the coordinates, ADB authorization, screen orientation and that official PS Remote Play is in the foreground.
- If ADB reports that no device is connected, check the USB cable, authorization and drivers.
- If commands become inconsistent, reduce unnecessary load on the PC and Android device, and check the network. Test a few isolated inputs before blaming the timing model.

After use, disconnect Remote Play and revoke or disable USB debugging if you no longer need it.

## Acknowledgments and references

**Special thanks to Tirlititi, the developer of Hades Workshop.** The ability to inspect the actual FFIX field event logic was the turning point of the entire investigation. Without this tool, the project would probably have remained an exercise in trial and error.

Thanks also to **Septomor and QueueTip** for their pioneering jump-rope scripts and the community members who shared their timing experiments. Their approach provided both inspiration and a valuable reference against which the data-mined model could be checked.

- [Hades Workshop — Tirlititi's source repository](https://github.com/Tirlititi/Hades-Workshop)
- [Hades Workshop — Qhimm discussion and tool information](https://forums.qhimm.com/index.php?topic=14315.0)
- [Septomor / QueueTip — original FF9 Jump Rope Script](https://github.com/septomor/FF9-Jump-Rope-Script)
- [Compared AutoHotkey implementations in Jump.ahk (2e4099a)](https://github.com/septomor/FF9-Jump-Rope-Script/blob/2e4099a64d7c7598bebff220a62fe6a8a9d16b82/Jump.ahk)
- [Chiaki-ng](https://github.com/chiaki-ng/chiaki-ng)
- [chiaki-lib Python bindings](https://github.com/Rothen/chiaki-lib)
- [Official PS Remote Play on mobile devices](https://www.playstation.com/en-us/support/games/playstation-remote-play-on-mobile-devices/)
- [Android Debug Bridge documentation](https://developer.android.com/tools/adb)
- [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools)

This is an independent, unofficial automation project for personal use with a legally obtained copy of the game. FINAL FANTASY IX and related names belong to their respective owners. No affiliation with or endorsement by Square Enix, Sony, or the above open-source developers is implied.
