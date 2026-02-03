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
(define-constant err-tournament-not-found (err u110))
(define-constant err-tournament-not-active (err u111))
(define-constant err-already-joined-tournament (err u112))
(define-constant err-tournament-full (err u113))
(define-constant err-tournament-ended (err u114))
(define-constant err-insufficient-entry-fee (err u115))
(define-constant err-already-claimed-today (err u120))
(define-constant err-streak-broken (err u121))
(define-constant err-invalid-streak (err u122))
(define-constant err-no-new-achievement (err u123))

(define-fungible-token game-token)
(define-non-fungible-token achievement uint)

(define-data-var total-players uint u0)
(define-data-var total-games-played uint u0)
(define-data-var reward-pool uint u0)
(define-data-var base-reward-rate uint u10)
(define-data-var bonus-multiplier uint u2)
(define-data-var contract-paused bool false)
(define-data-var total-tournaments uint u0)
(define-data-var streak-base-reward uint u50)
(define-data-var max-streak-multiplier uint u5)
(define-data-var blocks-per-day uint u144)
(define-data-var achievement-counter uint u0)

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

(define-map tournaments uint {
    name: (string-ascii 50),
    game-type: (string-ascii 20),
    entry-fee: uint,
    prize-pool: uint,
    max-participants: uint,
    current-participants: uint,
    start-block: uint,
    end-block: uint,
    status: (string-ascii 10),
    winner: (optional principal)
})

(define-map tournament-participants {tournament-id: uint, player: principal} {
    joined-block: uint,
    best-score: uint,
    score-submitted: bool
})

(define-map tournament-rankings uint (list 10 {player: principal, score: uint}))

(define-map daily-streaks principal {
    current-streak: uint,
    longest-streak: uint,
    last-claim-block: uint,
    total-check-ins: uint,
    total-streak-rewards: uint
})

