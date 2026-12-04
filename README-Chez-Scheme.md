FACTORY I/O SDK with Chez Scheme
================================

This repository includes a [Chez Scheme](https://cisco.github.io/ChezScheme/) port of the `samples/Controllers` soft PLC, in [`samples/Controllers-Scheme`](samples/Controllers-Scheme). Chez Scheme acts as the PLC: it reads FACTORY I/O sensors, runs one of the 21 scene controllers, and writes the actuators.

How it works
------------

`Engine IO.dll` is a .NET assembly, and Chez Scheme cannot load .NET assemblies. The port does not host .NET at all. Instead, `factoryio/engine-io.sls` reimplements Engine I/O in Scheme. Through Chez's foreign function interface it opens the same Win32 objects that FACTORY I/O uses:

* the shared memory `EngineIO.MemoryMappedFile.ID`, and
* the mutex `EngineIO.Mutex.ID`.

It then reads and writes I/O points using the same memory layout as `lib/Engine IO.dll`. As far as FACTORY I/O can tell, a Scheme program is just another Engine I/O client.

Requirements
------------

* Windows, with FACTORY I/O Ultimate Edition (the SDK requires it).
* In FACTORY I/O, the I/O driver set to **None**.
* 64-bit Chez Scheme for Windows, either:
  * x64: `ta6nt` (threaded) or `a6nt`, or
  * ARM64: `tarm64nt` (threaded) or `arm64nt`.

32-bit builds (`ti3nt`, `i3nt`) are not supported.

Installing Chez Scheme on Windows
---------------------------------

### x64 Windows

Download the Windows installer from the [Chez Scheme releases page](https://github.com/cisco/ChezScheme/releases) and run it. If `scheme` is not found afterwards, add the folder containing `scheme.exe` to your `PATH`.

The x64 build also runs on ARM64 Windows under emulation. That is the quickest route on ARM if you don't want to build from source.

### ARM64 Windows, native (for example, a Parallels VM on Apple silicon)

There is no ARM64 installer, so you build Chez from source. The steps below follow the official [BUILDING](https://github.com/cisco/ChezScheme/blob/main/BUILDING) instructions.

1. **Install Visual Studio 2022, version 17.4 or later.** The free Community edition is fine.
   * Under *Workloads*, select **Desktop development with C++**.
   * Under *Individual components*, make sure both the **ARM64 build tools** and the **x64/x86 build tools** are selected.
2. **Get the source.** Install [Git for Windows](https://git-scm.com/download/win), then run:
   ```
   git clone https://github.com/cisco/ChezScheme.git
   cd ChezScheme
   ```
3. **Build.** From a Command Prompt in the `ChezScheme` folder, run:
   ```
   build.bat tarm64nt /only
   ```
   * `build.bat` finds Visual Studio by itself.
   * `/only` builds just `scheme.exe` and its boot files.
   * The script first builds a portable version of Chez, which it then uses to build the native one, so the build takes a while.
4. **Add it to your PATH.** The result is in `ChezScheme\tarm64nt\bin\tarm64nt`. Add that folder to your `PATH`.
   * Leave `scheme.exe` in place, because it loads its boot files from the build tree.
   * It also needs `vcruntime140.dll`, which Visual Studio installs.
5. **Check it.** Start `scheme` and evaluate `(machine-type)`. It should print `tarm64nt`.

FACTORY I/O itself is an x64 program, so on ARM it runs under emulation. That doesn't matter here, because the shared memory and mutex work between native ARM64 and emulated x64 processes.

If the build fails, the usual cause is missing ARM64 build tools. Open the Visual Studio Installer, choose **Modify**, and add them.

Running a controller
--------------------

Open a scene in FACTORY I/O. Then, from `samples/Controllers-Scheme`, run:

```
scheme --libdirs . --script run.ss from-a-to-b
```

* The runner switches FACTORY I/O to run mode, scans every 8 ms, and stops on **Escape** or **Ctrl+C**.
* Scene names can be written Scheme style (`sorting-station`) or as the C# class name (`SortingStation`).
* Running with an unknown name lists all the scenes.

If the repository lives on the Mac and you are working in a Parallels VM, you can reach it through the shared folder, for example:

```
cd \\Mac\Home\Scheme\factoryio-sdk\samples\Controllers-Scheme
```

Writing your own controller
---------------------------

A controller is a closure. Its constructor looks up the tags, and the procedure it returns is called once per scan with the elapsed milliseconds:

```scheme
(import (chezscheme) (factoryio engine-io))

(define (make-from-a-to-b)
  (define-tags
    [conveyor bit "Conveyor" output]
    [sensor   bit "Sensor"   input])
  (set! conveyor #f)
  (lambda (elapsed-ms)
    (set! conveyor sensor)))
```

`define-tags` binds each tag as a variable. Reading the variable gives the tag's value, and `set!` writes it, like `.Value` in C#. Call `engine-io-update!` each scan, just as you would call `MemoryMap.Instance.Update()`.

Timers, counters, edge triggers and PID are in `(factoryio function-blocks)`. See [`samples/Controllers-Scheme/README.md`](samples/Controllers-Scheme/README.md) for the full API, the list of scenes, and a C#-to-Scheme mapping.

Testing without FACTORY I/O
---------------------------

On macOS or Linux, or on Windows with `FACTORYIO_SIMULATE=1` set, Engine I/O uses an in-process simulated memory map instead of the real shared memory. The test suite runs in that mode, so it needs neither Windows nor FACTORY I/O:

```
cd samples/Controllers-Scheme
scheme --libdirs . --script tests/run-tests.ss
```

On macOS, Homebrew installs Chez Scheme as `chez` (`brew install chezscheme`). Use `chez` in place of `scheme` there, since `scheme` may be MIT Scheme.

Notes
-----

* **Tested so far:** the code has been tested offline with the simulated map. It has not yet been run against a live FACTORY I/O.
* **Memory layout:** the layout matches the `Engine IO.dll` in `lib/`. If a future FACTORY I/O release changes it, update `block-specs` in `samples/Controllers-Scheme/factoryio/engine-io.sls`.
* **ElevatorAdvanced:** the C# sample queues floor 3 on the wrong sensor edge. The Scheme port fixes this.
