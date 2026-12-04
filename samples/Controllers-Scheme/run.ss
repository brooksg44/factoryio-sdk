;;; -*- mode: scheme -*-
;;;----------------------------------------------------------------------------
;;; FACTORY I/O (SDK) - Chez Scheme soft PLC  (port of Controllers/Program.cs)
;;;
;;;   scheme --libdirs . --script run.ss <scene>
;;;
;;; <scene> is a scene name such as from-a-to-b or FromAToB (default).
;;; Press Escape (Windows console) or Ctrl+C to shut down.
;;;----------------------------------------------------------------------------

(import (chezscheme)
        (factoryio engine-io)
        (factoryio function-blocks)
        (scenes))

;; Cycle time in milliseconds.
(define cycle-time 8)

(define (sleep-ms ms)
  (sleep (make-time 'time-duration (* ms 1000000) 0)))

(define (usage)
  (printf "usage: scheme --libdirs . --script run.ss <scene>\n\nscenes:\n")
  (for-each (lambda (s) (printf "  ~a  (~a)\n" (scene-name s) (scene-class s)))
            scenes)
  (exit 1))

;;----------------------------------------------------------------------------
;; Shutdown requests: Escape on a Windows console, Ctrl+C everywhere.
;;----------------------------------------------------------------------------

(define stop-requested #f)

(keyboard-interrupt-handler (lambda () (set! stop-requested #t)))

(define escape-pressed? (lambda () #f))

;; Console.KeyAvailable / ReadKey through the C runtime on Windows.
(define (install-escape-key!)
  (when (eq? (engine-io-backend) 'windows)
    (set! escape-pressed?
      (guard (e [#t (lambda () #f)])
        (load-shared-object "msvcrt.dll")
        (let ([kbhit (foreign-procedure "_kbhit" () int)]
              [getch (foreign-procedure "_getch" () int)])
          (lambda ()
            (and (not (= (kbhit) 0))
                 (= (getch) 27))))))))

(define (stop?)
  (or stop-requested (escape-pressed?)))

;;----------------------------------------------------------------------------
;; Program
;;----------------------------------------------------------------------------

;; Forces a rising edge on the start bit so FACTORY I/O can detect it.
(define (switch-to-run! start)
  (memory-value-set! start #f)
  (engine-io-update!)
  (sleep-ms 500)
  (memory-value-set! start #t)
  (engine-io-update!)
  (sleep-ms 500))

(define (shutdown! start)
  (memory-value-set! start #f)
  (engine-io-update!)
  (engine-io-close!))

(define (main args)
  (let* ([name (if (null? args) "FromAToB" (car args))]
         [scene (or (find-scene name)
                    (begin (printf "Unknown scene: ~a\n\n" name) (usage)))])
    (engine-io-open!)
    (install-escape-key!)
    (when (eq? (engine-io-backend) 'simulated)
      (printf "Warning: running against a simulated memory map (FACTORY I/O ~
               is only reachable from Windows).\n"))

    ;; Reserved addresses: bit 496 (BitCount - 16)
    ;;   output: switch FACTORY I/O between edit and run mode
    ;;   input:  FACTORY I/O is in run mode
    (let ([start (get-bit (- bit-count 16) 'output)]
          [running (get-bit (- bit-count 16) 'input)]
          [stopwatch (make-stopwatch)])

      (switch-to-run! start)

      (let ([controller ((scene-constructor scene))])
        (printf "Running controller: ~a\n" (scene-class scene))
        (printf "Press Escape (or Ctrl+C) to shutdown...\n")

        (stopwatch-start! stopwatch)
        (sleep-ms cycle-time)

        (let loop ()
          (unless (stop?)
            ;; Update the memory map before executing the controller
            (engine-io-update!)
            (when (memory-value running)
              (stopwatch-stop! stopwatch)
              (controller (->int (stopwatch-elapsed-ms stopwatch)))
              (stopwatch-restart! stopwatch))
            (sleep-ms cycle-time)
            (loop))))

      (shutdown! start))))

(main (command-line-arguments))
