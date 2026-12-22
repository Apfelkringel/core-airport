# Core Airport

![Programs queue in seven lanes in front of ten check-in desks](Film/bilder/halle.jpg)

A Mac app that shows who is waiting for your processor. Every desk is a CPU core, every traveller a process that wants to run. The head is the program's logo, the colour is the project it belongs to.

- **Lanes** come from what is running: project folders, apps, macOS. When a project is done, its plane takes off and the next biggest one gets the gate.
- **"again"** means the time slice is over and the process goes back in line. Finished processes leave through the gate.
- 🐢 marks the efficiency cores, 🐇 the performance cores.
- A **suitcase** 🧳 stands for at least 0.5 GB of memory per process. The more memory, the bigger the suitcase.
- It gets dark outside when it gets dark where you are.

The numbers are measured. Which traveller stands at which desk at any moment is staged, because macOS does not reveal that.

## What you can do with it

![The list on the right shows how much CPU time each program used today](Film/bilder/heute.jpg)

- **Send to back** moves a program or a whole project to the efficiency cores. Single programs can stay there after a restart. "Bring forward" undoes it.
- **Today** counts CPU time per program since midnight, as long as the app is running.
- **Quit ghost browsers** that automated tests left behind. It asks first.
- **Alert on congestion** notifies you when more than twice as many processes as cores have wanted to run for a minute. Turn it on in the View menu.
- **Point at a traveller** to see its program and memory. **Click it** to open the program in the list, with the folder it runs in and what started it.

Everything stays on your Mac. The app makes no network connections.

## Build

You need a Mac with Apple silicon, macOS 15 or later, and Apple's Command Line Tools.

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
| `Kernflughafen --stand` | prints the current measurement as text | |

## Code

Names and comments in the code are German.

| Folder | Contents |
| --- | --- |
| `Sources/Flughafen` | rules without UI: lanes, queues, simulation, names |
| `Sources/Kernflughafen` | measuring, priorities, window and film |
| `Laufwege` | walking paths through the barriers, written in Rattle |
| `Modelle` | Blender scripts for all images |
| `Film` | soundtrack in Rattle and the filming script |

`Laufwege` comes with a proof that no path inside a lane crosses a barrier. The built library is included. If you change `laufwege.rt`, the build asks for a new proof and needs a [Rattle](https://github.com/anthropics/rattle) compiler with a macOS target, which the official repository does not include yet.

## License

[MIT](LICENSE). Program logos belong to their owners. Projects and numbers in the screenshots are made up.
