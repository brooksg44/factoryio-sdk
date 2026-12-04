;;; Scene: Elevator (Basic)  (port of Scenes/ElevatorBasic.cs)

(library (scenes elevator-basic)
  (export make-elevator-basic)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-elevator-basic)
    ;; Actuators
    (define-tags
      [entry-conveyor bit "Entry conveyor" output]
      [exit-conveyor  bit "Exit conveyor"  output]
      [load-left      bit "Load left"      output]
      [load-right     bit "Load right"     output]
      [left-up        bit "Left up"        output]
      [left-slow      bit "Left slow"      output]
      [left-down      bit "Left down"      output]
      [right-up       bit "Right up"       output]
      [right-slow     bit "Right slow"     output]
      [right-down     bit "Right down"     output]
      [conveyor-0     bit "Conveyor 0"     output]
      [conveyor-1     bit "Conveyor 1"     output]
      [conveyor-2     bit "Conveyor 2"     output])

    ;; Sensors
    (define-tags
      [at-left-low-0   bit "At left low 0"   input]
      [at-left-high-0  bit "At left high 0"  input]
      [at-left-low-1   bit "At left low 1"   input]
      [at-left-high-1  bit "At left high 1"  input]
      [at-left-low-2   bit "At left low 2"   input]
      [at-left-high-2  bit "At left high 2"  input]
      [at-right-low-0  bit "At right low 0"  input]
      [at-right-high-0 bit "At right high 0" input]
      [at-right-low-1  bit "At right low 1"  input]
      [at-right-high-1 bit "At right high 1" input]
      [at-right-low-2  bit "At right low 2"  input]
      [at-right-high-2 bit "At right high 2" input]
      [at-entry-left   bit "At entry left"   input]
      [at-entry-0      bit "At entry 0"      input]
      [at-entry-1      bit "At entry 1"      input]
      [at-entry-2      bit "At entry 2"      input]
      [at-exit-0       bit "At exit 0"       input]
      [at-exit-1       bit "At exit 1"       input]
      [at-exit-2       bit "At exit 2"       input]
      [at-exit-right   bit "At exit right"   input]
      [at-exit         bit "At exit"         input])

    (define load-state 0)
    (define unload-state 0)
    (define right-elevator-state 0)
    (define left-elevator-state 0)
    (define left-elevator-floor 0)
    (define right-elevator-floor 0)
    (define conveyor-0-busy #f)
    (define conveyor-1-busy #f)
    (define conveyor-2-busy #f)

    (define ft-at-entry-left (make-ftrig))
    (define ft-at-exit-right (make-ftrig))
    (define ft-at-exit (make-ftrig))
    (define ft-at-entry-0 (make-ftrig))
    (define ft-at-entry-1 (make-ftrig))
    (define ft-at-entry-2 (make-ftrig))
    (define rt-at-exit-0 (make-rtrig))
    (define rt-at-exit-1 (make-rtrig))
    (define rt-at-exit-2 (make-rtrig))
    (define rt-at-exit-right (make-rtrig))

    (set! entry-conveyor #f)
    (set! exit-conveyor #f)
    (set! load-left #f)
    (set! load-right #f)
    (set! left-up #f)
    (set! left-slow #f)
    (set! left-down #f)
    (set! right-up #f)
    (set! right-slow #f)
    (set! right-down #f)
    (set! conveyor-0 #f)
    (set! conveyor-1 #f)
    (set! conveyor-2 #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-at-entry-left (not at-entry-left))
      (ftrig-clk! ft-at-exit-right (not at-exit-right))
      (ftrig-clk! ft-at-exit (not at-exit))
      (ftrig-clk! ft-at-entry-0 (not at-entry-0))
      (ftrig-clk! ft-at-entry-1 (not at-entry-1))
      (ftrig-clk! ft-at-entry-2 (not at-entry-2))
      (rtrig-clk! rt-at-exit-0 (not at-exit-0))
      (rtrig-clk! rt-at-exit-1 (not at-exit-1))
      (rtrig-clk! rt-at-exit-2 (not at-exit-2))
      (rtrig-clk! rt-at-exit-right (not at-exit-right))

      ;; Left elevator: state 0 = idle, 1/2/3 = go to floor 0/1/2
      (case left-elevator-state
        [(0) (set! left-up #f)
             (set! left-slow #f)
             (set! left-down #f)
             (cond
               [(and at-left-low-0 at-left-high-0) (set! left-elevator-floor 0)]
               [(and at-left-low-1 at-left-high-1) (set! left-elevator-floor 1)]
               [(and at-left-low-2 at-left-high-2) (set! left-elevator-floor 2)])]
        [(1) (if (> left-elevator-floor 0)
                 (begin
                   (set! left-slow at-left-high-0)
                   (set! left-down #t)
                   (when (and at-left-low-0 at-left-high-0)
                     (set! left-elevator-state 0)))
                 (set! left-elevator-state 0))]
        [(2) (cond
               [(> left-elevator-floor 1)
                (set! left-slow at-left-high-1)
                (set! left-down #t)
                (when (and at-left-low-1 at-left-high-1)
                  (set! left-elevator-state 0))]
               [(< left-elevator-floor 1)
                (set! left-up #t)
                (set! left-slow at-left-low-1)
                (when (and at-left-low-1 at-left-high-1)
                  (set! left-elevator-state 0))]
               [else (set! left-elevator-state 0)])]
        [(3) (if (< left-elevator-floor 3)
                 (begin
                   (set! left-up #t)
                   (set! left-slow at-left-low-2)
                   (when (and at-left-low-2 at-left-high-2)
                     (set! left-elevator-state 0)))
                 (set! left-elevator-state 0))])

      ;; Right elevator
      (case right-elevator-state
        [(0) (set! right-up #f)
             (set! right-slow #f)
             (set! right-down #f)
             (cond
               [(and at-right-low-0 at-right-high-0) (set! right-elevator-floor 0)]
               [(and at-right-low-1 at-right-high-1) (set! right-elevator-floor 1)]
               [(and at-right-low-2 at-right-high-2) (set! right-elevator-floor 2)])]
        [(1) (if (> right-elevator-floor 0)
                 (begin
                   (set! right-slow at-right-high-0)
                   (set! right-down #t)
                   (when (and at-right-low-0 at-right-high-0)
                     (set! right-elevator-state 0)))
                 (set! right-elevator-state 0))]
        [(2) (cond
               [(> right-elevator-floor 1)
                (set! right-slow at-right-high-1)
                (set! right-down #t)
                (when (and at-right-low-1 at-right-high-1)
                  (set! right-elevator-state 0))]
               [(< right-elevator-floor 1)
                (set! right-up #t)
                (set! right-slow at-right-low-1)
                (when (and at-right-low-1 at-right-high-1)
                  (set! right-elevator-state 0))]
               [else (set! right-elevator-state 0)])]
        [(3) (if (< right-elevator-floor 3)
                 (begin
                   (set! right-up #t)
                   (set! right-slow at-right-low-2)
                   (when (and at-right-low-2 at-right-high-2)
                     (set! right-elevator-state 0)))
                 (set! right-elevator-state 0))])

      ;; Load into conveyors
      (case load-state
        [(0) ;; load into left elevator if any conveyor is free
             (when (or (not conveyor-0-busy) (not conveyor-1-busy) (not conveyor-2-busy))
               (set! entry-conveyor #t)
               (set! load-left #t)
               (when (ftrig-q ft-at-entry-left)
                 (set! entry-conveyor #f)
                 (set! load-left #f)
                 (cond
                   [(not conveyor-0-busy) (set! load-state 1)]
                   [(not conveyor-1-busy) (set! load-state 10)]
                   [(not conveyor-2-busy) (set! load-state 20)])))]
        [(1) ;; send to conveyor 0
             (set! load-left #t)
             (set! conveyor-0 #t)
             (set! conveyor-0-busy #t)
             (when (ftrig-q ft-at-entry-0)
               (set! conveyor-0 #f)
               (set! load-left #f)
               (set! load-state 0))]
        [(10) ;; send to conveyor 1
              (set! left-elevator-state 2)
              (set! load-state 11)]
        [(11) (when (= left-elevator-state 0)       ; stopped at conveyor 1
                (set! conveyor-1 #t)
                (set! conveyor-1-busy #t)
                (set! load-left #t)
                (when (ftrig-q ft-at-entry-1)
                  (set! conveyor-1 #f)
                  (set! load-left #f)
                  (set! left-elevator-state 1)      ; back to floor 0
                  (set! load-state 12)))]
        [(12) (when (= left-elevator-state 0) (set! load-state 0))]
        [(20) ;; send to conveyor 2
              (set! left-elevator-state 3)
              (set! load-state 21)]
        [(21) (when (= left-elevator-state 0)       ; stopped at conveyor 2
                (set! conveyor-2 #t)
                (set! conveyor-2-busy #t)
                (set! load-left #t)
                (when (ftrig-q ft-at-entry-2)
                  (set! conveyor-2 #f)
                  (set! load-left #f)
                  (set! left-elevator-state 1)      ; back to floor 0
                  (set! load-state 22)))]
        [(22) (when (= left-elevator-state 0) (set! load-state 0))])

      ;; Unload from conveyors
      (case unload-state
        [(0) ;; choose where to pick from
             (cond
               [conveyor-0-busy (set! unload-state 1)]
               [conveyor-1-busy (set! unload-state 10)]
               [conveyor-2-busy (set! unload-state 20)])]
        [(1) (set! right-elevator-state 1)          ; to floor 0
             (set! unload-state 2)]
        [(2) (when (= right-elevator-state 0) (set! unload-state 3))]
        [(3) ;; at floor 0: unload
             (set! conveyor-0 #t)
             (set! load-right #t)
             (set! exit-conveyor #t)
             (when (ftrig-q ft-at-exit-right)
               (set! conveyor-0 #f)
               (set! conveyor-0-busy #f)
               (set! load-right #f)
               (set! unload-state 4))]
        [(4) (when (ftrig-q ft-at-exit)
               (set! exit-conveyor #f)
               (set! unload-state 0))]
        [(10) (set! right-elevator-state 2)         ; to floor 1
              (set! unload-state 11)]
        [(11) (when (= right-elevator-state 0) (set! unload-state 12))]
        [(12) ;; at floor 1: load the elevator
              (set! conveyor-1 #t)
              (set! load-right #t)
              (when (rtrig-q rt-at-exit-right)
                (set! conveyor-1 #f)
                (set! conveyor-1-busy #f)
                (set! load-right #f)
                (set! right-elevator-state 1)       ; to floor 0
                (set! unload-state 13))]
        [(13) (when (= right-elevator-state 0) (set! unload-state 14))]
        [(14) ;; at floor 0: unload
              (set! load-right #t)
              (set! exit-conveyor #t)
              (when (ftrig-q ft-at-exit)
                (set! load-right #f)
                (set! exit-conveyor #f)
                (set! unload-state 0))]
        [(20) (set! right-elevator-state 3)         ; to floor 2
              (set! unload-state 21)]
        [(21) (when (= right-elevator-state 0) (set! unload-state 22))]
        [(22) ;; at floor 2: load the elevator
              (set! conveyor-2 #t)
              (set! load-right #t)
              (when (rtrig-q rt-at-exit-right)
                (set! conveyor-2 #f)
                (set! conveyor-2-busy #f)
                (set! load-right #f)
                (set! right-elevator-state 1)       ; to floor 0
                (set! unload-state 23))]
        [(23) (when (= right-elevator-state 0) (set! unload-state 24))]
        [(24) ;; at floor 0: unload
              (set! load-right #t)
              (set! exit-conveyor #t)
              (when (ftrig-q ft-at-exit)
                (set! load-right #f)
                (set! exit-conveyor #f)
                (set! unload-state 0))]))))
