;;; Scene: Queue of Items  (port of Scenes/QueueOfItems.cs)

(library (scenes queue-of-items)
  (export make-queue-of-items)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-queue-of-items)
    (define-tags
      [entry-conveyor  bit "Entry conveyor"  output]
      [buffer-conveyor bit "Buffer conveyor" output]
      [item-ready      bit "Item ready"      input]
      [at-entry        bit "At entry"        input]
      [at-exit         bit "At exit"         input])

    (define watch-state 0)
    (define loading-state 0)
    (define unloading-state 0)
    (define loading #f)
    (define unloading #f)
    (define counter 0)

    (define rt-at-entry (make-rtrig))
    (define ft-at-entry (make-ftrig))
    (define ft-at-exit (make-ftrig))

    (set! entry-conveyor #f)
    (set! buffer-conveyor #f)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-at-entry (not at-entry))
      (ftrig-clk! ft-at-entry (not at-entry))
      (ftrig-clk! ft-at-exit (not at-exit))

      ;; Master controller
      (case watch-state
        [(0) (set! loading #t)
             (set! unloading #f)
             (when (= counter 3) (set! watch-state 1))]
        [(1) (set! loading #f)
             (set! unloading #t)
             (when (= counter 0) (set! watch-state 0))])

      ;; Loading controller
      (when loading
        (case loading-state
          [(0) (set! entry-conveyor #t)
               (set! buffer-conveyor #f)
               (when (or (not item-ready) (not at-entry))
                 (set! loading-state 1))]
          [(1) (set! entry-conveyor #t)
               (set! buffer-conveyor #f)
               (when (rtrig-q rt-at-entry) (set! loading-state 2))]
          [(2) (set! entry-conveyor #t)
               (set! buffer-conveyor #t)
               (when (ftrig-q ft-at-entry) (set! loading-state 3))]
          [(3) (set! counter (+ counter 1))
               (set! loading-state 0)]))

      ;; Unloading controller
      (when unloading
        (case unloading-state
          [(0) (set! entry-conveyor #f)
               (set! buffer-conveyor #t)
               (when (ftrig-q ft-at-exit) (set! unloading-state 1))]
          [(1) (set! counter (- counter 1))
               (set! unloading-state 0)])))))
