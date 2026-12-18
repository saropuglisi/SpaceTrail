# SpaceTrail for Windows

SpaceTrail keeps a local index of your local drives, so you can explore its files and storage as soon as you open the app. The Windows edition uses a Rust broker, SQLite, and the Microsoft Edge WebView2 Runtime for the desktop window.

## Install the preview

Download **SpaceTrail-Setup-x64.exe** for most Intel and AMD PCs or **SpaceTrail-Setup-arm64.exe** for Windows on Arm. [Windows preview release](https://github.com/saropuglisi/SpaceTrail/releases/tag/windows-v0.5.0)

Run Setup on Windows 11 for a new installation or to update an existing copy. Setup closes running copies, replaces the application, and keeps your saved index and sign-in preference. SpaceTrail is available in the Start menu.

SpaceTrail starts scanning accessible fixed drives with drive letters automatically. **First Scan** shows each drive and its progress. A saved drive index resumes after the update, and additional drives start their own scans. Files and Search cover all indexed drives by default, and the Drive selector narrows the view. You can still limit scanning to a folder in **Settings**.

On first launch, choose **Open at Sign-in** to open the SpaceTrail window when you sign in to Windows, or **Not Now** to keep your current startup setting. Under **Settings → Startup**, choose whether to open SpaceTrail, index in the background, or turn startup off. The broker continues in the notification area after you close the window.

- **Storage** shows capacity, how much disk usage changed, and recent growth by file or folder. Use **Show Files** to inspect the files that contributed most to a folder’s growth. Select the folder name to browse it. **Find Large Files** opens Files at a 100 MB minimum and keeps the selected drive.
- **Files and Search** combine name, file type, and minimum size on disk. Preview supported files with Windows thumbnails and use **Open Containing Folder** to browse their location.
- **Folders and Map** show the space used by subfolders and let you open locations in Explorer.

<img src="../docs/media/windows-storage.gif" alt="SpaceTrail on Windows shows two growing files grouped under Studio and opens that folder" width="1000">

**On disk** shows allocated bytes. A leading **≈** marks an estimate, shared allocation, or incomplete folder coverage. Use **Show in Explorer** to manage files. SpaceTrail runs under the current user account and skips directory junctions, the Recycle Bin, and its own index.

Uninstall SpaceTrail from **Settings → Apps → Installed apps**. Scan data stays in `%LOCALAPPDATA%\SpaceTrail` for future installations. Remove that folder after uninstalling if you also want to clear the saved index.

## Build

On Windows, install Rust 1.89 or newer and the Visual Studio C++ Build Tools and Windows SDK for your target architecture. From the repository root, run:

```powershell
.\Scripts\build-windows.ps1
```

Add `-Architecture arm64` to select Windows on Arm explicitly. Use `rustup target add aarch64-pc-windows-msvc` or `rustup target add x86_64-pc-windows-msvc` if that target is missing.

On macOS or Linux, put the LLVM-MinGW UCRT toolchain on your path or set `LLVM_MINGW_BIN` to its `bin` directory. Add the Rust targets and build:

```sh
rustup target add x86_64-pc-windows-gnullvm aarch64-pc-windows-gnullvm
./Scripts/build-windows.sh
```

Native Windows builds include SQLite and the WebView2 loader in the executable. Cross-builds place the executable and its architecture-specific WebView2 loader DLL together in `dist/windows/SpaceTrail-x64` or `dist/windows/SpaceTrail-arm64`. Keep the two files together.

With NSIS installed on Windows, run `.\Scripts\package-windows.ps1` to create the setup executable. Setup includes Microsoft's WebView2 bootstrapper for systems that need the runtime. When preparing a release, start **Windows installers** with **Run workflow** in GitHub Actions. It builds and checks both installer architectures. [Windows installer workflow](https://github.com/saropuglisi/SpaceTrail/actions/workflows/windows.yml)

## Verify

Run the index tests on the host:

```sh
cargo test --locked --manifest-path windows/Cargo.toml
```

The tests cover name, format, and size filtering, growth, moves to the Recycle Bin, removals during broker downtime, and restart recovery. On Windows, the watcher uses the system directory-change APIs through `notify`. The broker reads individual changed paths, updates the compact index in SQLite transactions, and reconciles folders in batches after a restart or missed events. The desktop window reads saved results independently.

## Verify the installer

From your download folder, run this PowerShell command and compare the SHA-256 hash for your installer with the corresponding value from [preview v0.5.0](https://github.com/saropuglisi/SpaceTrail/releases/tag/windows-v0.5.0).

```powershell
Get-FileHash -Algorithm SHA256 -Path .\SpaceTrail-Setup-*.exe | Format-List Path, Hash
```

| Installer | SHA-256 |
| --- | --- |
| SpaceTrail-Setup-x64.exe | `cdab0e74cef51e1c2f9bb84ebef0683875dae24d5116dc2ca01feea90e364b9c` |
| SpaceTrail-Setup-arm64.exe | `6653dac3c0cac2d65833b324e22521c1c6ff8d3341e882e937cf8707b3b2835d` |
