(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-session-expired (err u107))
(define-constant err-invalid-rating (err u108))
(define-constant err-already-rated (err u109))
(define-constant err-not-completed (err u110))

(define-data-var next-tutor-id uint u1)
(define-data-var next-session-id uint u1)
(define-data-var platform-fee-rate uint u250)

(define-constant err-badge-not-found (err u201))
(define-constant err-cannot-verify-self (err u202))
(define-constant err-already-verified (err u203))
(define-constant err-verification-expired (err u204))
(define-constant err-insufficient-verifications (err u205))

(define-constant err-dispute-exists (err u301))
(define-constant err-dispute-not-found (err u302))
(define-constant err-already-voted (err u303))
(define-constant err-dispute-window-closed (err u304))
(define-constant err-not-jury-eligible (err u305))
(define-constant err-dispute-active (err u306))

(define-constant err-invalid-tier (err u401))
(define-constant err-no-subscription (err u402))
(define-constant err-no-sessions-left (err u403))

(define-data-var next-subscription-id uint u1)

(define-data-var next-dispute-id uint u1)
(define-data-var jury-size-required uint u5)
(define-data-var dispute-window-blocks uint u720)

(define-data-var next-verification-id uint u1)
(define-data-var min-verifications-required uint u3)

(define-map tutors
  { tutor-id: uint }
  {
    tutor: principal,
    subject: (string-ascii 50),
    hourly-rate: uint,
    available: bool,
    total-sessions: uint,
    rating: uint
  }
)

(define-map tutor-by-principal
  { tutor: principal }
  { tutor-id: uint }
)

(define-map sessions
  { session-id: uint }
  {
    tutor-id: uint,
    student: principal,
    amount: uint,
    duration-hours: uint,
    status: (string-ascii 20),
    created-at: uint,
    completed-at: (optional uint),
    expires-at: uint
  }
)

(define-map escrow
  { session-id: uint }
  { amount: uint }
)

(define-map student-sessions
  { student: principal, session-id: uint }
  { active: bool }
)

(define-map tutor-sessions
  { tutor-id: uint, session-id: uint }
  { active: bool }
)

(define-map session-ratings
  { session-id: uint }
  { rating: uint, rated-at: uint }
)

(define-map tutor-rating-totals
  { tutor-id: uint }
  { total-rating-points: uint, total-ratings: uint }
)

(define-data-var total-tutors uint u0)
(define-data-var total-sessions uint u0)
(define-data-var platform-earnings uint u0)

(define-public (register-tutor (subject (string-ascii 50)) (hourly-rate uint))
  (let
    (
      (tutor-id (var-get next-tutor-id))
      (existing-tutor (map-get? tutor-by-principal { tutor: tx-sender }))
    )
    (asserts! (is-none existing-tutor) err-already-exists)
    (asserts! (> hourly-rate u0) err-invalid-amount)
    (map-set tutors
      { tutor-id: tutor-id }
      {
        tutor: tx-sender,
        subject: subject,
        hourly-rate: hourly-rate,
        available: true,
        total-sessions: u0,
        rating: u0
      }
    )
    (map-set tutor-by-principal
      { tutor: tx-sender }
      { tutor-id: tutor-id }
    )
    (var-set next-tutor-id (+ tutor-id u1))
    (var-set total-tutors (+ (var-get total-tutors) u1))
    (ok tutor-id)
  )
)

(define-public (update-availability (available bool))
  (let
    (
      (tutor-data (map-get? tutor-by-principal { tutor: tx-sender }))
    )
    (asserts! (is-some tutor-data) err-not-found)
    (let
      (
        (tutor-id (get tutor-id (unwrap! tutor-data err-not-found)))
        (current-tutor (unwrap! (map-get? tutors { tutor-id: tutor-id }) err-not-found))
      )
      (map-set tutors
        { tutor-id: tutor-id }
        (merge current-tutor { available: available })
      )
      (ok true)
    )
  )
)

