AEM Manager for macOS
=====================

A menu bar app for AEM developers: start, stop and watch your local Adobe Experience Manager
instances, and jump straight to CRX, CRXDE Lite, the Felix console or the log files.

<img src="images/menu-bar.png" width="186" alt="Menu bar icons with the menu of a running instance">

Version 0.2.0 is a native Apple Silicon build, written in Swift 6, with a redesigned interface.
It continues [wcm.io AEM Manager for macOS](https://github.com/wcm-io-devops/aem-manager-osx),
which has been archived. A Windows version of the original exists as
[wcm-io-devops/aem-manager](https://github.com/wcm-io-devops/aem-manager).


Features
--------

### In the menu bar

Every instance can have its own icon in the menu bar. The number tells instances apart, the dot
shows the status, updated every few seconds:

* **green**: running
* **orange**: starting or stopping
* **gray**: not running

Click an icon for the instance menu:

* **Start Instance** and **Stop Instance**, offered only when they make sense for the current status
* **Open Author/Publish**, **Open CRX**, **Open CRXDE Lite** and **Open Felix Console** in the browser
* **Open in "Finder"**: the folder of the quickstart jar
* **Error Log** and **Request Log**: open `crx-quickstart/logs/error.log` and `request.log`
* **Edit**: change the instance's settings

### Instance list

The main window lists all instances with their address and status. Use the toolbar, the
**Instances** menu or the context menu of a row to add, edit, delete, start, stop and open them.
Closing the window keeps AEM Manager running in the menu bar. Click its Dock icon to bring the
window back.

<img src="images/main-window.png" width="640" alt="Main window with three instances: running, starting and not running">

### Instance settings

<img src="images/instance-editor.png" width="420" alt="Instance editor: general settings, quickstart jar and Java"> <img src="images/instance-editor-debugging.png" width="420" alt="Instance editor: debugging and menu bar settings">

* **General**: name, host, port, context path, run mode (Author or Publish), and whether AEM
  installs its sample content on first start
* **Quickstart & Java**: quickstart jar, Java executable, admin user and password, minimum and
  maximum heap size
* **Debugging**: JVM remote debugging, JProfiler agent and JConsole (JMX), each on its own port,
  plus any custom JVM arguments
* **Menu Bar & Startup**: show the instance in the menu bar and with which number, show the
  process window, open the browser once AEM has started

The editor checks your input while you type: Save stays disabled until every port, heap size and
required field is valid.

### Update check

AEM Manager checks the release tags of this repository on start and tells you when a newer version
is available. You can also check at any time with **AEM Manager → Check for new Version**.


Requirements
------------

* macOS 12 Monterey or later
* Apple Silicon or Intel Mac (universal app)
* A Java runtime that suits your AEM version, for example Java 11 or 21 for the AEM SDK
* The AEM quickstart jar and your license


Installation
------------

1. Download `AEM-Manager-<version>.dmg` from the [Releases](https://github.com/petermannel/aem-manager-osx-arm/releases) page and open it.
2. Drag **AEM Manager** onto the **Applications** folder in the window that opens.
3. The app is not signed by an identified developer. On first start macOS blocks it: open
   **System Settings → Privacy & Security** and click **Open Anyway** next to the AEM Manager
   message.

<img src="images/dmg-window.png" width="560" alt="Installer window: drag AEM Manager to Applications">

Upgrading from 0.1.x: your instances are kept. AEM Manager reads the existing instance file and
converts it on the next save. Older versions were installed as `aem-manager-osx`; delete that app
from your Applications folder after installing the new one.


Where your instances are stored
-------------------------------

The instance list is kept in `~/Documents/.aeminstances.bin`. If AEM Manager cannot read that file,
it moves it aside as `.aeminstances.bin.unreadable-<timestamp>` and starts with an empty list, so
nothing is overwritten. If saving fails, AEM Manager tells you; your changes stay in the app until
you quit it.


Building from source
--------------------

You need Xcode with the macOS SDK; the project uses Swift 6 and targets macOS 12.

```bash
xcodebuild -project aem-manager-osx.xcodeproj -scheme aem-manager-osx -configuration Release build
```

### Installer (DMG)

`scripts/make-dmg.sh` builds the Release app and packs it into `build/AEM-Manager-<version>.dmg`,
with a background and a link to the Applications folder. The version comes from `Info.plist`.
It needs [create-dmg](https://github.com/create-dmg/create-dmg) (`brew install create-dmg`) and
arranges the window through the Finder, so run it in a logged-in session.

```bash
scripts/make-dmg.sh
```

The app icon and the DMG background are drawn by `scripts/artwork/make-artwork.swift`. After
changing it, run `swift scripts/artwork/make-artwork.swift .` to update the images.

### Tests

`scripts/run-tests.sh` compiles the app's model and action code together with the test harness in
`Tests/harness`, starts a mock AEM server and a test quickstart jar, and runs every test. It needs
Python 3 and a JDK (`javac`, `jar`). It exits with 0 only if all tests pass.

```bash
scripts/run-tests.sh
```


Version history
---------------

* **0.2.0**: native Apple Silicon build (universal), Swift 6, new menu bar icons with status dots,
  new instance list and editor in SwiftUI, update check against this repository. Needs macOS 12 or
  later.
* **0.1.8** and older: original wcm.io releases, see
  [wcm-io-devops/aem-manager-osx](https://github.com/wcm-io-devops/aem-manager-osx/releases).
  0.1.7 was tested with macOS 10.13 High Sierra, 0.1.6 with 10.12 Sierra, 0.1.5 with
  OS X 10.11 El Capitan.


Known limitations
-----------------

* If an instance fails to start, for example because the jar or Java is missing, the reason is
  written to the system log only (Console app), not shown in AEM Manager.
* **Error Log** and **Request Log** do nothing until AEM has created the log file.


Issues and license
------------------

Please report bugs and ideas as [GitHub issues](https://github.com/petermannel/aem-manager-osx-arm/issues).

AEM Manager is licensed under the [Apache License 2.0](LICENSE).
