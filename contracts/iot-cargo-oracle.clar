;; IoT Cargo Oracle Contract
;; Ingests GPS, temperature, and seal integrity telemetry from IoT sensors
;; Provides real-time cargo monitoring and data validation

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_DATA (err u101))
(define-constant ERR_CARGO_NOT_FOUND (err u102))
(define-constant ERR_SENSOR_NOT_AUTHORIZED (err u103))
(define-constant ERR_DUPLICATE_READING (err u104))
(define-constant ERR_TIMESTAMP_TOO_OLD (err u105))
(define-constant ERR_TEMPERATURE_OUT_OF_RANGE (err u106))

;; Data Variables
(define-data-var cargo-counter uint u0)
(define-data-var reading-counter uint u0)
(define-data-var max-temperature-variance int 50) ;; 5.0 degrees Celsius
(define-data-var max-reading-age uint u3600) ;; 1 hour in seconds

;; Data Maps
(define-map cargo-shipments
  uint ;; cargo-id
  {
    shipper: principal,
    origin: {lat: int, lon: int},
    destination: {lat: int, lon: int},
    created-at: uint,
    status: (string-ascii 20),
    active: bool
  }
)

(define-map sensor-readings
  uint ;; reading-id
  {
    cargo-id: uint,
    sensor-id: (string-ascii 50),
    gps-lat: int,
    gps-lon: int,
    temperature: int, ;; in tenths of degrees Celsius
    humidity: uint,
    seal-intact: bool,
    battery-level: uint,
    timestamp: uint,
    verified: bool
  }
)

(define-map authorized-sensors
  (string-ascii 50) ;; sensor-id
  {
    owner: principal,
    cargo-id: uint,
    authorized-at: uint,
    active: bool
  }
)

(define-map cargo-latest-reading
  uint ;; cargo-id
  uint ;; latest-reading-id
)

(define-map cargo-alerts
  uint ;; alert-id
  {
    cargo-id: uint,
    alert-type: (string-ascii 30),
    message: (string-ascii 100),
    severity: uint, ;; 1-5 scale
    timestamp: uint,
    resolved: bool
  }
)

;; Private Functions
(define-private (validate-temperature (temp int))
  (and (>= temp -500) (<= temp 800)) ;; -50.0 to 80.0 degrees Celsius
)

(define-private (validate-coordinates (lat int) (lon int))
  (and 
    (and (>= lat -900000) (<= lat 900000)) ;; -90.0 to 90.0 degrees
    (and (>= lon -1800000) (<= lon 1800000)) ;; -180.0 to 180.0 degrees
  )
)

