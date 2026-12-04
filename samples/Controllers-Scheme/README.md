Controllers (Chez Scheme)
=========================

A Chez Scheme port of the `samples/Controllers` C# soft PLC. Chez Scheme acts as the PLC: it reads FACTORY I/O sensors, runs one of the 21 scene controllers, and writes the actuators.

Chez cannot load `Engine IO.dll`, which is a .NET assembly. Instead, `factoryio/engine-io.sls` reimplements Engine I/O in Scheme. It opens the same Win32 shared memory (`EngineIO.MemoryMappedFile.ID`) and mutex (`EngineIO.Mutex.ID`) through Chez's foreign function interface, and it uses the memory layout of `lib/Engine IO.dll`. No .NET runtime is involved.

Requirements
------------

* FACTORY I/O Ultimate Edition (the SDK requires it), with the I/O driver set to **None**.
* 64-bit [Chez Scheme](https://cisco.github.io/ChezScheme/) for Windows: x64 (`ta6nt` or `a6nt`) or ARM64 (`tarm64nt` or `arm64nt`). The FFI declarations assume a 64-bit Windows calling convention, so 32-bit builds (`ti3nt`, `i3nt`) won't work.

Running
-------

Open a scene in FACTORY I/O, then from this directory run:

```
scheme --libdirs . --script run.ss from-a-to-b
```

Scene names can be given in Scheme style (`sorting-station`) or with the C# class name (`SortingStation`). Run with an unknown name to list them all. As in `Program.cs`, the runner switches FACTORY I/O to run mode, scans every 8 ms, and stops on **Escape** or **Ctrl+C**.

| Scheme name | C# class | | Scheme name | C# class |
|---|---|---|---|---|
| from-a-to-b | FromAToB | | level-control | LevelControl |
| from-a-to-b-set-reset | FromAToBSetReset | | palletizer | Palletizer |
| filling-tank | FillingTank | | pick-place-basic | PickPlaceBasic |
| queue-of-items | QueueOfItems | | pick-place-xyz | PickPlaceXYZ |
| assembler | Assembler | | production-line | ProductionLine |
| assembler-analog | AssemblerAnalog | | separating-station | SeparatingStation |
| automated-warehouse | AutomatedWarehouse | | sorting-height-advanced | SortingHeightAdvanced |
| buffer-station | BufferStation | | sorting-height-basic | SortingHeightBasic |
| converge-station | ConvergeStation | | sorting-weight | SortingWeight |
| elevator-advanced | ElevatorAdvanced | | sorting-station | SortingStation |
| elevator-basic | ElevatorBasic | | | |

Layout
------

```
run.ss                      Program.cs: main loop
scenes.sls                  scene registry
scenes/*.sls                Scenes/*.cs: one library per scene
factoryio/engine-io.sls     Engine IO.dll: shared memory, tags, update
factoryio/function-blocks.sls
                            FunctionBlocks.cs: FTRIG RTRIG CTU CTD CTUD TOF TON TP PID,
                            plus a FIFO queue (Queue<T>) and a stopwatch
tests/run-tests.ss          offline tests (no FACTORY I/O needed)
```

From C# to Scheme
-----------------

A controller is a closure. Calling its constructor looks up the tags. The returned procedure is `Execute(elapsedMilliseconds)`:

```scheme
(define (make-from-a-to-b)
  (define-tags
    [conveyor bit "Conveyor" output]       ; MemoryMap.Instance.GetBit("Conveyor", MemoryType.Output)
    [sensor   bit "Sensor"   input])
  (set! conveyor #f)                       ; conveyor.Value = false;
  (lambda (elapsed-ms)
    (set! conveyor sensor)))               ; conveyor.Value = sensor.Value;
```

`define-tags` binds each name as a variable. Reading the name gives the tag's cached value, and `set!` changes it, just like `.Value` in C#. The types are `bit byte short int long float double string datetime timespan`, and the groups are `input output memory`. Tags can also be fetched as handles with `get-bit`, `get-int`, `get-float`, and so on, taking a name or an address, and then read and written with `memory-value` and `memory-value-set!`.

C# `State` enums become plain integers (`State.State10` becomes `10`), and `if / else if` chains on a state become `case`. Function block properties become procedures, for example:

| C# | Scheme |
|---|---|
| `ft.CLK(x); ft.Q` | `(ftrig-clk! ft x) (ftrig-q ft)` |
| `ton.PT = 1000; ton.IN = true; ton.Q` | `(make-ton 1000) (ton-in! ton #t) (ton-q ton)` |
| `pid.CLK(sp, pv, ms); pid.OV` | `(pid-clk! pid sp pv ms) (pid-ov pid)` |
| `queue.Enqueue(x); queue.Dequeue()` | `(fifo-enqueue! q x) (fifo-dequeue! q)` |

`engine-io-update!` behaves like `MemoryMap.Instance.Update()`. Values the program changed since the last update are written to shared memory, and every other value is read from it. Assigning the value a tag already has does nothing, as in C#. Float tags are rounded to single precision, and integer tags are truncated and wrapped the way a C# cast would.

Tests
-----

On operating systems other than Windows, or on Windows with the environment variable `FACTORYIO_SIMULATE=1`, Engine I/O uses an in-process simulated memory map instead of the real shared memory. In that mode, looking up an unknown tag name creates the tag. The test suite uses it to check the memory layout and value conversions, compare every function block with the C# semantics, run all 21 controllers against random sensor input, and step several scenes through their sequences:

```
scheme --libdirs . --script tests/run-tests.ss
```

Notes
-----

* **ElevatorAdvanced**: the C# original queues floor 3 on the rising edge of `At 2` (it tests `rtAt2.Q` twice), so floor-3 items are never fetched correctly. This port uses `At 3`.
* The shared memory layout matches the `Engine IO.dll` in `lib/`. If a future FACTORY I/O release changes the layout, update `block-specs` in `factoryio/engine-io.sls`.
