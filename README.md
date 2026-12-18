<div align="center">
  <img src="Packaging/SpaceTrail.png" alt="" width="80" height="80">
  <h1>SpaceTrail</h1>
  <p><strong>Where did my disk space go this week?</strong></p>
  <p>Track disk usage on macOS and Windows. See which folders grew, then open the files behind the change.</p>
  <p><a href="#windows-11">Download Windows preview</a> · <a href="docs/macos.md">Build for macOS 14+</a> · <a href="#how-tracking-works">How tracking works</a></p>
</div>

<img src="docs/media/macos-storage.gif" alt="Recent Growth on macOS groups growing files by folder, shows the files behind the increase and opens the Studio folder." width="1088">

<details>
<summary>Watch the Windows walkthrough</summary>

<img src="docs/media/windows-storage.gif" alt="The Windows Storage view groups two growing files under Studio and opens that folder." width="1000">

</details>

Both demos use sample files and storage history.

## Try it

### Windows 11

[**Intel or AMD (x64)**](https://github.com/saropuglisi/SpaceTrail/releases/download/windows-v0.5.0/SpaceTrail-Setup-x64.exe) · [**Windows on Arm**](https://github.com/saropuglisi/SpaceTrail/releases/download/windows-v0.5.0/SpaceTrail-Setup-arm64.exe) · [Preview v0.5.0](https://github.com/saropuglisi/SpaceTrail/releases/tag/windows-v0.5.0)

Run the installer. **First Scan** shows progress for each accessible fixed drive. See the [Windows guide](windows/README.md) for installer checksums, startup options and removal.

### macOS 14+

Build from source with Swift 6. From the repository root, run the following commands.

```sh
./Scripts/build-app.sh
open dist/SpaceTrail.app
```

Start with **Limited Access** to explore what SpaceTrail can read. The [macOS guide](docs/macos.md) covers setup, Full Disk Access, keyboard shortcuts and previews.

## Find the files behind a change

**On the first scan**, open **Storage → Find Large Files** to see files using at least 100 MB on disk. Switch to **Map** to see how large files fit into their folders.

**After SpaceTrail records changes**, open **Storage → Recent Growth**. For example, a 50 GB video archive might be unchanged while a folder of small exports grew by 8 GB this week.

1. Choose **Folders** to group the increases by location.
2. Select **Show Files** to see up to five of the biggest contributors.
3. Select the folder name to browse it. Use Finder or Explorer to inspect the files before deciding what to keep.

<details>
<summary>See the disk map on macOS</summary>

<img src="docs/media/macos-map.png" alt="A treemap of a sample workspace with large videos and project archives highlighted." width="896">

</details>

## How tracking works

A background process records changes in a local SQLite index. After the initial scan, SpaceTrail can read saved results while updates continue. History begins when tracking starts. It cannot reconstruct last week’s activity on a new installation.

| Question | Where to look |
| --- | --- |
| How much did overall usage change? | **Storage** charts used space over time. |
| Which files grew? | **Recent Growth** ranks net increases for files still in the index, grouped by their current folder. Deletions and moves can make these totals differ from the chart. |
| Why does a file look smaller here? | **Files** filters by space allocated on disk. A sparse file can use less space than its logical size. Shared blocks can also reduce the space freed by deletion. |
| How do I find a particular file? | **Search** combines a name, file type and minimum size. **Open Containing Folder** takes you to its location in SpaceTrail. |

The index can contain personal filenames and paths. On macOS, [deleted history](docs/macos.md#deleted-history) can retain names after removal. You can [check how much space SpaceTrail uses on your Mac](docs/macos.md#how-much-space-does-the-index-use) or [see where each platform stores its index](docs/development.md).

## Feedback and development

[Report a bug](https://github.com/saropuglisi/SpaceTrail/issues/new?template=bug_report.md) · [Suggest an improvement](https://github.com/saropuglisi/SpaceTrail/issues/new?template=feature_request.md) · [Build and test](docs/development.md#tests)

When reporting a size discrepancy, include the platform, scan status and whether you compared logical size or space on disk. Replace personal paths with examples and crop private filenames out of screenshots.
