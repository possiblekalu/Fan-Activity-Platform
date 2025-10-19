;; Fan Rewards Platform - A decentralized system for artists to incentivize fan engagement contract
;; Artists create reward campaigns for fan activities (social media, streaming, events)
;; Fans earn STX tokens for verified participation in campaigns

;; Authorization and validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-ARTIST-PROFILE-NOT-FOUND (err u101))
(define-constant ERR-CAMPAIGN-DOES-NOT-EXIST (err u102))
(define-constant ERR-CAMPAIGN-TIME-EXPIRED (err u103))
(define-constant ERR-CAMPAIGN-IS-INACTIVE (err u104))
(define-constant ERR-INSUFFICIENT-REWARD-BALANCE (err u105))
(define-constant ERR-REWARD-ALREADY-CLAIMED (err u106))
(define-constant ERR-INVALID-ENGAGEMENT-TYPE (err u107))
(define-constant ERR-INVALID-AMOUNT-PROVIDED (err u108))
(define-constant ERR-CAMPAIGN-ID-EXISTS (err u109))
(define-constant ERR-INVALID-DURATION-SPECIFIED (err u110))
(define-constant ERR-FAN-PROFILE-NOT-FOUND (err u111))
(define-constant ERR-PROFILE-ALREADY-EXISTS (err u112))
(define-constant ERR-VERIFICATION-FAILED (err u113))
(define-constant ERR-INVALID-INPUT-DATA (err u114))

;; Campaign configuration limits
(define-constant maximum-campaign-duration-blocks u8760)
(define-constant minimum-campaign-duration-blocks u24)
(define-constant maximum-reward-per-action u1000000)
(define-constant minimum-reward-per-action u1)
(define-constant maximum-campaign-identifier u1000000)
(define-constant maximum-engagement-submissions u1000)

;; Platform administrator address
(define-constant platform-administrator tx-sender)

;; Artist profile storage mapping
(define-map artist-profiles
    { artist-wallet: principal }
    {
        display-name: (string-ascii 64),
        music-genre: (string-ascii 32),
        is-verified: bool,
        campaigns-created: uint,
        rewards-paid-out: uint,
        joined-at-block: uint
    }
)

;; Fan profile storage mapping
(define-map fan-profiles
    { fan-wallet: principal }
    {
        user-handle: (string-ascii 32),
        activities-completed: uint,
        tokens-accumulated: uint,
        joined-at-block: uint,
        trust-score: uint
    }
)

;; Campaign details storage mapping
(define-map reward-campaigns
    { campaign-identifier: uint }
    {
        creator-wallet: principal,
        campaign-name: (string-ascii 128),
        campaign-details: (string-ascii 256),
        activity-category: (string-ascii 32),
        tokens-per-activity: uint,
        initial-reward-budget: uint,
        available-reward-balance: uint,
        launched-at-block: uint,
        expires-at-block: uint,
        is-currently-active: bool,
        max-activities-per-participant: uint,
        requires-manual-verification: bool
    }
)

;; Fan participation tracking per campaign
(define-map participant-activity-records
    { participant-wallet: principal, campaign-identifier: uint }
    {
        activities-submitted: uint,
        tokens-received: uint,
        last-activity-block: uint,
        is-verified: bool
    }
)

;; Activity verification data for manual approval
(define-map activity-verification-records
    { participant-wallet: principal, campaign-identifier: uint, activity-sequence-number: uint }
    {
        evidence-hash: (buff 32),
        approval-status: bool,
        verified-at-block: uint
    }
)

;; Platform-wide counters
(define-data-var next-available-campaign-id uint u1)
(define-data-var registered-artists-count uint u0)
(define-data-var registered-fans-count uint u0)
(define-data-var platform-commission-rate uint u5)

;; Platform revenue tracking
(define-data-var accumulated-platform-revenue uint u0)

;; Validate campaign identifier is within acceptable range
(define-private (is-valid-campaign-id (campaign-id uint))
    (and (> campaign-id u0) (<= campaign-id maximum-campaign-identifier))
)

;; Validate activity sequence number is within acceptable range
(define-private (is-valid-activity-index (activity-index uint))
    (and (>= activity-index u0) (< activity-index maximum-engagement-submissions))
)