(define-public (book-session (tutor-id uint) (duration-hours uint))
  (let
    (
      (tutor-data (unwrap! (map-get? tutors { tutor-id: tutor-id }) err-not-found))
      (session-id (var-get next-session-id))
      (total-amount (* (get hourly-rate tutor-data) duration-hours))
      (current-block stacks-block-height)
      (expires-at (+ current-block u144))
    )
    (asserts! (get available tutor-data) err-invalid-status)
    (asserts! (> duration-hours u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender (get tutor tutor-data))) err-unauthorized)
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    (map-set sessions
      { session-id: session-id }
      {
        tutor-id: tutor-id,
        student: tx-sender,
        amount: total-amount,
        duration-hours: duration-hours,
        status: "booked",
        created-at: current-block,
        completed-at: none,
        expires-at: expires-at
      }
    )
    (map-set escrow
      { session-id: session-id }
      { amount: total-amount }
    )
    (map-set student-sessions
      { student: tx-sender, session-id: session-id }
      { active: true }
    )
    (map-set tutor-sessions
      { tutor-id: tutor-id, session-id: session-id }
      { active: true }
    )
    (var-set next-session-id (+ session-id u1))
    (var-set total-sessions (+ (var-get total-sessions) u1))
    (ok session-id)
  )
)
(define-public (start-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (tutor-data (unwrap! (map-get? tutors { tutor-id: (get tutor-id session-data) }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get tutor tutor-data)) err-unauthorized)
    (asserts! (is-eq (get status session-data) "booked") err-invalid-status)
    (asserts! (< stacks-block-height (get expires-at session-data)) err-session-expired)
    (map-set sessions
      { session-id: session-id }
      (merge session-data { status: "in-progress" })
    )
    (ok true)
  )
)

(define-public (complete-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (escrow-data (unwrap! (map-get? escrow { session-id: session-id }) err-not-found))
      (tutor-data (unwrap! (map-get? tutors { tutor-id: (get tutor-id session-data) }) err-not-found))
      (platform-fee (/ (* (get amount escrow-data) (var-get platform-fee-rate)) u10000))
      (tutor-payment (- (get amount escrow-data) platform-fee))
    )
    (asserts! (is-eq tx-sender (get student session-data)) err-unauthorized)
    (asserts! (is-eq (get status session-data) "in-progress") err-invalid-status)
    (try! (as-contract (stx-transfer? tutor-payment tx-sender (get tutor tutor-data))))
    (map-set sessions
      { session-id: session-id }
      (merge session-data { 
        status: "completed",
        completed-at: (some stacks-block-height)
      })
    )
    (map-delete escrow { session-id: session-id })
    (map-set tutors
      { tutor-id: (get tutor-id session-data) }
      (merge tutor-data { 
        total-sessions: (+ (get total-sessions tutor-data) u1)
      })
    )
    (var-set platform-earnings (+ (var-get platform-earnings) platform-fee))
    (ok true)
  )
)
(define-public (cancel-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (escrow-data (unwrap! (map-get? escrow { session-id: session-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get student session-data)) err-unauthorized)
    (asserts! (is-eq (get status session-data) "booked") err-invalid-status)
    (try! (as-contract (stx-transfer? (get amount escrow-data) tx-sender (get student session-data))))
    (map-set sessions
      { session-id: session-id }
      (merge session-data { status: "cancelled" })
    )
    (map-delete escrow { session-id: session-id })
    (ok true)
  )
)

(define-public (refund-expired-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (escrow-data (unwrap! (map-get? escrow { session-id: session-id }) err-not-found))
    )
    (asserts! (>= stacks-block-height (get expires-at session-data)) err-invalid-status)
    (asserts! (is-eq (get status session-data) "booked") err-invalid-status)
    (try! (as-contract (stx-transfer? (get amount escrow-data) tx-sender (get student session-data))))
    (map-set sessions
      { session-id: session-id }
      (merge session-data { status: "expired" })
    )
    (map-delete escrow { session-id: session-id })
    (ok true)
  )
)

(define-public (update-hourly-rate (new-rate uint))
  (let
    (
      (tutor-data (map-get? tutor-by-principal { tutor: tx-sender }))
    )
    (asserts! (is-some tutor-data) err-not-found)
    (asserts! (> new-rate u0) err-invalid-amount)
    (let
      (
        (tutor-id (get tutor-id (unwrap! tutor-data err-not-found)))
        (current-tutor (unwrap! (map-get? tutors { tutor-id: tutor-id }) err-not-found))
      )
      (map-set tutors
        { tutor-id: tutor-id }
        (merge current-tutor { hourly-rate: new-rate })
      )
      (ok true)
    )
  )
)

(define-public (withdraw-platform-earnings)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let
      (
        (earnings (var-get platform-earnings))
      )
      (asserts! (> earnings u0) err-insufficient-funds)
      (try! (as-contract (stx-transfer? earnings tx-sender contract-owner)))
      (var-set platform-earnings u0)
      (ok earnings)
    )
  )
)

