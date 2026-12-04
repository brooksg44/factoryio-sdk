;;; Scene: Converge Station  (port of Scenes/ConvergeStation.cs)

(library (scenes converge-station)
  (export make-converge-station)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-converge-station)
    (define-tags
      [conveyor-1       bit "Conveyor 1"       output]
      [conveyor-2       bit "Conveyor 2"       output]
      [load-1           bit "Load 1"           output]
      [transfer-left-1  bit "Transfer left 1"  output]
      [load-2           bit "Load 2"           output]
      [transfer-left-2  bit "Transfer left 2"  output]
      [exit-conveyor    bit "Exit conveyor"    output]
      [at-entry-2       bit "At entry 2"       input]
      [at-transfer-2    bit "At transfer 2"    input]
      [at-entry-1       bit "At entry 1"       input]
      [at-transfer-1    bit "At transfer 1"    input]
      [at-exit          bit "At exit"          input])

    (define mng-state 0)
    (define trf-state-1 0)
    (define trf-state-2 0)
    (define do-transfer-1 #f)
    (define do-transfer-2 #f)

    (define rt-at-entry-1 (make-rtrig))
    (define rt-at-entry-2 (make-rtrig))
    (define rt-at-exit (make-rtrig))
    (define ft-at-exit (make-ftrig))

    (set! conveyor-1 #f)
    (set! conveyor-2 #f)
    (set! load-1 #f)
    (set! transfer-left-1 #f)
    (set! load-2 #f)
    (set! transfer-left-2 #f)
    (set! exit-conveyor #f)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-at-entry-1 at-entry-1)
      (rtrig-clk! rt-at-entry-2 at-entry-2)
      (rtrig-clk! rt-at-exit at-exit)
      (ftrig-clk! ft-at-exit at-exit)

      ;; Master controller
      (case mng-state
        [(0) (cond
               [at-entry-1 (set! mng-state 1)]
               [at-entry-2 (set! mng-state 2)])]
        [(1) (set! do-transfer-1 #t)
             (when (ftrig-q ft-at-exit) (set! mng-state 0))]
        [(2) (set! do-transfer-2 #t)
             (when (ftrig-q ft-at-exit) (set! mng-state 0))])

      ;; Transfer 1
      (when do-transfer-1
        (case trf-state-1
          [(0) (set! load-1 #f)
               (when at-entry-1 (set! trf-state-1 1))]
          [(1) (set! load-1 #t)
               (when (ftrig-q ft-at-exit)
                 (set! do-transfer-1 #f)
                 (set! trf-state-1 0))]))

      ;; Transfer 2
      (when do-transfer-2
        (case trf-state-2
          [(0) (set! load-2 #f)
               (when at-entry-2 (set! trf-state-2 1))]
          [(1) (set! load-2 #t)
               (when at-transfer-2 (set! trf-state-2 2))]
          [(2) (set! load-2 #f)
               (set! transfer-left-1 #t)
               (set! transfer-left-2 #t)
               (when at-transfer-1 (set! trf-state-2 3))]
          [(3) (set! load-1 #t)
               (set! transfer-left-1 #f)
               (set! transfer-left-2 #f)
               (when (ftrig-q ft-at-exit)
                 (set! do-transfer-2 #f)
                 (set! trf-state-2 0))]))

      (set! conveyor-1 (or (not at-entry-1) (and load-1 do-transfer-1)))
      (set! conveyor-2 (or (not at-entry-2) load-2))
      (set! exit-conveyor (or at-exit load-1)))))