;; Validate wallet address is not zero address
(define-private (is-valid-wallet-address (wallet-address principal))
    (not (is-eq wallet-address 'ST000000000000000000002AMW42H))
)

;; Validate evidence hash is not empty
(define-private (is-valid-evidence-hash (evidence-hash (buff 32)))
    (> (len evidence-hash) u0)
)

;; Create new artist profile
(define-public (create-artist-profile (display-name (string-ascii 64)) (music-genre (string-ascii 32)))
    (let
        (
            (existing-profile (map-get? artist-profiles { artist-wallet: tx-sender }))
        )
        (asserts! (is-none existing-profile) ERR-PROFILE-ALREADY-EXISTS)
        (asserts! (> (len display-name) u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (> (len music-genre) u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (map-set artist-profiles
            { artist-wallet: tx-sender }
            {
                display-name: display-name,
                music-genre: music-genre,
                is-verified: false,
                campaigns-created: u0,
                rewards-paid-out: u0,
                joined-at-block: block-height
            }
        )
        (var-set registered-artists-count (+ (var-get registered-artists-count) u1))
        (ok true)
    )
)

;; Create new fan profile
(define-public (create-fan-profile (user-handle (string-ascii 32)))
    (let
        (
            (existing-profile (map-get? fan-profiles { fan-wallet: tx-sender }))
        )
        (asserts! (is-none existing-profile) ERR-PROFILE-ALREADY-EXISTS)
        (asserts! (> (len user-handle) u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (map-set fan-profiles
            { fan-wallet: tx-sender }
            {
                user-handle: user-handle,
                activities-completed: u0,
                tokens-accumulated: u0,
                joined-at-block: block-height,
                trust-score: u100
            }
        )
        (var-set registered-fans-count (+ (var-get registered-fans-count) u1))
        (ok true)
    )
)

;; Launch a new reward campaign
(define-public (launch-reward-campaign 
    (campaign-name (string-ascii 128))
    (campaign-details (string-ascii 256))
    (activity-category (string-ascii 32))
    (tokens-per-activity uint)
    (duration-in-blocks uint)
    (max-activities-per-participant uint)
    (requires-manual-verification bool)
)
    (let
        (
            (new-campaign-id (var-get next-available-campaign-id))
            (artist-data (unwrap! (map-get? artist-profiles { artist-wallet: tx-sender }) ERR-ARTIST-PROFILE-NOT-FOUND))
            (total-budget-needed (* tokens-per-activity max-activities-per-participant))
            (commission-amount (/ (* total-budget-needed (var-get platform-commission-rate)) u100))
            (total-stx-required (+ total-budget-needed commission-amount))
        )
        
        (asserts! (> (len campaign-name) u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (> (len campaign-details) u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (> (len activity-category) u0) ERR-INVALID-ENGAGEMENT-TYPE)
        (asserts! (and (>= tokens-per-activity minimum-reward-per-action) 
                      (<= tokens-per-activity maximum-reward-per-action)) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (and (>= duration-in-blocks minimum-campaign-duration-blocks) 
                      (<= duration-in-blocks maximum-campaign-duration-blocks)) ERR-INVALID-DURATION-SPECIFIED)
        (asserts! (> max-activities-per-participant u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (<= new-campaign-id maximum-campaign-identifier) ERR-INVALID-INPUT-DATA)
        
        (try! (stx-transfer? total-stx-required tx-sender (as-contract tx-sender)))
        
        (map-set reward-campaigns
            { campaign-identifier: new-campaign-id }
            {
                creator-wallet: tx-sender,
                campaign-name: campaign-name,
                campaign-details: campaign-details,
                activity-category: activity-category,
                tokens-per-activity: tokens-per-activity,
                initial-reward-budget: total-budget-needed,
                available-reward-balance: total-budget-needed,
                launched-at-block: block-height,
                expires-at-block: (+ block-height duration-in-blocks),
                is-currently-active: true,
                max-activities-per-participant: max-activities-per-participant,
                requires-manual-verification: requires-manual-verification
            }
        )
        
        (map-set artist-profiles
            { artist-wallet: tx-sender }
            (merge artist-data { campaigns-created: (+ (get campaigns-created artist-data) u1) })
        )
        
        (var-set accumulated-platform-revenue (+ (var-get accumulated-platform-revenue) commission-amount))
        (var-set next-available-campaign-id (+ new-campaign-id u1))
        
        (ok new-campaign-id)
    )
)

;; Submit activity for campaign participation
(define-public (submit-campaign-activity (campaign-identifier uint) (evidence-hash (buff 32)))
    (let
        (
            (validated-campaign-id (begin 
                (asserts! (is-valid-campaign-id campaign-identifier) ERR-INVALID-INPUT-DATA)
                campaign-identifier))
            (validated-evidence-hash (begin 
                (asserts! (is-valid-evidence-hash evidence-hash) ERR-INVALID-INPUT-DATA)
                evidence-hash))
            (campaign-info (unwrap! (map-get? reward-campaigns { campaign-identifier: validated-campaign-id }) ERR-CAMPAIGN-DOES-NOT-EXIST))
            (fan-info (unwrap! (map-get? fan-profiles { fan-wallet: tx-sender }) ERR-FAN-PROFILE-NOT-FOUND))
            (current-participation (default-to 
                { activities-submitted: u0, tokens-received: u0, last-activity-block: u0, is-verified: false }
                (map-get? participant-activity-records { participant-wallet: tx-sender, campaign-identifier: validated-campaign-id })))
        )
        
        (asserts! (get is-currently-active campaign-info) ERR-CAMPAIGN-IS-INACTIVE)
        (asserts! (< block-height (get expires-at-block campaign-info)) ERR-CAMPAIGN-TIME-EXPIRED)
        (asserts! (< (get activities-submitted current-participation) (get max-activities-per-participant campaign-info)) ERR-REWARD-ALREADY-CLAIMED)
        (asserts! (>= (get available-reward-balance campaign-info) (get tokens-per-activity campaign-info)) ERR-INSUFFICIENT-REWARD-BALANCE)
        (asserts! (is-valid-activity-index (get activities-submitted current-participation)) ERR-INVALID-INPUT-DATA)
        
        (if (get requires-manual-verification campaign-info)
            (begin
                (map-set activity-verification-records
                    { participant-wallet: tx-sender, campaign-identifier: validated-campaign-id, activity-sequence-number: (get activities-submitted current-participation) }
                    {
                        evidence-hash: validated-evidence-hash,
                        approval-status: false,
                        verified-at-block: block-height
                    }
                )
                (map-set participant-activity-records
                    { participant-wallet: tx-sender, campaign-identifier: validated-campaign-id }
                    (merge current-participation 
                        { 
                            activities-submitted: (+ (get activities-submitted current-participation) u1),
                            last-activity-block: block-height
                        })
                )
                (ok "engagement-submitted-pending-verification")
            )
            (begin
                (try! (distribute-activity-reward validated-campaign-id campaign-info current-participation fan-info))
                (ok "engagement-processed-reward-distributed")
            )
        )
    )
)

;; Approve submitted activity (artist only)
(define-public (approve-participant-activity (participant-wallet principal) (campaign-identifier uint) (activity-sequence-number uint))
    (let
        (
            (validated-participant (begin 
                (asserts! (is-valid-wallet-address participant-wallet) ERR-INVALID-INPUT-DATA)
                participant-wallet))
            (validated-campaign-id (begin 
                (asserts! (is-valid-campaign-id campaign-identifier) ERR-INVALID-INPUT-DATA)
                campaign-identifier))
            (validated-activity-index (begin 
                (asserts! (is-valid-activity-index activity-sequence-number) ERR-INVALID-INPUT-DATA)
                activity-sequence-number))
            (campaign-info (unwrap! (map-get? reward-campaigns { campaign-identifier: validated-campaign-id }) ERR-CAMPAIGN-DOES-NOT-EXIST))
            (verification-record (unwrap! (map-get? activity-verification-records 
                { participant-wallet: validated-participant, campaign-identifier: validated-campaign-id, activity-sequence-number: validated-activity-index }) ERR-VERIFICATION-FAILED))
            (fan-info (unwrap! (map-get? fan-profiles { fan-wallet: validated-participant }) ERR-FAN-PROFILE-NOT-FOUND))
            (participation-record (unwrap! (map-get? participant-activity-records { participant-wallet: validated-participant, campaign-identifier: validated-campaign-id }) ERR-VERIFICATION-FAILED))
        )
        
        (asserts! (is-eq tx-sender (get creator-wallet campaign-info)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (get approval-status verification-record)) ERR-REWARD-ALREADY-CLAIMED)
        
        (map-set activity-verification-records
            { participant-wallet: validated-participant, campaign-identifier: validated-campaign-id, activity-sequence-number: validated-activity-index }
            (merge verification-record { approval-status: true, verified-at-block: block-height })
        )
        
        (try! (distribute-reward-to-participant validated-campaign-id campaign-info participation-record fan-info validated-participant))
        (ok true)
    )
)

;; Internal helper: distribute reward for current user
(define-private (distribute-activity-reward 
    (campaign-identifier uint)
    (campaign-info { creator-wallet: principal, campaign-name: (string-ascii 128), campaign-details: (string-ascii 256), 
               activity-category: (string-ascii 32), tokens-per-activity: uint, initial-reward-budget: uint,
               available-reward-balance: uint, launched-at-block: uint, expires-at-block: uint, is-currently-active: bool,
               max-activities-per-participant: uint, requires-manual-verification: bool })
    (participation-record { activities-submitted: uint, tokens-received: uint, last-activity-block: uint, is-verified: bool })
    (fan-info { user-handle: (string-ascii 32), activities-completed: uint, tokens-accumulated: uint, 
               joined-at-block: uint, trust-score: uint })
)
    (distribute-reward-to-participant campaign-identifier campaign-info participation-record fan-info tx-sender)
)

;; Internal helper: distribute reward to specific participant
(define-private (distribute-reward-to-participant
    (campaign-identifier uint)
    (campaign-info { creator-wallet: principal, campaign-name: (string-ascii 128), campaign-details: (string-ascii 256), 
               activity-category: (string-ascii 32), tokens-per-activity: uint, initial-reward-budget: uint,
               available-reward-balance: uint, launched-at-block: uint, expires-at-block: uint, is-currently-active: bool,
               max-activities-per-participant: uint, requires-manual-verification: bool })
    (participation-record { activities-submitted: uint, tokens-received: uint, last-activity-block: uint, is-verified: bool })
    (fan-info { user-handle: (string-ascii 32), activities-completed: uint, tokens-accumulated: uint, 
               joined-at-block: uint, trust-score: uint })
    (recipient-wallet principal)
)
    (let
        (
            (payment-amount (get tokens-per-activity campaign-info))
            (artist-info (unwrap! (map-get? artist-profiles { artist-wallet: (get creator-wallet campaign-info) }) ERR-ARTIST-PROFILE-NOT-FOUND))
        )
        
        (try! (as-contract (stx-transfer? payment-amount tx-sender recipient-wallet)))
        
        (map-set reward-campaigns
            { campaign-identifier: campaign-identifier }
            (merge campaign-info { available-reward-balance: (- (get available-reward-balance campaign-info) payment-amount) })
        )
        
        (map-set participant-activity-records
            { participant-wallet: recipient-wallet, campaign-identifier: campaign-identifier }
            (merge participation-record 
                { 
                    tokens-received: (+ (get tokens-received participation-record) payment-amount),
                    last-activity-block: block-height,
                    is-verified: true
                })
        )
        
        (map-set fan-profiles
            { fan-wallet: recipient-wallet }
            (merge fan-info 
                { 
                    activities-completed: (+ (get activities-completed fan-info) u1),
                    tokens-accumulated: (+ (get tokens-accumulated fan-info) payment-amount),
                    trust-score: (+ (get trust-score fan-info) u1)
                })
        )
        
        (map-set artist-profiles
            { artist-wallet: (get creator-wallet campaign-info) }
            (merge artist-info 
                { rewards-paid-out: (+ (get rewards-paid-out artist-info) payment-amount) })
        )
        
        (ok true)
    )
)

;; Terminate campaign before expiration (artist only)
(define-public (terminate-campaign-early (campaign-identifier uint))
    (let
        (
            (validated-campaign-id (begin 
                (asserts! (is-valid-campaign-id campaign-identifier) ERR-INVALID-INPUT-DATA)
                campaign-identifier))
            (campaign-info (unwrap! (map-get? reward-campaigns { campaign-identifier: validated-campaign-id }) ERR-CAMPAIGN-DOES-NOT-EXIST))
            (refund-amount (get available-reward-balance campaign-info))
        )
        
        (asserts! (is-eq tx-sender (get creator-wallet campaign-info)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-currently-active campaign-info) ERR-CAMPAIGN-IS-INACTIVE)
        
        (map-set reward-campaigns
            { campaign-identifier: validated-campaign-id }
            (merge campaign-info { is-currently-active: false })
        )
        
        (if (> refund-amount u0)
            (try! (as-contract (stx-transfer? refund-amount tx-sender (get creator-wallet campaign-info))))
            true
        )
        
        (ok refund-amount)
    )
)

;; Grant verification status to artist (admin only)
(define-public (grant-artist-verification (artist-wallet principal))
    (let
        (
            (validated-artist (begin 
                (asserts! (is-valid-wallet-address artist-wallet) ERR-INVALID-INPUT-DATA)
                artist-wallet))
            (artist-info (unwrap! (map-get? artist-profiles { artist-wallet: validated-artist }) ERR-ARTIST-PROFILE-NOT-FOUND))
        )
        
        (asserts! (is-eq tx-sender platform-administrator) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set artist-profiles
            { artist-wallet: validated-artist }
            (merge artist-info { is-verified: true })
        )
        (ok true)
    )
)

;; Adjust platform commission rate (admin only)
(define-public (adjust-commission-rate (new-commission-percentage uint))
    (begin
        (asserts! (is-eq tx-sender platform-administrator) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (<= new-commission-percentage u20) ERR-INVALID-AMOUNT-PROVIDED)
        (var-set platform-commission-rate new-commission-percentage)
        (ok true)
    )
)

;; Withdraw accumulated platform revenue (admin only)
(define-public (withdraw-platform-earnings)
    (let
        (
            (withdrawal-amount (var-get accumulated-platform-revenue))
        )
        
        (asserts! (is-eq tx-sender platform-administrator) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (> withdrawal-amount u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender platform-administrator)))
        (var-set accumulated-platform-revenue u0)
        (ok withdrawal-amount)
    )
)

;; Query artist profile information
(define-read-only (fetch-artist-profile (artist-wallet principal))
    (map-get? artist-profiles { artist-wallet: artist-wallet })
)

;; Query fan profile information
(define-read-only (fetch-fan-profile (fan-wallet principal))
    (map-get? fan-profiles { fan-wallet: fan-wallet })
)

;; Query campaign details
(define-read-only (fetch-campaign-details (campaign-identifier uint))
    (map-get? reward-campaigns { campaign-identifier: campaign-identifier })
)

;; Query participant activity in campaign
(define-read-only (fetch-participation-record (participant-wallet principal) (campaign-identifier uint))
    (map-get? participant-activity-records { participant-wallet: participant-wallet, campaign-identifier: campaign-identifier })
)

;; Query activity verification status
(define-read-only (fetch-verification-status (participant-wallet principal) (campaign-identifier uint) (activity-sequence-number uint))
    (map-get? activity-verification-records { participant-wallet: participant-wallet, campaign-identifier: campaign-identifier, activity-sequence-number: activity-sequence-number })
)

;; Get platform-wide statistics
(define-read-only (fetch-platform-metrics)
    {
        registered-artists-count: (var-get registered-artists-count),
        registered-fans-count: (var-get registered-fans-count),
        next-available-campaign-id: (var-get next-available-campaign-id),
        platform-commission-rate: (var-get platform-commission-rate),
        accumulated-platform-revenue: (var-get accumulated-platform-revenue)
    }
)

;; Check if campaign is currently accepting submissions
(define-read-only (check-campaign-active-status (campaign-identifier uint))
    (match (map-get? reward-campaigns { campaign-identifier: campaign-identifier })
        campaign-info (and (get is-currently-active campaign-info) (< block-height (get expires-at-block campaign-info)))
        false
    )
)

;; Calculate remaining time for campaign
(define-read-only (calculate-campaign-time-remaining (campaign-identifier uint))
    (match (map-get? reward-campaigns { campaign-identifier: campaign-identifier })
        campaign-info 
            (if (< block-height (get expires-at-block campaign-info))
                (some (- (get expires-at-block campaign-info) block-height))
                (some u0))
        none
    )
)
