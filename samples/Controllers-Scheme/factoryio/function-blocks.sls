;;; -*- mode: scheme -*-
;;;----------------------------------------------------------------------------
;;; FACTORY I/O (SDK) - IEC 61131-3 style function blocks for Chez Scheme
;;;
;;; Port of samples/Controllers/FunctionBlocks.cs.  Each C# class becomes a
;;; record; C# property setters become `-set!` procedures (TON.IN = x  ==>
;;; (ton-in! t x)) and getters become accessors (TON.Q  ==>  (ton-q t)).
;;;
;;; Timers read the clock through the `current-milliseconds` parameter, so
;;; tests can substitute a fake clock.
;;;----------------------------------------------------------------------------

(library (factoryio function-blocks)
  (export
    current-milliseconds
    ;; stopwatch (System.Diagnostics.Stopwatch)
    make-stopwatch stopwatch-start! stopwatch-stop! stopwatch-reset!
    stopwatch-restart! stopwatch-running? stopwatch-elapsed-ms
    ;; triggers
    make-ftrig ftrig? ftrig-clk! ftrig-q
    make-rtrig rtrig? rtrig-clk! rtrig-q
    ;; counters
    make-ctu ctu? ctu-cu! ctu-reset! ctu-pv ctu-pv-set! ctu-q ctu-cv
    make-ctd ctd? ctd-cd! ctd-load! ctd-pv-set! ctd-q ctd-cv
    make-ctud ctud? ctud-cu! ctud-cd! ctud-reset! ctud-load! ctud-pv-set!
    ctud-qu ctud-qd ctud-cv
    ;; timers
    make-tof tof? tof-pt-set! tof-in! tof-q tof-et
    make-ton ton? ton-pt ton-pt-set! ton-in! ton-q ton-et
    make-tp tp? tp-pt-set! tp-in! tp-q tp-et
    ;; control
    make-pid pid? pid-clk! pid-sp pid-pv pid-ov
    pid-kp pid-kp-set! pid-ki pid-ki-set! pid-kd pid-kd-set!
    pid-cv-low pid-cv-low-set! pid-cv-high pid-cv-high-set!
    ;; helpers
    ->int
    make-fifo fifo? fifo-enqueue! fifo-dequeue! fifo-count)
  (import (chezscheme))

  ;;--------------------------------------------------------------------------
  ;; Clock and stopwatch
  ;;--------------------------------------------------------------------------

  (define (monotonic-ms)
    (let ([t (current-time 'time-monotonic)])
      (+ (* (time-second t) 1000.0) (/ (time-nanosecond t) 1e6))))

  ;; A thunk returning the current time in (possibly fractional) milliseconds.
  (define current-milliseconds (make-parameter monotonic-ms))

  (define (now) ((current-milliseconds)))

  (define-record-type stopwatch
    (fields (mutable running?) (mutable started) (mutable accumulated))
    (protocol (lambda (new) (lambda () (new #f 0 0)))))

  (define (stopwatch-start! sw)
    (unless (stopwatch-running? sw)
      (stopwatch-started-set! sw (now))
      (stopwatch-running?-set! sw #t)))

  (define (stopwatch-stop! sw)
    (when (stopwatch-running? sw)
      (stopwatch-accumulated-set! sw
        (+ (stopwatch-accumulated sw) (- (now) (stopwatch-started sw))))
      (stopwatch-running?-set! sw #f)))

  (define (stopwatch-reset! sw)
    (stopwatch-running?-set! sw #f)
    (stopwatch-accumulated-set! sw 0))

  (define (stopwatch-restart! sw)
    (stopwatch-reset! sw)
    (stopwatch-start! sw))

  ;; Elapsed time in milliseconds (a real, like Elapsed.TotalMilliseconds).
  (define (stopwatch-elapsed-ms sw)
    (if (stopwatch-running? sw)
        (+ (stopwatch-accumulated sw) (- (now) (stopwatch-started sw)))
        (stopwatch-accumulated sw)))

  ;; C# (int) cast: truncate toward zero.
  (define (->int x)
    (if (and (integer? x) (exact? x)) x (exact (truncate x))))

  ;;--------------------------------------------------------------------------
  ;; Triggers
  ;;--------------------------------------------------------------------------

  ;; Falling edge detection.
  (define-record-type ftrig
    (fields (mutable clk) (mutable q))
    (protocol (lambda (new) (lambda () (new #f #f)))))

  (define (ftrig-clk! t val)
    (ftrig-q-set! t (and (ftrig-clk t) (not val)))
    (ftrig-clk-set! t val))

  ;; Rising edge detection.  Starts with clk = q = true, exactly like the C#.
  (define-record-type rtrig
    (fields (mutable clk) (mutable q))
    (protocol (lambda (new) (lambda () (new #t #t)))))

  (define (rtrig-clk! t val)
    (rtrig-q-set! t (and (not (rtrig-clk t)) val))
    (rtrig-clk-set! t val))

  ;;--------------------------------------------------------------------------
  ;; Counters
  ;;--------------------------------------------------------------------------

  ;; Up counter.
  (define-record-type ctu
    (fields (mutable cu) (mutable reset) (mutable count) (mutable pv))
    (protocol (lambda (new)
                (case-lambda
                  [() (new #f #f 0 0)]
                  [(pv) (new #f #f 0 pv)]))))

  (define (ctu-cv c) (if (ctu-reset c) 0 (ctu-count c)))
  (define (ctu-q c) (and (>= (ctu-cv c) (ctu-pv c)) (> (ctu-pv c) 0)))

  (define (ctu-cu! c val)
    (when (and (not (ctu-cu c)) val (not (ctu-reset c)) (< (ctu-cv c) (ctu-pv c)))
      (ctu-count-set! c (+ (ctu-count c) 1)))
    (ctu-cu-set! c val))

  (define (ctu-reset! c val)
    (when val (ctu-count-set! c 0))
    (ctu-reset-set! c val))

  ;; Down counter.
  (define-record-type ctd
    (fields (mutable cd) (mutable load) (mutable count) (mutable pv))
    (protocol (lambda (new)
                (case-lambda
                  [() (new #f #f 0 0)]
                  [(pv) (new #f #f 0 pv)]))))

  (define (ctd-cv c) (if (ctd-load c) (ctd-pv c) (ctd-count c)))
  (define (ctd-q c) (and (<= (ctd-cv c) 0) (> (ctd-pv c) 0)))

  (define (ctd-cd! c val)
    (when (and (not (ctd-cd c)) val (not (ctd-load c)) (> (ctd-cv c) 0))
      (ctd-count-set! c (- (ctd-count c) 1)))
    (ctd-cd-set! c val))

  (define (ctd-load! c val)
    (when val (ctd-count-set! c (ctd-pv c)))
    (ctd-load-set! c val))

  ;; Up/down counter.
  (define-record-type ctud
    (fields (mutable cu) (mutable cd) (mutable reset) (mutable load)
            (mutable count) (mutable pv))
    (protocol (lambda (new)
                (case-lambda
                  [() (new #f #f #f #f 0 0)]
                  [(pv) (new #f #f #f #f 0 pv)]))))

  (define (ctud-cv c) (if (ctud-reset c) 0 (ctud-count c)))
  (define (ctud-qu c) (and (>= (ctud-cv c) (ctud-pv c)) (> (ctud-pv c) 0)))
  (define (ctud-qd c) (and (<= (ctud-cv c) 0) (> (ctud-pv c) 0)))

  (define (ctud-cu! c val)
    (when (and (not (ctud-cu c)) val (not (ctud-reset c)) (< (ctud-cv c) (ctud-pv c)))
      (ctud-count-set! c (+ (ctud-count c) 1)))
    (ctud-cu-set! c val))

  (define (ctud-cd! c val)
    (when (and (not (ctud-cd c)) val (not (ctud-load c)) (not (ctud-qd c)))
      (ctud-count-set! c (- (ctud-count c) 1)))
    (ctud-cd-set! c val))

  (define (ctud-reset! c val)
    (when val (ctud-count-set! c 0))
    (ctud-reset-set! c val))

  (define (ctud-load! c val)
    (when val (ctud-count-set! c (ctud-pv c)))
    (ctud-load-set! c val))

  ;;--------------------------------------------------------------------------
  ;; Timers
  ;;--------------------------------------------------------------------------

  ;; Off delay timer.
  (define-record-type tof
    (fields sw (mutable input) (mutable q-state) (mutable et-state) (mutable pt))
    (protocol (lambda (new)
                (case-lambda
                  [() (new (make-stopwatch) #f #f 0 0)]
                  [(pt) (new (make-stopwatch) #f #f 0 pt)]))))

  (define (tof-check! t)
    (tof-et-state-set! t (->int (stopwatch-elapsed-ms (tof-sw t))))
    (when (> (tof-et-state t) (tof-pt t))
      (tof-q-state-set! t #f)
      (tof-et-state-set! t (tof-pt t))))

  (define (tof-in! t val)
    (when (and (not (tof-input t)) val)
      (stopwatch-reset! (tof-sw t))
      (tof-q-state-set! t #t))
    (when (and (tof-input t) (not val))
      (stopwatch-start! (tof-sw t)))
    (tof-input-set! t val))

  (define (tof-q t) (tof-check! t) (tof-q-state t))
  (define (tof-et t) (tof-check! t) (tof-et-state t))

  ;; On delay timer.
  (define-record-type ton
    (fields sw (mutable input) (mutable pt))
    (protocol (lambda (new)
                (case-lambda
                  [() (new (make-stopwatch) #f 0)]
                  [(pt) (new (make-stopwatch) #f pt)]))))

  (define (ton-in! t val)
    (when (and val (not (ton-input t)))
      (stopwatch-start! (ton-sw t)))
    (when (and (not val) (ton-input t))
      (stopwatch-reset! (ton-sw t)))
    (ton-input-set! t val))

  (define (ton-q t) (> (stopwatch-elapsed-ms (ton-sw t)) (ton-pt t)))
  (define (ton-et t)
    (if (ton-q t) (ton-pt t) (->int (stopwatch-elapsed-ms (ton-sw t)))))

  ;; Pulse timer.
  (define-record-type tp
    (fields sw (mutable input) (mutable et-state) (mutable pt))
    (protocol (lambda (new)
                (case-lambda
                  [() (new (make-stopwatch) #f 0 0)]
                  [(pt) (new (make-stopwatch) #f 0 pt)]))))

  (define (tp-check! t)
    (let ([sw (tp-sw t)])
      (when (stopwatch-running? sw)
        (tp-et-state-set! t (->int (stopwatch-elapsed-ms sw))))
      (when (> (tp-et-state t) (tp-pt t))
        (stopwatch-reset! sw)
        (tp-et-state-set! t (tp-pt t)))))

  (define (tp-in! t val)
    (let ([sw (tp-sw t)])
      (unless (stopwatch-running? sw)
        (when (and (not (tp-input t)) val)
          (stopwatch-start! sw))
        (when (and (tp-input t) (not val) (not (stopwatch-running? sw)))
          (tp-et-state-set! t 0))
        (tp-input-set! t val))))

  (define (tp-q t) (tp-check! t) (stopwatch-running? (tp-sw t)))
  (define (tp-et t) (tp-check! t) (tp-et-state t))

  ;;--------------------------------------------------------------------------
  ;; FIFO queue (System.Collections.Generic.Queue<T>)
  ;;--------------------------------------------------------------------------

  (define-record-type fifo
    (fields (mutable front) (mutable back))
    (protocol (lambda (new) (lambda () (new '() '())))))

  (define (fifo-enqueue! q x)
    (fifo-back-set! q (cons x (fifo-back q))))

  (define (fifo-dequeue! q)
    (when (null? (fifo-front q))
      (when (null? (fifo-back q))
        (error 'fifo-dequeue! "queue is empty"))
      (fifo-front-set! q (reverse (fifo-back q)))
      (fifo-back-set! q '()))
    (let ([x (car (fifo-front q))])
      (fifo-front-set! q (cdr (fifo-front q)))
      x))

  (define (fifo-count q)
    (+ (length (fifo-front q)) (length (fifo-back q))))

  ;;--------------------------------------------------------------------------
  ;; PID controller
  ;;--------------------------------------------------------------------------

  (define-record-type pid
    (fields (mutable i-term) (mutable prv-pv)
            (mutable sp) (mutable pv) (mutable ov)
            (mutable kp) (mutable ki) (mutable kd)
            (mutable cv-low) (mutable cv-high))
    (protocol (lambda (new)
                (case-lambda
                  [() (new 0.0 0.0 0.0 0.0 0.0 1.0 0.0 0.0
                           (- (greatest-double)) (greatest-double))]
                  [(kp ki kd)
                   (new 0.0 0.0 0.0 0.0 0.0
                        (inexact kp) (inexact ki) (inexact kd)
                        (- (greatest-double)) (greatest-double))]))))

  (define (greatest-double) 1.7976931348623157e308)

  (define (clamp x lo hi) (max lo (min hi x)))

  (define (pid-clk! p sp pv elapsed-ms)
    (let* ([sp (inexact sp)]
           [pv (inexact pv)]
           [dt (* elapsed-ms 0.001)]                       ; ms -> s
           [err (- sp pv)]
           ;; derivative on measurement removes derivative kick
           [d-err (if (= dt 0.0) 0.0 (/ (- (pid-prv-pv p) pv) dt))])
      (pid-sp-set! p sp)
      (pid-pv-set! p pv)
      (pid-prv-pv-set! p pv)
      ;; Ki inside the integral gives softer tuning changes
      (pid-i-term-set! p (+ (pid-i-term p) (* err dt (pid-ki p))))
      ;; clamp for reset windup
      (pid-i-term-set! p (clamp (pid-i-term p) (pid-cv-low p) (pid-cv-high p)))
      (when (= (pid-ki p) 0.0) (pid-i-term-set! p 0.0))
      (pid-ov-set! p (clamp (+ (* (pid-kp p) err) (pid-i-term p) (* (pid-kd p) d-err))
                            (pid-cv-low p) (pid-cv-high p)))))
)
