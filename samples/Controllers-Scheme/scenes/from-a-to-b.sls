;;; Scene: From A to B  (port of Scenes/FromAtoB.cs)

(library (scenes from-a-to-b)
  (export make-from-a-to-b)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-from-a-to-b)
    (define-tags
      [conveyor bit "Conveyor" output]
      [sensor   bit "Sensor"   input])

    (set! conveyor #f)

    (lambda (elapsed-ms)
      (set! conveyor sensor))))
