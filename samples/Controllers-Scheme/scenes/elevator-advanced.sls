;;; Scene: Elevator (Advanced)  (port of Scenes/ElevatorAdvanced.cs)
;;;
;;; Note: the C# original enqueues floor 3 on the rising edge of "At 2"
;;; (it tests rtAt2.Q twice).  This port uses "At 3" for floor 3, which is
;;; what the surrounding code clearly intends.

(library (scenes elevator-advanced)
  (export make-elevator-advanced)
  (import (chezscheme) (factoryio engine-io) (factoryio function-blocks))

  (define item-count 4)

  (define (make-elevator-advanced)
    ;; Actuators
    (define-tags
      [conveyor-0     bit "Conveyor 0"    output]
      [conveyor-1     bit "Conveyor 1"    output]
      [conveyor-2     bit "Conveyor 2"    output]
      [conveyor-3     bit "Conveyor 3"    output]
      [load           bit "Load"          output]
      [unload         bit "Unload"        output]
      [exit-conveyor  bit "Exit conveyor" output]
      [up             bit "Up"            output]
      [slow           bit "Slow"          output]
      [down           bit "Down"          output]
      [warning-light  bit "Warning light" output]
      [floor-1-light  bit "Floor 1"       output]
      [floor-2-light  bit "Floor 2"       output]
      [floor-3-light  bit "Floor 3"       output])

    ;; Sensors
    (define-tags
      [at-elevator bit "At elevator" input]
      [at-entry    bit "At entry"    input]
      [at-exit     bit "At exit"     input]
      [at-1        bit "At 1"        input]
      [at-2        bit "At 2"        input]
      [at-3        bit "At 3"        input]
      [at-0-low    bit "At 0 (low)"  input]
      [at-0-high   bit "At 0 (high)" input]
      [at-1-low    bit "At 1 (low)"  input]
      [at-1-high   bit "At 1 (high)" input]
      [at-2-low    bit "At 2 (low)"  input]
      [at-2-high   bit "At 2 (high)" input]
      [at-3-low    bit "At 3 (low)"  input]
      [at-3-high   bit "At 3 (high)" input]
      [floor-0     bit "Floor 0"     input]
      [floor-1     bit "Floor 1"     input]
      [floor-2     bit "Floor 2"     input]
      [floor-3     bit "Floor 3"     input])

    (define load-unload-state 1)
    (define get-items-state 0)
    ;; 0 = idle, 1..4 = go to floor 0..3
    (define elevator-state 0)
    (define elevator-floor 0)
    (define items-in-box 0)

    (define rt-at-elevator (make-rtrig))
    (define rt-at-exit (make-rtrig))
    (define ft-at-entry (make-ftrig))
    (define ft-at-exit (make-ftrig))
    (define ft-at-1 (make-ftrig))
    (define ft-at-2 (make-ftrig))
    (define ft-at-3 (make-ftrig))
    (define rt-at-1 (make-rtrig))
    (define rt-at-2 (make-rtrig))
    (define rt-at-3 (make-rtrig))

    ;; Each item ready to be picked up adds the elevator state for its floor:
    ;; 2 = floor 1, 3 = floor 2, 4 = floor 3.
    (define items-queue (make-fifo))
    (define wait-for-item-timer (make-ton 2000))

    ;; Wait 2 s at a floor after taking an item, then fetch the next one or
    ;; return to floor 0 when the box is full.
    (define (wait-at-floor! floor)
      (ton-in! wait-for-item-timer #t)
      (when (ton-q wait-for-item-timer)
        (printf "Waited 2s at floor ~a\n" floor)
        (ton-in! wait-for-item-timer #f)
        (if (= items-in-box item-count)
            (begin (set! get-items-state 0)
                   (set! elevator-state 1))
            (set! get-items-state 1))))

    (set! conveyor-0 #f)
    (set! conveyor-1 #t)
    (set! conveyor-2 #t)
    (set! conveyor-3 #t)
    (set! exit-conveyor #f)
    (set! up #f)
    (set! down #f)
    (set! slow #f)

    (lambda (elapsed-ms)
      (rtrig-clk! rt-at-elevator (not at-elevator))
      (rtrig-clk! rt-at-exit (not at-exit))
      (ftrig-clk! ft-at-entry (not at-entry))
      (ftrig-clk! ft-at-exit (not at-exit))
      (ftrig-clk! ft-at-1 (not at-1))
      (ftrig-clk! ft-at-2 (not at-2))
      (ftrig-clk! ft-at-3 (not at-3))
      (rtrig-clk! rt-at-1 (not at-1))
      (rtrig-clk! rt-at-2 (not at-2))
      (rtrig-clk! rt-at-3 (not at-3))

      ;; Elevator
      (case elevator-state
        [(0) (set! up #f)
             (set! slow #f)
             (set! down #f)
             (cond
               [(and at-0-low at-0-high) (set! elevator-floor 0)]
               [(and at-1-low at-1-high) (set! elevator-floor 1)]
               [(and at-2-low at-2-high) (set! elevator-floor 2)]
               [(and at-3-low at-3-high) (set! elevator-floor 3)])]
        [(1) ;; floor 0
             (if (> elevator-floor 0)
                 (begin
                   (set! slow at-0-high)
                   (set! down #t)
                   (when (and at-0-low at-0-high) (set! elevator-state 0)))
                 (set! elevator-state 0))]
        [(2) ;; floor 1
             (cond
               [(> elevator-floor 1)
                (set! slow at-1-high)
                (set! down #t)
                (when (and at-1-low at-1-high) (set! elevator-state 0))]
               [(< elevator-floor 1)
                (set! up #t)
                (set! slow at-1-low)
                (when (and at-1-low at-1-high) (set! elevator-state 0))]
               [else (set! elevator-state 0)])]
        [(3) ;; floor 2
             (cond
               [(> elevator-floor 2)
                (set! slow at-2-high)
                (set! down #t)
                (when (and at-2-low at-2-high) (set! elevator-state 0))]
               [(< elevator-floor 2)
                (set! up #t)
                (set! slow at-2-low)
                (when (and at-2-low at-2-high) (set! elevator-state 0))]
               [else (set! elevator-state 0)])]
        [(4) ;; floor 3
             (if (< elevator-floor 3)
                 (begin
                   (set! up #t)
                   (set! slow at-3-low)
                   (when (and at-3-low at-3-high) (set! elevator-state 0)))
                 (set! elevator-state 0))])

      ;; Load and unload
      (case load-unload-state
        [(0) ;; reset
             (set! conveyor-0 #f)
             (set! load #f)
             (set! exit-conveyor #f)]
        [(1) ;; load start
             (set! conveyor-0 #t)
             (set! load #f)
             (set! exit-conveyor #f)
             (when (rtrig-q rt-at-elevator) (set! load-unload-state 2))]
        [(2) ;; load; when finished start getting items
             (set! load #t)
             (when (ftrig-q ft-at-entry)
               (set! get-items-state 1)
               (set! load-unload-state 0))]
        [(3) ;; unload start
             (set! load #t)
             (when (rtrig-q rt-at-exit) (set! load-unload-state 4))]
        [(4) ;; unload, then load another box
             (set! exit-conveyor #t)
             (when (ftrig-q ft-at-exit) (set! load-unload-state 1))])

      ;; Get items
      (case get-items-state
        [(0) ;; box full: unload once the elevator is back at floor 0
             (when (and (= items-in-box item-count) (= elevator-state 0))
               (set! load-unload-state 3)
               (set! items-in-box 0))]
        [(1) ;; elevator at destination: pick up the next waiting item
             (when (and (= elevator-state 0) (> (fifo-count items-queue) 0))
               (set! elevator-state (fifo-dequeue! items-queue))
               (case elevator-state
                 [(2) (printf "Getting item from floor 1\n") (set! get-items-state 2)]
                 [(3) (printf "Getting item from floor 2\n") (set! get-items-state 4)]
                 [(4) (printf "Getting item from floor 3\n") (set! get-items-state 6)]))]
        [(2) ;; get from floor 1
             (when (= elevator-state 0)
               (set! conveyor-1 #t)
               (when (ftrig-q ft-at-1)
                 (set! items-in-box (+ items-in-box 1))
                 (set! get-items-state 3)
                 (printf "Got item from floor 1 (total:~a)\n" items-in-box)))]
        [(3) (wait-at-floor! 1)]
        [(4) ;; get from floor 2
             (when (= elevator-state 0)
               (set! conveyor-2 #t)
               (when (ftrig-q ft-at-2)
                 (set! items-in-box (+ items-in-box 1))
                 (set! get-items-state 5)
                 (printf "Got item from floor 2 (total:~a)\n" items-in-box)))]
        [(5) (wait-at-floor! 2)]
        [(6) ;; get from floor 3
             (when (= elevator-state 0)
               (set! conveyor-3 #t)
               (when (ftrig-q ft-at-3)
                 (set! items-in-box (+ items-in-box 1))
                 (set! get-items-state 7)
                 (printf "Got item from floor 3 (total:~a)\n" items-in-box)))]
        [(7) (wait-at-floor! 3)])

      ;; FIFO
      (when (rtrig-q rt-at-1) (fifo-enqueue! items-queue 2))
      (when (rtrig-q rt-at-2) (fifo-enqueue! items-queue 3))
      (when (rtrig-q rt-at-3) (fifo-enqueue! items-queue 4))

      ;; Conveyors
      (when (rtrig-q rt-at-1) (set! conveyor-1 #f))
      (when (rtrig-q rt-at-2) (set! conveyor-2 #f))
      (when (rtrig-q rt-at-3) (set! conveyor-3 #f))

      ;; Floor lights
      (set! floor-1-light (and at-1-low at-1-high))
      (set! floor-2-light (and at-2-low at-2-high))
      (set! floor-3-light (and at-3-low at-3-high))

      (set! warning-light (not (= elevator-state 0))))))
