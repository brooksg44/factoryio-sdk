;;; Scene: Automated Warehouse  (port of Scenes/AutomatedWarehouse.cs)

(library (scenes automated-warehouse)
  (export make-automated-warehouse)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-automated-warehouse)
    (define-tags
      [entry-conveyor  bit "Entry Conveyor"  output]
      [load-conveyor   bit "Load Conveyor"   output]
      [target-position int "Target Position" output]
      [forks-left      bit "Forks Left"      output]
      [lift            bit "Lift"            output]
      [forks-right     bit "Forks Right"     output]
      [moving-x        bit "Moving X"        input]
      [moving-z        bit "Moving Z"        input]
      [at-load         bit "At Load"         input]
      [at-left         bit "At Left"         input]
      [at-middle       bit "At Middle"       input]
      [at-right        bit "At Right"        input])

    (define ft-mov-xz (make-ftrig))
    (define rt-at-load (make-rtrig))
    (define rt-at-left (make-rtrig))
    (define ft-mov-z (make-ftrig))
    (define rt-at-middle (make-rtrig))
    (define rt-at-right (make-rtrig))

    (define current-pos 0)
    (define state 1)

    (set! entry-conveyor #f)
    (set! load-conveyor #f)
    (set! target-position 55)
    (set! forks-left #f)
    (set! lift #f)
    (set! forks-right #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-mov-xz (or moving-x moving-z))
      (rtrig-clk! rt-at-load (not at-load))
      (rtrig-clk! rt-at-left at-left)
      (ftrig-clk! ft-mov-z moving-z)
      (rtrig-clk! rt-at-middle at-middle)
      (rtrig-clk! rt-at-right at-right)

      (case state
        [(0) (set! target-position 55)
             (when (ftrig-q ft-mov-xz) (set! state 1))]
        [(1) ;; waiting for load...
             (unless at-load (set! state 2))]
        [(2) (set! forks-left #t)
             (when (rtrig-q rt-at-left) (set! state 3))]
        [(3) (set! lift #t)
             (when (ftrig-q ft-mov-z) (set! state 4))]
        [(4) (set! forks-left #f)
             (when (rtrig-q rt-at-middle) (set! state 5))]
        [(5) (set! current-pos (+ current-pos 1))
             (set! target-position current-pos)
             (set! state 6)]
        [(6) ;; moving to destination...
             (when (ftrig-q ft-mov-xz) (set! state 7))]
        [(7) (set! forks-right #t)
             (when (rtrig-q rt-at-right) (set! state 8))]
        [(8) (set! lift #f)
             (when (ftrig-q ft-mov-z) (set! state 9))]
        [(9) (set! forks-right #f)
             (when (rtrig-q rt-at-middle) (set! state 0))])

      (set! load-conveyor at-load)
      (set! entry-conveyor load-conveyor))))
