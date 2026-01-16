;; title: ProductDAO
;; version: 1.0.0
;; summary: Customer-driven governance protocol for software feature prioritization
;; description: A DAO enabling stake-weighted voting on feature proposals and development
;;              roadmap decisions with token-incentivized participation.

;; =============================================
;; TRAITS
;; =============================================

;; =============================================
;; TOKEN DEFINITIONS
;; =============================================

;; Governance token for voting power and rewards
(define-fungible-token product-governance-token)

;; =============================================
;; CONSTANTS
;; =============================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u101))
(define-constant ERR-PROPOSAL-EXPIRED (err u102))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-INSUFFICIENT-STAKE (err u105))
(define-constant ERR-PROPOSAL-STILL-ACTIVE (err u106))
(define-constant ERR-INVALID-AMOUNT (err u107))
(define-constant ERR-INSUFFICIENT-BALANCE (err u108))
(define-constant ERR-COOLDOWN-NOT-PASSED (err u109))
(define-constant ERR-NO-STAKE-FOUND (err u110))
(define-constant ERR-INVALID-PROPOSAL-TYPE (err u111))
(define-constant ERR-QUORUM-NOT-MET (err u112))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Voting parameters
(define-constant VOTING-PERIOD u1440) ;; ~10 days in blocks (assuming 10 min blocks)
(define-constant MIN-STAKE-TO-PROPOSE u1000000) ;; Minimum tokens to create proposal (1M microunits)
(define-constant MIN-STAKE-TO-VOTE u100000) ;; Minimum tokens to vote (100K microunits)
(define-constant QUORUM-PERCENTAGE u20) ;; 20% of total staked tokens must vote
(define-constant UNSTAKE-COOLDOWN u144) ;; ~1 day cooldown for unstaking

;; Proposal types
(define-constant PROPOSAL-TYPE-FEATURE u1)
(define-constant PROPOSAL-TYPE-ROADMAP u2)
(define-constant PROPOSAL-TYPE-PARAMETER u3)

;; Reward rates (per 1000 blocks of staking)
(define-constant STAKE-REWARD-RATE u10) ;; 1% per ~7 days
(define-constant VOTE-REWARD u1000) ;; Reward for participating in votes

;; =============================================
;; DATA VARIABLES
;; =============================================

;; Proposal counter
(define-data-var proposal-counter uint u0)

;; Total tokens staked in the system
(define-data-var total-staked uint u0)

;; Treasury balance for rewards
(define-data-var treasury-balance uint u0)

;; Contract paused state
(define-data-var contract-paused bool false)

;; =============================================
;; DATA MAPS
;; =============================================

;; Proposal storage
(define-map proposals
    uint ;; proposal-id
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        proposal-type: uint,
        created-at: uint,
        ends-at: uint,
        votes-for: uint,
        votes-against: uint,
        total-vote-weight: uint,
        status: (string-ascii 20), ;; "active", "passed", "rejected", "executed"
        priority-score: uint
    }
)

;; User stakes
(define-map stakes
    principal ;; staker
    {
        amount: uint,
        staked-at: uint,
        last-reward-claim: uint,
        pending-unstake: uint,
        unstake-initiated-at: uint
    }
)

;; Vote tracking
(define-map votes
    { proposal-id: uint, voter: principal }
    {
        vote-weight: uint,
        vote-for: bool,
        voted-at: uint
    }
)

;; User participation stats for reputation
(define-map user-stats
    principal
    {
        proposals-created: uint,
        votes-cast: uint,
        rewards-earned: uint,
        reputation-score: uint
    }
)

;; Authorized admins for emergency actions
(define-map admins principal bool)

;; =============================================
;; PRIVATE FUNCTIONS
;; =============================================

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if caller is admin
(define-private (is-admin (caller principal))
    (default-to false (map-get? admins caller))
)

;; Calculate voting power based on stake and reputation
(define-private (calculate-voting-power (staker principal))
    (let (
        (stake-data (default-to
            { amount: u0, staked-at: u0, last-reward-claim: u0, pending-unstake: u0, unstake-initiated-at: u0 }
            (map-get? stakes staker)))
        (user-data (default-to
            { proposals-created: u0, votes-cast: u0, rewards-earned: u0, reputation-score: u0 }
            (map-get? user-stats staker)))
        (stake-amount (get amount stake-data))
        (reputation (get reputation-score user-data))
        ;; Cap reputation bonus at 50%
        (capped-reputation (if (< reputation u50) reputation u50))
    )
        ;; Base voting power is stake amount, boosted by reputation (max 50% bonus)
        (+ stake-amount (/ (* stake-amount capped-reputation) u100))
    )
)

