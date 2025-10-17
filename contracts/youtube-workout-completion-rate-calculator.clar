;; title: youtube-workout-completion-rate-calculator
;; version: 1.0.0
;; summary: Tracks the inverse relationship between fitness channel subscriptions and actual exercise completion
;; description: YouTube Workout Completion Rate Calculator - Models the predictable decline in workout completion as fitness subscriptions increase

;; YouTube Workout Completion Rate Calculator
;; Tracks the inverse relationship between fitness channel subscriptions and actual exercise completion

;; Define constants
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant CONTRACT_OWNER tx-sender)

;; Define data variables
(define-data-var next-equipment-id uint u1)
(define-data-var total-equipments uint u0)
(define-data-var total-workouts uint u0)
(define-data-var total-completed-workouts uint u0)

;; Define maps
(define-map equipments
  { equipment-id: uint }
  {
    owner: principal,
    name: (string-ascii 50),
    purchase-price: uint,
    purchase-date: (string-ascii 10),
    current-phase: (string-ascii 20),
    total-workouts: uint,
    completed-workouts: uint,
    subscription-count: uint,
    last-workout-block: uint,
    created-at: uint
  })

(define-map workout-sessions
  { session-id: uint }
  {
    equipment-id: uint,
    owner: principal,
    planned-duration: uint,
    actual-duration: uint,
    completion-rate: uint,
    youtube-video: (string-ascii 100),
    session-date: uint,
    motivation-level: uint
  })

(define-map user-subscriptions
  { user: principal }
  {
    fitness-channels: uint,
    workout-videos-watched: uint,
    actual-workouts-completed: uint,
    motivation-decline-rate: uint,
    equipment-count: uint
  })

(define-map equipment-phases
  { equipment-id: uint, phase: (string-ascii 20) }
  {
    start-block: uint,
    duration: uint,
    usage-frequency: uint,
    clothes-hanging-incidents: uint
  })

;; Define data var for session counter
(define-data-var next-session-id uint u1)

;; Public functions

;; Register new exercise equipment
(define-public (register-equipment (name (string-ascii 50)) (purchase-price uint) (purchase-date (string-ascii 10)))
  (let ((equipment-id (var-get next-equipment-id)))
    (if (map-insert equipments
          { equipment-id: equipment-id }
          {
            owner: tx-sender,
            name: name,
            purchase-price: purchase-price,
            purchase-date: purchase-date,
            current-phase: "active",
            total-workouts: u0,
            completed-workouts: u0,
            subscription-count: u0,
            last-workout-block: stacks-block-height,
            created-at: stacks-block-height
          })
        (begin
          (var-set next-equipment-id (+ equipment-id u1))
          (var-set total-equipments (+ (var-get total-equipments) u1))
          ;; Initialize active phase
          (map-set equipment-phases
            { equipment-id: equipment-id, phase: "active" }
            {
              start-block: stacks-block-height,
              duration: u0,
              usage-frequency: u100,
              clothes-hanging-incidents: u0
            })
          (ok equipment-id))
        ERR_ALREADY_EXISTS)))

;; Log a workout session
(define-public (log-workout-session (equipment-id uint) (planned-duration uint) (actual-duration uint) (youtube-video (string-ascii 100)))
  (let ((session-id (var-get next-session-id))
        (equipment-data (unwrap! (map-get? equipments { equipment-id: equipment-id }) ERR_NOT_FOUND))
        (completion-rate (if (> planned-duration u0) (* (/ actual-duration planned-duration) u100) u0))
        (motivation-level (calculate-motivation-level completion-rate)))
    ;; Verify ownership
    (asserts! (is-eq tx-sender (get owner equipment-data)) ERR_UNAUTHORIZED)
    ;; Insert workout session
    (map-set workout-sessions
      { session-id: session-id }
      {
        equipment-id: equipment-id,
        owner: tx-sender,
        planned-duration: planned-duration,
        actual-duration: actual-duration,
        completion-rate: completion-rate,
        youtube-video: youtube-video,
        session-date: stacks-block-height,
        motivation-level: motivation-level
      })
    ;; Update equipment data
    (map-set equipments
      { equipment-id: equipment-id }
      (merge equipment-data {
        total-workouts: (+ (get total-workouts equipment-data) u1),
        completed-workouts: (if (>= completion-rate u50) 
                               (+ (get completed-workouts equipment-data) u1)
                               (get completed-workouts equipment-data)),
        last-workout-block: stacks-block-height
      }))
    ;; Update global counters
    (var-set total-workouts (+ (var-get total-workouts) u1))
    (if (>= completion-rate u50)
        (var-set total-completed-workouts (+ (var-get total-completed-workouts) u1))
        true)
    ;; Update session counter
    (var-set next-session-id (+ session-id u1))
    ;; Check for phase transition
    (try! (check-phase-transition equipment-id))
    (ok session-id)))

