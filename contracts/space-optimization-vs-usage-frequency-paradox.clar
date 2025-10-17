;; title: space-optimization-vs-usage-frequency-paradox
;; version: 1.0.0
;; summary: Documents how equipment designed to save gym commute time becomes obstacles requiring navigation
;; description: Space Optimization vs Usage Frequency Paradox - Tracks the ironic transformation of space-saving fitness equipment into space-consuming furniture

;; Space Optimization vs Usage Frequency Paradox
;; Documents how equipment designed to save gym commute time becomes obstacles requiring navigation around sedentary lifestyle

;; Define constants
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_INVALID_TRANSITION (err u422))
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_NAVIGATION_DIFFICULTY u100)
(define-constant MAX_SPACE_EFFICIENCY u100)

;; Define data variables
(define-data-var total-rooms uint u0)
(define-data-var total-equipment-pieces uint u0)
(define-data-var global-space-efficiency uint u100)
(define-data-var total-navigation-incidents uint u0)

;; Define maps for room management
(define-map rooms
  { room-id: uint }
  {
    owner: principal,
    room-name: (string-ascii 30),
    original-purpose: (string-ascii 50),
    current-function: (string-ascii 50),
    total-area: uint,
    usable-area: uint,
    equipment-count: uint,
    navigation-difficulty: uint,
    last-cleaning: uint,
    created-at: uint
  })

(define-map equipment-placement
  { placement-id: uint }
  {
    room-id: uint,
    equipment-name: (string-ascii 50),
    owner: principal,
    original-location: (string-ascii 30),
    current-location: (string-ascii 30),
    intended-use-frequency: uint,
    actual-use-frequency: uint,
    space-occupied: uint,
    obstruction-level: uint,
    last-moved: uint,
    placement-date: uint
  })

(define-map space-optimization-scores
  { room-id: uint, date: uint }
  {
    efficiency-score: uint,
    navigation-score: uint,
    usage-vs-space-ratio: uint,
    clothes-storage-ratio: uint,
    procrastination-index: uint
  })

(define-map navigation-incidents
  { incident-id: uint }
  {
    room-id: uint,
    reporter: principal,
    incident-type: (string-ascii 30),
    equipment-involved: (string-ascii 50),
    difficulty-level: uint,
    time-to-navigate: uint,
    injury-occurred: bool,
    incident-date: uint
  })

(define-map room-transitions
  { room-id: uint, transition-type: (string-ascii 30) }
  {
    from-state: (string-ascii 50),
    to-state: (string-ascii 50),
    transition-date: uint,
    equipment-count-change: int,
    space-efficiency-change: int
  })

;; Define counters
(define-data-var next-room-id uint u1)
(define-data-var next-placement-id uint u1)
(define-data-var next-incident-id uint u1)

;; Public functions

;; Register a new room for tracking
(define-public (register-room (room-name (string-ascii 30)) (original-purpose (string-ascii 50)) (total-area uint))
  (let ((room-id (var-get next-room-id)))
    (if (map-insert rooms
          { room-id: room-id }
          {
            owner: tx-sender,
            room-name: room-name,
            original-purpose: original-purpose,
            current-function: original-purpose,
            total-area: total-area,
            usable-area: total-area,
            equipment-count: u0,
            navigation-difficulty: u0,
            last-cleaning: stacks-block-height,
            created-at: stacks-block-height
          })
        (begin
          (var-set next-room-id (+ room-id u1))
          (var-set total-rooms (+ (var-get total-rooms) u1))
          ;; Initialize optimization score
          (map-set space-optimization-scores
            { room-id: room-id, date: stacks-block-height }
            {
              efficiency-score: u100,
              navigation-score: u100,
              usage-vs-space-ratio: u100,
              clothes-storage-ratio: u0,
              procrastination-index: u0
            })
          (ok room-id))
        ERR_ALREADY_EXISTS)))

;; Place equipment in a room
(define-public (place-equipment (room-id uint) (equipment-name (string-ascii 50)) (location (string-ascii 30)) 
                               (intended-frequency uint) (space-required uint))
  (let ((placement-id (var-get next-placement-id))
        (room-data (unwrap! (map-get? rooms { room-id: room-id }) ERR_NOT_FOUND)))
    ;; Verify ownership
    (asserts! (is-eq tx-sender (get owner room-data)) ERR_UNAUTHORIZED)
    ;; Insert equipment placement
    (map-set equipment-placement
      { placement-id: placement-id }
      {
        room-id: room-id,
        equipment-name: equipment-name,
        owner: tx-sender,
        original-location: location,
        current-location: location,
        intended-use-frequency: intended-frequency,
        actual-use-frequency: intended-frequency,
        space-occupied: space-required,
        obstruction-level: u10,
        last-moved: stacks-block-height,
        placement-date: stacks-block-height
      })
    ;; Update room data
    (let ((new-usable-area (if (>= (get usable-area room-data) space-required)
                             (- (get usable-area room-data) space-required)
                             u0))
          (new-equipment-count (+ (get equipment-count room-data) u1)))
      (map-set rooms
        { room-id: room-id }
        (merge room-data {
          equipment-count: new-equipment-count,
          usable-area: new-usable-area,
          navigation-difficulty: (calculate-navigation-difficulty new-equipment-count (get total-area room-data) new-usable-area)
        }))
      ;; Update global counters
      (var-set total-equipment-pieces (+ (var-get total-equipment-pieces) u1))
      (var-set next-placement-id (+ placement-id u1))
      ;; Recalculate space optimization
      (try! (update-space-optimization room-id))
      (ok placement-id))))

