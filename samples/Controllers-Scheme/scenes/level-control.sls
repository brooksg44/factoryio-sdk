;;; Scene: Level Control  (port of Scenes/LevelControl.cs)

(library (scenes level-control)
  (export make-level-control)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-level-control)
    (define-tags
      [fill-valve  float "Fill valve"  output]
      [sp-display  int   "SP"          output]
      [pv-display  int   "PV"          output]
      [level-meter float "Level meter" input]
      [setpoint    float "Setpoint"    input])

    (define controller (make-pid 10 0.35 0))
    (pid-cv-low-set! controller 0.0)
    (pid-cv-high-set! controller 10.0)

    (set! fill-valve 0)

    (lambda (elapsed-ms)
      (pid-clk! controller setpoint level-meter elapsed-ms)
      (set! fill-valve (pid-ov controller))
      (set! sp-display (->int (/ (* setpoint 300) 10)))
      (set! pv-display (->int (/ (* level-meter 300) 10)))
      (printf "OV: ~a\n" (pid-ov controller)))))
