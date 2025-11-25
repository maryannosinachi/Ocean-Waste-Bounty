;; Ocean Cleanup Rewards Contract
;; Blockchain-based incentive program that distributes cryptocurrency rewards to participants
;; who collect marine plastic waste and submit verified cleanup activities with photographic evidence

(define-constant admin-principal tx-sender)

;; Error codes for validation and authorization failures
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-AMOUNT (err u101))
(define-constant ERR-INSUFFICIENT-FUNDS (err u102))
(define-constant ERR-USER-NOT-FOUND (err u103))
(define-constant ERR-SUBMISSION-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-VERIFIED (err u105))
(define-constant ERR-INVALID-LOCATION (err u106))
(define-constant ERR-REWARD-FAILED (err u107))
(define-constant ERR-TRANSFER-FAILED (err u108))
(define-constant ERR-INVALID-VERIFIER (err u109))
(define-constant ERR-DEADLINE-PASSED (err u110))

;; Cleanup submission validation parameters
(define-constant min-kilograms u1)
(define-constant max-kilograms u10000)
(define-constant tokens-per-kg u100)
(define-constant verification-bonus u150)
(define-constant verification-window u144)
(define-constant max-location-length u100)
(define-constant min-hash-length u32)
(define-constant max-hash-length u64)

;; Global contract state tracking
(define-data-var is-active bool true)
(define-data-var total-plastic-collected uint u0)
(define-data-var total-rewards-issued uint u0)
(define-data-var reward-pool uint u1000000)
(define-data-var verifier-stake-requirement uint u10000)

;; Storage for cleanup submission records
(define-map submissions
    uint
    {
        submitter: principal,
        location: (string-ascii 100),
        kilograms: uint,
        block-submitted: uint,
        is-verified: bool,
        verified-by: (optional principal),
        reward-amount: uint,
        photo-hash: (string-ascii 64)
    }
)

;; User participation tracking
(define-map user-stats
    principal
    {
        submission-count: uint,
        total-kilograms: uint,
        total-rewards: uint,
        reputation: uint,
        joined-at-block: uint
    }
)

;; Authorized verifier registry
(define-map verifiers
    principal
    {
        stake: uint,
        verifications-completed: uint,
        reputation: uint,
        is-active: bool
    }
)

;; Location-based cleanup analytics
(define-map location-stats
    (string-ascii 100)
    {
        cleanup-count: uint,
        total-kilograms: uint,
        last-cleanup-block: uint
    }
)

;; Submission ID counter
(define-data-var next-submission-id uint u1)

;; User token balances
(define-map balances principal uint)

;; Admin function to pause or resume contract operations
(define-public (set-contract-status (new-status bool))
    (begin
        (asserts! (is-eq tx-sender admin-principal) ERR-NOT-AUTHORIZED)
        (var-set is-active new-status)
        (ok new-status)
    )
)

;; Admin function to update the reward pool
(define-public (update-reward-pool (amount uint))
    (begin
        (asserts! (is-eq tx-sender admin-principal) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (var-set reward-pool amount)
        (ok amount)
    )
)

;; Register as a verifier by staking tokens
(define-public (register-verifier (stake-amount uint))
    (let ((current-balance (default-to u0 (map-get? balances tx-sender))))
        (asserts! (var-get is-active) ERR-NOT-AUTHORIZED)
        (asserts! (>= stake-amount (var-get verifier-stake-requirement)) ERR-INVALID-AMOUNT)
        (asserts! (>= current-balance stake-amount) ERR-INSUFFICIENT-FUNDS)
        (map-set balances tx-sender (- current-balance stake-amount))
        (map-set verifiers tx-sender {
            stake: stake-amount,
            verifications-completed: u0,
            reputation: u100,
            is-active: true
        })
        (ok true)
    )
)

;; Submit a cleanup activity for verification
(define-public (submit-cleanup (location (string-ascii 100)) (kilograms uint) (photo-hash (string-ascii 64)))
    (let (
        (submission-id (var-get next-submission-id))
        (hash-length (len photo-hash))
    )
        (asserts! (var-get is-active) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= kilograms min-kilograms) (<= kilograms max-kilograms)) ERR-INVALID-AMOUNT)
        (asserts! (and (> (len location) u0) (<= (len location) max-location-length)) ERR-INVALID-LOCATION)
        (asserts! (and (>= hash-length min-hash-length) (<= hash-length max-hash-length)) ERR-INVALID-AMOUNT)
        (map-set submissions submission-id {
            submitter: tx-sender,
            location: location,
            kilograms: kilograms,
            block-submitted: block-height,
            is-verified: false,
            verified-by: none,
            reward-amount: u0,
            photo-hash: photo-hash
        })
        (update-user-stats tx-sender kilograms u0)
        (update-location-stats location kilograms)
        (var-set next-submission-id (+ submission-id u1))
        (var-set total-plastic-collected (+ (var-get total-plastic-collected) kilograms))
        (ok submission-id)
    )
)

;; Verify a cleanup submission and distribute rewards
(define-public (verify-submission (submission-id uint) (approved bool))
    (let (
        (submission (unwrap! (map-get? submissions submission-id) ERR-SUBMISSION-NOT-FOUND))
        (verifier-info (unwrap! (map-get? verifiers tx-sender) ERR-INVALID-VERIFIER))
    )
        (asserts! (var-get is-active) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active verifier-info) ERR-INVALID-VERIFIER)
        (asserts! (is-eq (get is-verified submission) false) ERR-ALREADY-VERIFIED)
        (asserts! (<= (- block-height (get block-submitted submission)) verification-window) ERR-DEADLINE-PASSED)
        (map-set submissions submission-id (merge submission {
            is-verified: approved,
            verified-by: (some tx-sender)
        }))
        (if approved
            (let ((reward (calculate-reward (get kilograms submission) true)))
                (if (is-ok (distribute-reward (get submitter submission) reward submission-id))
                    (begin
                        (update-verifier-stats tx-sender)
                        (ok true)
                    )
                    ERR-REWARD-FAILED
                )
            )
            (begin
                (update-verifier-stats tx-sender)
                (ok false)
            )
        )
    )
)

