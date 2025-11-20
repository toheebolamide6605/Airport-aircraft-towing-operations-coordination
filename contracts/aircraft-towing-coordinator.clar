;; Aircraft Towing Coordinator Contract
;; Manages aircraft towing operations, safety protocols, and equipment coordination

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-clearance (err u105))
(define-constant err-equipment-unavailable (err u106))
(define-constant err-invalid-params (err u107))

;; Status constants
(define-constant status-pending u1)
(define-constant status-assigned u2)
(define-constant status-in-progress u3)
(define-constant status-completed u4)
(define-constant status-cancelled u5)

;; Equipment status
(define-constant equipment-available u1)
(define-constant equipment-in-use u2)
(define-constant equipment-maintenance u3)

;; Data Variables
(define-data-var aircraft-id-nonce uint u0)
(define-data-var equipment-id-nonce uint u0)
(define-data-var towing-operation-nonce uint u0)
(define-data-var coordinator-address principal contract-owner)

;; Aircraft Registry
(define-map aircraft
  { aircraft-id: uint }
  {
    tail-number: (string-ascii 20),
    aircraft-type: (string-ascii 50),
    wingspan: uint,
    length: uint,
    weight: uint,
    registered-by: principal,
    registration-height: uint,
    active: bool
  }
)

;; Equipment Registry
(define-map tow-equipment
  { equipment-id: uint }
  {
    equipment-name: (string-ascii 50),
    equipment-type: (string-ascii 30),
    max-capacity: uint,
    status: uint,
    last-maintenance: uint,
    registered-by: principal,
    active: bool
  }
)

;; Towing Operations
(define-map towing-operations
  { operation-id: uint }
  {
    aircraft-id: uint,
    equipment-id: uint,
    origin-position: (string-ascii 50),
    destination-position: (string-ascii 50),
    requested-by: principal,
    assigned-operator: (optional principal),
    status: uint,
    priority: uint,
    wing-clearance-left: uint,
    wing-clearance-right: uint,
    safety-check-completed: bool,
    supervisor-approved: bool,
    request-height: uint,
    start-height: (optional uint),
    completion-height: (optional uint)
  }
)

;; Safety Checks
(define-map safety-checks
  { operation-id: uint, check-id: uint }
  {
    check-description: (string-ascii 100),
    verified-by: principal,
    verified-at: uint,
    passed: bool
  }
)

;; Incidents
(define-map incidents
  { operation-id: uint }
  {
    incident-description: (string-ascii 200),
    severity: uint,
    reported-by: principal,
    reported-at: uint,
    resolved: bool
  }
)

;; Authorized coordinators
(define-map authorized-coordinators
  { coordinator: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-aircraft (aircraft-id uint))
  (map-get? aircraft { aircraft-id: aircraft-id })
)

(define-read-only (get-equipment (equipment-id uint))
  (map-get? tow-equipment { equipment-id: equipment-id })
)

(define-read-only (get-towing-operation (operation-id uint))
  (map-get? towing-operations { operation-id: operation-id })
)

(define-read-only (get-safety-check (operation-id uint) (check-id uint))
  (map-get? safety-checks { operation-id: operation-id, check-id: check-id })
)

(define-read-only (get-incident (operation-id uint))
  (map-get? incidents { operation-id: operation-id })
)

(define-read-only (is-coordinator (address principal))
  (default-to false (get authorized (map-get? authorized-coordinators { coordinator: address })))
)

(define-read-only (get-aircraft-count)
  (var-get aircraft-id-nonce)
)

(define-read-only (get-equipment-count)
  (var-get equipment-id-nonce)
)

(define-read-only (get-operation-count)
  (var-get towing-operation-nonce)
)

;; Private functions

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (check-coordinator)
  (or (is-owner) (is-coordinator tx-sender))
)

;; Public functions

