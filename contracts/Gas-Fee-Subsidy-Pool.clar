(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-ELIGIBLE (err u101))
(define-constant ERR-INSUFFICIENT-FUNDS (err u102))
(define-constant ERR-ALREADY-REGISTERED (err u103))
(define-constant ERR-NOT-REGISTERED (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-COOLDOWN-ACTIVE (err u106))

(define-data-var pool-balance uint u0)
(define-data-var min-subsidy uint u1000000)
(define-data-var max-subsidy uint u10000000)
(define-data-var cooldown-period uint u144)
(define-data-var registration-fee uint u500000)
(define-data-var total-users uint u0)
(define-data-var total-subsidies-paid uint u0)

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