;; Calculate pending staking rewards
(define-private (calculate-pending-rewards (staker principal))
    (let (
        (stake-data (default-to
            { amount: u0, staked-at: u0, last-reward-claim: u0, pending-unstake: u0, unstake-initiated-at: u0 }
            (map-get? stakes staker)))
        (stake-amount (get amount stake-data))
        (last-claim (get last-reward-claim stake-data))
        (blocks-staked (- stacks-block-height last-claim))
    )
        (if (> stake-amount u0)
            (/ (* stake-amount (* blocks-staked STAKE-REWARD-RATE)) u1000000)
            u0
        )
    )
)

;; Update user reputation based on activity
(define-private (update-reputation (user principal) (action-type uint))
    (let (
        (current-stats (default-to
            { proposals-created: u0, votes-cast: u0, rewards-earned: u0, reputation-score: u0 }
            (map-get? user-stats user)))
        (current-reputation (get reputation-score current-stats))
        ;; Reputation increase: 5 for voting, 10 for proposals
        (reputation-increase (if (is-eq action-type u1) u5 u10))
    )
        (map-set user-stats user
            (merge current-stats { reputation-score: (+ current-reputation reputation-increase) })
        )
    )
)

;; =============================================
;; PUBLIC FUNCTIONS
;; =============================================

;; Initialize contract with initial token supply for treasury
(define-public (initialize (initial-supply uint))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (try! (ft-mint? product-governance-token initial-supply CONTRACT-OWNER))
        (var-set treasury-balance initial-supply)
        (ok true)
    )
)

;; Stake tokens to gain voting power
(define-public (stake-tokens (amount uint))
    (let (
        (current-stake (default-to
            { amount: u0, staked-at: u0, last-reward-claim: u0, pending-unstake: u0, unstake-initiated-at: u0 }
            (map-get? stakes tx-sender)))
        (current-amount (get amount current-stake))
    )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= (ft-get-balance product-governance-token tx-sender) amount) ERR-INSUFFICIENT-BALANCE)

        ;; Transfer tokens to contract
        (try! (ft-transfer? product-governance-token amount tx-sender (as-contract tx-sender)))

        ;; Update stake record
        (map-set stakes tx-sender {
            amount: (+ current-amount amount),
            staked-at: (if (is-eq current-amount u0) stacks-block-height (get staked-at current-stake)),
            last-reward-claim: stacks-block-height,
            pending-unstake: (get pending-unstake current-stake),
            unstake-initiated-at: (get unstake-initiated-at current-stake)
        })

        ;; Update total staked
        (var-set total-staked (+ (var-get total-staked) amount))

        (ok true)
    )
)

;; Initiate unstaking (starts cooldown period)
(define-public (initiate-unstake (amount uint))
    (let (
        (stake-data (map-get? stakes tx-sender))
    )
        (asserts! (is-some stake-data) ERR-NO-STAKE-FOUND)
        (let (
            (current-stake (unwrap-panic stake-data))
            (current-amount (get amount current-stake))
        )
            (asserts! (>= current-amount amount) ERR-INSUFFICIENT-STAKE)
            (asserts! (> amount u0) ERR-INVALID-AMOUNT)

            ;; Update stake with pending unstake
            (map-set stakes tx-sender {
                amount: (- current-amount amount),
                staked-at: (get staked-at current-stake),
                last-reward-claim: (get last-reward-claim current-stake),
                pending-unstake: (+ (get pending-unstake current-stake) amount),
                unstake-initiated-at: stacks-block-height
            })

            ;; Update total staked
            (var-set total-staked (- (var-get total-staked) amount))

            (ok true)
        )
    )
)

;; Complete unstaking after cooldown
(define-public (complete-unstake)
    (let (
        (stake-data (map-get? stakes tx-sender))
    )
        (asserts! (is-some stake-data) ERR-NO-STAKE-FOUND)
        (let (
            (current-stake (unwrap-panic stake-data))
            (pending-amount (get pending-unstake current-stake))
            (unstake-time (get unstake-initiated-at current-stake))
        )
            (asserts! (> pending-amount u0) ERR-INVALID-AMOUNT)
            (asserts! (>= stacks-block-height (+ unstake-time UNSTAKE-COOLDOWN)) ERR-COOLDOWN-NOT-PASSED)

            ;; Transfer tokens back to user
            (try! (as-contract (ft-transfer? product-governance-token pending-amount tx-sender tx-sender)))

            ;; Clear pending unstake
            (map-set stakes tx-sender (merge current-stake {
                pending-unstake: u0,
                unstake-initiated-at: u0
            }))

            (ok pending-amount)
        )
    )
)

