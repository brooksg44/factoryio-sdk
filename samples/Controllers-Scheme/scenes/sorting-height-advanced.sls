;;; Scene: Sorting by Height (Advanced)  (port of Scenes/SortingHeightAdvanced.cs)

(library (scenes sorting-height-advanced)
  (export make-sorting-height-advanced)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-sorting-height-advanced)
    (define-tags
      [feeder-conveyor     bit "Feeder conveyor"     output]
      [entry-conveyor      bit "Entry conveyor"      output]
      [load                bit "Load"                output]
      [unload              bit "Unload"              output]
      [turn                bit "Turn"                output]
      [right-conveyor      bit "Right conveyor"      output]
      [left-conveyor       bit "Left conveyor"       output]
      [at-entry            bit "At entry"            input]
      [high-box            bit "High box"            input]
      [low-box             bit "Low box"             input]
      [at-turntable-entry  bit "At turntable entry"  input]
      [at-front            bit "At front"            input]
      [at-back             bit "At back"             input]
      [at-right-entry      bit "At right entry"      input]
      [at-left-entry       bit "At left entry"       input]
      [at-right-exit       bit "At right exit"       input]
      [at-left-exit        bit "At left exit"        input]
      [at-load-position    bit "At load position"    input]
      [at-unload-position  bit "At unload position"  input])

    (define rt-low (make-rtrig))
    (define rt-at-turntable-entry (make-rtrig))
    (define rt-at-front (make-rtrig))
    (define rt-at-back (make-rtrig))
    (define rt-at-right-entry (make-rtrig))
    (define rt-at-left-entry (make-rtrig))
    (define ft-at-back (make-ftrig))
    (define ft-at-front (make-ftrig))
    (define ft-at-right-entry (make-ftrig))
    (define ft-at-left-entry (make-ftrig))
    (define ft-at-right-exit (make-ftrig))
    (define ft-at-left-exit (make-ftrig))
    (define ft-at-turntable-entry (make-ftrig))

    (define parts-fifo (make-fifo))       ; #t = high box, #f = low box

    (define turn-table-state 0)
    (define entry-conveyor-state 0)

    (set! feeder-conveyor #f)
    (set! entry-conveyor #f)
    (set! load #f)
    (set! unload #f)
    (set! turn #f)
    (set! right-conveyor #f)
    (set! left-conveyor #f)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-low low-box)
      (rtrig-clk! rt-at-turntable-entry at-turntable-entry)
      (rtrig-clk! rt-at-front at-front)
      (rtrig-clk! rt-at-back at-back)
      (rtrig-clk! rt-at-right-entry at-right-entry)
      (rtrig-clk! rt-at-left-entry at-left-entry)
      (ftrig-clk! ft-at-back at-back)
      (ftrig-clk! ft-at-front at-front)
      (ftrig-clk! ft-at-right-entry at-right-entry)
      (ftrig-clk! ft-at-left-entry at-left-entry)
      (ftrig-clk! ft-at-right-exit at-right-exit)
      (ftrig-clk! ft-at-left-exit at-left-exit)
      (ftrig-clk! ft-at-turntable-entry at-turntable-entry)

      ;; Conveyors
      (case entry-conveyor-state
        [(0) (set! entry-conveyor (not at-turntable-entry))]
        [(1) (set! entry-conveyor #t)
             (when (ftrig-q ft-at-turntable-entry)
               (set! entry-conveyor-state 0))])

      (set! feeder-conveyor entry-conveyor)

      (unless at-entry (set! feeder-conveyor #t))
      (unless at-turntable-entry (set! entry-conveyor #t))

      (when (rtrig-q rt-at-right-entry) (set! right-conveyor #t))
      (when (ftrig-q ft-at-right-exit) (set! right-conveyor #f))
      (when (rtrig-q rt-at-left-entry) (set! left-conveyor #t))
      (when (ftrig-q ft-at-left-exit) (set! left-conveyor #f))

      ;; FIFO
      (when (rtrig-q rt-low)
        (fifo-enqueue! parts-fifo high-box))

      ;; Turntable
      (case turn-table-state
        [(0) (when (and at-turntable-entry (> (fifo-count parts-fifo) 0))
               (set! turn-table-state
                 (if (fifo-dequeue! parts-fifo)
                     10                 ; high boxes
                     20))               ; low boxes
               (set! entry-conveyor-state 1))]

        ;; High boxes go right
        [(10) (set! load #t)
              (when (ftrig-q ft-at-back)
                (set! load #f)
                (set! turn #t)
                (set! turn-table-state 11))]
        [(11) (when at-unload-position
                (set! unload #t)
                (set! turn-table-state 12))]
        [(12) (when (ftrig-q ft-at-right-entry)
                (set! turn #f)
                (set! unload #f)
                (set! turn-table-state 13))]
        [(13) (when at-load-position (set! turn-table-state 0))]

        ;; Low boxes go left
        [(20) (set! entry-conveyor #t)
              (set! load #t)
              (when (ftrig-q ft-at-back)
                (set! entry-conveyor #f)
                (set! turn #t)
                (set! turn-table-state 21))]
        [(21) (when at-front
                (set! load #f)
                (set! turn-table-state 22))]
        [(22) (when at-unload-position
                (set! load #t)
                (set! turn-table-state 23))]
        [(23) (when (ftrig-q ft-at-left-entry)
                (set! load #f)
                (set! turn #f)
                (set! turn-table-state 24))]
        [(24) (when at-load-position (set! turn-table-state 0))]))))