;; Record phase transition for equipment
(define-public (record-phase-transition (room-id uint) (transition-type (string-ascii 30)))
  (let ((room-data (unwrap! (map-get? rooms { room-id: room-id }) ERR_NOT_FOUND)))
    ;; Verify ownership
    (asserts! (is-eq tx-sender (get owner room-data)) ERR_UNAUTHORIZED)
    ;; Determine transition states and effects
    (let ((transition-effects (get-transition-effects transition-type)))
      ;; Record transition
      (map-set room-transitions
        { room-id: room-id, transition-type: transition-type }
        {
          from-state: (get current-function room-data),
          to-state: (get new-function transition-effects),
          transition-date: stacks-block-height,
          equipment-count-change: (get equipment-change transition-effects),
          space-efficiency-change: (get efficiency-change transition-effects)
        })
      ;; Update room function
      (map-set rooms
        { room-id: room-id }
        (merge room-data { current-function: (get new-function transition-effects) }))
      ;; Update optimization scores
      (try! (update-space-optimization room-id))
      (ok true))))

;; Report navigation incident
(define-public (report-navigation-incident (room-id uint) (incident-type (string-ascii 30)) 
                                          (equipment-name (string-ascii 50)) (difficulty uint) (time-taken uint))
  (let ((incident-id (var-get next-incident-id))
        (room-data (unwrap! (map-get? rooms { room-id: room-id }) ERR_NOT_FOUND)))
    ;; Verify ownership
    (asserts! (is-eq tx-sender (get owner room-data)) ERR_UNAUTHORIZED)
    ;; Validate difficulty level
    (asserts! (<= difficulty MAX_NAVIGATION_DIFFICULTY) ERR_INVALID_INPUT)
    ;; Record incident
    (map-set navigation-incidents
      { incident-id: incident-id }
      {
        room-id: room-id,
        reporter: tx-sender,
        incident-type: incident-type,
        equipment-involved: equipment-name,
        difficulty-level: difficulty,
        time-to-navigate: time-taken,
        injury-occurred: (>= difficulty u80),
        incident-date: stacks-block-height
      })
    ;; Update global incident counter
    (var-set total-navigation-incidents (+ (var-get total-navigation-incidents) u1))
    (var-set next-incident-id (+ incident-id u1))
    ;; Update room navigation difficulty
    (let ((current-difficulty (get navigation-difficulty room-data))
          (new-difficulty (if (<= (+ current-difficulty (/ difficulty u10)) MAX_NAVIGATION_DIFFICULTY)
                             (+ current-difficulty (/ difficulty u10))
                             MAX_NAVIGATION_DIFFICULTY)))
      (map-set rooms
        { room-id: room-id }
        (merge room-data { navigation-difficulty: new-difficulty })))
    (ok incident-id)))

;; Update equipment usage frequency
(define-public (update-usage-frequency (placement-id uint) (new-frequency uint))
  (let ((placement-data (unwrap! (map-get? equipment-placement { placement-id: placement-id }) ERR_NOT_FOUND)))
    ;; Verify ownership
    (asserts! (is-eq tx-sender (get owner placement-data)) ERR_UNAUTHORIZED)
    ;; Update frequency and calculate obstruction change
    (let ((frequency-decline (if (> (get actual-use-frequency placement-data) new-frequency)
                               (- (get actual-use-frequency placement-data) new-frequency)
                               u0))
          (obstruction-increase (* frequency-decline u2)))
      (map-set equipment-placement
        { placement-id: placement-id }
        (merge placement-data {
          actual-use-frequency: new-frequency,
          obstruction-level: (if (<= (+ (get obstruction-level placement-data) obstruction-increase) u100)
                               (+ (get obstruction-level placement-data) obstruction-increase)
                               u100)
        }))
      ;; Update room optimization scores
      (try! (update-space-optimization (get room-id placement-data)))
      (ok true))))

;; Private helper functions

