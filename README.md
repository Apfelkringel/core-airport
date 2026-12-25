# Core Airport

![Programs queue in seven lanes in front of ten check-in desks](Film/bilder/halle.jpg)

When your computer is slow, this app shows which programs are queueing for the processor. The desks are the CPU cores. The travellers are processes that want to run, with the program's logo as a head and the colour of the project they belong to.

- There is a lane for each project folder or app that is busy, and one for macOS. When a project is done, its plane takes off and the next biggest one gets the lane.
- The display in front of each lane shows how many processes are waiting, who they are, and how many of your cores they get. If the lane is full, the last rope shows how many are still behind it.
- "again" means the time slice is over and the process goes back in line. Finished processes leave through the gate.
- 🐢 marks the efficiency cores, 🐇 the performance cores. A 🐢 on a lane's display means it may only use the efficiency cores.
- Processes with a suitcase 🧳 use at least 0.5 GB of memory. The suitcase grows with the memory.
- It gets dark outside when it gets dark where you are.

The numbers are measured. Which traveller stands at which desk is staged, because the system does not reveal that.

It runs on macOS and Linux. This page describes the Mac. [What differs on Linux](#linux) is listed below.

## What you can do with it

![The list on the right shows how much CPU time each program used today](Film/bilder/heute.jpg)

- "Send to back" moves a program or a whole project to the efficiency cores, and "Bring forward" undoes it. A single program can stay there after a restart.
- "My apps first" is a switch in the top bar and in the menu bar. When it is on and there is a jam, test browsers, scripts and tools move to the efficiency cores, and so does anything that starts later. The performance cores are then left to your apps. The line below the switch says how many programs are making room. Small services such as VPNs or device drivers stay in front. When the jam is over, or after 5 minutes without input, everything may use all cores again.
- The graph in the top bar shows the last 10 minutes or the last 24 hours. Red means more processes wanted to run than there are cores. Point at it to see when that was and who queued the most. Click a bar in the 24-hour graph and the list shows which programs were in line during those ten minutes. The arrows go to the ten minutes before or after.
- "Today" counts CPU time per program since midnight, as long as the app is running.
- Browsers that automated tests left behind can be quit with one button. It asks first.
- "Notify Me About Jams" in the View menu notifies you when more than twice as many processes as cores have wanted to run for a minute.
- Scripts are listed by what they do. "Tests", "Web server" or the name of the script appears instead of "Python". From the command line the app only takes the name of the script, module or package, never other arguments.
- "Tell me when it's done" sends a notification when a program has finished.
- When memory runs low, the top bar names the project or app that uses the most.
- Rest the pointer on a switch, a number, a sign or a symbol and a card explains it.
- Point at a traveller to see its program and memory. Click it to open the program in the list, with what started it and a link to the folder it runs in.

## Install

You need a Mac with Apple silicon and macOS 15 or later.

1. Download [Core-Airport.zip](https://github.com/Apfelkringel/core-airport/releases/latest/download/Core-Airport.zip) or the German [Kernflughafen.zip](https://github.com/Apfelkringel/core-airport/releases/latest/download/Kernflughafen.zip).
2. Unpack it and move the app to your Applications folder.
3. Open it. macOS blocks the first start because the app is not notarized by Apple. Go to System Settings > Privacy & Security and click "Open Anyway".

When a new version is out, a button appears in the top bar. It shows what is new and installs the update when you click it. The app accepts a download only if its checksum matches the one on GitHub.

The app asks GitHub for the latest version when it starts and every six hours. That is its only network connection, and it sends nothing about your Mac or your programs. You can turn it off with "Check for Updates Automatically" in the app menu.

## Build

You also need Apple's Command Line Tools.

```sh
git clone https://github.com/Apfelkringel/core-airport.git
cd core-airport
./bauen.sh
```

This puts two apps into `~/Applications`: Core Airport (English) and Kernflughafen (German). `./testen.sh` runs the tests.

| Command | Purpose | Also needs |
| --- | --- | --- |
| `Modelle/rendern.sh [part]` | renders travellers, hall and planes again | Blender |
| `Film/drehen.sh` | makes the video with sound in `Video/` | ffmpeg, Rattle |
| `veroeffentlichen.sh` | puts the version in `VERSION` on GitHub as a release | gh |
| `Kernflughafen --stand` | prints the current measurement as text | |

## Linux

Built and tested on Fedora 45 with GNOME. Other desktops need GTK 4 and libadwaita.

```sh
sudo dnf install swift-lang gtk4-devel libadwaita-devel
git clone https://github.com/Apfelkringel/core-airport.git
cd core-airport
./bauen-linux.sh
```

This puts the app into `~/.local`, and it appears in your app menu. `./bauen-linux.sh /other/folder` puts it somewhere else. To update, run `git pull` and the script again.

- The app speaks German or English, depending on your system language.
- 🐢 marks the E-cores of Intel processors and the small cores of ARM processors. If all cores are the same, there is no 🐢, and "Send to back" limits a program to a quarter of them.
- An app is recognized by its entry in the app menu, everything else by the folder it runs in.
- The film, the menu bar item and the updates from within the app exist only on the Mac.
- "My apps first" notices that you are away only on GNOME.

## Code

Names and comments in the code are German.

| Folder | Contents |
| --- | --- |
| `Sources/Flughafen` | rules without UI: lanes, queues, simulation, names |
| `Sources/Kernflughafen` | measuring and texts, in `Mac` and `Linux` what each system does its own way: window, priorities, film |
| `Laufwege` | walking paths through the barriers, written in Rattle |
| `Modelle` | Blender scripts for all images |
| `Film` | soundtrack in Rattle and the filming script |

`Laufwege` comes with a proof that no path inside a lane crosses a barrier. The built library is included. If you change `laufwege.rt`, the build asks for a new proof and needs a [Rattle](https://github.com/anthropics/rattle) compiler with a macOS target, which the official repository does not include yet. On Linux, a table with the values from the proven library takes its place.

## License

[MIT](LICENSE). Program logos belong to their owners. Projects and numbers in the screenshots are made up.