(define-private (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  ;; Simplified distance calculation (not haversine, but adequate for basic checks)
  (let (
    (dlat (- lat2 lat1))
    (dlon (- lon2 lon1))
  )
    (+ (* dlat dlat) (* dlon dlon))
  )
)

(define-private (generate-alert (cargo-id uint) (alert-type (string-ascii 30)) (message (string-ascii 100)) (severity uint))
  (let (
    (alert-id (+ (var-get reading-counter) u1000000)) ;; Offset to avoid collision
  )
    (map-set cargo-alerts alert-id {
      cargo-id: cargo-id,
      alert-type: alert-type,
      message: message,
      severity: severity,
      timestamp: stacks-block-height,
      resolved: false
    })
    (ok alert-id)
  )
)

(define-private (check-temperature-alert (cargo-id uint) (temperature int))
  (if (not (validate-temperature temperature))
    (generate-alert cargo-id "TEMPERATURE_ALERT" "Temperature out of safe range" u4)
    (ok u0)
  )
)

(define-private (check-seal-alert (cargo-id uint) (seal-intact bool))
  (if (not seal-intact)
    (generate-alert cargo-id "TAMPER_ALERT" "Cargo seal has been compromised" u5)
    (ok u0)
  )
)

;; Read-Only Functions
(define-read-only (get-cargo-info (cargo-id uint))
  (map-get? cargo-shipments cargo-id)
)

(define-read-only (get-reading (reading-id uint))
  (map-get? sensor-readings reading-id)
)

(define-read-only (get-latest-reading (cargo-id uint))
  (match (map-get? cargo-latest-reading cargo-id)
    latest-id (map-get? sensor-readings latest-id)
    none
  )
)

(define-read-only (is-sensor-authorized (sensor-id (string-ascii 50)))
  (match (map-get? authorized-sensors sensor-id)
    sensor-info (get active sensor-info)
    false
  )
)

(define-read-only (get-cargo-count)
  (var-get cargo-counter)
)

(define-read-only (get-reading-count)
  (var-get reading-counter)
)

;; Public Functions
(define-public (create-cargo-shipment (origin-lat int) (origin-lon int) (dest-lat int) (dest-lon int))
  (let (
    (cargo-id (+ (var-get cargo-counter) u1))
  )
    (asserts! (validate-coordinates origin-lat origin-lon) ERR_INVALID_DATA)
    (asserts! (validate-coordinates dest-lat dest-lon) ERR_INVALID_DATA)
    
    (map-set cargo-shipments cargo-id {
      shipper: tx-sender,
      origin: {lat: origin-lat, lon: origin-lon},
      destination: {lat: dest-lat, lon: dest-lon},
      created-at: stacks-block-height,
      status: "CREATED",
      active: true
    })
    
    (var-set cargo-counter cargo-id)
    (ok cargo-id)
  )
)

(define-public (authorize-sensor (sensor-id (string-ascii 50)) (cargo-id uint))
  (let (
    (cargo-info (unwrap! (map-get? cargo-shipments cargo-id) ERR_CARGO_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get shipper cargo-info)) ERR_UNAUTHORIZED)
    
    (map-set authorized-sensors sensor-id {
      owner: tx-sender,
      cargo-id: cargo-id,
      authorized-at: stacks-block-height,
      active: true
    })
    
    (ok true)
  )
)

(define-public (submit-reading 
  (sensor-id (string-ascii 50))
  (cargo-id uint)
  (gps-lat int)
  (gps-lon int)
  (temperature int)
  (humidity uint)
  (seal-intact bool)
  (battery-level uint)
)
  (let (
    (reading-id (+ (var-get reading-counter) u1))
    (sensor-info (unwrap! (map-get? authorized-sensors sensor-id) ERR_SENSOR_NOT_AUTHORIZED))
    (cargo-info (unwrap! (map-get? cargo-shipments cargo-id) ERR_CARGO_NOT_FOUND))
  )
    ;; Validate sensor is authorized for this cargo
    (asserts! (is-eq (get cargo-id sensor-info) cargo-id) ERR_SENSOR_NOT_AUTHORIZED)
    (asserts! (get active sensor-info) ERR_SENSOR_NOT_AUTHORIZED)
    (asserts! (get active cargo-info) ERR_CARGO_NOT_FOUND)
    
    ;; Validate data
    (asserts! (validate-coordinates gps-lat gps-lon) ERR_INVALID_DATA)
    (asserts! (validate-temperature temperature) ERR_TEMPERATURE_OUT_OF_RANGE)
    (asserts! (<= humidity u100) ERR_INVALID_DATA)
    (asserts! (<= battery-level u100) ERR_INVALID_DATA)
    
    ;; Store the reading
    (map-set sensor-readings reading-id {
      cargo-id: cargo-id,
      sensor-id: sensor-id,
      gps-lat: gps-lat,
      gps-lon: gps-lon,
      temperature: temperature,
      humidity: humidity,
      seal-intact: seal-intact,
      battery-level: battery-level,
      timestamp: stacks-block-height,
      verified: true
    })
    
    ;; Update latest reading for cargo
    (map-set cargo-latest-reading cargo-id reading-id)
    
    ;; Update counter
    (var-set reading-counter reading-id)
    
    ;; Check for alerts
    (unwrap-panic (check-temperature-alert cargo-id temperature))
    (unwrap-panic (check-seal-alert cargo-id seal-intact))
    
    (ok reading-id)
  )
)

(define-public (update-cargo-status (cargo-id uint) (new-status (string-ascii 20)))
  (let (
    (cargo-info (unwrap! (map-get? cargo-shipments cargo-id) ERR_CARGO_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get shipper cargo-info)) ERR_UNAUTHORIZED)
    
    (map-set cargo-shipments cargo-id (merge cargo-info {status: new-status}))
    (ok true)
  )
)

(define-public (deactivate-cargo (cargo-id uint))
  (let (
    (cargo-info (unwrap! (map-get? cargo-shipments cargo-id) ERR_CARGO_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get shipper cargo-info)) ERR_UNAUTHORIZED)
    
    (map-set cargo-shipments cargo-id (merge cargo-info {active: false}))
    (ok true)
  )
)

(define-public (deactivate-sensor (sensor-id (string-ascii 50)))
  (let (
    (sensor-info (unwrap! (map-get? authorized-sensors sensor-id) ERR_SENSOR_NOT_AUTHORIZED))
  )
    (asserts! (is-eq tx-sender (get owner sensor-info)) ERR_UNAUTHORIZED)
    
    (map-set authorized-sensors sensor-id (merge sensor-info {active: false}))
    (ok true)
  )
)

(define-public (resolve-alert (alert-id uint))
  (let (
    (alert-info (unwrap! (map-get? cargo-alerts alert-id) ERR_INVALID_DATA))
    (cargo-info (unwrap! (map-get? cargo-shipments (get cargo-id alert-info)) ERR_CARGO_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get shipper cargo-info)) ERR_UNAUTHORIZED)
    
    (map-set cargo-alerts alert-id (merge alert-info {resolved: true}))
    (ok true)
  )
)

