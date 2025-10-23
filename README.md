# Decentralized Freight Insurance

A blockchain-based freight insurance platform that leverages IoT sensors and smart contracts to provide automated, parametric insurance coverage for cargo shipments.

## Overview

The Decentralized Freight Insurance system provides real-time monitoring and automated claim processing for freight shipments. By integrating IoT sensors with smart contracts on the Stacks blockchain, the platform enables transparent, efficient, and trustless insurance operations.

## Key Features

- **IoT-Based Monitoring**: Real-time tracking of GPS location, temperature, and seal integrity
- **Parametric Claims**: Automatic claim processing when predefined thresholds are exceeded
- **Transparent Operations**: All insurance policies and claims recorded on-chain
- **Instant Payouts**: Automated claim settlements without manual intervention
- **Tamper Detection**: Seal integrity monitoring to detect unauthorized access

## System Architecture

The system consists of two main smart contracts:

### 1. IoT Cargo Oracle
- Ingests telemetry data from IoT sensors
- Tracks GPS coordinates, temperature readings, and seal status
- Validates data integrity and timestamps
- Provides real-time cargo status updates

### 2. Parametric Claim Engine
- Monitors cargo conditions against SLA thresholds
- Automatically triggers claims when conditions are violated
- Processes payouts based on predefined parameters
- Maintains insurance policy records and claim history

## How It Works

1. **Policy Creation**: Shippers create insurance policies specifying coverage amounts and SLA parameters
2. **Sensor Integration**: IoT devices are attached to cargo containers to monitor conditions
3. **Data Ingestion**: The IoT Cargo Oracle continuously receives and validates sensor data
4. **Threshold Monitoring**: The Parametric Claim Engine monitors conditions against policy thresholds
5. **Automatic Claims**: When thresholds are exceeded, claims are automatically processed and paid out

## SLA Parameters

The system monitors several key parameters:

- **Temperature Range**: Ensures cargo stays within specified temperature limits
- **Location Tracking**: Monitors route adherence and delivery timeframes
- **Seal Integrity**: Detects tampering or unauthorized container access
- **Delivery Timeline**: Tracks on-time delivery performance

## Benefits

- **Reduced Fraud**: Tamper-proof IoT data and blockchain transparency
- **Lower Costs**: Automated processing eliminates manual claim handling
- **Faster Settlements**: Instant payouts upon threshold violations
- **Global Coverage**: Blockchain-based system works worldwide
- **Real-time Visibility**: Continuous cargo monitoring and status updates

## Technology Stack

- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contracts**: Clarity programming language
- **IoT Sensors**: GPS, temperature, and tamper detection devices
- **Development Framework**: Clarinet for local development and testing

## Getting Started

### Prerequisites

- Node.js and npm
- Clarinet CLI tool
- Stacks wallet for testing

### Installation

1. Clone the repository
2. Install dependencies: `npm install`
3. Run tests: `clarinet test`
4. Deploy to local network: `clarinet integrate`

### Testing

The project includes comprehensive test suites for both contracts:

```bash
# Run all tests
clarinet test

# Check contract syntax
clarinet check
```

## Contract Deployment

### Local Development
```bash
clarinet console
```

### Testnet Deployment
```bash
clarinet deploy --network testnet
```

### Mainnet Deployment
```bash
clarinet deploy --network mainnet
```

## Usage Examples

### Creating an Insurance Policy
```clarity
;; Create a new insurance policy
(contract-call? .parametric-claim-engine create-policy
  {
    coverage-amount: u1000000, ;; 1M microSTX
    temperature-min: -10,
    temperature-max: 25,
    max-delivery-days: u7
  }
)
```

### Submitting IoT Data
```clarity
;; Submit sensor reading
(contract-call? .iot-cargo-oracle submit-reading
  policy-id
  {
    gps-lat: 40742,
    gps-lon: -73989,
    temperature: 22,
    seal-intact: true,
    timestamp: (get-time)
  }
)
```

## Security Considerations

- IoT data is cryptographically signed to prevent tampering
- Smart contracts use fail-safe mechanisms for critical operations
- Multi-signature requirements for high-value policies
- Regular security audits and updates

## Roadmap

- [ ] Integration with major shipping companies
- [ ] Mobile app for real-time cargo monitoring
- [ ] Support for additional IoT sensor types
- [ ] Machine learning for predictive risk assessment
- [ ] Cross-chain compatibility for other blockchains

## Contributing

We welcome contributions from the community. Please read our contributing guidelines and submit pull requests for any improvements.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For support and questions:
- Documentation: [Project Wiki]
- Issues: [GitHub Issues]
- Community: [Discord Channel]

---

*Revolutionizing freight insurance through blockchain technology and IoT integration.*