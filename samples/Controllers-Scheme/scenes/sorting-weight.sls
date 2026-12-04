;;; Scene: Sorting by Weight  (port of Scenes/SortingWeight.cs)

(library (scenes sorting-weight)
  (export make-sorting-weight)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-sorting-weight)
    (define-tags
      [entry-conveyor   bit   "Entry conveyor"   output]
      [load-scale       bit   "Load scale"       output]
      [send-left        bit   "Send left"        output]
      [left-conveyor    bit   "Left conveyor"    output]
      [send             bit   "Send forward"     output]
      [front-conveyor   bit   "Front conveyor"   output]
      [send-right       bit   "Send right"       output]
      [right-conveyor   bit   "Right conveyor"   output]
      [weight-display   int   "Weight"           output]
      [at-scale-entry   bit   "At scale entry"   input]
      [at-scale         bit   "At scale"         input]
      [weight           float "Weight"           input]
      [at-scale-exit    bit   "At scale exit"    input]
      [at-left-entry    bit   "At left entry"    input]
      [at-forward-entry bit   "At forward entry" input]
      [at-right-entry   bit   "At right entry"   input])

    (define rt-at-scale (make-rtrig))
    (define ft-at-scale-exit (make-ftrig))
    (define ft-at-left-entry (make-ftrig))
    (define ft-at-forward-entry (make-ftrig))
    (define ft-at-right-entry (make-ftrig))
    (define ft-at-scale-entry (make-ftrig))

    (define m-weight 0)
    (define state 0)
    (define scale-timer (make-ton 1000))

    (set! entry-conveyor #f)
    (set! load-scale #f)
    (set! send-left #f)
    (set! send #f)
    (set! send-right #f)
    (set! left-conveyor #t)
    (set! front-conveyor #t)
    (set! right-conveyor #t)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-at-scale (not at-scale))
      (ftrig-clk! ft-at-scale-exit (not at-scale-exit))
      (ftrig-clk! ft-at-left-entry at-left-entry)
      (ftrig-clk! ft-at-forward-entry at-forward-entry)
      (ftrig-clk! ft-at-right-entry at-right-entry)
      (ftrig-clk! ft-at-scale-entry (not at-scale-entry))

      (set! entry-conveyor (or at-scale-entry (= state 1)))

      (case state
        [(0) (set! front-conveyor #f)
             (set! left-conveyor #f)
             (set! right-conveyor #f)
             (unless at-scale-entry (set! state 1))]
        [(1) (set! send #f)
             (set! send-right #f)
             (set! send-left #f)
             (set! load-scale #t)
             (when (ftrig-q ft-at-scale-entry)
               (set! entry-conveyor #f)
               (set! state 2))]
        [(2) (when at-scale
               (set! load-scale #f)
               (set! state 3))]
        [(3) (ton-in! scale-timer #t)
             (when (ton-q scale-timer)
               (set! m-weight (->int (* weight 2)))
               (when (< m-weight 8) (set! state 4))
               (when (and (> m-weight 8) (< m-weight 10)) (set! state 5))
               (when (> m-weight 10) (set! state 6))
               (ton-in! scale-timer #f))]
        [(4) ;; light: left
             (set! load-scale #t)
             (set! send #t)
             (set! send-right #f)
             (set! send-left #t)
             (set! left-conveyor #t)
             (when (ftrig-q ft-at-left-entry) (set! state 0))]
        [(5) ;; medium: forward
             (set! load-scale #t)
             (set! send #t)
             (set! send-right #f)
             (set! send-left #f)
             (set! front-conveyor #t)
             (when (ftrig-q ft-at-forward-entry) (set! state 0))]
        [(6) ;; heavy: right
             (set! load-scale #t)
             (set! send #t)
             (set! send-right #t)
             (set! send-left #f)
             (set! right-conveyor #t)
             (when (ftrig-q ft-at-right-entry) (set! state 0))])

      (set! weight-display (->int (* weight 2))))))