;; Calculate reward tokens based on weight and verification
(define-private (calculate-reward (kilograms uint) (verified bool))
    (let ((base-reward (* kilograms tokens-per-kg)))
        (if verified
            (/ (* base-reward verification-bonus) u100)
            base-reward
        )
    )
)

;; Transfer rewards from pool to user
(define-private (distribute-reward (recipient principal) (amount uint) (submission-id uint))
    (let (
        (recipient-balance (default-to u0 (map-get? balances recipient)))
        (pool-balance (var-get reward-pool))
    )
        (asserts! (>= pool-balance amount) ERR-INSUFFICIENT-FUNDS)
        (map-set balances recipient (+ recipient-balance amount))
        (var-set reward-pool (- pool-balance amount))
        (var-set total-rewards-issued (+ (var-get total-rewards-issued) amount))
        (let ((submission (unwrap! (map-get? submissions submission-id) ERR-SUBMISSION-NOT-FOUND)))
            (map-set submissions submission-id (merge submission {
                reward-amount: amount
            }))
        )
        (update-user-stats recipient u0 amount)
        (ok amount)
    )
)

;; Update user statistics after cleanup submission or reward
(define-private (update-user-stats (user principal) (kilograms uint) (rewards uint))
    (let ((stats (default-to 
            {submission-count: u0, total-kilograms: u0, total-rewards: u0, reputation: u50, joined-at-block: block-height}
            (map-get? user-stats user)
        )))
        (map-set user-stats user {
            submission-count: (+ (get submission-count stats) (if (> kilograms u0) u1 u0)),
            total-kilograms: (+ (get total-kilograms stats) kilograms),
            total-rewards: (+ (get total-rewards stats) rewards),
            reputation: (calculate-reputation 
                (+ (get submission-count stats) (if (> kilograms u0) u1 u0))
                (+ (get total-kilograms stats) kilograms)
            ),
            joined-at-block: (get joined-at-block stats)
        })
    )
)

;; Update location statistics after cleanup
(define-private (update-location-stats (location (string-ascii 100)) (kilograms uint))
    (let ((stats (default-to 
            {cleanup-count: u0, total-kilograms: u0, last-cleanup-block: u0}
            (map-get? location-stats location)
        )))
        (map-set location-stats location {
            cleanup-count: (+ (get cleanup-count stats) u1),
            total-kilograms: (+ (get total-kilograms stats) kilograms),
            last-cleanup-block: block-height
        })
    )
)

;; Update verifier statistics after verification
(define-private (update-verifier-stats (verifier principal))
    (let (
        (info (unwrap-panic (map-get? verifiers verifier)))
        (new-reputation (+ (get reputation info) u5))
    )
        (map-set verifiers verifier (merge info {
            verifications-completed: (+ (get verifications-completed info) u1),
            reputation: (if (<= new-reputation u1000) new-reputation u1000)
        }))
    )
)

;; Calculate user reputation score
(define-private (calculate-reputation (submission-count uint) (kilograms uint))
    (let (
        (submission-score (* submission-count u10))
        (kilogram-score (/ kilograms u10))
        (total (+ submission-score kilogram-score))
    )
        (if (<= total u1000) total u1000)
    )
)

;; Retrieve submission details
(define-read-only (get-submission (submission-id uint))
    (map-get? submissions submission-id)
)

;; Retrieve user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

;; Retrieve verifier information
(define-read-only (get-verifier (verifier principal))
    (map-get? verifiers verifier)
)

;; Retrieve location statistics
(define-read-only (get-location-stats (location (string-ascii 100)))
    (map-get? location-stats location)
)

;; Retrieve user balance
(define-read-only (get-balance (user principal))
    (default-to u0 (map-get? balances user))
)

;; Retrieve contract statistics
(define-read-only (get-contract-stats)
    {
        total-plastic: (var-get total-plastic-collected),
        total-rewards: (var-get total-rewards-issued),
        pool: (var-get reward-pool),
        active: (var-get is-active),
        next-id: (var-get next-submission-id)
    }
)

;; Calculate potential reward amount
(define-read-only (estimate-reward (kilograms uint) (verified bool))
    (calculate-reward kilograms verified)
)

;; Emergency withdrawal of reward pool by admin
(define-public (emergency-withdraw)
    (let ((pool-balance (var-get reward-pool)))
        (asserts! (is-eq tx-sender admin-principal) ERR-NOT-AUTHORIZED)
        (asserts! (> pool-balance u0) ERR-INSUFFICIENT-FUNDS)
        (map-set balances admin-principal 
            (+ (default-to u0 (map-get? balances admin-principal)) pool-balance))
        (var-set reward-pool u0)
        (ok pool-balance)
    )
)

;; Withdraw verifier stake and deactivate
(define-public (withdraw-stake)
    (let (
        (info (unwrap! (map-get? verifiers tx-sender) ERR-INVALID-VERIFIER))
        (stake-amount (get stake info))
    )
        (asserts! (get is-active info) ERR-INVALID-VERIFIER)
        (map-set verifiers tx-sender (merge info {is-active: false}))
        (map-set balances tx-sender 
            (+ (default-to u0 (map-get? balances tx-sender)) stake-amount))
        (ok stake-amount)
    )
)