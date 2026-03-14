;; RoadNet Traffic Coordination Smart Contract
;; A decentralized crowd-sourced traffic management system
;; Enables drivers, authorities, and community members to coordinate traffic in real-time

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INPUT (err u101))
(define-constant ERR-USER-NOT-FOUND (err u102))
(define-constant ERR-INCIDENT-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-VERIFIED (err u104))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u105))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u106))
(define-constant ERR-ALREADY-VOTED (err u107))
(define-constant ERR-INACTIVE-PROPOSAL (err u108))
(define-constant ERR-INSUFFICIENT-BALANCE (err u109))

;; Reward amounts
(define-constant BASIC-REPORT-REWARD u10)
(define-constant PRIORITY-ALERT-REWARD u25)
(define-constant ROUTE-SUGGESTION-REWARD u15)
(define-constant VERIFICATION-REWARD u5)
(define-constant GOVERNANCE-REWARD u20)

;; Minimum reputation thresholds
(define-constant MIN-REPUTATION-VERIFY u50)
(define-constant MIN-REPUTATION-PROPOSE u100)

;; Data Variables
(define-data-var next-incident-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var total-incidents uint u0)
(define-data-var total-users uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps

;; User profiles with registration info, reputation, and rewards
(define-map users principal {
    registered-at: uint,
    reputation: uint,
    total-reports: uint,
    verified-reports: uint,
    total-rewards: uint,
    last-activity: uint,
    is-active: bool
})

;; Traffic incident reports with location and verification status
(define-map incidents uint {
    reporter: principal,
    incident-type: (string-ascii 50),
    severity: uint,
    latitude: int,
    longitude: int,
    description: (string-ascii 500),
    reported-at: uint,
    verified-at: (optional uint),
    verifier: (optional principal),
    is-verified: bool,
    verification-count: uint,
    reward-claimed: bool
})

;; Route suggestions for traffic optimization
(define-map route-suggestions uint {
    suggester: principal,
    from-lat: int,
    from-lon: int,
    to-lat: int,
    to-lon: int,
    route-description: (string-ascii 200),
    traffic-level: uint,
    suggested-at: uint,
    upvotes: uint,
    downvotes: uint
})

;; Governance proposals for community decision-making
(define-map proposals uint {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: (string-ascii 30),
    created-at: uint,
    voting-end: uint,
    yes-votes: uint,
    no-votes: uint,
    total-voters: uint,
    is-active: bool,
    is-executed: bool
})

;; Track user votes on proposals
(define-map proposal-votes {proposal-id: uint, voter: principal} {
    vote: bool,
    voted-at: uint
})

;; Track incident verifications
(define-map incident-verifications {incident-id: uint, verifier: principal} {
    verified-at: uint,
    is-accurate: bool
})

;; Public Functions

;; Register a new user in the traffic coordination system
(define-public (register-driver)
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
    )
        (asserts! (is-none (map-get? users caller)) ERR-INVALID-INPUT)
        (map-set users caller {
            registered-at: current-time,
            reputation: u100,
            total-reports: u0,
            verified-reports: u0,
            total-rewards: u0,
            last-activity: current-time,
            is-active: true
        })
        (var-set total-users (+ (var-get total-users) u1))
        (ok "Driver registered successfully")
    )
)

;; Report a traffic incident with location and severity
(define-public (report-incident 
    (incident-type (string-ascii 50)) 
    (severity uint) 
    (latitude int) 
    (longitude int) 
    (description (string-ascii 500))
)
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
        (incident-id (var-get next-incident-id))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
    )
        (asserts! (and (<= severity u5) (> severity u0)) ERR-INVALID-INPUT)
        (asserts! (> (len incident-type) u0) ERR-INVALID-INPUT)
        
        ;; Create incident record
        (map-set incidents incident-id {
            reporter: caller,
            incident-type: incident-type,
            severity: severity,
            latitude: latitude,
            longitude: longitude,
            description: description,
            reported-at: current-time,
            verified-at: none,
            verifier: none,
            is-verified: false,
            verification-count: u0,
            reward-claimed: false
        })
        
        ;; Update user stats
        (map-set users caller (merge user-data {
            total-reports: (+ (get total-reports user-data) u1),
            last-activity: current-time
        }))
        
        ;; Update global counters
        (var-set next-incident-id (+ incident-id u1))
        (var-set total-incidents (+ (var-get total-incidents) u1))
        
        (ok incident-id)
    )
)

