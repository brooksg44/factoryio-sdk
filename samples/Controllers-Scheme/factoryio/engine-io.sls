;;; -*- mode: scheme -*-
;;;----------------------------------------------------------------------------
;;; FACTORY I/O (SDK) - Engine I/O for Chez Scheme
;;;
;;; A pure Chez Scheme re-implementation of lib/Engine IO.dll.  Instead of
;;; hosting .NET, it talks to FACTORY I/O through the same Win32 shared memory
;;; ("EngineIO.MemoryMappedFile.ID") and mutex ("EngineIO.Mutex.ID") that the
;;; .NET assembly uses, via Chez's foreign function interface.
;;;
;;; Shared memory layout (reverse-engineered from Engine IO.dll):
;;;
;;;   [Inputs group][Outputs group][Memories group]
;;;
;;;   Each group holds 10 typed blocks, in this order:
;;;     bit(512) byte(256) short(256) int(256) long(256)
;;;     float(256) double(256) string(256) datetime(256) timespan(256)
;;;
;;;   Each slot in a block is a 137-byte name header followed by the value:
;;;     +0    u8      name length in bytes (max 128)
;;;     +1    u64     name hash (SyncStr.StableHash)
;;;     +9    128 B   name, UTF-16LE
;;;     +137  value   (bit/byte: 1, short: 2, int/float: 4,
;;;                    long/double/datetime/timespan: 8, string: 137)
;;;
;;; Semantics follow the .NET MemoryMap class:
;;;   * memory handles cache their value;
;;;   * (engine-io-update!) synchronises the cache with shared memory while
;;;     holding the mutex: values changed locally since the last update are
;;;     written, every other value is read;
;;;   * setting a value equal to the cached value is a no-op.
;;;
;;; On platforms other than Windows (or when the environment variable
;;; FACTORYIO_SIMULATE is set) a private in-process buffer is used instead.
;;; That "simulated" backend exists so controllers can be loaded and tested
;;; without FACTORY I/O; in it, looking up an unknown tag name creates it.
;;;----------------------------------------------------------------------------

