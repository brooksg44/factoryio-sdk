;;; Scene: Separating Station  (port of Scenes/SeparatingStation.cs)

(library (scenes separating-station)
  (export make-separating-station)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (make-separating-station)
    (define-tags
      [entry-conveyor-1  bit "Entry conveyor 1" output]
      [entry-conveyor-2  bit "Entry conveyor 2" output]
      [pusher-1          bit "Pusher 1"         output]
      [pusher-2          bit "Pusher 2"         output]
      [conveyor-1        bit "Conveyor 1"       output]
      [conveyor-2        bit "Conveyor 2"       output]
      [vision-sensor-1   int "Vision sensor 1"  input]
      [vision-sensor-2   int "Vision sensor 2"  input]
      [sensor-1          bit "Sensor 1"         input]
      [sensor-2          bit "Sensor 2"         input]
      [at-pusher-1-exit  bit "At pusher 1 exit" input]
      [at-pusher-2-exit  bit "At pusher 2 exit" input]
      [pusher-back-1     bit "Pusher 1 back"    input]
      [pusher-front-1    bit "Pusher 1 front"   input]
      [pusher-back-2     bit "Pusher 2 back"    input]
      [pusher-front-2    bit "Pusher 2 front"   input])

    ;; Vision sensor values
    (define blue 1)
    (define green 4)

    (define ft-sensor-1 (make-ftrig))
    (define ft-sensor-2 (make-ftrig))
    (define ft-at-pusher-1-exit (make-ftrig))
    (define ft-at-pusher-2-exit (make-ftrig))

    (define state 0)
    (define counter 0)

    (set! entry-conveyor-1 #f)
    (set! entry-conveyor-2 #f)
    (set! pusher-1 #f)
    (set! pusher-2 #f)
    (set! conveyor-1 #f)
    (set! conveyor-2 #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-sensor-1 sensor-1)
      (ftrig-clk! ft-sensor-2 sensor-2)
      (ftrig-clk! ft-at-pusher-1-exit at-pusher-1-exit)
      (ftrig-clk! ft-at-pusher-2-exit at-pusher-2-exit)

      (case state
        [(0) (set! entry-conveyor-1 (= vision-sensor-1 0))
             (set! entry-conveyor-2 (= vision-sensor-2 0))
             (set! conveyor-1 #f)
             (set! conveyor-2 #f)
             (when (and (not (= vision-sensor-1 0)) (not (= vision-sensor-2 0)))
               (if (and (= vision-sensor-1 blue) (= vision-sensor-2 green))
                   ;; already on the right sides: let both through
                   (begin
                     (set! entry-conveyor-1 #t)
                     (set! entry-conveyor-2 #t)
                     (set! conveyor-1 #t)
                     (set! conveyor-2 #t)
                     (set! counter 0)
                     (set! state 1))
                   (set! state 10)))]
        [(1) (when (ftrig-q ft-sensor-1) (set! entry-conveyor-1 #f))
             (when (ftrig-q ft-sensor-2) (set! entry-conveyor-2 #f))
             (when (ftrig-q ft-at-pusher-1-exit)
               (set! conveyor-1 #f)
               (set! counter (+ counter 1)))
             (when (ftrig-q ft-at-pusher-2-exit)
               (set! conveyor-2 #f)
               (set! counter (+ counter 1)))
             (when (> counter 1) (set! state 0))]
        [(10) (cond
                [(= vision-sensor-1 green)
                 (set! entry-conveyor-1 #t)
                 (set! conveyor-1 #t)
                 (set! state 11)]
                [(= vision-sensor-2 blue)
                 (set! entry-conveyor-2 #t)
                 (set! conveyor-2 #t)
                 (set! state 20)])]
        [(11) (when (ftrig-q ft-sensor-1)
                (set! entry-conveyor-1 #f)
                (set! conveyor-1 #f)
                (set! pusher-1 #t)
                (set! state 12))]
        [(12) (when pusher-front-1
                (set! pusher-1 #f)
                (set! conveyor-2 #t))
              (when (ftrig-q ft-at-pusher-2-exit) (set! state 0))]
        [(20) (when (ftrig-q ft-sensor-2)
                (set! entry-conveyor-2 #f)
                (set! conveyor-2 #f)
                (set! pusher-2 #t)
                (set! state 21))]
        [(21) (when pusher-front-2
                (set! pusher-2 #f)
                (set! conveyor-1 #t))
              (when (ftrig-q ft-at-pusher-1-exit) (set! state 0))]))))