(define-read-only (get-tutor (tutor-id uint))
  (map-get? tutors { tutor-id: tutor-id })
)

(define-read-only (get-session (session-id uint))
  (map-get? sessions { session-id: session-id })
)

(define-read-only (get-tutor-by-principal (tutor principal))
  (map-get? tutor-by-principal { tutor: tutor })
)

(define-read-only (get-platform-stats)
  {
    total-tutors: (var-get total-tutors),
    total-sessions: (var-get total-sessions),
    platform-earnings: (var-get platform-earnings),
    platform-fee-rate: (var-get platform-fee-rate)
  }
)

(define-read-only (get-escrow-amount (session-id uint))
  (map-get? escrow { session-id: session-id })
)

(define-public (rate-tutor (session-id uint) (rating uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (existing-rating (map-get? session-ratings { session-id: session-id }))
      (tutor-id (get tutor-id session-data))
      (current-totals (default-to 
        { total-rating-points: u0, total-ratings: u0 }
        (map-get? tutor-rating-totals { tutor-id: tutor-id })
      ))
    )
    (asserts! (is-eq tx-sender (get student session-data)) err-unauthorized)
    (asserts! (is-eq (get status session-data) "completed") err-not-completed)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (is-none existing-rating) err-already-rated)
    (map-set session-ratings
      { session-id: session-id }
      { rating: rating, rated-at: stacks-block-height }
    )
    (let
      (
        (new-total-points (+ (get total-rating-points current-totals) rating))
        (new-total-ratings (+ (get total-ratings current-totals) u1))
        (new-average (/ (* new-total-points u100) new-total-ratings))
      )
      (map-set tutor-rating-totals
        { tutor-id: tutor-id }
        { total-rating-points: new-total-points, total-ratings: new-total-ratings }
      )
      (let
        (
          (tutor-data (unwrap! (map-get? tutors { tutor-id: tutor-id }) err-not-found))
        )
        (map-set tutors
          { tutor-id: tutor-id }
          (merge tutor-data { rating: new-average })
        )
        (ok new-average)
      )
    )
  )
)

(define-read-only (get-session-rating (session-id uint))
  (map-get? session-ratings { session-id: session-id })
)

(define-read-only (get-tutor-rating-details (tutor-id uint))
  (map-get? tutor-rating-totals { tutor-id: tutor-id })
)

(define-read-only (can-rate-session (session-id uint) (student principal))
  (match (map-get? sessions { session-id: session-id })
    session-data
      (and 
        (is-eq student (get student session-data))
        (is-eq (get status session-data) "completed")
        (is-none (map-get? session-ratings { session-id: session-id }))
      )
    false
  )
)


(define-map skill-badges
  { tutor-id: uint, skill: (string-ascii 30) }
  { verified: bool, verification-count: uint, earned-at: uint }
)

(define-map verification-requests
  { verification-id: uint }
  { 
    requester-tutor-id: uint,
    skill: (string-ascii 30),
    expires-at: uint,
    verifications-received: uint
  }
)

(define-map verification-votes
  { verification-id: uint, verifier-tutor-id: uint }
  { approved: bool, voted-at: uint }
)

(define-public (request-skill-verification (skill (string-ascii 30)))
  (let
    (
      (tutor-data (unwrap! (map-get? tutor-by-principal { tutor: tx-sender }) err-not-found))
      (tutor-id (get tutor-id tutor-data))
      (verification-id (var-get next-verification-id))
      (expires-at (+ stacks-block-height u1008))
    )
    (asserts! (is-none (map-get? skill-badges { tutor-id: tutor-id, skill: skill })) err-already-verified)
    (map-set verification-requests
      { verification-id: verification-id }
      {
        requester-tutor-id: tutor-id,
        skill: skill,
        expires-at: expires-at,
        verifications-received: u0
      }
    )
    (var-set next-verification-id (+ verification-id u1))
    (ok verification-id)
  )
)