;; Calculate navigation difficulty based on equipment density
(define-private (calculate-navigation-difficulty (equipment-count uint) (total-area uint) (usable-area uint))
  (if (is-eq total-area u0) u0
    (let ((density-ratio (* (/ equipment-count total-area) u100))
          (space-ratio (if (is-eq total-area u0) u0 (* (/ usable-area total-area) u100))))
      (if (<= (+ density-ratio (- u100 space-ratio)) MAX_NAVIGATION_DIFFICULTY)
          (+ density-ratio (- u100 space-ratio))
          MAX_NAVIGATION_DIFFICULTY))))

;; Get transition effects based on transition type
(define-private (get-transition-effects (transition-type (string-ascii 30)))
  (if (is-eq transition-type "gym-to-storage")
      { new-function: "storage-room", equipment-change: 0, efficiency-change: -30 }
    (if (is-eq transition-type "storage-to-closet")
        { new-function: "walk-in-closet", equipment-change: 0, efficiency-change: -20 }
      (if (is-eq transition-type "active-to-abandoned")
          { new-function: "abandoned-room", equipment-change: 0, efficiency-change: -50 }
        { new-function: "unknown", equipment-change: 0, efficiency-change: 0 }))))

;; Update space optimization scores for a room
(define-private (update-space-optimization (room-id uint))
  (let ((room-data (unwrap! (map-get? rooms { room-id: room-id }) ERR_NOT_FOUND))
        (efficiency (calculate-space-efficiency room-data))
        (navigation (- u100 (get navigation-difficulty room-data)))
        (usage-ratio (calculate-usage-vs-space-ratio room-id)))
    (map-set space-optimization-scores
      { room-id: room-id, date: stacks-block-height }
      {
        efficiency-score: efficiency,
        navigation-score: navigation,
        usage-vs-space-ratio: usage-ratio,
        clothes-storage-ratio: (calculate-clothes-storage-ratio room-id),
        procrastination-index: (calculate-procrastination-index room-data)
      })
    (ok true)))

;; Calculate space efficiency for a room
(define-private (calculate-space-efficiency (room-data (tuple (owner principal) (room-name (string-ascii 30)) (original-purpose (string-ascii 50)) (current-function (string-ascii 50)) (total-area uint) (usable-area uint) (equipment-count uint) (navigation-difficulty uint) (last-cleaning uint) (created-at uint))))
  (if (is-eq (get total-area room-data) u0) u0
    (* (/ (get usable-area room-data) (get total-area room-data)) u100)))

;; Calculate usage vs space ratio for room equipment
(define-private (calculate-usage-vs-space-ratio (room-id uint))
  ;; Simplified calculation - in reality would iterate through equipment
  (let ((base-ratio u50)) ;; Placeholder for complex calculation
    base-ratio))

;; Calculate clothes storage ratio
(define-private (calculate-clothes-storage-ratio (room-id uint))
  ;; Simplified - would typically analyze equipment usage patterns
  u25)

;; Calculate procrastination index
(define-private (calculate-procrastination-index (room-data (tuple (owner principal) (room-name (string-ascii 30)) (original-purpose (string-ascii 50)) (current-function (string-ascii 50)) (total-area uint) (usable-area uint) (equipment-count uint) (navigation-difficulty uint) (last-cleaning uint) (created-at uint))))
  (let ((blocks-since-cleaning (- stacks-block-height (get last-cleaning room-data))))
    (if (<= (/ blocks-since-cleaning u100) u100)
        (/ blocks-since-cleaning u100)
        u100)))

;; Read-only functions

;; Get room details
(define-read-only (get-room (room-id uint))
  (map-get? rooms { room-id: room-id }))

;; Get equipment placement details
(define-read-only (get-equipment-placement (placement-id uint))
  (map-get? equipment-placement { placement-id: placement-id }))

;; Get space optimization scores
(define-read-only (get-optimization-scores (room-id uint) (date uint))
  (map-get? space-optimization-scores { room-id: room-id, date: date }))

;; Get navigation incident details
(define-read-only (get-navigation-incident (incident-id uint))
  (map-get? navigation-incidents { incident-id: incident-id }))

;; Get room transition history
(define-read-only (get-room-transition (room-id uint) (transition-type (string-ascii 30)))
  (map-get? room-transitions { room-id: room-id, transition-type: transition-type }))

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-rooms: (var-get total-rooms),
    total-equipment: (var-get total-equipment-pieces),
    global-space-efficiency: (var-get global-space-efficiency),
    navigation-incidents: (var-get total-navigation-incidents),
    next-room-id: (var-get next-room-id),
    next-placement-id: (var-get next-placement-id),
    next-incident-id: (var-get next-incident-id)
  }))

;; Calculate room space efficiency
(define-read-only (calculate-room-efficiency (room-id uint))
  (let ((room-data (map-get? rooms { room-id: room-id })))
    (match room-data
      room (ok (calculate-space-efficiency room))
      ERR_NOT_FOUND)))

