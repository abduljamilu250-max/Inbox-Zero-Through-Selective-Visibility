;; title: thread-archaeology-avoidance-module
;; version: 1.0.0
;; summary: Detects emails older than 3 days and labels them 'resolved-ish'
;; description: A smart contract that automatically manages aging email threads
;;              by tracking message timestamps and applying resolution labels
;;              to prevent unnecessary thread archaeology.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_MESSAGE_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_LABELED (err u102))
(define-constant ERR_INVALID_TIMESTAMP (err u103))
(define-constant ERR_MESSAGE_ALREADY_EXISTS (err u104))
(define-constant ERR_INVALID_MESSAGE_ID (err u105))

;; Age threshold in blocks (approximately 3 days at 10 min/block = 432 blocks)
(define-constant AGE_THRESHOLD_BLOCKS u432)

;; Status constants
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_RESOLVED_ISH "resolved-ish")
(define-constant STATUS_ARCHIVED "archived")

;; Data Variables
(define-data-var total-messages uint u0)
(define-data-var total-resolved-ish uint u0)
(define-data-var contract-enabled bool true)

;; Data Maps
;; Main message tracking map
(define-map messages
  { message-id: uint }
  {
    sender: principal,
    subject: (string-ascii 100),
    created-at: uint,
    labeled-at: uint,
    status: (string-ascii 20),
    thread-count: uint
  }
)

;; User message index for quick lookups
(define-map user-messages
  { user: principal, message-id: uint }
  { exists: bool }
)

;; Message statistics per user
(define-map user-stats
  { user: principal }
  {
    total: uint,
    resolved-ish: uint,
    active: uint
  }
)

;; Public Functions

;; Register a new message in the system
(define-public (register-message (message-id uint) (subject (string-ascii 100)))
  (let
    (
      (sender tx-sender)
    )
    ;; Validate message doesn't exist
    (asserts! (is-none (map-get? messages { message-id: message-id })) ERR_MESSAGE_ALREADY_EXISTS)
    (asserts! (> message-id u0) ERR_INVALID_MESSAGE_ID)
    
    ;; Create message record
    (map-set messages
      { message-id: message-id }
      {
        sender: sender,
        subject: subject,
        created-at: stacks-block-height,
        labeled-at: u0,
        status: STATUS_ACTIVE,
        thread-count: u1
      }
    )
    
    ;; Update user index
    (map-set user-messages
      { user: sender, message-id: message-id }
      { exists: true }
    )
    
    ;; Update statistics
    (update-user-stats sender u1 u0)
    (var-set total-messages (+ (var-get total-messages) u1))
    
    (ok message-id)
  )
)

;; Check and label old messages as resolved-ish
(define-public (label-old-message (message-id uint))
  (let
    (
      (message-data (unwrap! (map-get? messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
      (message-age (- stacks-block-height (get created-at message-data)))
    )
    ;; Check if message is old enough
    (asserts! (>= message-age AGE_THRESHOLD_BLOCKS) ERR_INVALID_TIMESTAMP)
    ;; Check if not already labeled
    (asserts! (is-eq (get status message-data) STATUS_ACTIVE) ERR_ALREADY_LABELED)
    
    ;; Update message status
    (map-set messages
      { message-id: message-id }
      (merge message-data {
        status: STATUS_RESOLVED_ISH,
        labeled-at: stacks-block-height
      })
    )
    
    ;; Update statistics
    (update-user-stats (get sender message-data) u0 u1)
    (var-set total-resolved-ish (+ (var-get total-resolved-ish) u1))
    
    (ok true)
  )
)

;; Batch label multiple old messages
(define-public (batch-label-messages (message-ids (list 10 uint)))
  (ok (map label-old-message-internal message-ids))
)

;; Archive a resolved-ish message
(define-public (archive-message (message-id uint))
  (let
    (
      (message-data (unwrap! (map-get? messages { message-id: message-id }) ERR_MESSAGE_NOT_FOUND))
      (sender (get sender message-data))
    )
    ;; Only message sender can archive
    (asserts! (is-eq tx-sender sender) ERR_UNAUTHORIZED)
    ;; Can only archive resolved-ish messages
    (asserts! (is-eq (get status message-data) STATUS_RESOLVED_ISH) ERR_INVALID_TIMESTAMP)
    
    (map-set messages
      { message-id: message-id }
      (merge message-data { status: STATUS_ARCHIVED })
    )
    
    (ok true)
  )
)

;; Toggle contract enabled status (owner only)
(define-public (toggle-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-enabled (not (var-get contract-enabled)))
    (ok (var-get contract-enabled))
  )
)

;; Read-Only Functions

;; Get message details
(define-read-only (get-message (message-id uint))
  (map-get? messages { message-id: message-id })
)

;; Check if message is old enough to be labeled
(define-read-only (is-message-old (message-id uint))
  (match (map-get? messages { message-id: message-id })
    message-data
      (let
        (
          (message-age (- stacks-block-height (get created-at message-data)))
        )
        (ok (>= message-age AGE_THRESHOLD_BLOCKS))
      )
    (err ERR_MESSAGE_NOT_FOUND)
  )
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (default-to
    { total: u0, resolved-ish: u0, active: u0 }
    (map-get? user-stats { user: user })
  )
)

;; Get total system statistics
(define-read-only (get-total-stats)
  (ok {
    total-messages: (var-get total-messages),
    total-resolved-ish: (var-get total-resolved-ish),
    contract-enabled: (var-get contract-enabled)
  })
)

;; Check if user owns a message
(define-read-only (user-owns-message (user principal) (message-id uint))
  (is-some (map-get? user-messages { user: user, message-id: message-id }))
)

;; Get message age in blocks
(define-read-only (get-message-age (message-id uint))
  (match (map-get? messages { message-id: message-id })
    message-data
      (ok (- stacks-block-height (get created-at message-data)))
    (err ERR_MESSAGE_NOT_FOUND)
  )
)

;; Private Functions

;; Internal function for batch labeling
(define-private (label-old-message-internal (message-id uint))
  (match (label-old-message message-id)
    success true
    error false
  )
)

;; Update user statistics helper
(define-private (update-user-stats (user principal) (new-active uint) (new-resolved uint))
  (let
    (
      (current-stats (default-to
        { total: u0, resolved-ish: u0, active: u0 }
        (map-get? user-stats { user: user })
      ))
    )
    (map-set user-stats
      { user: user }
      {
        total: (+ (get total current-stats) new-active),
        resolved-ish: (+ (get resolved-ish current-stats) new-resolved),
        active: (if (> new-resolved u0)
                   (- (get active current-stats) new-resolved)
                   (+ (get active current-stats) new-active))
      }
    )
  )
)

