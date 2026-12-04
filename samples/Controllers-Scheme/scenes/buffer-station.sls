;;; Scene: Buffer Station  (port of Scenes/BufferStation.cs)

(library (scenes buffer-station)
  (export make-buffer-station)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-buffer-station)
    (define-tags
      [buffer-conveyor float "Buffer conveyor" output]
      [exit-conveyor   float "Exit conveyor"   output]
      [stop-blade      bit   "Stop blade"      output]
      [at-buffer-exit  bit   "At buffer exit"  input]
      [at-exit         bit   "At exit"         input]
      [buffer-vel      float "Buffer Vel."     input])

    (define ft-at-buffer-exit (make-ftrig))
    (define state 0)

    (set! buffer-conveyor 0)
    (set! exit-conveyor 10)
    (set! stop-blade #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-at-buffer-exit (not at-buffer-exit))

      (case state
        [(0) (set! buffer-conveyor buffer-vel)
             (set! exit-conveyor 0)
             (set! stop-blade #t)
             (unless at-buffer-exit
               (set! stop-blade #f)
               (set! exit-conveyor 10)
               (set! state 1))]
        [(1) (when (ftrig-q ft-at-buffer-exit)
               (set! stop-blade #t)
               (set! state 2))]
        [(2) (set! buffer-conveyor (if at-buffer-exit buffer-vel 0))
             (unless at-exit (set! state 0))]))))
