;;; Scene: Pick & Place (Basic)  (port of Scenes/PickPlaceBasic.cs)

(library (scenes pick-place-basic)
  (export make-pick-place-basic)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-pick-place-basic)
    (define-tags
      [move-z          bit "Move Z"         output]
      [move-x          bit "Move X"         output]
      [grab            bit "Grab"           output]
      [entry-conveyor  bit "Entry conveyor" output]
      [exit-conveyor   bit "Exit conveyor"  output]
      [counter-display int "Counter"        output]
      [moving-z        bit "Moving Z"       input]
      [moving-x        bit "Moving X"       input]
      [item-detected   bit "Item detected"  input]
      [item-at-entry   bit "Item at entry"  input]
      [item-at-exit    bit "Item at exit"   input])

    (define ft-moving-z (make-ftrig))
    (define ft-moving-x (make-ftrig))
    (define rt-item-at-entry (make-rtrig))
    (define rt-item-at-exit (make-rtrig))
    (define rt-item-detected (make-rtrig))
    (define ft-mxmz (make-ftrig))

    (define state 0)
    (define counter 0)

    (set! move-z #f)
    (set! move-x #f)
    (set! grab #f)
    (set! entry-conveyor #t)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-moving-z moving-z)
      (ftrig-clk! ft-moving-x moving-x)
      (rtrig-clk! rt-item-at-entry item-at-entry)
      (rtrig-clk! rt-item-at-exit item-at-exit)
      (rtrig-clk! rt-item-detected item-detected)
      (ftrig-clk! ft-mxmz (and moving-z moving-x))

      (case state
        [(0) (when item-at-entry (set! state 1))]
        [(1) (set! move-z #t)
             (when (rtrig-q rt-item-detected) (set! state 2))]
        [(2) (set! grab #t)
             (set! move-z #f)
             (when (ftrig-q ft-moving-z) (set! state 3))]
        [(3) (set! move-x #t)
             (when (ftrig-q ft-moving-x)
               (set! entry-conveyor #t)
               (set! exit-conveyor #f)
               (set! state 4))]
        [(4) (set! move-z #t)
             (when (rtrig-q rt-item-at-exit) (set! state 5))]
        [(5) (set! grab #f)
             (set! move-z #f)
             (when (ftrig-q ft-moving-z)
               (set! counter (+ counter 1))
               (set! exit-conveyor #t)
               (set! state 6))]
        [(6) (set! move-x #f)
             (when (ftrig-q ft-moving-x) (set! state 0))])

      (set! counter-display counter)

      (when (rtrig-q rt-item-at-entry)
        (set! entry-conveyor #f)))))