(define-public (verify-skill (verification-id uint) (approved bool))
  (let
    (
      (verifier-data (unwrap! (map-get? tutor-by-principal { tutor: tx-sender }) err-not-found))
      (verifier-tutor-id (get tutor-id verifier-data))
      (request-data (unwrap! (map-get? verification-requests { verification-id: verification-id }) err-not-found))
      (existing-vote (map-get? verification-votes { verification-id: verification-id, verifier-tutor-id: verifier-tutor-id }))
    )
    (asserts! (< stacks-block-height (get expires-at request-data)) err-verification-expired)
    (asserts! (not (is-eq verifier-tutor-id (get requester-tutor-id request-data))) err-cannot-verify-self)
    (asserts! (is-none existing-vote) err-already-exists)
    (map-set verification-votes
      { verification-id: verification-id, verifier-tutor-id: verifier-tutor-id }
      { approved: approved, voted-at: stacks-block-height }
    )
    (if approved
      (let
        (
          (new-count (+ (get verifications-received request-data) u1))
        )
        (map-set verification-requests
          { verification-id: verification-id }
          (merge request-data { verifications-received: new-count })
        )
        (if (>= new-count (var-get min-verifications-required))
          (map-set skill-badges
            { tutor-id: (get requester-tutor-id request-data), skill: (get skill request-data) }
            { verified: true, verification-count: new-count, earned-at: stacks-block-height }
          )
          false
        )
      )
      false
    )
    (ok approved)
  )
)

(define-read-only (get-tutor-badges (tutor-id uint))
  (ok tutor-id)
)

(define-read-only (has-skill-badge (tutor-id uint) (skill (string-ascii 30)))
  (default-to false
    (get verified (map-get? skill-badges { tutor-id: tutor-id, skill: skill }))
  )
)

(define-read-only (get-verification-request (verification-id uint))
  (map-get? verification-requests { verification-id: verification-id })
)

(define-read-only (get-verification-status (verification-id uint))
  (match (map-get? verification-requests { verification-id: verification-id })
    request-data
      {
        active: (< stacks-block-height (get expires-at request-data)),
        progress: (get verifications-received request-data),
        required: (var-get min-verifications-required)
      }
    { active: false, progress: u0, required: u0 }
  )
)

(define-map tutor-performance-metrics
  { tutor-id: uint }
  {
    total-earnings: uint,
    average-session-duration: uint,
    completion-rate: uint,
    response-time-hours: uint,
    student-retention-rate: uint,
    peak-demand-subject: (string-ascii 50),
    last-updated: uint
  }
)

(define-map session-analytics
  { session-id: uint }
  {
    booking-to-start-hours: uint,
    actual-duration: uint,
    student-satisfaction: uint
  }
)

(define-map tutor-monthly-stats
  { tutor-id: uint, month-year: uint }
  {
    sessions-count: uint,
    total-earnings: uint,
    average-rating: uint
  }
)

(define-private (calculate-completion-rate (tutor-id uint))
  (let
    (
      (tutor-data (unwrap! (map-get? tutors { tutor-id: tutor-id }) u0))
      (session-count (get total-sessions tutor-data))
    )
    (if (> session-count u0) (/ (* session-count u100) session-count) u0)
  )
)

(define-private (update-performance-metrics (tutor-id uint) (session-earnings uint))
  (let
    (
      (current-metrics (default-to
        {
          total-earnings: u0,
          average-session-duration: u0,
          completion-rate: u0,
          response-time-hours: u0,
          student-retention-rate: u0,
          peak-demand-subject: "",
          last-updated: u0
        }
        (map-get? tutor-performance-metrics { tutor-id: tutor-id })
      ))
      (new-earnings (+ (get total-earnings current-metrics) session-earnings))
      (completion-rate (calculate-completion-rate tutor-id))
    )
    (map-set tutor-performance-metrics
      { tutor-id: tutor-id }
      (merge current-metrics {
        total-earnings: new-earnings,
        completion-rate: completion-rate,
        last-updated: stacks-block-height
      })
    )
  )
)

