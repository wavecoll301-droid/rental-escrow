;; Rental Security Deposit Escrow Smart Contract
;; A trustless escrow system for managing rental property security deposits
;; with automated dispute resolution and arbitration capabilities

;; Error codes for operation failures
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-ESCROW-NOT-FOUND (err u101))
(define-constant ERR-ESCROW-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))
(define-constant ERR-INVALID-STATE (err u105))
(define-constant ERR-DEPOSIT-ALREADY-MADE (err u106))
(define-constant ERR-NO-DEPOSIT-FOUND (err u107))
(define-constant ERR-DISPUTE-NOT-FOUND (err u108))
(define-constant ERR-DISPUTE-ALREADY-EXISTS (err u109))
(define-constant ERR-NOT-ARBITRATOR (err u110))
(define-constant ERR-ARBITRATOR-ASSIGNED (err u111))
(define-constant ERR-INVALID-PERCENTAGE (err u112))
(define-constant ERR-LEASE-NOT-EXPIRED (err u113))
(define-constant ERR-BOTH-PARTIES-REQUIRED (err u114))
(define-constant ERR-TRANSFER-FAILED (err u115))

;; Contract owner for admin functions
(define-constant CONTRACT-OWNER tx-sender)

;; Escrow status constants
(define-constant STATUS-CREATED u1)
(define-constant STATUS-FUNDED u2)
(define-constant STATUS-REFUND-REQUESTED u3)
(define-constant STATUS-DISPUTED u4)
(define-constant STATUS-ARBITRATION u5)
(define-constant STATUS-COMPLETED u6)
(define-constant STATUS-CANCELLED u7)

;; Data variables for contract state tracking
(define-data-var escrow-counter uint u0)
(define-data-var total-deposits-held uint u0)
(define-data-var total-escrows-created uint u0)
(define-data-var total-disputes-resolved uint u0)

;; Main escrow agreement structure
(define-map escrows
    { escrow-id: uint }
    {
        landlord: principal,
        tenant: principal,
        deposit-amount: uint,
        lease-start-block: uint,
        lease-end-block: uint,
        status: uint,
        funds-deposited: uint,
        created-at-block: uint,
        landlord-agrees-close: bool,
        tenant-agrees-close: bool
    }
)

;; Dispute tracking structure
(define-map disputes
    { escrow-id: uint }
    {
        initiator: principal,
        reason: (string-ascii 500),
        arbitrator: (optional principal),
        created-at-block: uint,
        resolved: bool,
        resolution-percentage-to-tenant: uint
    }
)

;; Arbitrator registry for dispute resolution
(define-map arbitrators
    { arbitrator: principal }
    {
        active: bool,
        cases-resolved: uint,
        assigned-at-block: uint
    }
)

;; Mapping for quick lookup of escrows by participant
(define-map user-escrows
    { user: principal, index: uint }
    { escrow-id: uint }
)

(define-map user-escrow-count
    { user: principal }
    { count: uint }
)

;; Public function: Create a new rental escrow agreement
;; Landlord initiates the escrow with rental terms
(define-public (create-escrow (tenant principal) (deposit-amount uint) (lease-duration-blocks uint))
    (let
        (
            (new-escrow-id (+ (var-get escrow-counter) u1))
            (current-block stacks-block-height)
            (lease-end (+ current-block lease-duration-blocks))
        )
        ;; Validation checks
        (asserts! (> deposit-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (> lease-duration-blocks u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq tx-sender tenant)) ERR-UNAUTHORIZED)
        
        ;; Create escrow record
        (map-set escrows
            { escrow-id: new-escrow-id }
            {
                landlord: tx-sender,
                tenant: tenant,
                deposit-amount: deposit-amount,
                lease-start-block: current-block,
                lease-end-block: lease-end,
                status: STATUS-CREATED,
                funds-deposited: u0,
                created-at-block: current-block,
                landlord-agrees-close: false,
                tenant-agrees-close: false
            }
        )
        
        ;; Update mappings for both parties
        (update-user-escrow-mapping tx-sender new-escrow-id)
        (update-user-escrow-mapping tenant new-escrow-id)
        
        ;; Update counters
        (var-set escrow-counter new-escrow-id)
        (var-set total-escrows-created (+ (var-get total-escrows-created) u1))
        
        (ok new-escrow-id)
    )
)

;; Public function: Tenant deposits funds into escrow
(define-public (deposit-funds (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (deposit-amount (get deposit-amount escrow-data))
        )
        ;; Validation checks
        (asserts! (is-eq tx-sender (get tenant escrow-data)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-CREATED) ERR-INVALID-STATE)
        (asserts! (is-eq (get funds-deposited escrow-data) u0) ERR-DEPOSIT-ALREADY-MADE)
        
        ;; Transfer funds from tenant to contract
        (unwrap! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)) ERR-TRANSFER-FAILED)
        
        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-FUNDED,
                funds-deposited: deposit-amount
            })
        )
        
        ;; Update total deposits held
        (var-set total-deposits-held (+ (var-get total-deposits-held) deposit-amount))
        
        (ok true)
    )
)