;; Verify an incident report (community verification)
(define-public (verify-report (incident-id uint) (is-accurate bool))
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
        (incident-data (unwrap! (map-get? incidents incident-id) ERR-INCIDENT-NOT-FOUND))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
        (reporter-data (unwrap! (map-get? users (get reporter incident-data)) ERR-USER-NOT-FOUND))
    )
        ;; Check if user has sufficient reputation to verify
        (asserts! (>= (get reputation user-data) MIN-REPUTATION-VERIFY) ERR-INSUFFICIENT-REPUTATION)
        
        ;; Check if already verified by this user
        (asserts! (is-none (map-get? incident-verifications {incident-id: incident-id, verifier: caller})) ERR-ALREADY-VERIFIED)
        
        ;; Check if not verifying own report
        (asserts! (not (is-eq caller (get reporter incident-data))) ERR-NOT-AUTHORIZED)
        
        ;; Record verification
        (map-set incident-verifications {incident-id: incident-id, verifier: caller} {
            verified-at: current-time,
            is-accurate: is-accurate
        })
        
        ;; Update incident verification count
        (map-set incidents incident-id (merge incident-data {
            verification-count: (+ (get verification-count incident-data) u1),
            is-verified: (or (get is-verified incident-data) is-accurate),
            verified-at: (if is-accurate (some current-time) (get verified-at incident-data)),
            verifier: (if is-accurate (some caller) (get verifier incident-data))
        }))
        
        ;; Update verifier's stats and reward them
        (map-set users caller (merge user-data {
            total-rewards: (+ (get total-rewards user-data) VERIFICATION-REWARD),
            reputation: (+ (get reputation user-data) u2),
            last-activity: current-time
        }))
        
        ;; Update reporter's reputation based on verification accuracy
        (if is-accurate
            (map-set users (get reporter incident-data) (merge reporter-data {
                reputation: (+ (get reputation reporter-data) u5),
                verified-reports: (+ (get verified-reports reporter-data) u1)
            }))
            (map-set users (get reporter incident-data) (merge reporter-data {
                reputation: (if (> (get reputation reporter-data) u5) (- (get reputation reporter-data) u5) u0)
            }))
        )
        
        (ok "Incident verified successfully")
    )
)

;; Suggest an alternative route for traffic optimization
(define-public (suggest-route 
    (from-lat int) 
    (from-lon int) 
    (to-lat int) 
    (to-lon int) 
    (route-description (string-ascii 200)) 
    (traffic-level uint)
)
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
        (route-id (var-get next-incident-id))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
    )
        (asserts! (and (<= traffic-level u5) (> traffic-level u0)) ERR-INVALID-INPUT)
        (asserts! (> (len route-description) u0) ERR-INVALID-INPUT)
        
        ;; Create route suggestion
        (map-set route-suggestions route-id {
            suggester: caller,
            from-lat: from-lat,
            from-lon: from-lon,
            to-lat: to-lat,
            to-lon: to-lon,
            route-description: route-description,
            traffic-level: traffic-level,
            suggested-at: current-time,
            upvotes: u0,
            downvotes: u0
        })
        
        ;; Reward the suggester
        (map-set users caller (merge user-data {
            total-rewards: (+ (get total-rewards user-data) ROUTE-SUGGESTION-REWARD),
            reputation: (+ (get reputation user-data) u3),
            last-activity: current-time
        }))
        
        (ok route-id)
    )
)

;; Create a governance proposal for community voting
(define-public (create-proposal 
    (title (string-ascii 100)) 
    (description (string-ascii 500)) 
    (proposal-type (string-ascii 30))
)
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
        (proposal-id (var-get next-proposal-id))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
    )
        (asserts! (>= (get reputation user-data) MIN-REPUTATION-PROPOSE) ERR-INSUFFICIENT-REPUTATION)
        (asserts! (> (len title) u0) ERR-INVALID-INPUT)
        (asserts! (> (len description) u0) ERR-INVALID-INPUT)
        
        ;; Create proposal
        (map-set proposals proposal-id {
            proposer: caller,
            title: title,
            description: description,
            proposal-type: proposal-type,
            created-at: current-time,
            voting-end: (+ current-time u1008), ;; Voting period of ~1 week (144 blocks/day * 7)
            yes-votes: u0,
            no-votes: u0,
            total-voters: u0,
            is-active: true,
            is-executed: false
        })
        
        (var-set next-proposal-id (+ proposal-id u1))
        
        (ok proposal-id)
    )
)

