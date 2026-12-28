# RustyFiles Optimiza

**A compact dock and direct display controls for Windows.**

[Upstream v1.3.5](https://github.com/gelenmedya/rustyfiles/tree/v1.3.5) · [Changes](https://github.com/JacobOptimiza/rustyfiles-optimiza/compare/f64254b4266e63ea3f983492613996b239dc37a7...optimiza) · [MIT](LICENSE) · [Companion terminal](https://github.com/JacobOptimiza/inalterm-optimiza)

[Optional Mica and laptop layout](optional/)

![The compact center island with six application icons and running indicators](docs/optimiza/island.png)

I wanted the center island to stay small when I restored a window, and I wanted to switch on Night Light without leaving my work. This fork brings those changes together with HDR brightness controls and consistent terminal launching.

## What changes in daily use

| Interaction | Optimiza behavior | Why |
| --- | --- | --- |
| Click the tray arrow | One click opens tray apps. Double-click within 200 ms for the network icon’s quick controls. | Reach either panel from the same spot. |
| Restore the last maximized window | The center island can stay short and narrow. | The dock occupies less of the desktop and keeps its shape as windows move. |
| Click the sunset icon | Night Light toggles directly. The icon reflects the state Windows reports. | Reading at night takes one click without opening Settings. |
| Adjust brightness on a compatible external HDR display | The slider adjusts SDR white level while HDR is active. | Tune the brightness of ordinary windows without turning off HDR. |
| Open Control Center | The bottom row omits the screenshot shortcut. | Keep more room for the remaining controls. |
| Change power mode | The control cycles through the available Windows power overlays in the background. | Keep the panel responsive without installing custom power plans. |
| Open a terminal from the desktop or workspace | The same launcher used by the context menu checks for the selected Inalterm add-on. | Open the chosen shell in the working folder consistently. |

## Hover zoom in performance mode

Optimiza keeps the selected icon effect in performance mode, including on the compact island. Choose Subtle (1.25×), Full (1.55×), Highlight or Off. Only the zoom transition follows the app or Windows motion preference. The dock retains its solid background and other performance settings.

## Set up the compact island

In **Settings → Dock**, enable the dock and turn on all three options in the middle section.

1. **Make the dock thin when a window is maximized**
2. **Keep the dock thin under the pointer**
3. **Compact thin Dock when a window is maximized**

Together these options keep the middle island compact even on an empty desktop. Switch off the third option to leave this persistent layout. Icon magnification is a separate preference. The screenshot is a cropped example from a local Windows build. Pinned apps and preferences are yours to choose.

## Implementation notes

- [Dock layout](crates/rf-app/src/dock/thin.rs) reuses the existing thin layout and monitor state. A test covers all eight combinations of the three switches.
- [Control Center](crates/rf-app/src/dock/control_centre.rs) runs display and power changes off the UI thread. A revision counter prevents an older poll from overwriting a newer click. The panel dims a pending control.
- [Night Light](crates/rf-win/src/sysstatus/toggles.rs) uses [win-nightlight-lib](https://github.com/kvnxiao/win-nightlight-cli) directly. No helper executable, PowerShell script or machine-specific plan IDs are required. The Windows state format is undocumented. If the state is unreadable, the icon stays dim and a click cannot change it. The button never opens Settings.
- [HDR support](crates/rf-win/src/sysstatus/brightness/hdr.rs) maps the Windows SDR white level to a 0–100 slider. The display worker checks for external changes every 750 ms when it has HDR targets. The write call uses an undocumented Windows interface, so driver and OS support can vary. This does not control peak HDR luminance. Standard monitors retain the existing brightness path.

The goal is fewer interruptions and less screen space spent on controls. There are no benchmark claims.

## Quick update for Windows x64

### Nushell

Use Nushell 0.118 or later with GitHub CLI authenticated and a standard per-user RustyFiles installation. Run from the checkout or download both .nu files in [local](local/) into the same folder. Windows supplies tar.exe. This path runs without PowerShell.

```nu
nu local/Actualizar.nu --test
nu local/Actualizar.nu
```

For interactive use add `use "C:/path/to/rustyfiles-optimiza/local/nushell.nu" *` to config.nu with your actual path. Run `rustyfiles update`, `rustyfiles update --test` or `rustyfiles update --restore`. Both shells share the same backup, private lock and installation record.

### PowerShell

Use [local/Actualizar.ps1](local/Actualizar.ps1) with an existing standard per-user RustyFiles installation, PowerShell 7.5+ and an authenticated, recent GitHub CLI. Run these commands from the Optimiza checkout. You can also download the script alone and run it from its folder.

```powershell
gh auth status
pwsh.exe -NoProfile -File .\local\Actualizar.ps1
```

The updater looks for the newest published [Optimiza package](https://github.com/JacobOptimiza/rustyfiles-optimiza/releases) matching the installed version. It checks SHA-256, GitHub build provenance for the exact tag and workflow, x64 format and file version. It never falls back to compiling. It replaces only rustyfiles.exe and keeps the previous executable for rollback. Reopen RustyFiles and the dock after updating. If Windows reports a locked file, close the app and dock before retrying.

- Add `-SoloPrueba` to verify the download without installing.
- Add `-Restaurar` to restore the previous executable if the installed file still matches the update.
- Keep a private build by creating an empty file at `%LOCALAPPDATA%\rustyfiles\optimiza\private.lock`. This blocks replacement and rollback.
- Optional preferences stay separate. Update the official base installation first when moving between upstream versions. These builds have GitHub provenance and no Authenticode signature.

Maintainers publish by pushing a fresh `opt-X.Y.Z-N` tag on a reviewed Optimiza commit matching the Cargo version. Increment N for each revision. Never tag a private build.

## Build from source (optional)

Install Git, [Rustup](https://rustup.rs/) and Visual Studio Build Tools with **Desktop development with C++** and a Windows SDK. Run in PowerShell.

```powershell
git clone -b optimiza https://github.com/JacobOptimiza/rustyfiles-optimiza.git
cd rustyfiles-optimiza
rustup toolchain install 1.100.1 --profile minimal
cargo +1.100.1 build --locked --release -p rf-app --bin rustyfiles
$env:RUSTYFILES_CONFIG_DIR = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$env:RUSTYFILES_MULTI_INSTANCE = '1'
.\target\release\rustyfiles.exe
```

These settings isolate the app profile for a trial run. Display and power actions still affect Windows. The commands do not install a new desktop shell. The terminal integration uses the installed Inalterm add-on when selected. The [Inalterm fork](https://github.com/JacobOptimiza/inalterm-optimiza) is a separate build.

### Check the changes

```powershell
cargo +1.100.1 test --locked -p rf-app --lib persistent_island
cargo +1.100.1 test --locked -p rf-app --lib the_quick_buttons_are_the_ones_not_hidden
cargo +1.100.1 test --locked -p rf-win --lib sdr_slider
```

For a manual check, maximize and restore a window, then move the pointer over the island. Toggle Night Light twice and compare the indicator with Windows. On an HDR display, move the SDR brightness slider in Windows and check that the panel follows it.

## Credits and scope

Independent Windows fork by [JacobOptimiza](https://github.com/JacobOptimiza) of [rustyfiles](https://github.com/gelenmedya/rustyfiles) by Özer Güzel (gelenmedya). Upstream provides the file manager, dock, compact layout and add-on architecture. This branch builds on those features. Official updates may replace a custom build.

Source distribution under the [original MIT license](LICENSE). See the [upstream documentation and acknowledgments](https://github.com/gelenmedya/rustyfiles/blob/v1.3.5/README.md) and [Night Light library license](docs/optimiza/nightlight-LICENSE.txt).
