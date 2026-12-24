<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Bonsai">
</p>

<h1 align="center">Bonsai</h1>

<p align="center">
  <b>Get back the gigabytes your dev tools leave behind. Safely.</b><br>
  A Mac menu-bar app for people with too many worktrees, node_modules and caches.
</p>

<p align="center">
  <a href="https://github.com/brauliovc1/bonsai/releases/latest"><b>Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="#install">How to install</a>
  &nbsp;·&nbsp; macOS 14 or later &nbsp;·&nbsp; Apple silicon and Intel &nbsp;·&nbsp; Free and open source
</p>

```bash
brew install --cask brauliovc1/tap/bonsai
```

<p align="center"><sub>Signed with a Developer ID and notarized by Apple, so it opens like any other app you download.</sub></p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-dark.png">
  <img src="docs/images/overview-light.png" alt="Bonsai's Overview: 23.5 GB ready to prune, drawn as a bonsai whose branches are the worktrees, tool caches, project folders and Xcode DerivedData that can go, with one Review and clean button">
</picture>

## One look. Everything you can free.

Bonsai finds what's taking your space, tells you what's safe to delete, and cleans it all in one review: everything ready is listed and ticked, you untick what you want to keep, and one confirm cleans the rest. A worktree you used in the last week is listed too, but not ticked. Each item is checked again right before it goes.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/review-dark.png">
  <img src="docs/images/review-light.png" alt="The review: worktrees, tool caches, project folders and Xcode DerivedData in one list, ticked except a worktree used this week, each with its size and why it's safe to delete, and one Prune button">
</picture>

<table>
  <tr>
    <td width="50%"><b>Worktrees</b><br>Extra checkouts of your repos, including the ones Claude and Cursor create. See which are finished and remove them. Your branches stay.</td>
    <td width="50%"><b>Project folders</b><br><code>node_modules</code>, <code>.next</code>, <code>build</code> and friends in projects you haven't touched in weeks.</td>
  </tr>
  <tr>
    <td><b>Tool caches</b><br>npm, Yarn, pip, CocoaPods, Gradle, Homebrew, SwiftPM and more, plus old Cursor data. Old folders Codex left behind can go to the Trash from its usage screen.</td>
    <td><b>Docker and Simulators</b><br>Stopped containers, dangling images and unused build cache, plus simulators Xcode can't use anymore. Unnamed volumes are listed for you to pick from, never ticked: they can hold a database.</td>
  </tr>
  <tr>
    <td><b>Xcode DerivedData</b><br>Build data of projects that no longer exist.</td>
    <td><b>In your menu bar</b><br>Free space at a glance, how much is ready to clean, and Prune right from there. Short on room? Show just the tree, and pick its colour for each level of free space, or keep the menu bar's own.</td>
  </tr>
</table>

<table>
  <tr>
    <td width="38%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/project-folders-dark.png">
        <img src="docs/images/project-folders-light.png" alt="Project folders: dependency and build folders of projects idle 30+ days, ready to clean">
      </picture>
    </td>
    <td width="38%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/tool-caches-dark.png">
        <img src="docs/images/tool-caches-light.png" alt="Tool caches: npm, Yarn, pip, CocoaPods, Homebrew, Gradle and SwiftPM caches and old Cursor agent versions with their sizes; npm's cache waits while npm is running">
      </picture>
    </td>
    <td width="24%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-dark.png">
        <img src="docs/images/menu-light.png" alt="The menu-bar window: what's ready to prune, a Prune button that opens the review, and free space">
      </picture>
    </td>
  </tr>
</table>

## Worktrees, sorted out

Every worktree, grouped by repo, with its size, when you last worked in it, and whether it can go.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/worktrees-dark.png">
  <img src="docs/images/worktrees-light.png" alt="The Worktrees screen: worktrees grouped by repo, ready to remove or with unsaved changes, and the details of one">
</picture>

## Safe by design

