(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-registered (err u101))
(define-constant err-already-registered (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-score (err u104))
(define-constant err-game-not-found (err u105))
(define-constant err-already-claimed (err u106))
(define-constant err-reward-expired (err u107))
(define-constant err-invalid-game-type (err u108))
(define-constant err-contract-paused (err u109))

(define-fungible-token game-token)

(define-data-var total-players uint u0)
(define-data-var total-games-played uint u0)
(define-data-var reward-pool uint u0)
(define-data-var base-reward-rate uint u10)
(define-data-var bonus-multiplier uint u2)
(define-data-var contract-paused bool false)

(define-map players principal {
    registered: bool,
    total-games: uint,
    total-score: uint,
    total-rewards: uint,
    level: uint,
    last-game-block: uint
})

(define-map game-sessions uint {
    player: principal,
    game-type: (string-ascii 20),
    score: uint,
    timestamp: uint,
    reward-amount: uint,
    claimed: bool,
    bonus-eligible: bool
})

(define-map leaderboard uint {
    player: principal,
    score: uint,
    rank: uint
})

(define-map game-types (string-ascii 20) {
    active: bool,
    base-multiplier: uint,
    min-score: uint,
    max-reward: uint
})

(define-public (initialize-contract (initial-reward-pool uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (try! (ft-mint? game-token initial-reward-pool tx-sender))
        (var-set reward-pool initial-reward-pool)
        (try! (add-game-type "puzzle" u1 u100 u1000))
        (try! (add-game-type "arcade" u2 u50 u2000))
        (try! (add-game-type "strategy" u3 u200 u5000))
        (ok true)
    )
)

(define-public (register-player)
    (let ((player-data (map-get? players tx-sender)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (is-none player-data) err-already-registered)
        (map-set players tx-sender {
            registered: true,
            total-games: u0,
            total-score: u0,
            total-rewards: u0,
            level: u1,
            last-game-block: stacks-block-height
        })
        (var-set total-players (+ (var-get total-players) u1))
        (ok true)
    )
)

(define-public (add-game-type (game-type (string-ascii 20)) (multiplier uint) (min-score uint) (max-reward uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set game-types game-type {
            active: true,
            base-multiplier: multiplier,
            min-score: min-score,
            max-reward: max-reward
        })
        (ok true)
    )
)

(define-public (submit-game-score (game-type (string-ascii 20)) (score uint))
    (let (
        (player-data (unwrap! (map-get? players tx-sender) err-not-registered))
        (game-config (unwrap! (map-get? game-types game-type) err-invalid-game-type))
        (game-id (+ (var-get total-games-played) u1))
        (reward-amount (calculate-reward score (get base-multiplier game-config)))
        (bonus-eligible (and (>= score (* (get min-score game-config) u2)) 
                           (> stacks-block-height (+ (get last-game-block player-data) u10))))
    )
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (get active game-config) err-invalid-game-type)
        (asserts! (>= score (get min-score game-config)) err-invalid-score)
        (asserts! (<= reward-amount (get max-reward game-config)) err-invalid-score)
        
        (map-set game-sessions game-id {
            player: tx-sender,
            game-type: game-type,
            score: score,
            timestamp: stacks-block-height,
            reward-amount: (if bonus-eligible (* reward-amount (var-get bonus-multiplier)) reward-amount),
            claimed: false,
            bonus-eligible: bonus-eligible
        })
        
        (map-set players tx-sender (merge player-data {
            total-games: (+ (get total-games player-data) u1),
            total-score: (+ (get total-score player-data) score),
            level: (calculate-player-level (+ (get total-score player-data) score)),
            last-game-block: stacks-block-height
        }))
        
        (begin
            (var-set total-games-played game-id)
            (update-leaderboard tx-sender (+ (get total-score player-data) score))
            (ok game-id)
        )
    )
)

(define-public (claim-reward (game-id uint))
    (let (
        (game-data (unwrap! (map-get? game-sessions game-id) err-game-not-found))
        (player-data (unwrap! (map-get? players tx-sender) err-not-registered))
    )
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (is-eq (get player game-data) tx-sender) err-owner-only)
        (asserts! (not (get claimed game-data)) err-already-claimed)
        (asserts! (<= (get timestamp game-data) (+ stacks-block-height u1000)) err-reward-expired)
        (asserts! (>= (var-get reward-pool) (get reward-amount game-data)) err-insufficient-balance)
        
        (try! (ft-mint? game-token (get reward-amount game-data) tx-sender))
        (map-set game-sessions game-id (merge game-data { claimed: true }))
        (map-set players tx-sender (merge player-data {
            total-rewards: (+ (get total-rewards player-data) (get reward-amount game-data))
        }))
        (var-set reward-pool (- (var-get reward-pool) (get reward-amount game-data)))
        (ok (get reward-amount game-data))
    )
)

(define-public (batch-claim-rewards (game-ids (list 10 uint)))
    (let ((results (map claim-reward-internal game-ids)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (ok results)
    )
)

(define-private (claim-reward-internal (game-id uint))
    (match (claim-reward game-id)
        success success
        error u0
    )
)

(define-public (add-reward-pool (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (try! (ft-mint? game-token amount tx-sender))
        (var-set reward-pool (+ (var-get reward-pool) amount))
        (ok amount)
    )
)

(define-public (update-reward-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set base-reward-rate new-rate)
        (ok new-rate)
    )
)

(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set contract-paused true)
        (ok true)
    )
)

(define-public (unpause-contract)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set contract-paused false)
        (ok true)
    )
)