(define-map player-achievements principal {
    tier: uint,
    last-token-id: (optional uint)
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

(define-public (create-tournament (name (string-ascii 50)) (game-type (string-ascii 20)) (entry-fee uint) (max-participants uint) (duration-blocks uint))
    (let ((tournament-id (+ (var-get total-tournaments) u1))
          (game-config (unwrap! (map-get? game-types game-type) err-invalid-game-type)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (get active game-config) err-invalid-game-type)
        (asserts! (> max-participants u0) (err u116))
        (asserts! (> duration-blocks u0) (err u117))
        
        (map-set tournaments tournament-id {
            name: name,
            game-type: game-type,
            entry-fee: entry-fee,
            prize-pool: u0,
            max-participants: max-participants,
            current-participants: u0,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height duration-blocks),
            status: "active",
            winner: none
        })
        
        (var-set total-tournaments tournament-id)
        (ok tournament-id)
    )
)

(define-public (join-tournament (tournament-id uint))
    (let ((tournament (unwrap! (map-get? tournaments tournament-id) err-tournament-not-found))
          (player-data (unwrap! (map-get? players tx-sender) err-not-registered))
          (participant-key {tournament-id: tournament-id, player: tx-sender}))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (is-eq (get status tournament) "active") err-tournament-not-active)
        (asserts! (<= stacks-block-height (get end-block tournament)) err-tournament-ended)
        (asserts! (< (get current-participants tournament) (get max-participants tournament)) err-tournament-full)
        (asserts! (is-none (map-get? tournament-participants participant-key)) err-already-joined-tournament)
        (asserts! (>= (ft-get-balance game-token tx-sender) (get entry-fee tournament)) err-insufficient-entry-fee)
        
        (try! (ft-burn? game-token (get entry-fee tournament) tx-sender))
        (map-set tournament-participants participant-key {
            joined-block: stacks-block-height,
            best-score: u0,
            score-submitted: false
        })
        
        (map-set tournaments tournament-id (merge tournament {
            current-participants: (+ (get current-participants tournament) u1),
            prize-pool: (+ (get prize-pool tournament) (get entry-fee tournament))
        }))
        
        (ok true)
    )
)

(define-public (submit-tournament-score (tournament-id uint) (score uint))
    (let ((tournament (unwrap! (map-get? tournaments tournament-id) err-tournament-not-found))
          (participant-key {tournament-id: tournament-id, player: tx-sender})
          (participant (unwrap! (map-get? tournament-participants participant-key) err-not-registered))
          (game-config (unwrap! (map-get? game-types (get game-type tournament)) err-invalid-game-type)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (is-eq (get status tournament) "active") err-tournament-not-active)
        (asserts! (>= stacks-block-height (get start-block tournament)) (err u118))
        (asserts! (<= stacks-block-height (get end-block tournament)) err-tournament-ended)
        (asserts! (>= score (get min-score game-config)) err-invalid-score)
        
        (map-set tournament-participants participant-key (merge participant {
            best-score: (if (> score (get best-score participant)) score (get best-score participant)),
            score-submitted: true
        }))
        
        (try! (submit-game-score (get game-type tournament) score))
        (ok true)
    )
)

(define-public (finalize-tournament (tournament-id uint))
    (let ((tournament (unwrap! (map-get? tournaments tournament-id) err-tournament-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (is-eq (get status tournament) "active") err-tournament-not-active)
        (asserts! (> stacks-block-height (get end-block tournament)) (err u119))
        
        (let ((winner (get-tournament-winner tournament-id))
              (prize-amount (/ (* (get prize-pool tournament) u80) u100)))
            (map-set tournaments tournament-id (merge tournament {
                status: "completed",
                winner: winner
            }))
            
            (match winner
                some-winner (begin
                    (try! (ft-mint? game-token prize-amount some-winner))
                    (ok prize-amount)
                )
                (ok u0)
            )
        )
    )
)

(define-private (get-tournament-winner (tournament-id uint))
    (let ((rankings (default-to (list) (map-get? tournament-rankings tournament-id))))
        (match (element-at? rankings u0)
            some-winner (some (get player some-winner))
            none
        )
    )
)

(define-public (claim-daily-streak-reward)
    (let ((player-data (unwrap! (map-get? players tx-sender) err-not-registered))
          (streak-data (default-to 
              {current-streak: u0, longest-streak: u0, last-claim-block: u0, total-check-ins: u0, total-streak-rewards: u0}
              (map-get? daily-streaks tx-sender)))
          (blocks-since-last-claim (- stacks-block-height (get last-claim-block streak-data)))
          (days-since-last-claim (/ blocks-since-last-claim (var-get blocks-per-day)))
          (is-consecutive (and (> blocks-since-last-claim u0) (<= days-since-last-claim u1)))
          (is-same-day (<= blocks-since-last-claim (var-get blocks-per-day)))
          (new-streak (if is-consecutive (+ (get current-streak streak-data) u1) u1))
          (streak-reward (calculate-streak-reward new-streak)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (not is-same-day) err-already-claimed-today)
        (asserts! (>= (var-get reward-pool) streak-reward) err-insufficient-balance)
        
        (try! (ft-mint? game-token streak-reward tx-sender))
        (map-set daily-streaks tx-sender {
            current-streak: new-streak,
            longest-streak: (if (> new-streak (get longest-streak streak-data)) new-streak (get longest-streak streak-data)),
            last-claim-block: stacks-block-height,
            total-check-ins: (+ (get total-check-ins streak-data) u1),
            total-streak-rewards: (+ (get total-streak-rewards streak-data) streak-reward)
        })
        
        (var-set reward-pool (- (var-get reward-pool) streak-reward))
        (ok {streak: new-streak, reward: streak-reward})
    )
)

(define-public (update-streak-base-reward (new-reward uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set streak-base-reward new-reward)
        (ok new-reward)
    )
)

(define-public (update-max-streak-multiplier (new-multiplier uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-multiplier u0) err-invalid-streak)
        (var-set max-streak-multiplier new-multiplier)
        (ok new-multiplier)
    )
)

(define-private (calculate-streak-reward (streak uint))
    (let ((base (var-get streak-base-reward))
          (multiplier (if (> streak (var-get max-streak-multiplier)) 
                         (var-get max-streak-multiplier) 
                         streak)))
        (* base multiplier)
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

(define-read-only (get-tournament (tournament-id uint))
    (map-get? tournaments tournament-id)
)

(define-read-only (get-tournament-participant (tournament-id uint) (player principal))
    (map-get? tournament-participants {tournament-id: tournament-id, player: player})
)

(define-read-only (get-active-tournaments)
    (let ((tournament-1 (map-get? tournaments u1))
          (tournament-2 (map-get? tournaments u2))
          (tournament-3 (map-get? tournaments u3)))
        (list tournament-1 tournament-2 tournament-3)
    )
)

(define-read-only (get-tournament-stats)
    {
        total-tournaments: (var-get total-tournaments)
    }
)

(define-read-only (is-tournament-active (tournament-id uint))
    (match (map-get? tournaments tournament-id)
        some-tournament (and 
            (is-eq (get status some-tournament) "active")
            (<= stacks-block-height (get end-block some-tournament))
        )
        false
    )
)

(define-read-only (get-player-streak (player principal))
    (map-get? daily-streaks player)
)

(define-read-only (get-current-streak (player principal))
    (default-to u0 (get current-streak (map-get? daily-streaks player)))
)

(define-read-only (get-longest-streak (player principal))
    (default-to u0 (get longest-streak (map-get? daily-streaks player)))
)

(define-read-only (can-claim-streak-reward (player principal))
    (let ((streak-data (map-get? daily-streaks player)))
        (match streak-data
            some-streak (let ((blocks-since-claim (- stacks-block-height (get last-claim-block some-streak))))
                (> blocks-since-claim (var-get blocks-per-day)))
            true
        )
    )
)

(define-read-only (get-next-streak-reward (player principal))
    (let ((streak-data (default-to 
              {current-streak: u0, longest-streak: u0, last-claim-block: u0, total-check-ins: u0, total-streak-rewards: u0}
              (map-get? daily-streaks player)))
          (blocks-since-last-claim (- stacks-block-height (get last-claim-block streak-data)))
          (days-since-last-claim (/ blocks-since-last-claim (var-get blocks-per-day)))
          (is-consecutive (and (> blocks-since-last-claim u0) (<= days-since-last-claim u1)))
          (next-streak (if is-consecutive (+ (get current-streak streak-data) u1) u1)))
        (calculate-streak-reward next-streak)
    )
)

(define-read-only (get-streak-stats)
    {
        base-reward: (var-get streak-base-reward),
        max-multiplier: (var-get max-streak-multiplier),
        blocks-per-day: (var-get blocks-per-day)
    }
)

(define-public (claim-achievement)
    (let ((player-data (unwrap! (map-get? players tx-sender) err-not-registered))
          (current (default-to {tier: u0, last-token-id: none} (map-get? player-achievements tx-sender)))
          (new-tier (calculate-achievement-tier (get total-score player-data)))
          (next-id (+ (var-get achievement-counter) u1)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (> new-tier (get tier current)) err-no-new-achievement)
        (try! (nft-mint? achievement next-id tx-sender))
        (map-set player-achievements tx-sender {tier: new-tier, last-token-id: (some next-id)})
        (var-set achievement-counter next-id)
        (ok {tier: new-tier, token-id: next-id})
    )
)

(define-read-only (get-player-achievement (player principal))
    (default-to {tier: u0, last-token-id: none} (map-get? player-achievements player))
)

(define-private (calculate-achievement-tier (total-score uint))
    (if (<= total-score u1000) u1
    (if (<= total-score u5000) u2
    (if (<= total-score u15000) u3
    u3)))
)

(define-constant err-not-authorized (err u124))

(define-map claim-delegates principal principal)

(define-read-only (get-claim-delegate (player principal))
    (map-get? claim-delegates player)
)

(define-public (set-claim-delegate (delegate principal))
    (let ((player-data (unwrap! (map-get? players tx-sender) err-not-registered)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (map-set claim-delegates tx-sender delegate)
        (ok true)
    )
)

(define-public (clear-claim-delegate)
    (begin
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (map-delete claim-delegates tx-sender)
        (ok true)
    )
)

(define-public (claim-reward-delegated (game-id uint))
    (let (
        (game-data (unwrap! (map-get? game-sessions game-id) err-game-not-found))
        (owner (get player game-data))
        (owner-data (unwrap! (map-get? players owner) err-not-registered))
        (delegate (map-get? claim-delegates owner))
        (is-authorized (or (is-eq tx-sender owner) (match delegate some-d (is-eq tx-sender some-d) false)))
    )
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! is-authorized err-not-authorized)
        (asserts! (not (get claimed game-data)) err-already-claimed)
        (asserts! (<= (get timestamp game-data) (+ stacks-block-height u1000)) err-reward-expired)
        (asserts! (>= (var-get reward-pool) (get reward-amount game-data)) err-insufficient-balance)
        (try! (ft-mint? game-token (get reward-amount game-data) owner))
        (map-set game-sessions game-id (merge game-data { claimed: true }))
        (map-set players owner (merge owner-data {
            total-rewards: (+ (get total-rewards owner-data) (get reward-amount game-data))
        }))
        (var-set reward-pool (- (var-get reward-pool) (get reward-amount game-data)))
        (ok (get reward-amount game-data))
    )
)

(define-constant err-invalid-stake (err u200))
(define-constant err-no-stake (err u201))

(define-data-var staking-rate uint u10) 
(define-data-var total-staked uint u0)

(define-map stakes principal {
    amount: uint,
    last-block: uint
})

(define-public (stake-tokens (amount uint))
    (let ((current-stake (default-to {amount: u0, last-block: stacks-block-height} (map-get? stakes tx-sender)))
          (pending-reward (calculate-staking-reward tx-sender)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (> amount u0) err-invalid-stake)
        
        (if (> pending-reward u0)
            (try! (ft-mint? game-token pending-reward tx-sender))
            true
        )
        
        (try! (ft-transfer? game-token amount tx-sender (as-contract tx-sender)))
        
        (map-set stakes tx-sender {
            amount: (+ (get amount current-stake) amount),
            last-block: stacks-block-height
        })
        
        (var-set total-staked (+ (var-get total-staked) amount))
        (ok true)
    )
)

(define-public (unstake-tokens (amount uint))
    (let ((current-stake (unwrap! (map-get? stakes tx-sender) err-no-stake))
          (pending-reward (calculate-staking-reward tx-sender))
          (original-sender tx-sender))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (<= amount (get amount current-stake)) err-insufficient-balance)
        
        (if (> pending-reward u0)
            (try! (ft-mint? game-token pending-reward tx-sender))
            true
        )
        
        (try! (as-contract (ft-transfer? game-token amount tx-sender original-sender)))
        
        (map-set stakes tx-sender {
            amount: (- (get amount current-stake) amount),
            last-block: stacks-block-height
        })
        
        (var-set total-staked (- (var-get total-staked) amount))
        (ok true)
    )
)

(define-public (claim-staking-rewards)
    (let ((pending-reward (calculate-staking-reward tx-sender))
          (current-stake (unwrap! (map-get? stakes tx-sender) err-no-stake)))
        (asserts! (not (var-get contract-paused)) err-contract-paused)
        (asserts! (> pending-reward u0) err-insufficient-balance)
        
        (try! (ft-mint? game-token pending-reward tx-sender))
        
        (map-set stakes tx-sender {
            amount: (get amount current-stake),
            last-block: stacks-block-height
        })
        
        (ok pending-reward)
    )
)

(define-read-only (get-staked-balance (player principal))
    (default-to u0 (get amount (map-get? stakes player)))
)

(define-read-only (get-pending-rewards (player principal))
    (calculate-staking-reward player)
)

(define-private (calculate-staking-reward (player principal))
    (let ((stake-info (map-get? stakes player)))
        (match stake-info
            info (let (
                (blocks-passed (- stacks-block-height (get last-block info)))
                (reward (* (* (get amount info) blocks-passed) (var-get staking-rate)))
            )
                (/ reward u10000)
            )
            u0
        )
    )
)
