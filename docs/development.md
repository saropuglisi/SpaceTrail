# How SpaceTrail works

[Back to SpaceTrail](../README.md) · [Build for macOS](macos.md) · [Build for Windows](../windows/README.md#build)

```mermaid
flowchart LR
    Disk["Files and folders"] -->|"First scan"| Broker["Background broker"]
    Disk -->|"File changes"| Broker
    Broker -->|"Incremental updates"| Index[("Local SQLite index")]
    Index -->|"Reads"| App["Desktop app"]
```

- **macOS** uses Swift and SwiftUI with FSEvents. The broker stores checkpoints while scanning the startup disk, measures APFS folder usage, and checks folders on a rotating schedule.
- **Windows** uses Rust and WebView2. The broker observes directory changes, updates each drive’s index, and reconciles folders in batches after downtime.
- **Both** store file metadata in SQLite, reuse directory references, and query the saved index while the broker records changes. Recent Growth uses the recorded net increases of files still in the index. The folder view attributes each file’s growth to its current containing folder.

On macOS the index lives in `~/Library/Application Support/SpaceTrail`. On Windows it lives in `%LOCALAPPDATA%\SpaceTrail`. The **≈** marker indicates an estimate and **≥** indicates a measured minimum. Shared storage affects how much space a deletion frees.

## Tests

After building for macOS, run the broker suite with Python 3.

```sh
python3 Scripts/test-broker.py
```

It checks scanning, search, FSEvents updates, scan resumption, index migration, and APFS clone accounting using temporary directories.

Run the Rust index and watcher tests with `cargo test --locked --manifest-path windows/Cargo.toml`. The installer workflow tests fresh setup, in-place updates, sign-in preferences, desktop filtering, and live folder growth on x64 and Arm64. [Windows build and test workflow](../.github/workflows/windows.yml)
