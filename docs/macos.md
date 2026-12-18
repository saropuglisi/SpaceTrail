# SpaceTrail on macOS

[Back to SpaceTrail](../README.md) · [Windows guide](../windows/README.md)

## Build and launch

You’ll need **macOS 14 or later** and **Swift 6** from Xcode 16 or a compatible toolchain. If you already have the source, start at the build command in the repository root.

```sh
git clone https://github.com/saropuglisi/SpaceTrail.git
cd SpaceTrail
./Scripts/build-app.sh
open dist/SpaceTrail.app
```

Choose a disk access mode on first launch. **Limited Access** indexes accessible locations. To include supported protected folders, follow the **Full Disk Access** setup for SpaceTrail Broker. After the first scan, the broker keeps the index current while the app is closed if macOS permits it to run in the background.

Choose **Open at Login** during setup to open the SpaceTrail window when you log in. You can change your choice under **Settings → Startup**. If macOS requires approval, use **Open Login Items** to finish setup.

The build script signs the local app ad hoc. Set `SPACETRAIL_SIGN_IDENTITY` before building to use an existing signing identity. macOS may ask you to confirm access again after an ad hoc rebuild.

If macOS refuses to start the background helper from a build folder inside Documents, copy `SpaceTrail.app` to `~/Applications` and open it there.

## Shortcuts and previews

| Shortcut | Action |
| --- | --- |
| **⌘F** | Open Search. Press **Return** to run the search. |
| **Space** | Open Quick Look for the selected file. |
| **⌘[** / **⌘]** | Go back or forward, like the toolbar arrows and mouse side buttons. |
| **⌘↑** | Go to the parent folder. |
| **⌘-click** / **⇧-click** | Add an item or a range to the selection. |

Previews include images, documents, embedded EPUB covers, MP4 and MOV video frames, and embedded audio artwork. Use **Allow Previews…** in Search to select a folder shown in the results. Access includes its subfolders and is saved across launches when macOS permits it. You can manage your selection in Settings.

The window also handles side buttons mapped to **⌘[** and **⌘]** by a mouse utility.

## Managing files

Files, Folders, and Search offer list, compact, and grid views. Search supports custom extensions and similar names. The Map context menu can show a folder in Finder or move eligible personal items to the Trash. **Show in Trash** selects the items you just moved. The permanent deletion confirmation shows the space allocated to each file and offers Quick Look for accessible files. SpaceTrail verifies an item’s identity before removal. System paths, standard home folders, and app bundles are protected.

## Deleted history

SpaceTrail remembers the name, last location, size, and deletion date of items that disappear from the Trash, and of files you permanently delete in the app. **Search Disk** lists matches under **Deleted**. File contents are not kept. Files removed outside the Trash by other apps are not recorded, and a name can be missed if the Trash is emptied before SpaceTrail has indexed it. Clear the history in **Settings › Indexing**.

## How much space does the index use?

The index grows with the number of items tracked and the history recorded. To see the current disk usage of SpaceTrail’s data folder, including its SQLite database and temporary database files, run this read-only command in Terminal.

```sh
du -sh "$HOME/Library/Application Support/SpaceTrail"
```

To stop updates while the app is closed, turn off **Keep the index updated in the background** in **Settings → Indexing**. The saved index remains available. **Clear Deleted History** removes records of deleted items and leaves the rest of the index in place.