;; Public function: Landlord releases deposit back to tenant
(define-public (release-deposit (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (deposit-amount (get funds-deposited escrow-data))
            (tenant-principal (get tenant escrow-data))
        )
        ;; Validation checks
        (asserts! (is-eq tx-sender (get landlord escrow-data)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-FUNDED) ERR-INVALID-STATE)
        (asserts! (> deposit-amount u0) ERR-NO-DEPOSIT-FOUND)
        
        ;; Transfer funds from contract to tenant
        (unwrap! (as-contract (stx-transfer? deposit-amount tx-sender tenant-principal)) ERR-TRANSFER-FAILED)
        
        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-COMPLETED,
                funds-deposited: u0
            })
        )
        
        ;; Update total deposits held
        (var-set total-deposits-held (- (var-get total-deposits-held) deposit-amount))
        
        (ok true)
    )
)

;; Public function: Tenant requests refund after lease expires
(define-public (request-refund (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
        )
        ;; Validation checks
        (asserts! (is-eq tx-sender (get tenant escrow-data)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-FUNDED) ERR-INVALID-STATE)
        (asserts! (>= stacks-block-height (get lease-end-block escrow-data)) ERR-LEASE-NOT-EXPIRED)
        
        ;; Update status to refund requested
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-REFUND-REQUESTED
            })
        )
        
        (ok true)
    )
)

;; Public function: Either party can raise a dispute
(define-public (raise-dispute (escrow-id uint) (reason (string-ascii 500)))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (existing-dispute (map-get? disputes { escrow-id: escrow-id }))
        )
        ;; Validation checks
        (asserts! (or 
            (is-eq tx-sender (get landlord escrow-data)) 
            (is-eq tx-sender (get tenant escrow-data))
        ) ERR-UNAUTHORIZED)
        (asserts! (or
            (is-eq (get status escrow-data) STATUS-FUNDED)
            (is-eq (get status escrow-data) STATUS-REFUND-REQUESTED)
        ) ERR-INVALID-STATE)
        (asserts! (is-none existing-dispute) ERR-DISPUTE-ALREADY-EXISTS)
        
        ;; Create dispute record
        (map-set disputes
            { escrow-id: escrow-id }
            {
                initiator: tx-sender,
                reason: reason,
                arbitrator: none,
                created-at-block: stacks-block-height,
                resolved: false,
                resolution-percentage-to-tenant: u0
            }
        )
        
        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-DISPUTED
            })
        )
        
        (ok true)
    )
)

;; Public function: Arbitrator accepts a dispute case
(define-public (accept-arbitration (escrow-id uint))
    (let
        (
            (dispute-data (unwrap! (map-get? disputes { escrow-id: escrow-id }) ERR-DISPUTE-NOT-FOUND))
            (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
        )
        ;; Validation checks
        (asserts! (get active arbitrator-data) ERR-NOT-ARBITRATOR)
        (asserts! (is-none (get arbitrator dispute-data)) ERR-ARBITRATOR-ASSIGNED)
        (asserts! (not (get resolved dispute-data)) ERR-INVALID-STATE)
        
        ;; Assign arbitrator to dispute
        (map-set disputes
            { escrow-id: escrow-id }
            (merge dispute-data {
                arbitrator: (some tx-sender)
            })
        )
        
        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-ARBITRATION
            })
        )
        
        (ok true)
    )
)

;; Public function: Arbitrator resolves dispute with percentage split
;; percentage-to-tenant: 0-100 representing percentage of deposit tenant receives
(define-public (resolve-dispute (escrow-id uint) (percentage-to-tenant uint))
    (let
        (
            (dispute-data (unwrap! (map-get? disputes { escrow-id: escrow-id }) ERR-DISPUTE-NOT-FOUND))
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
            (total-deposit (get funds-deposited escrow-data))
            (tenant-amount (/ (* total-deposit percentage-to-tenant) u100))
            (landlord-amount (- total-deposit tenant-amount))
            (tenant-principal (get tenant escrow-data))
            (landlord-principal (get landlord escrow-data))
        )
        ;; Validation checks
        (asserts! (is-some (get arbitrator dispute-data)) ERR-NOT-ARBITRATOR)
        (asserts! (is-eq (some tx-sender) (get arbitrator dispute-data)) ERR-UNAUTHORIZED)
        (asserts! (not (get resolved dispute-data)) ERR-INVALID-STATE)
        (asserts! (<= percentage-to-tenant u100) ERR-INVALID-PERCENTAGE)
        
        ;; Transfer funds based on arbitration decision
        (if (> tenant-amount u0)
            (unwrap! (as-contract (stx-transfer? tenant-amount tx-sender tenant-principal)) ERR-TRANSFER-FAILED)
            true
        )
        
        (if (> landlord-amount u0)
            (unwrap! (as-contract (stx-transfer? landlord-amount tx-sender landlord-principal)) ERR-TRANSFER-FAILED)
            true
        )
        
        ;; Update dispute as resolved
        (map-set disputes
            { escrow-id: escrow-id }
            (merge dispute-data {
                resolved: true,
                resolution-percentage-to-tenant: percentage-to-tenant
            })
        )
        
        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-COMPLETED,
                funds-deposited: u0
            })
        )
        
        ;; Update arbitrator stats
        (map-set arbitrators
            { arbitrator: tx-sender }
            (merge arbitrator-data {
                cases-resolved: (+ (get cases-resolved arbitrator-data) u1)
            })
        )
        
        ;; Update global counters
        (var-set total-deposits-held (- (var-get total-deposits-held) total-deposit))
        (var-set total-disputes-resolved (+ (var-get total-disputes-resolved) u1))
        
        (ok true)
    )
)