;; Create a new feature/roadmap proposal
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (proposal-type uint))
    (let (
        (proposer-stake (default-to
            { amount: u0, staked-at: u0, last-reward-claim: u0, pending-unstake: u0, unstake-initiated-at: u0 }
            (map-get? stakes tx-sender)))
        (stake-amount (get amount proposer-stake))
        (proposal-id (+ (var-get proposal-counter) u1))
    )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (>= stake-amount MIN-STAKE-TO-PROPOSE) ERR-INSUFFICIENT-STAKE)
        (asserts! (or
            (is-eq proposal-type PROPOSAL-TYPE-FEATURE)
            (is-eq proposal-type PROPOSAL-TYPE-ROADMAP)
            (is-eq proposal-type PROPOSAL-TYPE-PARAMETER)) ERR-INVALID-PROPOSAL-TYPE)

        ;; Create proposal
        (map-set proposals proposal-id {
            proposer: tx-sender,
            title: title,
            description: description,
            proposal-type: proposal-type,
            created-at: stacks-block-height,
            ends-at: (+ stacks-block-height VOTING-PERIOD),
            votes-for: u0,
            votes-against: u0,
            total-vote-weight: u0,
            status: "active",
            priority-score: u0
        })

        ;; Update proposal counter
        (var-set proposal-counter proposal-id)

        ;; Update user stats and reputation
        (let (
            (current-stats (default-to
                { proposals-created: u0, votes-cast: u0, rewards-earned: u0, reputation-score: u0 }
                (map-get? user-stats tx-sender)))
        )
            (map-set user-stats tx-sender
                (merge current-stats { proposals-created: (+ (get proposals-created current-stats) u1) })
            )
            (update-reputation tx-sender u2) ;; Reputation for creating proposal
        )

        (ok proposal-id)
    )
)

;; Vote on a proposal
(define-public (vote (proposal-id uint) (vote-for bool))
    (let (
        (proposal-data (map-get? proposals proposal-id))
        (voter-stake (default-to
            { amount: u0, staked-at: u0, last-reward-claim: u0, pending-unstake: u0, unstake-initiated-at: u0 }
            (map-get? stakes tx-sender)))
        (stake-amount (get amount voter-stake))
        (voting-power (calculate-voting-power tx-sender))
        (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
    )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (is-some proposal-data) ERR-PROPOSAL-NOT-FOUND)
        (asserts! (>= stake-amount MIN-STAKE-TO-VOTE) ERR-INSUFFICIENT-STAKE)
        (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)

        (let (
            (proposal (unwrap-panic proposal-data))
        )
            (asserts! (is-eq (get status proposal) "active") ERR-PROPOSAL-NOT-ACTIVE)
            (asserts! (<= stacks-block-height (get ends-at proposal)) ERR-PROPOSAL-EXPIRED)

            ;; Record vote
            (map-set votes { proposal-id: proposal-id, voter: tx-sender } {
                vote-weight: voting-power,
                vote-for: vote-for,
                voted-at: stacks-block-height
            })

            ;; Update proposal vote counts
            (map-set proposals proposal-id
                (merge proposal {
                    votes-for: (if vote-for (+ (get votes-for proposal) voting-power) (get votes-for proposal)),
                    votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) voting-power)),
                    total-vote-weight: (+ (get total-vote-weight proposal) voting-power)
                })
            )

            ;; Update user stats and reputation
            (let (
                (current-stats (default-to
                    { proposals-created: u0, votes-cast: u0, rewards-earned: u0, reputation-score: u0 }
                    (map-get? user-stats tx-sender)))
            )
                (map-set user-stats tx-sender
                    (merge current-stats { votes-cast: (+ (get votes-cast current-stats) u1) })
                )
                (update-reputation tx-sender u1) ;; Reputation for voting
            )

            (ok voting-power)
        )
    )
)

;; Finalize proposal after voting period ends
(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal-data (map-get? proposals proposal-id))
    )
        (asserts! (is-some proposal-data) ERR-PROPOSAL-NOT-FOUND)

        (let (
            (proposal (unwrap-panic proposal-data))
            (total-staked-tokens (var-get total-staked))
            (total-votes (get total-vote-weight proposal))
            (quorum-threshold (/ (* total-staked-tokens QUORUM-PERCENTAGE) u100))
        )
            (asserts! (is-eq (get status proposal) "active") ERR-PROPOSAL-NOT-ACTIVE)
            (asserts! (> stacks-block-height (get ends-at proposal)) ERR-PROPOSAL-STILL-ACTIVE)

            ;; Check quorum
            (if (< total-votes quorum-threshold)
                ;; Quorum not met - reject proposal
                (begin
                    (map-set proposals proposal-id (merge proposal { status: "rejected" }))
                    (ok "rejected-no-quorum")
                )
                ;; Quorum met - determine outcome
                (let (
                    (votes-for (get votes-for proposal))
                    (votes-against (get votes-against proposal))
                    (passed (> votes-for votes-against))
                    (new-status (if passed "passed" "rejected"))
                    ;; Calculate priority score based on vote margin and participation
                    (vote-margin (if passed (- votes-for votes-against) u0))
                    (priority (/ (* vote-margin u100) total-votes))
                )
                    (map-set proposals proposal-id (merge proposal {
                        status: new-status,
                        priority-score: priority
                    }))
                    (ok new-status)
                )
            )
        )
    )
)