(define-public (record-session-analytics (session-id uint) (actual-duration uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (tutor-data (unwrap! (map-get? tutors { tutor-id: (get tutor-id session-data) }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get tutor tutor-data)) err-unauthorized)
    (asserts! (is-eq (get status session-data) "completed") err-invalid-status)
    (let
      (
        (booking-time (- (get created-at session-data) stacks-block-height))
      )
      (map-set session-analytics
        { session-id: session-id }
        {
          booking-to-start-hours: booking-time,
          actual-duration: actual-duration,
          student-satisfaction: u0
        }
      )
      (update-performance-metrics (get tutor-id session-data) (get amount session-data))
      (ok true)
    )
  )
)

(define-read-only (get-tutor-performance (tutor-id uint))
  (map-get? tutor-performance-metrics { tutor-id: tutor-id })
)

(define-read-only (get-session-analytics (session-id uint))
  (map-get? session-analytics { session-id: session-id })
)


(define-map session-disputes
  { session-id: uint }
  {
    dispute-id: uint,
    raised-by: principal,
    reason: (string-ascii 100),
    created-at: uint,
    status: (string-ascii 20),
    votes-for-tutor: uint,
    votes-for-student: uint,
    resolved-at: (optional uint)
  }
)

(define-map dispute-votes
  { dispute-id: uint, juror-tutor-id: uint }
  { vote-for-tutor: bool, voted-at: uint }
)

(define-public (raise-dispute (session-id uint) (reason (string-ascii 100)))
  (let
    (
      (session-data (unwrap! (map-get? sessions { session-id: session-id }) err-not-found))
      (tutor-data (unwrap! (map-get? tutors { tutor-id: (get tutor-id session-data) }) err-not-found))
      (dispute-id (var-get next-dispute-id))
      (completed-at (unwrap! (get completed-at session-data) err-not-completed))
    )
    (asserts! (is-eq tx-sender (get tutor tutor-data)) err-unauthorized)
    (asserts! (<= (- stacks-block-height completed-at) (var-get dispute-window-blocks)) err-dispute-window-closed)
    (asserts! (is-none (map-get? session-disputes { session-id: session-id })) err-dispute-exists)
    (map-set session-disputes
      { session-id: session-id }
      {
        dispute-id: dispute-id,
        raised-by: tx-sender,
        reason: reason,
        created-at: stacks-block-height,
        status: "open",
        votes-for-tutor: u0,
        votes-for-student: u0,
        resolved-at: none
      }
    )
    (var-set next-dispute-id (+ dispute-id u1))
    (ok dispute-id)
  )
)

(define-public (vote-on-dispute (session-id uint) (vote-for-tutor bool))
  (let
    (
      (dispute-data (unwrap! (map-get? session-disputes { session-id: session-id }) err-dispute-not-found))
      (juror-data (unwrap! (map-get? tutor-by-principal { tutor: tx-sender }) err-not-found))
      (juror-id (get tutor-id juror-data))
      (juror-profile (unwrap! (map-get? tutors { tutor-id: juror-id }) err-not-found))
      (existing-vote (map-get? dispute-votes { dispute-id: (get dispute-id dispute-data), juror-tutor-id: juror-id }))
    )
    (asserts! (>= (get total-sessions juror-profile) u5) err-not-jury-eligible)
    (asserts! (is-eq (get status dispute-data) "open") err-invalid-status)
    (asserts! (is-none existing-vote) err-already-voted)
    (map-set dispute-votes
      { dispute-id: (get dispute-id dispute-data), juror-tutor-id: juror-id }
      { vote-for-tutor: vote-for-tutor, voted-at: stacks-block-height }
    )
    (let
      (
        (new-tutor-votes (if vote-for-tutor (+ (get votes-for-tutor dispute-data) u1) (get votes-for-tutor dispute-data)))
        (new-student-votes (if vote-for-tutor (get votes-for-student dispute-data) (+ (get votes-for-student dispute-data) u1)))
      )
      (map-set session-disputes
        { session-id: session-id }
        (merge dispute-data { votes-for-tutor: new-tutor-votes, votes-for-student: new-student-votes })
      )
      (if (>= (+ new-tutor-votes new-student-votes) (var-get jury-size-required))
        (resolve-dispute-internal session-id)
        (ok true)
      )
    )
  )
)

(define-private (resolve-dispute-internal (session-id uint))
  (let
    (
      (dispute-data (unwrap! (map-get? session-disputes { session-id: session-id }) err-dispute-not-found))
    )
    (map-set session-disputes
      { session-id: session-id }
      (merge dispute-data {
        status: (if (> (get votes-for-tutor dispute-data) (get votes-for-student dispute-data)) "tutor-wins" "student-wins"),
        resolved-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

(define-read-only (get-dispute (session-id uint))
  (map-get? session-disputes { session-id: session-id })
)

(define-read-only (can-vote-on-dispute (session-id uint) (juror principal))
  (match (map-get? tutor-by-principal { tutor: juror })
    juror-data
      (match (map-get? tutors { tutor-id: (get tutor-id juror-data) })
        tutor-profile
          (and
            (>= (get total-sessions tutor-profile) u5)
            (match (map-get? session-disputes { session-id: session-id })
              dispute (and
                (is-eq (get status dispute) "open")
                (is-none (map-get? dispute-votes { dispute-id: (get dispute-id dispute), juror-tutor-id: (get tutor-id juror-data) }))
              )
              false
            )
          )
        false
      )
    false
  )
)

(define-map subscription-tiers
  { tier-name: (string-ascii 10) }
  { sessions-included: uint, discount-percent: uint }
)

(define-map tutor-subscriptions
  { tutor-id: uint, tier-name: (string-ascii 10) }
  { active: bool, price-per-tier: uint }
)

(define-map student-subscriptions
  { subscription-id: uint }
  { 
    student: principal,
    tutor-id: uint,
    tier-name: (string-ascii 10),
    sessions-remaining: uint,
    purchased-at: uint,
    expires-at: uint
  }
)

(map-set subscription-tiers { tier-name: "bronze" } { sessions-included: u5, discount-percent: u5 })
(map-set subscription-tiers { tier-name: "silver" } { sessions-included: u10, discount-percent: u10 })
(map-set subscription-tiers { tier-name: "gold" } { sessions-included: u20, discount-percent: u15 })

(define-public (enable-subscription-tier (tier-name (string-ascii 10)))
  (let
    (
      (tutor-data (unwrap! (map-get? tutor-by-principal { tutor: tx-sender }) err-not-found))
      (tutor-id (get tutor-id tutor-data))
      (tutor-profile (unwrap! (map-get? tutors { tutor-id: tutor-id }) err-not-found))
      (tier-info (unwrap! (map-get? subscription-tiers { tier-name: tier-name }) err-invalid-tier))
      (sessions-included (get sessions-included tier-info))
      (discount (get discount-percent tier-info))
      (hourly-rate (get hourly-rate tutor-profile))
      (full-price (* hourly-rate sessions-included))
      (discounted-price (- full-price (/ (* full-price discount) u100)))
    )
    (map-set tutor-subscriptions
      { tutor-id: tutor-id, tier-name: tier-name }
      { active: true, price-per-tier: discounted-price }
    )
    (ok discounted-price)
  )
)

(define-public (purchase-subscription (tutor-id uint) (tier-name (string-ascii 10)))
  (let
    (
      (tier-data (unwrap! (map-get? tutor-subscriptions { tutor-id: tutor-id, tier-name: tier-name }) err-invalid-tier))
      (tier-info (unwrap! (map-get? subscription-tiers { tier-name: tier-name }) err-invalid-tier))
      (subscription-id (var-get next-subscription-id))
      (price (get price-per-tier tier-data))
    )
    (asserts! (get active tier-data) err-invalid-tier)
    (try! (stx-transfer? price tx-sender (as-contract tx-sender)))
    (map-set student-subscriptions
      { subscription-id: subscription-id }
      {
        student: tx-sender,
        tutor-id: tutor-id,
        tier-name: tier-name,
        sessions-remaining: (get sessions-included tier-info),
        purchased-at: stacks-block-height,
        expires-at: (+ stacks-block-height u52560)
      }
    )
    (var-set next-subscription-id (+ subscription-id u1))
    (ok subscription-id)
  )
)

(define-public (redeem-subscription-session (subscription-id uint) (duration-hours uint))
  (let
    (
      (sub-data (unwrap! (map-get? student-subscriptions { subscription-id: subscription-id }) err-no-subscription))
      (session-id (var-get next-session-id))
      (tutor-profile (unwrap! (map-get? tutors { tutor-id: (get tutor-id sub-data) }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get student sub-data)) err-unauthorized)
    (asserts! (> (get sessions-remaining sub-data) u0) err-no-sessions-left)
    (asserts! (< stacks-block-height (get expires-at sub-data)) err-session-expired)
    (map-set student-subscriptions
      { subscription-id: subscription-id }
      (merge sub-data { sessions-remaining: (- (get sessions-remaining sub-data) u1) })
    )
    (map-set sessions
      { session-id: session-id }
      {
        tutor-id: (get tutor-id sub-data),
        student: tx-sender,
        amount: u0,
        duration-hours: duration-hours,
        status: "booked",
        created-at: stacks-block-height,
        completed-at: none,
        expires-at: (+ stacks-block-height u144)
      }
    )
    (var-set next-session-id (+ session-id u1))
    (ok session-id)
  )
)

(define-read-only (get-subscription (subscription-id uint))
  (map-get? student-subscriptions { subscription-id: subscription-id })
)

(define-read-only (get-tier-pricing (tutor-id uint) (tier-name (string-ascii 10)))
  (map-get? tutor-subscriptions { tutor-id: tutor-id, tier-name: tier-name })
)