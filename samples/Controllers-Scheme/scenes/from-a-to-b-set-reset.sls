;;; Scene: From A to B (Set and Reset)  (port of Scenes/FromAtoBSetReset.cs)

(library (scenes from-a-to-b-set-reset)
  (export make-from-a-to-b-set-reset)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-from-a-to-b-set-reset)
    (define-tags
      [conveyor bit "Conveyor" output]
      [sensor-a bit "Sensor A" input]
      [sensor-b bit "Sensor B" input])

    (set! conveyor #f)

    (lambda (elapsed-ms)
      (unless sensor-a (set! conveyor #t))
      (unless sensor-b (set! conveyor #f)))))