- **Checks before every delete.** Unsaved changes, unpushed commits, open apps: Bonsai looks again right before it deletes, and stops if anything changed.
- **Your branches stay.** Removing a worktree never deletes its branch, so you can bring it back from Recently removed.
- **You see the cost first.** If a worktree holds unsaved work and you remove it anyway, Bonsai lists every file you'd lose first.
- **Everything is logged.** Every cleanup is written down, with what it freed.
- **Nothing leaves your Mac.** Bonsai works offline and sends nothing anywhere.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/remove-anyway-dark.png">
  <img src="docs/images/remove-anyway-light.png" alt="Remove anyway: every file that would be lost, listed before anything is deleted">
</picture>

## Clean up while you sleep

Turn on auto clean and once a day Bonsai cleans tool caches, Xcode DerivedData of deleted projects or the dependency folders of idle projects: each is its own switch, off until you turn it on. Whatever you turn on, the first week it only reports what it would do, and nothing runs while Bonsai is closed. Worktrees only ever go when you remove them.

Low on space? The notification can clean the always-safe things for you in the background (caches, DerivedData, idle projects' dependencies; never worktrees, Docker or simulators) or open the review.

## Install

1. **Download.** Click [**Download for Mac**](https://github.com/brauliovc1/bonsai/releases/latest). Under **Assets**, click the file that ends in `.dmg` (not the zip or the source code).
2. **Drag it to Applications.** Open the downloaded file; it's in your Downloads folder. In the window that appears, drag **Bonsai** onto the **Applications** folder.
3. **Open it.** Open your Applications folder (in Finder, **Go › Applications**) and double-click **Bonsai**, or press ⌘ Space, type `Bonsai` and press Return. The first time, macOS asks whether you're sure you want to open an app downloaded from the internet: click **Open**.
4. **That's Bonsai.** Its window opens. When you close it, Bonsai keeps running in the menu bar at the top right of your screen, as a small tree with a bar beside it: click it to see your free space and what Bonsai can free. To get the window back, open Bonsai again, or click the tree and choose **Open Bonsai**.

That's it. You can eject the Bonsai disk in Finder's sidebar and delete the downloaded file.

**Where it looks.** Bonsai looks for your code in `~/Documents/GitHub` until you choose other folders. If you don't have that folder, or it holds no git repos, Bonsai lists the folders on your Mac that do hold repos, each with how many, all ticked: keep the ones to scan (`github1` and `github2` both, say) and click **Scan**, or **Choose another folder…**. You can change them anytime in **Settings… › General › Scan roots**. When macOS asks whether Bonsai may access your Documents folder, click **Allow**: Bonsai only looks, and deletes nothing until you ask it to.

**With Homebrew**, if you use it:

```bash
brew install --cask brauliovc1/tap/bonsai
```

<details>
<summary><b>Updating, uninstalling, and if something looks wrong</b></summary>

**Updating.** Bonsai never goes online, so it doesn't check for updates itself. To hear about new versions, click **Watch › Custom › Releases** at the top of this page (you need a GitHub account). To update, choose **Quit Bonsai** in its menu-bar window, download the new `.dmg` and drag Bonsai to Applications again, choosing **Replace**. Your settings and log stay. With Homebrew: `brew upgrade --cask bonsai`.

**Uninstalling.** If you turned on **Launch at login**, turn it off first in **Settings… › Auto clean**. Quit Bonsai and drag it from Applications to the Trash. Its settings and log stay in `~/Library/Application Support/Bonsai`; to remove them too, open that folder with Finder's **Go › Go to Folder…** and move it to the Trash. With Homebrew, `brew uninstall --cask --zap bonsai` removes the app and its settings.

**I can't see the icon.** You don't need it: open Bonsai again from Applications and its window opens. When the menu bar is full, macOS hides the icons that don't fit; on a MacBook with a notch they can end up behind it. To make room, turn off **Settings… › General › Show the bar beside the tree** so Bonsai's icon is just the tree, quit another menu-bar app, or hold ⌘ and drag icons to rearrange them. On macOS 26 or later, also check that Bonsai is on under **System Settings › Menu Bar › Allow in the Menu Bar**.

**macOS says it can't verify that Bonsai is free of malware.** That doesn't happen with the download from this page, which Apple has notarized. Delete the copy you have and download it again from [Releases](https://github.com/brauliovc1/bonsai/releases/latest).
</details>

<details>
<summary><b>Other ways to install</b></summary>

**The command only.** Unzip `bonsai-<version>-macos.zip` from [Releases](https://github.com/brauliovc1/bonsai/releases/latest) and put `bonsai` on your `PATH`. It is notarized too; the first run checks that with Apple, so it needs to be online once.

**Build from source.** This needs the Xcode app, version 26 or later; Apple's Command Line Tools alone can't build Bonsai. Open Xcode once after installing it, then:

```bash
git clone https://github.com/brauliovc1/bonsai.git
cd bonsai
make install
```
</details>

## From the terminal

The same engine, as a command (`make install` adds it, or take `bonsai` from the zip on [Releases](https://github.com/brauliovc1/bonsai/releases/latest)):

```bash
bonsai scan                 # every worktree, with its size and whether it can go
bonsai remove <path>        # remove one the safe way (shows what it would do without --yes)
bonsai projects             # dependency folders in your projects
bonsai caches               # package-manager caches
```

<details>
<summary><b>All commands</b></summary>

| Command | What it does |
|---|---|
| `bonsai scan` | List every worktree with its repo, branch, size, idle days and status |
| `bonsai remove` | Remove worktrees the safe way (branches are kept) |
| `bonsai restore` | Put a removed worktree back from its kept branch |
| `bonsai prune` | Clear git's records of worktrees whose folders are gone |
| `bonsai light-clean` | Delete a worktree's dependency and build folders |
| `bonsai projects` | Dependency and build folders across your checkouts |
| `bonsai caches` | Package-manager caches and Cursor data |
| `bonsai derived-data` | Xcode DerivedData, and orphaned folders to delete |
| `bonsai docker` | Where Docker's space goes, and prune |
| `bonsai simulators` | Simulator disk use, and delete unavailable ones |
| `bonsai claude-usage` | Space taken by Claude's transcripts and versions (read-only) |
| `bonsai codex-usage` | Space taken by Codex's temporary files, sessions, worktrees and app data (read-only) |
| `bonsai cursor-usage` | Space taken by Cursor's chat database, snapshots, extensions and agent data (read-only) |
| `bonsai log` | Every cleanup Bonsai has done |
| `bonsai settings` | The settings the app and the command share |

Every command that deletes only prints what it would do until you add `--yes`. `bonsai <command> --help` has the details.
</details>

<details>
<summary><b>Good to know</b></summary>

- Sizes are estimates; what a cleanup frees is measured afterwards and can be a little lower.
- The first scan of your Documents folder asks for macOS's permission once.
- Time Machine's local snapshots can keep deleted data for a while.
- Docker cleanup works with Docker Desktop (not OrbStack or colima). Its number is the most Docker might free, so Bonsai says "up to" and leaves it out of the total.
- A Codex folder is offered once nothing in it has changed for 14 days. It goes to the Trash, so its space comes back when you empty that.
- Remove anyway looks at the worktree again a moment before git deletes it; a file written in that last moment isn't in the list.
- In the review, ⌘Return confirms and Esc cancels; Return alone never deletes anything, anywhere in Bonsai.
- The notification's buttons need notifications allowed for Bonsai (it asks the first time space runs low, or when you turn on auto clean).
- Bonsai keeps its settings and log in `~/Library/Application Support/Bonsai`.
- Bonsai was called clean-claude until November 2026: `make install` keeps a `clean-claude` command that runs `bonsai`, and Bonsai moves its old settings folder for you.
</details>

## What's next

- Cleanups that run in the background while you keep working
- Compare any branch with main before you open a pull request
- A map of your branches: where each was cut from, and when it was merged

## License

MIT © 2026 Braulio Vargas