(library (factoryio engine-io)
  (export
    ;; lifetime
    engine-io-open! engine-io-close! engine-io-update! engine-io-backend
    ;; memory handles
    get-memory get-bit get-byte get-short get-int get-long
    get-float get-double get-string get-datetime get-timespan
    memory? memory-group memory-type memory-address memory-name
    memory-value memory-value-set!
    ;; variable-like tags
    define-tag define-tags
    ;; raw shared-memory access (simulation / diagnostics)
    memory-peek memory-poke! slot-name slot-name-set! find-address
    ;; constants
    bit-count byte-count short-count int-count long-count float-count
    double-count string-count datetime-count timespan-count
    memory-map-size)
  (import (chezscheme))

  ;;--------------------------------------------------------------------------
  ;; Layout
  ;;--------------------------------------------------------------------------

  (define map-id   "EngineIO.MemoryMappedFile.ID")
  (define mutex-id "EngineIO.Mutex.ID")
  (define mutex-timeout-ms 1000)

  (define header-size 137)          ; 1 (len) + 8 (hash) + 128 (UTF-16 name)
  (define name-max-bytes 128)
  (define string-max-chars 64)

  (define bit-count 512)
  (define byte-count 256)
  (define short-count 256)
  (define int-count 256)
  (define long-count 256)
  (define float-count 256)
  (define double-count 256)
  (define string-count 256)
  (define datetime-count 256)
  (define timespan-count 256)

  ;; (type element-count value-size), in shared-memory order
  (define block-specs
    `((bit      ,bit-count      1)
      (byte     ,byte-count     1)
      (short    ,short-count    2)
      (int      ,int-count      4)
      (long     ,long-count     8)
      (float    ,float-count    4)
      (double   ,double-count   8)
      (string   ,string-count   ,header-size)
      (datetime ,datetime-count 8)
      (timespan ,timespan-count 8)))

  ;; type -> #(offset-in-group count slot-size)
  (define block-table
    (let loop ([specs block-specs] [offset 0] [acc '()])
      (if (null? specs)
          (reverse acc)
          (let* ([spec (car specs)]
                 [count (cadr spec)]
                 [slot-size (+ header-size (caddr spec))])
            (loop (cdr specs)
                  (+ offset (* count slot-size))
                  (cons (cons (car spec) (vector offset count slot-size)) acc))))))

  (define group-size
    (fold-left (lambda (sum entry)
                 (let ([v (cdr entry)])
                   (+ sum (* (vector-ref v 1) (vector-ref v 2)))))
               0 block-table))

  (define memory-map-size (* 3 group-size))

  (define (group-offset group)
    (case group
      [(input)  0]
      [(output) group-size]
      [(memory) (* 2 group-size)]
      [else (assertion-violation 'engine-io
              "group must be input, output or memory" group)]))

  (define (block-info type)
    (cond
      [(assq type block-table) => cdr]
      [else (assertion-violation 'engine-io "unknown memory type" type)]))

  (define (type-count type) (vector-ref (block-info type) 1))

  (define (slot-offset group type address)
    (let ([info (block-info type)])
      (unless (and (fixnum? address) (fx<= 0 address) (fx< address (vector-ref info 1)))
        (assertion-violation 'engine-io "address out of range" type address))
      (+ (group-offset group) (vector-ref info 0) (* address (vector-ref info 2)))))

  ;;--------------------------------------------------------------------------
  ;; Backends
  ;;--------------------------------------------------------------------------

  (define base 0)                   ; address of the mapped view
  (define backend #f)               ; #f | 'windows | 'simulated
  (define win-map 0)
  (define win-mutex 0)
  (define lock! (lambda () #t))
  (define unlock! (lambda () (void)))
  (define close-backend! (lambda () (void)))

  (define (windows?)
    (let* ([s (symbol->string (machine-type))]
           [n (string-length s)])
      (and (>= n 2) (string=? (substring s (- n 2) n) "nt"))))

  (define (simulate-requested?)
    (let ([v (getenv "FACTORYIO_SIMULATE")])
      (and v (not (string=? v "")) (not (string=? v "0")))))

  (define (engine-io-backend) backend)

  (define (open-windows!)
    (load-shared-object "kernel32.dll")
    (let ([CreateFileMappingW
           (foreign-procedure "CreateFileMappingW"
             (iptr uptr unsigned-32 unsigned-32 unsigned-32 wstring) uptr)]
          [MapViewOfFile
           (foreign-procedure "MapViewOfFile"
             (uptr unsigned-32 unsigned-32 unsigned-32 uptr) uptr)]
          [UnmapViewOfFile (foreign-procedure "UnmapViewOfFile" (uptr) int)]
          [OpenMutexW (foreign-procedure "OpenMutexW" (unsigned-32 int wstring) uptr)]
          [CreateMutexW (foreign-procedure "CreateMutexW" (uptr int wstring) uptr)]
          [WaitForSingleObject
           (foreign-procedure "WaitForSingleObject" (uptr unsigned-32) unsigned-32)]
          [ReleaseMutex (foreign-procedure "ReleaseMutex" (uptr) int)]
          [CloseHandle (foreign-procedure "CloseHandle" (uptr) int)]
          [GetLastError (foreign-procedure "GetLastError" () unsigned-32)])
      (define INVALID_HANDLE_VALUE -1)
      (define PAGE_READWRITE #x04)
      (define FILE_MAP_WRITE #x02)
      (define FILE_MAP_READ  #x04)
      (define SYNCHRONIZE        #x00100000)
      (define MUTEX_MODIFY_STATE #x00000001)
      (define WAIT_OBJECT_0  #x00)
      (define WAIT_ABANDONED #x80)
      ;; MemoryMappedFile.CreateOrOpen(map-id, size)
      (let ([h (CreateFileMappingW INVALID_HANDLE_VALUE 0 PAGE_READWRITE
                 0 memory-map-size map-id)])
        (when (= h 0)
          (error 'engine-io-open! "CreateFileMappingW failed" (GetLastError)))
        (set! win-map h))
      (let ([view (MapViewOfFile win-map (logor FILE_MAP_READ FILE_MAP_WRITE)
                    0 0 memory-map-size)])
        (when (= view 0)
          (CloseHandle win-map)
          (error 'engine-io-open! "MapViewOfFile failed" (GetLastError)))
        (set! base view))
      ;; Mutex.TryOpenExisting(mutex-id) || new Mutex(false, mutex-id)
      (let ([m (OpenMutexW (logor SYNCHRONIZE MUTEX_MODIFY_STATE) 0 mutex-id)])
        (set! win-mutex (if (= m 0) (CreateMutexW 0 0 mutex-id) m))
        (when (= win-mutex 0)
          (error 'engine-io-open! "could not open or create mutex" (GetLastError))))
      (set! lock!
        (lambda ()
          (let ([r (WaitForSingleObject win-mutex mutex-timeout-ms)])
            (or (= r WAIT_OBJECT_0) (= r WAIT_ABANDONED)))))
      (set! unlock! (lambda () (ReleaseMutex win-mutex) (void)))
      (set! close-backend!
        (lambda ()
          (UnmapViewOfFile base)
          (CloseHandle win-map)
          (CloseHandle win-mutex)
          (void)))
      (set! backend 'windows)))

  (define (open-simulated!)
    (let ([p (foreign-alloc memory-map-size)])
      (let loop ([i 0])
        (when (< i memory-map-size)
          (foreign-set! 'unsigned-64 p i 0)
          (loop (+ i 8))))
      (set! base p)
      (set! lock! (lambda () #t))
      (set! unlock! (lambda () (void)))
      (set! close-backend! (lambda () (foreign-free p)))
      (set! backend 'simulated)))

  ;; Opens the shared memory.  Called automatically by the first get-*/update.
  ;; mode: 'auto (default), 'windows or 'simulated.
  (define engine-io-open!
    (case-lambda
      [() (engine-io-open! 'auto)]
      [(mode)
       (unless backend
         (case mode
           [(windows) (open-windows!)]
           [(simulated) (open-simulated!)]
           [(auto) (if (and (windows?) (not (simulate-requested?)))
                       (open-windows!)
                       (open-simulated!))]
           [else (assertion-violation 'engine-io-open! "unknown mode" mode)]))
       backend]))

  (define (ensure-open!) (unless backend (engine-io-open!)))

  ;; MemoryMap.Dispose()
  (define (engine-io-close!)
    (when backend
      (close-backend!)
      (set! backend #f)
      (set! base 0)
      (set! memories '())
      (set! memory-table (make-hashtable equal-hash equal?))))

  (define (with-lock thunk)
    (if (lock!)
        (dynamic-wind void thunk unlock!)
        #f))

  ;;--------------------------------------------------------------------------
  ;; Synchronised strings (names and string values)
  ;;--------------------------------------------------------------------------

  (define hash-mask (- (expt 2 64) 1))

  ;; SyncStr.StableHash
  (define (stable-hash utf16-bytes)
    (let ([n (bytevector-length utf16-bytes)])
      (if (= n 0)
          0
          (let loop ([i 0] [h #x2aaaaaaaaaaaab67])
            (if (>= i n)
                h
                (loop (+ i 2)
                      (bitwise-and
                        (* (+ h (bytevector-u16-ref utf16-bytes i 'little))
                           #x2aaaaaaaaaaaab6f)
                        hash-mask)))))))

  (define (syncstr-read addr)
    (let ([len (min name-max-bytes (foreign-ref 'unsigned-8 addr 0))])
      (if (= len 0)
          ""
          (let ([bv (make-bytevector len)])
            (do ([i 0 (+ i 1)]) ((= i len))
              (bytevector-u8-set! bv i (foreign-ref 'unsigned-8 addr (+ 9 i))))
            (utf16->string bv 'little #t)))))

  (define (syncstr-write! addr s)
    (let* ([bytes (string->utf16 s 'little)]
           [len (min name-max-bytes (bytevector-length bytes))])
      (foreign-set! 'unsigned-8 addr 0 len)
      (foreign-set! 'unsigned-64 addr 1 (stable-hash bytes))
      (do ([i 0 (+ i 1)]) ((= i len))
        (foreign-set! 'unsigned-8 addr (+ 9 i) (bytevector-u8-ref bytes i)))))

  ;;--------------------------------------------------------------------------
  ;; Raw value access
  ;;--------------------------------------------------------------------------

  (define single-bv (make-bytevector 4))

  ;; Round a real to IEEE single precision, as a C# float would be.
  (define (->single x)
    (bytevector-ieee-single-native-set! single-bv 0 (inexact x))
    (bytevector-ieee-single-native-ref single-bv 0))

  (define (->integer who x)
    (cond
      [(and (integer? x) (exact? x)) x]
      [(real? x) (exact (truncate x))]           ; like a C# (int) cast
      [(boolean? x) (if x 1 0)]
      [else (assertion-violation who "not a number" x)]))

  (define (wrap x bits signed?)
    (let* ([m (expt 2 bits)]
           [u (modulo x m)])
      (if (and signed? (>= u (/ m 2))) (- u m) u)))

  ;; Coerce a value to what the C# field type would hold.
  (define (coerce type x)
    (case type
      [(bit) (and x #t)]
      [(byte) (wrap (->integer 'memory-value-set! x) 8 #f)]
      [(short) (wrap (->integer 'memory-value-set! x) 16 #t)]
      [(int) (wrap (->integer 'memory-value-set! x) 32 #t)]
      [(long datetime timespan) (wrap (->integer 'memory-value-set! x) 64 #t)]
      [(float) (->single x)]
      [(double) (inexact x)]
      [(string)
       (let ([s (if (string? x) x (format "~a" x))])
         (if (> (string-length s) string-max-chars)
             (substring s 0 string-max-chars)
             s))]
      [else (assertion-violation 'engine-io "unknown memory type" type)]))

  (define (raw-read type addr)
    (let ([v (+ addr header-size)])
      (case type
        [(bit) (> (foreign-ref 'unsigned-8 v 0) 0)]
        [(byte) (foreign-ref 'unsigned-8 v 0)]
        [(short) (foreign-ref 'integer-16 v 0)]
        [(int) (foreign-ref 'integer-32 v 0)]
        [(long datetime timespan) (foreign-ref 'integer-64 v 0)]
        [(float) (foreign-ref 'single-float v 0)]
        [(double) (foreign-ref 'double-float v 0)]
        [(string) (syncstr-read v)])))

  (define (raw-write! type addr x)
    (let ([v (+ addr header-size)])
      (case type
        [(bit) (foreign-set! 'unsigned-8 v 0 (if x 1 0))]
        [(byte) (foreign-set! 'unsigned-8 v 0 x)]
        [(short) (foreign-set! 'integer-16 v 0 x)]
        [(int) (foreign-set! 'integer-32 v 0 x)]
        [(long datetime timespan) (foreign-set! 'integer-64 v 0 x)]
        [(float) (foreign-set! 'single-float v 0 x)]
        [(double) (foreign-set! 'double-float v 0 x)]
        [(string) (syncstr-write! v x)])))

  (define (slot-addr group type address)
    (ensure-open!)
    (+ base (slot-offset group type address)))

  ;; Name of a slot as currently stored in shared memory.
  (define (slot-name group type address)
    (syncstr-read (slot-addr group type address)))

  ;; Writes a slot's name (FACTORY I/O does this when tags are created).
  (define (slot-name-set! group type address name)
    (let ([addr (slot-addr group type address)])
      (with-lock (lambda () (syncstr-write! addr name)))
      (void)))

  ;; Address of the first slot named `name`, or #f.
  (define (find-address group type name)
    (ensure-open!)
    (let ([n (type-count type)])
      (let loop ([i 0])
        (cond
          [(= i n) #f]
          [(string=? (slot-name group type i) name) i]
          [else (loop (+ i 1))]))))

  (define (resolve-address who group type name-or-address)
    (cond
      [(fixnum? name-or-address) name-or-address]
      [(string? name-or-address)
       (or (find-address group type name-or-address)
           (and (eq? backend 'simulated)
                ;; simulation: behave like FACTORY I/O creating the tag
                (let ([free (find-address group type "")])
                  (and free
                       (begin (slot-name-set! group type free name-or-address)
                              free))))
           (error who
             (format "no ~a ~a tag named ~s (is the scene loaded in FACTORY I/O?)"
                     group type name-or-address)))]
      [else (assertion-violation who "expected a tag name or an address"
              name-or-address)]))

  ;; Reads the current shared-memory value of a slot, bypassing any handle.
  (define (memory-peek group type name-or-address)
    (let ([addr (slot-addr group type
                  (resolve-address 'memory-peek group type name-or-address))])
      (with-lock (lambda () (raw-read type addr)))))

  ;; Writes a slot directly in shared memory, bypassing any handle.
  (define (memory-poke! group type name-or-address value)
    (let ([addr (slot-addr group type
                  (resolve-address 'memory-poke! group type name-or-address))])
      (with-lock (lambda () (raw-write! type addr (coerce type value))))
      (void)))

  ;;--------------------------------------------------------------------------
  ;; Memory handles (MemoryBit, MemoryInt, MemoryFloat, ...)
  ;;--------------------------------------------------------------------------

  (define-record-type memory
    (fields group type address addr (mutable cache) (mutable dirty))
    (protocol (lambda (new)
                (lambda (group type address addr cache)
                  (new group type address addr cache #f)))))

  (define memories '())                          ; every handle handed out
  (define memory-table (make-hashtable equal-hash equal?))   ; (group type address) -> handle

  (define (memory-value m) (memory-cache m))

  ;; Memory<T>.Value setter: only a real change marks the value for writing.
  (define (memory-value-set! m x)
    (let ([v (coerce (memory-type m) x)])
      (unless (equal? v (memory-cache m))
        (memory-cache-set! m v)
        (memory-dirty-set! m #t))))

  (define (memory-name m)
    (syncstr-read (memory-addr m)))

  ;; MemoryMap.GetBit/GetInt/... by name or address.
  ;; group is one of 'input, 'output or 'memory.
  (define (get-memory type name-or-address group)
    (ensure-open!)
    (group-offset group)                        ; validates group
    (block-info type)                           ; validates type
    (let* ([address (resolve-address 'get-memory group type name-or-address)]
           [key (list group type address)])
      (or (hashtable-ref memory-table key #f)
          (let* ([addr (slot-addr group type address)]
                 [initial (let ([cell (with-lock
                                        (lambda () (list (raw-read type addr))))])
                            (if cell (car cell) (raw-read type addr)))]
                 [m (make-memory group type address addr initial)])
            (hashtable-set! memory-table key m)
            (set! memories (cons m memories))
            m))))

  (define (get-bit x group)      (get-memory 'bit x group))
  (define (get-byte x group)     (get-memory 'byte x group))
  (define (get-short x group)    (get-memory 'short x group))
  (define (get-int x group)      (get-memory 'int x group))
  (define (get-long x group)     (get-memory 'long x group))
  (define (get-float x group)    (get-memory 'float x group))
  (define (get-double x group)   (get-memory 'double x group))
  (define (get-string x group)   (get-memory 'string x group))
  (define (get-datetime x group) (get-memory 'datetime x group))
  (define (get-timespan x group) (get-memory 'timespan x group))

  ;; MemoryMap.Update(): write what changed locally, read everything else.
  ;; Returns #f if the mutex could not be acquired within 1 s.
  (define (engine-io-update!)
    (ensure-open!)
    (with-lock
      (lambda ()
        (for-each
          (lambda (m)
            (if (memory-dirty m)
                (begin
                  (raw-write! (memory-type m) (memory-addr m) (memory-cache m))
                  (memory-dirty-set! m #f))
                (memory-cache-set! m (raw-read (memory-type m) (memory-addr m)))))
          memories)
        #t)))

  ;;--------------------------------------------------------------------------
  ;; Tags as variables
  ;;
  ;;   (define-tag conveyor bit "Conveyor" output)
  ;;
  ;; binds `conveyor` so that reading it yields the cached value and
  ;; (set! conveyor #t) changes it, just like conveyor.Value in C#.
  ;;--------------------------------------------------------------------------

  (define-syntax define-tag
    (syntax-rules ()
      [(_ id type name group)
       (begin
         (define handle (get-memory 'type name 'group))
         (define-syntax id
           (identifier-syntax
             [self (memory-value handle)]
             [(set! self e) (memory-value-set! handle e)])))]))

  (define-syntax define-tags
    (syntax-rules ()
      [(_ [id type name group] ...)
       (begin (define-tag id type name group) ...)]))
)
