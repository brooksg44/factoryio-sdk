;;; Scene: Pick & Place (XYZ)  (port of Scenes/PickPlaceXYZ.cs)

(library (scenes pick-place-xyz)
  (export make-pick-place-xyz)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define (near? a b delta) (< (abs (- a b)) delta))

  (define (make-pick-place-xyz)
    (define-tags
      [part-conveyor bit   "Part conveyor" output]
      [box-conveyor  bit   "Box conveyor"  output]
      [exit-conveyor bit   "Exit conveyor" output]
      [grab          bit   "Grab"          output]
      [c             bit   "C +"           output]
      [sp-x          float "SP X"          output]
      [sp-y          float "SP Y"          output]
      [sp-z          float "SP Z"          output]
      [exit-yellow   bit   "Exit yellow"   output]
      [exit-green    bit   "Exit green"    output]
      [part-at-place bit   "Part at place" input]
      [box-at-place  bit   "Box at place"  input]
      [detected      bit   "Detected"      input]
      [pos-x         float "X"             input]
      [pos-y         float "Y"             input]
      [pos-z         float "Z"             input])

    (define rt-part-at-place (make-rtrig))
    (define rt-box-at-place (make-rtrig))
    (define ft-part-at-place (make-ftrig))
    (define ft-box-at-place (make-ftrig))

    (define picking-state 0)
    (define grab-state 0)
    (define grab-timer (make-ton 1000))
    (define counter 0)

    (define (at-xy?)
      (and (near? pos-x sp-x 0.01) (near? pos-y sp-y 0.01)))

    (set! part-conveyor #f)
    (set! box-conveyor #f)
    (set! exit-yellow #f)
    (set! exit-green #t)
    (set! sp-x 0)
    (set! sp-y 0)
    (set! sp-z 0)
    (set! grab #f)

    (lambda (elapsed-ms)
      (ftrig-clk! ft-part-at-place (not part-at-place))
      (ftrig-clk! ft-box-at-place (not box-at-place))
      (rtrig-clk! rt-part-at-place (not part-at-place))
      (rtrig-clk! rt-box-at-place (not box-at-place))

      (set! part-conveyor #f)
      (set! box-conveyor #f)
      (set! exit-conveyor #f)
      (set! exit-yellow #f)
      (set! exit-green #t)

      ;; X & Y movement
      (case picking-state
        [(0) ;; waiting for part and box
             (set! grab-state 0)
             (when (and (not part-at-place) (not box-at-place) (< counter 3))
               (set! picking-state 1))]
        [(1) (set! c #f)
             (set! sp-x 8.3)
             (set! sp-y 5.5)
             (when (at-xy?)
               (set! grab-state 1)
               (set! picking-state 2))]
        [(2) (when (= grab-state 0) (set! picking-state 3))]
        [(3) (case counter
               [(0) (set! sp-x 3.1) (set! sp-y 3.8)]
               [(1) (set! sp-x 3.1) (set! sp-y 6.7)]
               [(2) (set! c #t) (set! sp-x 3.1) (set! sp-y 5.3)])
             (when (at-xy?) (set! picking-state 4))]
        [(4) (case counter
               [(0 1) (set! sp-z 10)]
               [(2) (set! sp-z 5)])
             (when (near? pos-z sp-z 0.01)
               (set! grab #f)
               (set! counter (+ counter 1))
               (set! picking-state 5))]
        [(5) (set! sp-z 0)
             (when (near? pos-z sp-z 0.01) (set! picking-state 0))])

      ;; Grab
      (case grab-state
        [(0) (void)]                    ; idle
        [(1) (set! sp-z 5.3)
             (when detected
               (set! sp-z pos-z)
               (set! grab-state 2))]
        [(2) (set! grab #t)
             (ton-in! grab-timer #t)
             (when (ton-q grab-timer)
               (ton-in! grab-timer #f)
               (set! grab-state 3))]
        [(3) (set! sp-z 0)
             (when (near? sp-z pos-z 0.01) (set! grab-state 0))])

      ;; Conveyors
      (when part-at-place (set! part-conveyor #t))

      (if (= counter 3)
          (begin
            (set! box-conveyor #t)
            (set! exit-conveyor #t)
            (when (ftrig-q ft-box-at-place)
              (set! counter 0)
              (set! exit-conveyor #f)))
          (when box-at-place
            (set! box-conveyor #t)
            (set! exit-conveyor #t)))

      (if (= picking-state 0)
          (begin (set! exit-yellow #f) (set! exit-green #t))
          (begin (set! exit-yellow #t) (set! exit-green #f))))))