;; Authorization management
(define-public (add-coordinator (coordinator principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (ok (map-set authorized-coordinators
      { coordinator: coordinator }
      { authorized: true }
    ))
  )
)

(define-public (remove-coordinator (coordinator principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (ok (map-set authorized-coordinators
      { coordinator: coordinator }
      { authorized: false }
    ))
  )
)

;; Aircraft management
(define-public (register-aircraft
  (tail-number (string-ascii 20))
  (aircraft-type (string-ascii 50))
  (wingspan uint)
  (length uint)
  (weight uint)
)
  (let
    (
      (new-aircraft-id (+ (var-get aircraft-id-nonce) u1))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (> wingspan u0) err-invalid-params)
    (asserts! (> length u0) err-invalid-params)
    (asserts! (> weight u0) err-invalid-params)
    (map-set aircraft
      { aircraft-id: new-aircraft-id }
      {
        tail-number: tail-number,
        aircraft-type: aircraft-type,
        wingspan: wingspan,
        length: length,
        weight: weight,
        registered-by: tx-sender,
        registration-height: block-height,
        active: true
      }
    )
    (var-set aircraft-id-nonce new-aircraft-id)
    (ok new-aircraft-id)
  )
)

(define-public (deactivate-aircraft (aircraft-id uint))
  (let
    (
      (aircraft-data (unwrap! (get-aircraft aircraft-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (map-set aircraft
      { aircraft-id: aircraft-id }
      (merge aircraft-data { active: false })
    )
    (ok true)
  )
)

;; Equipment management
(define-public (register-equipment
  (equipment-name (string-ascii 50))
  (equipment-type (string-ascii 30))
  (max-capacity uint)
)
  (let
    (
      (new-equipment-id (+ (var-get equipment-id-nonce) u1))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (> max-capacity u0) err-invalid-params)
    (map-set tow-equipment
      { equipment-id: new-equipment-id }
      {
        equipment-name: equipment-name,
        equipment-type: equipment-type,
        max-capacity: max-capacity,
        status: equipment-available,
        last-maintenance: block-height,
        registered-by: tx-sender,
        active: true
      }
    )
    (var-set equipment-id-nonce new-equipment-id)
    (ok new-equipment-id)
  )
)

(define-public (update-equipment-status (equipment-id uint) (new-status uint))
  (let
    (
      (equipment-data (unwrap! (get-equipment equipment-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (<= new-status equipment-maintenance) err-invalid-params)
    (map-set tow-equipment
      { equipment-id: equipment-id }
      (merge equipment-data { status: new-status })
    )
    (ok true)
  )
)

(define-public (record-equipment-maintenance (equipment-id uint))
  (let
    (
      (equipment-data (unwrap! (get-equipment equipment-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (map-set tow-equipment
      { equipment-id: equipment-id }
      (merge equipment-data { 
        last-maintenance: block-height,
        status: equipment-available
      })
    )
    (ok true)
  )
)

;; Towing operations
(define-public (create-towing-request
  (aircraft-id uint)
  (origin-position (string-ascii 50))
  (destination-position (string-ascii 50))
  (priority uint)
  (wing-clearance-left uint)
  (wing-clearance-right uint)
)
  (let
    (
      (new-operation-id (+ (var-get towing-operation-nonce) u1))
      (aircraft-data (unwrap! (get-aircraft aircraft-id) err-not-found))
    )
    (asserts! (get active aircraft-data) err-invalid-params)
    (asserts! (> priority u0) err-invalid-params)
    (map-set towing-operations
      { operation-id: new-operation-id }
      {
        aircraft-id: aircraft-id,
        equipment-id: u0,
        origin-position: origin-position,
        destination-position: destination-position,
        requested-by: tx-sender,
        assigned-operator: none,
        status: status-pending,
        priority: priority,
        wing-clearance-left: wing-clearance-left,
        wing-clearance-right: wing-clearance-right,
        safety-check-completed: false,
        supervisor-approved: false,
        request-height: block-height,
        start-height: none,
        completion-height: none
      }
    )
    (var-set towing-operation-nonce new-operation-id)
    (ok new-operation-id)
  )
)

(define-public (assign-equipment-to-operation
  (operation-id uint)
  (equipment-id uint)
  (operator principal)
)
  (let
    (
      (operation-data (unwrap! (get-towing-operation operation-id) err-not-found))
      (equipment-data (unwrap! (get-equipment equipment-id) err-not-found))
      (aircraft-data (unwrap! (get-aircraft (get aircraft-id operation-data)) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (is-eq (get status operation-data) status-pending) err-invalid-status)
    (asserts! (is-eq (get status equipment-data) equipment-available) err-equipment-unavailable)
    (asserts! (>= (get max-capacity equipment-data) (get weight aircraft-data)) err-invalid-params)
    (map-set towing-operations
      { operation-id: operation-id }
      (merge operation-data {
        equipment-id: equipment-id,
        assigned-operator: (some operator),
        status: status-assigned
      })
    )
    (map-set tow-equipment
      { equipment-id: equipment-id }
      (merge equipment-data { status: equipment-in-use })
    )
    (ok true)
  )
)

(define-public (verify-safety-check
  (operation-id uint)
  (check-id uint)
  (check-description (string-ascii 100))
  (passed bool)
)
  (begin
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (is-some (get-towing-operation operation-id)) err-not-found)
    (map-set safety-checks
      { operation-id: operation-id, check-id: check-id }
      {
        check-description: check-description,
        verified-by: tx-sender,
        verified-at: block-height,
        passed: passed
      }
    )
    (ok true)
  )
)

(define-public (approve-safety-clearance (operation-id uint))
  (let
    (
      (operation-data (unwrap! (get-towing-operation operation-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (is-eq (get status operation-data) status-assigned) err-invalid-status)
    (map-set towing-operations
      { operation-id: operation-id }
      (merge operation-data {
        safety-check-completed: true,
        supervisor-approved: true
      })
    )
    (ok true)
  )
)

(define-public (start-towing-operation (operation-id uint))
  (let
    (
      (operation-data (unwrap! (get-towing-operation operation-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (is-eq (get status operation-data) status-assigned) err-invalid-status)
    (asserts! (get safety-check-completed operation-data) err-invalid-status)
    (asserts! (get supervisor-approved operation-data) err-unauthorized)
    (map-set towing-operations
      { operation-id: operation-id }
      (merge operation-data {
        status: status-in-progress,
        start-height: (some block-height)
      })
    )
    (ok true)
  )
)

(define-public (complete-towing-operation (operation-id uint))
  (let
    (
      (operation-data (unwrap! (get-towing-operation operation-id) err-not-found))
      (equipment-id (get equipment-id operation-data))
      (equipment-data (unwrap! (get-equipment equipment-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (is-eq (get status operation-data) status-in-progress) err-invalid-status)
    (map-set towing-operations
      { operation-id: operation-id }
      (merge operation-data {
        status: status-completed,
        completion-height: (some block-height)
      })
    )
    (map-set tow-equipment
      { equipment-id: equipment-id }
      (merge equipment-data { status: equipment-available })
    )
    (ok true)
  )
)

(define-public (cancel-towing-operation (operation-id uint))
  (let
    (
      (operation-data (unwrap! (get-towing-operation operation-id) err-not-found))
      (equipment-id (get equipment-id operation-data))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (asserts! (not (is-eq (get status operation-data) status-completed)) err-invalid-status)
    (map-set towing-operations
      { operation-id: operation-id }
      (merge operation-data { status: status-cancelled })
    )
    (if (> equipment-id u0)
      (let
        (
          (equipment-data (unwrap! (get-equipment equipment-id) err-not-found))
        )
        (map-set tow-equipment
          { equipment-id: equipment-id }
          (merge equipment-data { status: equipment-available })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

(define-public (report-incident
  (operation-id uint)
  (incident-description (string-ascii 200))
  (severity uint)
)
  (begin
    (asserts! (is-some (get-towing-operation operation-id)) err-not-found)
    (asserts! (and (>= severity u1) (<= severity u5)) err-invalid-params)
    (map-set incidents
      { operation-id: operation-id }
      {
        incident-description: incident-description,
        severity: severity,
        reported-by: tx-sender,
        reported-at: block-height,
        resolved: false
      }
    )
    (ok true)
  )
)

(define-public (resolve-incident (operation-id uint))
  (let
    (
      (incident-data (unwrap! (get-incident operation-id) err-not-found))
    )
    (asserts! (check-coordinator) err-unauthorized)
    (map-set incidents
      { operation-id: operation-id }
      (merge incident-data { resolved: true })
    )
    (ok true)
  )
)