;; Add fitness channel subscription
(define-public (add-subscription (fitness-channels-count uint))
  (let ((current-data (default-to 
                        { fitness-channels: u0, workout-videos-watched: u0, actual-workouts-completed: u0, 
                          motivation-decline-rate: u0, equipment-count: u0 }
                        (map-get? user-subscriptions { user: tx-sender }))))
    (map-set user-subscriptions
      { user: tx-sender }
      (merge current-data {
        fitness-channels: fitness-channels-count,
        motivation-decline-rate: (calculate-decline-rate fitness-channels-count)
      }))
    (ok true)))

;; Record video watching activity
(define-public (record-video-watch)
  (let ((current-data (default-to 
                        { fitness-channels: u0, workout-videos-watched: u0, actual-workouts-completed: u0, 
                          motivation-decline-rate: u0, equipment-count: u0 }
                        (map-get? user-subscriptions { user: tx-sender }))))
    (map-set user-subscriptions
      { user: tx-sender }
      (merge current-data {
        workout-videos-watched: (+ (get workout-videos-watched current-data) u1)
      }))
    (ok true)))

;; Private helper functions

;; Calculate motivation level based on completion rate
(define-private (calculate-motivation-level (completion-rate uint))
  (if (>= completion-rate u80) u5
    (if (>= completion-rate u60) u4
      (if (>= completion-rate u40) u3
        (if (>= completion-rate u20) u2 u1)))))

;; Calculate motivation decline rate
(define-private (calculate-decline-rate (subscription-count uint))
  (if (> subscription-count u10) u80
    (if (> subscription-count u5) u60
      (if (> subscription-count u2) u40 u20))))

;; Check if equipment should transition to next phase
(define-private (check-phase-transition (equipment-id uint))
  (let ((equipment-data (unwrap! (map-get? equipments { equipment-id: equipment-id }) ERR_NOT_FOUND))
        (blocks-since-last-workout (- stacks-block-height (get last-workout-block equipment-data)))
        (completion-rate (if (> (get total-workouts equipment-data) u0) 
                           (* (/ (get completed-workouts equipment-data) (get total-workouts equipment-data)) u100) 
                           u0)))
    ;; Transition logic
    (if (and (is-eq (get current-phase equipment-data) "active") 
             (or (> blocks-since-last-workout u1440) ;; ~10 days
                 (< completion-rate u30)))
        (begin
          (map-set equipments
            { equipment-id: equipment-id }
            (merge equipment-data { current-phase: "transitional" }))
          (map-set equipment-phases
            { equipment-id: equipment-id, phase: "transitional" }
            {
              start-block: stacks-block-height,
              duration: u0,
              usage-frequency: u50,
              clothes-hanging-incidents: u1
            })
          (ok true))
        (if (and (is-eq (get current-phase equipment-data) "transitional")
                 (> blocks-since-last-workout u2880)) ;; ~20 days
            (begin
              (map-set equipments
                { equipment-id: equipment-id }
                (merge equipment-data { current-phase: "clothes-hanger" }))
              (map-set equipment-phases
                { equipment-id: equipment-id, phase: "clothes-hanger" }
                {
                  start-block: stacks-block-height,
                  duration: u0,
                  usage-frequency: u10,
                  clothes-hanging-incidents: u10
                })
              (ok true))
            (ok false)))))

;; Read-only functions

;; Get equipment details
(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipments { equipment-id: equipment-id }))

;; Get workout session details
(define-read-only (get-workout-session (session-id uint))
  (map-get? workout-sessions { session-id: session-id }))

;; Get user subscription data
(define-read-only (get-user-subscriptions (user principal))
  (map-get? user-subscriptions { user: user }))

;; Calculate global completion rate
(define-read-only (get-global-completion-rate)
  (let ((total-workout-count (var-get total-workouts))
        (completed-workouts (var-get total-completed-workouts)))
    (if (> total-workout-count u0)
        (ok (* (/ completed-workouts total-workout-count) u100))
        (ok u0))))

;; Get equipment phase data
(define-read-only (get-equipment-phase (equipment-id uint) (phase (string-ascii 20)))
  (map-get? equipment-phases { equipment-id: equipment-id, phase: phase }))

;; Get total statistics
(define-read-only (get-total-stats)
  (ok {
    total-equipments: (var-get total-equipments),
    total-workouts: (var-get total-workouts),
    total-completed-workouts: (var-get total-completed-workouts),
    next-equipment-id: (var-get next-equipment-id),
    next-session-id: (var-get next-session-id)
  }))