;; Claim staking rewards
(define-public (claim-rewards)
    (let (
        (stake-data (map-get? stakes tx-sender))
    )
        (asserts! (is-some stake-data) ERR-NO-STAKE-FOUND)

        (let (
            (current-stake (unwrap-panic stake-data))
            (pending-rewards (calculate-pending-rewards tx-sender))
            (treasury (var-get treasury-balance))
        )
            (asserts! (> pending-rewards u0) ERR-INVALID-AMOUNT)
            (asserts! (>= treasury pending-rewards) ERR-INSUFFICIENT-BALANCE)

            ;; Transfer rewards from contract
            (try! (as-contract (ft-transfer? product-governance-token pending-rewards tx-sender tx-sender)))

            ;; Update last claim time
            (map-set stakes tx-sender (merge current-stake {
                last-reward-claim: stacks-block-height
            }))

            ;; Update treasury and user stats
            (var-set treasury-balance (- treasury pending-rewards))
            (let (
                (current-stats (default-to
                    { proposals-created: u0, votes-cast: u0, rewards-earned: u0, reputation-score: u0 }
                    (map-get? user-stats tx-sender)))
            )
                (map-set user-stats tx-sender
                    (merge current-stats { rewards-earned: (+ (get rewards-earned current-stats) pending-rewards) })
                )
            )

            (ok pending-rewards)
        )
    )
)

;; Transfer governance tokens
(define-public (transfer (amount uint) (recipient principal))
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (try! (ft-transfer? product-governance-token amount tx-sender recipient))
        (ok true)
    )
)

;; =============================================
;; ADMIN FUNCTIONS
;; =============================================

;; Add admin
(define-public (add-admin (new-admin principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set admins new-admin true)
        (ok true)
    )
)

;; Remove admin
(define-public (remove-admin (admin principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-delete admins admin)
        (ok true)
    )
)

;; Pause contract (emergency)
(define-public (pause-contract)
    (begin
        (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

;; Unpause contract
(define-public (unpause-contract)
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (var-set contract-paused false)
        (ok true)
    )
)

;; Fund treasury with additional tokens
(define-public (fund-treasury (amount uint))
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (try! (ft-transfer? product-governance-token amount tx-sender (as-contract tx-sender)))
        (var-set treasury-balance (+ (var-get treasury-balance) amount))
        (ok true)
    )
)

;; Mint additional tokens (only owner)
(define-public (mint-tokens (amount uint) (recipient principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (try! (ft-mint? product-governance-token amount recipient))
        (ok true)
    )
)

;; =============================================
;; READ-ONLY FUNCTIONS
;; =============================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get user stake
(define-read-only (get-stake (staker principal))
    (map-get? stakes staker)
)

;; Get user's vote on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

;; Get user's voting power
(define-read-only (get-voting-power (staker principal))
    (calculate-voting-power staker)
)

;; Get pending rewards for a staker
(define-read-only (get-pending-rewards (staker principal))
    (calculate-pending-rewards staker)
)

;; Get total staked tokens
(define-read-only (get-total-staked)
    (var-get total-staked)
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
    (var-get treasury-balance)
)

;; Get total proposals count
(define-read-only (get-proposal-count)
    (var-get proposal-counter)
)

;; Get token balance
(define-read-only (get-balance (account principal))
    (ft-get-balance product-governance-token account)
)

;; Get token supply
(define-read-only (get-total-supply)
    (ft-get-supply product-governance-token)
)

;; Check if contract is paused
(define-read-only (is-paused)
    (var-get contract-paused)
)

;; Check if address is admin
(define-read-only (check-is-admin (address principal))
    (default-to false (map-get? admins address))
)

;; Get quorum threshold for current total staked
(define-read-only (get-quorum-threshold)
    (/ (* (var-get total-staked) QUORUM-PERCENTAGE) u100)
)

;; Check if proposal met quorum
(define-read-only (proposal-met-quorum (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal (>= (get total-vote-weight proposal) (get-quorum-threshold))
        false
    )
)