;; Vote on an active governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let (
        (caller tx-sender)
        (current-time stacks-block-height)
        (proposal-data (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
    )
        (asserts! (get is-active proposal-data) ERR-INACTIVE-PROPOSAL)
        (asserts! (<= current-time (get voting-end proposal-data)) ERR-INACTIVE-PROPOSAL)
        
        ;; Check if user hasn't voted yet
        (asserts! (is-none (map-get? proposal-votes {proposal-id: proposal-id, voter: caller})) ERR-ALREADY-VOTED)
        
        ;; Record vote
        (map-set proposal-votes {proposal-id: proposal-id, voter: caller} {
            vote: vote,
            voted-at: current-time
        })
        
        ;; Update proposal vote counts
        (map-set proposals proposal-id (merge proposal-data {
            yes-votes: (if vote (+ (get yes-votes proposal-data) u1) (get yes-votes proposal-data)),
            no-votes: (if vote (get no-votes proposal-data) (+ (get no-votes proposal-data) u1)),
            total-voters: (+ (get total-voters proposal-data) u1)
        }))
        
        ;; Reward voter for participation
        (map-set users caller (merge user-data {
            total-rewards: (+ (get total-rewards user-data) GOVERNANCE-REWARD),
            reputation: (+ (get reputation user-data) u1),
            last-activity: current-time
        }))
        
        (ok "Vote recorded successfully")
    )
)

;; Claim rewards for verified incident reports
(define-public (claim-rewards (incident-id uint))
    (let (
        (caller tx-sender)
        (incident-data (unwrap! (map-get? incidents incident-id) ERR-INCIDENT-NOT-FOUND))
        (user-data (unwrap! (map-get? users caller) ERR-USER-NOT-FOUND))
    )
        (asserts! (is-eq caller (get reporter incident-data)) ERR-NOT-AUTHORIZED)
        (asserts! (get is-verified incident-data) ERR-INVALID-INPUT)
        (asserts! (not (get reward-claimed incident-data)) ERR-INVALID-INPUT)
        
        (let (
            (reward-amount (if (>= (get severity incident-data) u4) 
                              PRIORITY-ALERT-REWARD 
                              BASIC-REPORT-REWARD))
        )
            ;; Mark reward as claimed
            (map-set incidents incident-id (merge incident-data {reward-claimed: true}))
            
            ;; Update user rewards
            (map-set users caller (merge user-data {
                total-rewards: (+ (get total-rewards user-data) reward-amount)
            }))
            
            (ok reward-amount)
        )
    )
)

;; Read-Only Functions

;; Get user profile information
(define-read-only (get-user-profile (user principal))
    (map-get? users user)
)

;; Get incident details by ID
(define-read-only (get-incident-details (incident-id uint))
    (map-get? incidents incident-id)
)

;; Get route suggestion details
(define-read-only (get-route-suggestion (route-id uint))
    (map-get? route-suggestions route-id)
)

;; Get proposal details
(define-read-only (get-proposal-details (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get contract statistics
(define-read-only (get-traffic-stats)
    {
        total-users: (var-get total-users),
        total-incidents: (var-get total-incidents),
        next-incident-id: (var-get next-incident-id),
        next-proposal-id: (var-get next-proposal-id),
        contract-balance: (var-get contract-balance)
    }
)

;; Check if user has voted on a proposal
(define-read-only (get-user-vote (proposal-id uint) (voter principal))
    (map-get? proposal-votes {proposal-id: proposal-id, voter: voter})
)

;; Get incident verification status by user
(define-read-only (get-verification-status (incident-id uint) (verifier principal))
    (map-get? incident-verifications {incident-id: incident-id, verifier: verifier})
)

;; Private Functions

;; Calculate user's total contribution score
(define-private (calculate-contribution-score (user principal))
    (let (
        (user-data (default-to 
            {registered-at: u0, reputation: u0, total-reports: u0, verified-reports: u0, 
             total-rewards: u0, last-activity: u0, is-active: false} 
            (map-get? users user)))
    )
        (+ 
            (* (get verified-reports user-data) u10)
            (* (get reputation user-data) u2)
            (get total-rewards user-data)
        )
    )
)