;; Public function: Both parties agree to close escrow early
(define-public (accept-mutual-close (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (is-landlord (is-eq tx-sender (get landlord escrow-data)))
            (is-tenant (is-eq tx-sender (get tenant escrow-data)))
            (updated-escrow (if is-landlord
                (merge escrow-data { landlord-agrees-close: true })
                (merge escrow-data { tenant-agrees-close: true })
            ))
            (both-agree (and 
                (get landlord-agrees-close updated-escrow)
                (get tenant-agrees-close updated-escrow)
            ))
        )
        ;; Validation checks
        (asserts! (or is-landlord is-tenant) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-FUNDED) ERR-INVALID-STATE)
        
        ;; Update agreement status
        (map-set escrows
            { escrow-id: escrow-id }
            updated-escrow
        )
        
        ;; If both parties agree, release funds to tenant
        (if both-agree
            (let
                (
                    (deposit-amount (get funds-deposited updated-escrow))
                    (tenant-principal (get tenant updated-escrow))
                )
                (unwrap! (as-contract (stx-transfer? deposit-amount tx-sender tenant-principal)) ERR-TRANSFER-FAILED)
                (map-set escrows
                    { escrow-id: escrow-id }
                    (merge updated-escrow {
                        status: STATUS-COMPLETED,
                        funds-deposited: u0
                    })
                )
                (var-set total-deposits-held (- (var-get total-deposits-held) deposit-amount))
                (ok true)
            )
            (ok true)
        )
    )
)

;; Admin function: Assign a new arbitrator
(define-public (assign-arbitrator (arbitrator principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        
        (map-set arbitrators
            { arbitrator: arbitrator }
            {
                active: true,
                cases-resolved: u0,
                assigned-at-block: stacks-block-height
            }
        )
        
        (ok true)
    )
)

;; Admin function: Deactivate an arbitrator
(define-public (deactivate-arbitrator (arbitrator principal))
    (let
        (
            (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: arbitrator }) ERR-NOT-ARBITRATOR))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        
        (map-set arbitrators
            { arbitrator: arbitrator }
            (merge arbitrator-data {
                active: false
            })
        )
        
        (ok true)
    )
)

;; Helper function: Update user escrow mapping
(define-private (update-user-escrow-mapping (user principal) (escrow-id uint))
    (let
        (
            (current-count (default-to { count: u0 } (map-get? user-escrow-count { user: user })))
            (new-count (+ (get count current-count) u1))
        )
        (map-set user-escrows
            { user: user, index: new-count }
            { escrow-id: escrow-id }
        )
        (map-set user-escrow-count
            { user: user }
            { count: new-count }
        )
        true
    )
)

;; Read-only function: Get escrow details
(define-read-only (get-escrow-details (escrow-id uint))
    (map-get? escrows { escrow-id: escrow-id })
)

;; Read-only function: Get escrow status
(define-read-only (get-escrow-status (escrow-id uint))
    (match (map-get? escrows { escrow-id: escrow-id })
        escrow-data (ok (get status escrow-data))
        ERR-ESCROW-NOT-FOUND
    )
)

;; Read-only function: Get dispute information
(define-read-only (get-dispute-info (escrow-id uint))
    (map-get? disputes { escrow-id: escrow-id })
)

;; Read-only function: Check if address is an active arbitrator
(define-read-only (is-arbitrator (address principal))
    (match (map-get? arbitrators { arbitrator: address })
        arbitrator-data (ok (get active arbitrator-data))
        (ok false)
    )
)

;; Read-only function: Get arbitrator details
(define-read-only (get-arbitrator-details (arbitrator principal))
    (map-get? arbitrators { arbitrator: arbitrator })
)

;; Read-only function: Get total escrows created
(define-read-only (get-total-escrows-created)
    (ok (var-get total-escrows-created))
)

;; Read-only function: Get total deposits currently held
(define-read-only (get-total-deposits-held)
    (ok (var-get total-deposits-held))
)

;; Read-only function: Get total disputes resolved
(define-read-only (get-total-disputes-resolved)
    (ok (var-get total-disputes-resolved))
)

;; Read-only function: Get user escrow count
(define-read-only (get-user-escrow-count (user principal))
    (match (map-get? user-escrow-count { user: user })
        count-data (ok (get count count-data))
        (ok u0)
    )
)

;; Read-only function: Get user escrow by index
(define-read-only (get-user-escrow-by-index (user principal) (index uint))
    (map-get? user-escrows { user: user, index: index })
)

;; title: rental-deposit-escrow
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

