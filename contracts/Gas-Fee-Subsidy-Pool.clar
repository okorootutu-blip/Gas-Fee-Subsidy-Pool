(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-ELIGIBLE (err u101))
(define-constant ERR-INSUFFICIENT-FUNDS (err u102))
(define-constant ERR-ALREADY-REGISTERED (err u103))
(define-constant ERR-NOT-REGISTERED (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-COOLDOWN-ACTIVE (err u106))

(define-constant ERR-POOL-PAUSED (err u108))
(define-constant ERR-INVALID-THRESHOLD (err u109))

(define-data-var pool-paused bool false)
(define-data-var auto-pause-enabled bool true)
(define-data-var critical-threshold-percentage uint u1000)
(define-data-var pause-trigger-block uint u0)
(define-data-var total-pauses-triggered uint u0)

(define-data-var pool-balance uint u0)
(define-data-var min-subsidy uint u1000000)
(define-data-var max-subsidy uint u10000000)
(define-data-var cooldown-period uint u144)
(define-data-var registration-fee uint u500000)
(define-data-var total-users uint u0)
(define-data-var total-subsidies-paid uint u0)

(define-data-var analytics-enabled bool true)
(define-data-var ranking-update-interval uint u1008)

(define-map registered-users principal {
  registration-block: uint,
  last-subsidy-block: uint,
  total-received: uint,
  is-active: bool
})

(define-map user-applications principal {
  applied-block: uint,
  reason: (string-ascii 256),
  approved: bool
})

(define-map dao-votes principal {
  proposal-id: uint,
  vote: bool,
  block-height: uint
})

(define-read-only (get-pool-balance)
  (var-get pool-balance)
)

(define-read-only (get-user-info (user principal))
  (map-get? registered-users user)
)

(define-read-only (get-application-info (user principal))
  (map-get? user-applications user)
)

(define-read-only (is-eligible-for-subsidy (user principal))
  (match (map-get? registered-users user)
    user-data (and 
      (get is-active user-data)
      (>= (- stacks-block-height (get last-subsidy-block user-data)) (var-get cooldown-period))
    )
    false
  )
)

(define-read-only (calculate-subsidy-amount (user principal))
  (match (map-get? registered-users user)
    user-data (let (
      (blocks-since-registration (- stacks-block-height (get registration-block user-data)))
      (base-amount (var-get min-subsidy))
      (bonus (if (< (get total-received user-data) u5000000) 
        (/ (var-get max-subsidy) u2) 
        u0))
    )
      (+ base-amount bonus)
    )
    u0
  )
)

(define-read-only (get-contract-stats)
  {
    pool-balance: (var-get pool-balance),
    total-users: (var-get total-users),
    total-subsidies-paid: (var-get total-subsidies-paid),
    min-subsidy: (var-get min-subsidy),
    max-subsidy: (var-get max-subsidy),
    cooldown-period: (var-get cooldown-period)
  }
)

(define-public (fund-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set pool-balance (+ (var-get pool-balance) amount))
    (ok amount)
  )
)

(define-public (apply-for-subsidy (reason (string-ascii 256)))
  (let (
    (existing-app (map-get? user-applications tx-sender))
  )
    (if (is-none existing-app)
      (begin
        (map-set user-applications tx-sender {
          applied-block: stacks-block-height,
          reason: reason,
          approved: false
        })
        (ok true)
      )
      (err ERR-ALREADY-REGISTERED)
    )
  )
)

(define-public (register-user (user principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (let (
      (app-info (unwrap! (map-get? user-applications user) ERR-NOT-REGISTERED))
    )
      (asserts! (not (get approved app-info)) ERR-ALREADY-REGISTERED)
      (try! (stx-transfer? (var-get registration-fee) (as-contract tx-sender) tx-sender))
      (map-set registered-users user {
        registration-block: stacks-block-height,
        last-subsidy-block: u0,
        total-received: u0,
        is-active: true
      })
      (map-set user-applications user (merge app-info {approved: true}))
      (var-set total-users (+ (var-get total-users) u1))
      (ok true)
    )
  )
)

(define-public (request-gas-subsidy)
  (let (
    (user-info (unwrap! (map-get? registered-users tx-sender) ERR-NOT-REGISTERED))
    (subsidy-amount (calculate-subsidy-amount tx-sender))
  )
    (asserts! (get is-active user-info) ERR-NOT-ELIGIBLE)
    (asserts! (>= (- stacks-block-height (get last-subsidy-block user-info)) (var-get cooldown-period)) ERR-COOLDOWN-ACTIVE)
    (asserts! (<= subsidy-amount (var-get pool-balance)) ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? subsidy-amount tx-sender tx-sender)))
    (var-set pool-balance (- (var-get pool-balance) subsidy-amount))
    (var-set total-subsidies-paid (+ (var-get total-subsidies-paid) subsidy-amount))
    
    (map-set registered-users tx-sender (merge user-info {
      last-subsidy-block: stacks-block-height,
      total-received: (+ (get total-received user-info) subsidy-amount)
    }))
    (ok subsidy-amount)
  )
)