(define-private (calculate-reward (score uint) (multiplier uint))
    (let ((base-reward (* score (var-get base-reward-rate))))
        (* base-reward multiplier)
    )
)

(define-private (calculate-player-level (total-score uint))
    (if (<= total-score u1000) u1
    (if (<= total-score u5000) u2  
    (if (<= total-score u15000) u3
    (if (<= total-score u35000) u4
    u5))))
)

(define-private (update-leaderboard (player principal) (score uint))
    (let ((current-rank (+ (var-get total-players) u1)))
        (map-set leaderboard current-rank {
            player: player,
            score: score,
            rank: current-rank
        })
    )
)

(define-read-only (get-player-stats (player principal))
    (map-get? players player)
)

(define-read-only (get-game-session (game-id uint))
    (map-get? game-sessions game-id)
)

(define-read-only (get-contract-stats)
    {
        total-players: (var-get total-players),
        total-games: (var-get total-games-played),
        reward-pool: (var-get reward-pool),
        base-reward-rate: (var-get base-reward-rate),
        paused: (var-get contract-paused)
    }
)

(define-read-only (get-game-type-config (game-type (string-ascii 20)))
    (map-get? game-types game-type)
)

(define-read-only (get-player-balance (player principal))
    (ft-get-balance game-token player)
)

(define-read-only (get-top-players (limit uint))
    (list 
        {player: contract-owner, score: u0, rank: u1}
    )
)

(define-read-only (is-player-registered (player principal))
    (default-to false (get registered (map-get? players player)))
)

(define-read-only (get-unclaimed-rewards (player principal))
    (let ((game1 (get-game-reward-if-unclaimed player u1))
          (game2 (get-game-reward-if-unclaimed player u2))
          (game3 (get-game-reward-if-unclaimed player u3))
          (game4 (get-game-reward-if-unclaimed player u4))
          (game5 (get-game-reward-if-unclaimed player u5)))
        (+ game1 (+ game2 (+ game3 (+ game4 game5))))
    )
)

(define-private (get-game-reward-if-unclaimed (player principal) (game-id uint))
    (match (map-get? game-sessions game-id)
        some-game (if (and (is-eq (get player some-game) player) 
                          (not (get claimed some-game)))
                     (get reward-amount some-game)
                     u0)
        u0
    )
)

(define-read-only (get-player-level (player principal))
    (default-to u1 (get level (map-get? players player)))
)

(define-read-only (can-earn-bonus (player principal))
    (match (map-get? players player)
        some-player (> stacks-block-height (+ (get last-game-block some-player) u10))
        false
    )
)
