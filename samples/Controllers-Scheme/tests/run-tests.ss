;;; -*- mode: scheme -*-
;;; Offline tests: run from samples/Controllers-Scheme with
;;;
;;;   scheme --libdirs . --script tests/run-tests.ss
;;;
;;; Uses the simulated memory map (no FACTORY I/O needed) and a fake clock.

(import (chezscheme)
        (factoryio engine-io)
        (factoryio function-blocks)
        (scenes))

;;----------------------------------------------------------------------------
;; Tiny test harness
;;----------------------------------------------------------------------------

(define passed 0)
(define failed 0)

(define-syntax check
  (syntax-rules ()
    [(_ label expected expr)
     (let ([actual (guard (e [#t (list 'exception (condition-message* e))]) expr)]
           [want expected])
       (if (equal? actual want)
           (set! passed (+ passed 1))
           (begin
             (set! failed (+ failed 1))
             (printf "FAIL ~a: ~s\n  expected ~s\n  got      ~s\n"
                     label 'expr want actual))))]))

(define (condition-message* e)
  (if (message-condition? e) (condition-message e) e))

(define-syntax section
  (syntax-rules ()
    [(_ name body ...) (begin (printf "~a\n" name) body ...)]))

;;----------------------------------------------------------------------------
;; Fake clock and simulated plant
;;----------------------------------------------------------------------------

(define clock 0)
(current-milliseconds (lambda () clock))
(define (advance! ms) (set! clock (+ clock ms)))

(define (fresh-map!)
  (engine-io-close!)
  (engine-io-open! 'simulated))

;; Simulate FACTORY I/O: set sensors, then one PLC scan, then publish outputs.
(define (in! name v) (memory-poke! 'input 'bit name v))
(define (in-int! name v) (memory-poke! 'input 'int name v))
(define (in-float! name v) (memory-poke! 'input 'float name v))
(define (out name) (memory-peek 'output 'bit name))
(define (out-int name) (memory-peek 'output 'int name))
(define (out-float name) (memory-peek 'output 'float name))

(define (scan! controller . ms)
  (let ([ms (if (null? ms) 8 (car ms))])
    (advance! ms)
    (engine-io-update!)
    (controller ms)
    (engine-io-update!)))

(define (scans! controller n)
  (do ([i 0 (+ i 1)]) ((= i n)) (scan! controller)))

;;----------------------------------------------------------------------------
;; Engine I/O
;;----------------------------------------------------------------------------

(section "engine-io"
  (fresh-map!)
  (check "backend" 'simulated (engine-io-backend))
  ;; 3 groups x 432384 bytes, as computed from Engine IO.dll's block sizes
  (check "map size" 1297152 memory-map-size)

  (slot-name-set! 'input 'bit 3 "Sensor")
  (check "name round-trip" "Sensor" (slot-name 'input 'bit 3))
  (check "find by name" 3 (find-address 'input 'bit "Sensor"))
  (check "same name, other group" #f (find-address 'output 'bit "Sensor"))

  (let ([s (get-bit "Sensor" 'input)]
        [s2 (get-bit 3 'input)])
    (check "same handle by name/address" #t (eq? s s2))
    (check "initial value" #f (memory-value s))
    (memory-poke! 'input 'bit 3 #t)
    (check "cached until update" #f (memory-value s))
    (engine-io-update!)
    (check "read on update" #t (memory-value s)))

  ;; local writes win over shared memory exactly once
  (let ([m (get-int 10 'output)])
    (memory-value-set! m 42)
    (memory-poke! 'output 'int 10 7)
    (engine-io-update!)
    (check "dirty value written" 42 (memory-peek 'output 'int 10))
    (memory-poke! 'output 'int 10 9)
    (engine-io-update!)
    (check "clean value read back" 9 (memory-value m)))

  (let ([f (get-float 0 'output)] [d (get-double 0 'memory)]
        [sh (get-short 0 'output)] [b (get-byte 0 'output)]
        [str (get-string 0 'memory)] [l (get-long 0 'input)])
    (memory-value-set! f 8.3)
    (memory-value-set! d 8.3)
    (memory-value-set! sh 40000)
    (memory-value-set! b 300)
    (memory-value-set! str "hello, Factory I/O")
    (memory-value-set! l (- (expt 2 40)))
    (engine-io-update!)
    (check "float is single precision" 8.300000190734863 (memory-peek 'output 'float 0))
    (check "double" 8.3 (memory-peek 'memory 'double 0))
    (check "short wraps like C#" -25536 (memory-peek 'output 'short 0))
    (check "byte wraps like C#" 44 (memory-peek 'output 'byte 0))
    (check "string" "hello, Factory I/O" (memory-peek 'memory 'string 0))
    (check "long" (- (expt 2 40)) (memory-peek 'input 'long 0)))

  (let ()
    (define-tags [counter int "Counter" output]
                 [level float "Level" input])
    (set! counter (+ counter 3))
    (set! counter (+ counter 1.9))          ; (int) truncation
    (in-float! "Level" 2.5)
    (engine-io-update!)
    (check "define-tags write" 4 (out-int "Counter"))
    (check "define-tags read" 2.5 level))

  (check "unknown tag on Windows-style lookup"
         #t
         (guard (e [#t #t]) (get-bit 9999 'input) #f)))

;;----------------------------------------------------------------------------
;; Function blocks
;;----------------------------------------------------------------------------

(section "function-blocks"
  (let ([ft (make-ftrig)])
    (ftrig-clk! ft #t) (check "ftrig rise" #f (ftrig-q ft))
    (ftrig-clk! ft #f) (check "ftrig fall" #t (ftrig-q ft))
    (ftrig-clk! ft #f) (check "ftrig once" #f (ftrig-q ft)))

  (let ([rt (make-rtrig)])
    ;; clk starts true, so an initially-true input is not an edge
    (rtrig-clk! rt #t) (check "rtrig initial true" #f (rtrig-q rt))
    (rtrig-clk! rt #f) (check "rtrig low" #f (rtrig-q rt))
    (rtrig-clk! rt #t) (check "rtrig rise" #t (rtrig-q rt))
    (rtrig-clk! rt #t) (check "rtrig once" #f (rtrig-q rt)))

  (let ([c (make-ctu 2)])
    (ctu-cu! c #t) (ctu-cu! c #f) (ctu-cu! c #t) (ctu-cu! c #f) (ctu-cu! c #t)
    (check "ctu limited to pv" 2 (ctu-cv c))
    (check "ctu q" #t (ctu-q c))
    (ctu-reset! c #t)
    (check "ctu reset" 0 (ctu-cv c)))

  (let ([c (make-ctd 2)])
    (ctd-load! c #t) (ctd-load! c #f)
    (ctd-cd! c #t) (ctd-cd! c #f) (ctd-cd! c #t)
    (check "ctd cv" 0 (ctd-cv c))
    (check "ctd q" #t (ctd-q c)))

  (let ([c (make-ctud 3)])
    (ctud-cu! c #t) (ctud-cu! c #f) (ctud-cu! c #t)
    (ctud-cd! c #t)
    (check "ctud cv" 1 (ctud-cv c)))

  (let ([t (make-ton 1000)])
    (ton-in! t #t)
    (advance! 600)  (check "ton not yet" #f (ton-q t))
    (check "ton et" 600 (ton-et t))
    (advance! 500)  (check "ton done" #t (ton-q t))
    (check "ton et clamps" 1000 (ton-et t))
    (ton-in! t #f)  (check "ton reset" #f (ton-q t)))

  (let ([t (make-tof 1000)])
    (tof-in! t #t)  (check "tof on" #t (tof-q t))
    (tof-in! t #f)
    (advance! 500)  (check "tof holds" #t (tof-q t))
    (advance! 600)  (check "tof off" #f (tof-q t))
    (check "tof et" 1000 (tof-et t)))

  (let ([t (make-tp 1000)])
    (tp-in! t #t)   (check "tp pulse" #t (tp-q t))
    (tp-in! t #f)
    (advance! 500)  (check "tp ignores input" #t (tp-q t))
    (advance! 600)  (check "tp ends" #f (tp-q t)))

  (let ([p (make-pid 10 0.35 0)])
    (pid-cv-low-set! p 0.0)
    (pid-cv-high-set! p 10.0)
    (pid-clk! p 5.0 0.0 100)
    (check "pid clamps high" 10.0 (pid-ov p))
    (pid-clk! p 0.0 5.0 100)
    (check "pid clamps low" 0.0 (pid-ov p)))

  (let ([q (make-fifo)])
    (fifo-enqueue! q 'a) (fifo-enqueue! q 'b)
    (check "fifo order" 'a (fifo-dequeue! q))
    (fifo-enqueue! q 'c)
    (check "fifo count" 2 (fifo-count q))
    (check "fifo order 2" 'b (fifo-dequeue! q))))

;;----------------------------------------------------------------------------
;; Scenes: every controller runs with randomly toggling sensors
;;----------------------------------------------------------------------------

(section "scenes (smoke)"
  (for-each
    (lambda (scene)
      (fresh-map!)
      (let ([controller ((scene-constructor scene))])
        (check (scene-class scene) 'ok
          (parameterize ([current-output-port (open-output-string)])
            (do ([i 0 (+ i 1)]) ((= i 400) 'ok)
              ;; flip random input bits / ints / floats among named tags
              (let ([a (random 40)])
                (memory-poke! 'input 'bit a (zero? (random 2)))
                (memory-poke! 'input 'int (random 4) (random 6))
                (memory-poke! 'input 'float (random 4) (random 10.0)))
              (scan! controller (+ 1 (random 50))))))))
    scenes))

;;----------------------------------------------------------------------------
;; Scenes: behaviour
;;----------------------------------------------------------------------------

(define (make name) ((scene-constructor (find-scene name))))

(section "from-a-to-b"
  (fresh-map!)
  (let ([c (make "FromAToB")])
    (in! "Sensor" #f) (scan! c)
    (check "off" #f (out "Conveyor"))
    (in! "Sensor" #t) (scan! c)
    (check "on" #t (out "Conveyor"))))

(section "from-a-to-b-set-reset"
  (fresh-map!)
  (let ([c (make "from-a-to-b-set-reset")])
    (in! "Sensor A" #t) (in! "Sensor B" #t) (scan! c)
    (check "idle" #f (out "Conveyor"))
    (in! "Sensor A" #f) (scan! c)
    (check "set" #t (out "Conveyor"))
    (in! "Sensor A" #t) (scan! c)
    (check "latched" #t (out "Conveyor"))
    (in! "Sensor B" #f) (scan! c)
    (check "reset" #f (out "Conveyor"))))

(section "filling-tank"
  (fresh-map!)
  (let ([c (make "filling-tank")])
    (in! "Discharge" #t)
    (in! "Fill" #t) (scan! c)
    (check "filling" #t (out "Fill valve"))
    (check "light" #t (out "Filling"))
    (in! "Fill" #f) (scan! c)                    ; off-delay starts now
    (scan! c 3000)
    (check "still filling" #t (out "Fill valve"))
    (check "timer" 5 (out-int "Timer"))
    (scan! c 6000)
    (check "stopped" #f (out "Fill valve"))))

(section "level-control"
  (fresh-map!)
  (let ([c (make "level-control")])
    (in-float! "Setpoint" 5.0)
    (in-float! "Level meter" 2.0)
    (parameterize ([current-output-port (open-output-string)])
      (scan! c 100))
    (check "valve saturates" 10.0 (out-float "Fill valve"))
    (check "SP display" 150 (out-int "SP"))
    (check "PV display" 60 (out-int "PV"))))

(section "sorting-station"
  (fresh-map!)
  (let ([c (make "sorting-station")])
    (in! "At exit" #t)
    (in-int! "Vision sensor" 0) (scan! c)
    (check "feeding" #t (out "Entry conveyor"))
    (in-int! "Vision sensor" 4) (scan! c)       ; green -> sorter 2
    (scan! c)
    (check "sorter 2" #t (out "Sorter 2 turn"))
    (check "sorter 1 idle" #f (out "Sorter 1 turn"))
    (in! "At exit" #f) (scan! c) (in! "At exit" #t) (scan! c)
    (scan! c)                                   ; state 0 drives outputs next scan
    (check "back to idle" #f (out "Sorter 2 turn"))))

(section "pick-place-basic"
  (fresh-map!)
  (let ([c (make "pick-place-basic")])
    (scan! c)
    (check "entry running" #t (out "Entry conveyor"))
    (in! "Item at entry" #t) (scan! c)
    (check "entry stops" #f (out "Entry conveyor"))
    (scan! c)
    (check "lowers Z" #t (out "Move Z"))
    (in! "Item detected" #t) (scan! c)
    (scan! c)
    (check "grabs" #t (out "Grab"))
    (check "raises Z" #f (out "Move Z"))))

(section "elevator-advanced (floor 3 queue)"
  (fresh-map!)
  (let ([c (make "elevator-advanced")])
    (parameterize ([current-output-port (open-output-string)])
      ;; sensors are normally-closed style: true = clear
      (for-each (lambda (n) (in! n #t)) '("At 1" "At 2" "At 3" "At elevator" "At entry" "At exit"))
      (in! "At 0 (low)" #t) (in! "At 0 (high)" #t)
      (scans! c 2)
      ;; an item arrives at floor 3 only
      (in! "At 3" #f) (scan! c)
      (check "conveyor 3 stops" #f (out "Conveyor 3"))
      (check "floor 2 untouched" #t (out "Conveyor 2"))
      ;; load the empty box so the elevator starts fetching
      (in! "At elevator" #f) (scan! c)
      (in! "At entry" #f) (scan! c) (in! "At entry" #t) (scan! c)
      (scan! c)
      (check "goes up to floor 3" #t (out "Up")))))

;;----------------------------------------------------------------------------

(engine-io-close!)
(printf "\n~a passed, ~a failed\n" passed failed)
(exit (if (= failed 0) 0 1))