(define-public (deactivate-user (user principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (let ((user-data (unwrap! (map-get? registered-users user) ERR-NOT-REGISTERED)))
      (map-set registered-users user (merge user-data {is-active: false}))
      (ok true)
    )
  )
)

(define-public (update-parameters (new-min-subsidy uint) (new-max-subsidy uint) (new-cooldown uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (> new-min-subsidy u0) ERR-INVALID-AMOUNT)
    (asserts! (> new-max-subsidy new-min-subsidy) ERR-INVALID-AMOUNT)
    (var-set min-subsidy new-min-subsidy)
    (var-set max-subsidy new-max-subsidy)
    (var-set cooldown-period new-cooldown)
    (ok true)
  )
)

(define-public (emergency-withdraw)
  (let (
    (balance (var-get pool-balance))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (try! (as-contract (stx-transfer? balance tx-sender CONTRACT-OWNER)))
    (var-set pool-balance u0)
    (ok balance)
  )
)

(define-public (donate-to-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set pool-balance (+ (var-get pool-balance) amount))
    (ok amount)
  )
)



(define-map user-analytics principal {
  subsidy-count: uint,
  total-amount-received: uint,
  avg-time-between-requests: uint,
  efficiency-score: uint,
  last-score-update: uint,
  usage-pattern-score: uint
})

(define-map user-rankings uint principal)
(define-map ranking-positions principal uint)
(define-data-var total-ranked-users uint u0)

(define-read-only (get-user-analytics (user principal))
  (map-get? user-analytics user)
)

(define-read-only (get-user-ranking (user principal))
  (map-get? ranking-positions user)
)

(define-read-only (get-top-users (limit uint))
  (let ((max-limit (if (> limit u20) u20 limit)))
    (map get-user-by-rank (generate-sequence u1 max-limit))
  )
)

(define-read-only (get-user-by-rank (rank uint))
  (map-get? user-rankings rank)
)

(define-read-only (generate-sequence (start uint) (end uint))
  (if (<= start end)
    (list start)
    (list)
  )
)

(define-private (calculate-efficiency-score (user principal))
  (match (map-get? user-analytics user)
    analytics (let (
      (subsidy-count (get subsidy-count analytics))
      (total-received (get total-amount-received analytics))
      (avg-interval (get avg-time-between-requests analytics))
    )
      (if (> subsidy-count u0)
        (let (
          (frequency-score (let ((score (/ (* subsidy-count u1000) u50))) (if (> score u100) u100 score)))
          (amount-score (let ((score (/ total-received u100000))) (if (> score u100) u100 score)))
          (timing-score (if (> avg-interval u0) 
            (let ((score (/ u14400 avg-interval))) (if (> score u100) u100 score)) u0))
        )
          (/ (+ frequency-score amount-score timing-score) u3)
        )
        u0
      )
    )
    u0
  )
)

(define-private (update-user-analytics (user principal) (amount uint))
  (let (
    (current-analytics (default-to {
      subsidy-count: u0,
      total-amount-received: u0,
      avg-time-between-requests: u0,
      efficiency-score: u0,
      last-score-update: stacks-block-height,
      usage-pattern-score: u0
    } (map-get? user-analytics user)))
    (new-count (+ (get subsidy-count current-analytics) u1))
    (new-total (+ (get total-amount-received current-analytics) amount))
  )
    (map-set user-analytics user (merge current-analytics {
      subsidy-count: new-count,
      total-amount-received: new-total,
      efficiency-score: (calculate-efficiency-score user),
      last-score-update: stacks-block-height
    }))
    (update-rankings user)
  )
)

(define-private (update-rankings (user principal))
  (let (
    (user-score (calculate-efficiency-score user))
    (current-position (map-get? ranking-positions user))
  )
    (if (is-none current-position)
      (let ((new-rank (+ (var-get total-ranked-users) u1)))
        (map-set user-rankings new-rank user)
        (map-set ranking-positions user new-rank)
        (var-set total-ranked-users new-rank)
      )
      true
    )
  )
)

(define-constant ERR-RESERVE-VIOLATION (err u107))

(define-data-var reserve-ratio uint u2000)
(define-data-var minimum-reserve-balance uint u50000000)
(define-data-var reserve-locked bool false)

(define-map reserve-history uint {
  timestamp-block: uint,
  action: (string-ascii 32),
  old-ratio: uint,
  new-ratio: uint,
  triggered-by: principal
})

(define-data-var reserve-history-index uint u0)

(define-read-only (get-reserve-info)
  {
    reserve-ratio: (var-get reserve-ratio),
    minimum-reserve: (var-get minimum-reserve-balance),
    is-locked: (var-get reserve-locked),
    current-reserve: (calculate-required-reserve),
    available-balance: (get-available-balance)
  }
)

(define-read-only (get-available-balance)
  (let (
    (total-balance (var-get pool-balance))
    (required-reserve (calculate-required-reserve))
  )
    (if (> total-balance required-reserve)
      (- total-balance required-reserve)
      u0
    )
  )
)

(define-read-only (is-reserve-healthy)
  (let (
    (current-balance (var-get pool-balance))
    (required (calculate-required-reserve))
  )
    (>= current-balance required)
  )
)

(define-private (calculate-required-reserve)
  (let (
    (ratio-based (/ (* (var-get pool-balance) (var-get reserve-ratio)) u10000))
    (minimum (var-get minimum-reserve-balance))
  )
    (if (> ratio-based minimum) ratio-based minimum)
  )
)

(define-public (set-reserve-parameters (new-ratio uint) (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= new-ratio u10000) ERR-INVALID-AMOUNT)
    (asserts! (> new-minimum u0) ERR-INVALID-AMOUNT)
    (map-set reserve-history (var-get reserve-history-index) {
      timestamp-block: stacks-block-height,
      action: "parameter-update",
      old-ratio: (var-get reserve-ratio),
      new-ratio: new-ratio,
      triggered-by: tx-sender
    })
    (var-set reserve-history-index (+ (var-get reserve-history-index) u1))
    (var-set reserve-ratio new-ratio)
    (var-set minimum-reserve-balance new-minimum)
    (ok true)
  )
)

(define-public (lock-reserve)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set reserve-locked true)
    (ok true)
  )
)

(define-public (unlock-reserve)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set reserve-locked false)
    (ok true)
  )
)


(define-map pool-health-snapshots uint {
  snapshot-block: uint,
  pool-balance: uint,
  health-percentage: uint,
  was-paused: bool,
  active-users: uint
})

(define-data-var health-snapshot-index uint u0)

(define-read-only (get-pool-health-status)
  {
    is-paused: (var-get pool-paused),
    auto-pause-enabled: (var-get auto-pause-enabled),
    current-balance: (var-get pool-balance),
    health-percentage: (calculate-health-percentage),
    critical-threshold: (var-get critical-threshold-percentage),
    is-operational: (is-pool-operational),
    pause-trigger-block: (var-get pause-trigger-block),
    total-pauses: (var-get total-pauses-triggered)
  }
)

(define-read-only (is-pool-operational)
  (not (var-get pool-paused))
)

(define-read-only (get-pause-history (index uint))
  (map-get? pool-health-snapshots index)
)

(define-private (calculate-health-percentage)
  (let (
    (current-balance (var-get pool-balance))
    (total-distributed (var-get total-subsidies-paid))
    (total-funded (+ current-balance total-distributed))
  )
    (if (> total-funded u0)
      (/ (* current-balance u10000) total-funded)
      u10000
    )
  )
)

(define-private (check-and-update-pool-health)
  (let (
    (health-pct (calculate-health-percentage))
    (threshold (var-get critical-threshold-percentage))
    (auto-pause (var-get auto-pause-enabled))
  )
    (if (and auto-pause (< health-pct threshold) (not (var-get pool-paused)))
      (begin
        (var-set pool-paused true)
        (var-set pause-trigger-block stacks-block-height)
        (var-set total-pauses-triggered (+ (var-get total-pauses-triggered) u1))
        (map-set pool-health-snapshots (var-get health-snapshot-index) {
          snapshot-block: stacks-block-height,
          pool-balance: (var-get pool-balance),
          health-percentage: health-pct,
          was-paused: true,
          active-users: (var-get total-users)
        })
        (var-set health-snapshot-index (+ (var-get health-snapshot-index) u1))
        false
      )
      true
    )
  )
)

(define-public (toggle-auto-pause (enabled bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set auto-pause-enabled enabled)
    (ok enabled)
  )
)

(define-public (set-critical-threshold (percentage uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= percentage u10000) ERR-INVALID-THRESHOLD)
    (asserts! (> percentage u0) ERR-INVALID-THRESHOLD)
    (var-set critical-threshold-percentage percentage)
    (ok percentage)
  )
)

(define-public (manual-resume-pool)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set pool-paused false)
    (ok true)
  )
)