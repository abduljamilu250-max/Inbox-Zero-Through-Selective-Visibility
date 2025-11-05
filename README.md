# Inbox-Zero-Through-Selective-Visibility

A smart contract system that achieves inbox zero by hiding everything after page one.

## Overview

This project implements a decentralized email management solution on the Stacks blockchain using Clarity smart contracts. The system helps users achieve the coveted "inbox zero" state through intelligent message categorization and automated workflow management.

## Architecture

The system consists of two core smart contracts:

### 1. Thread Archaeology Avoidance Module

The **thread-archaeology-avoidance-module** contract automatically detects and manages aging email threads to prevent unnecessary excavation of old conversations.

**Key Features:**
- Automatically identifies emails older than 3 days
- Labels them as "resolved-ish" for future reference
- Maintains a decentralized record of message states
- Provides query functions to retrieve message status

**Use Cases:**
- Preventing endless scrolling through old threads
- Automatically archiving stale conversations
- Maintaining a clean inbox view without manual intervention

### 2. Reply Later Forever Queue

The **reply-later-forever-queue** contract manages deferred responses by snoozing messages until they naturally become someone else's responsibility.

**Key Features:**
- Snoozed message tracking with timestamp management
- Automatic responsibility delegation over time
- Priority-based message queuing
- Transparent workflow status for all stakeholders

**Use Cases:**
- Deferring non-urgent responses strategically
- Managing workload by time-based distribution
- Creating accountability through on-chain records

## Technical Details

**Blockchain:** Stacks  
**Language:** Clarity  
**Contract Standard:** Independent contracts (no cross-contract calls)  
**Data Types:** Maps, uint, principal, string-ascii

## Smart Contract Features

- **Immutability:** All records stored on-chain provide permanent audit trails
- **Transparency:** Message states and snooze durations are publicly verifiable
- **Decentralization:** No central authority controls message classification
- **Gas Efficiency:** Optimized data structures minimize transaction costs

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for testing)
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/abduljamilu250-max/Inbox-Zero-Through-Selective-Visibility.git
cd Inbox-Zero-Through-Selective-Visibility

# Install dependencies
npm install

# Check contracts
clarinet check
```

### Development Workflow

```bash
# Create new contracts
clarinet contract new <contract-name>

# Run tests
npm test

# Deploy to devnet
clarinet integrate
```

## Contract Deployment

The contracts are designed to be deployed independently on the Stacks blockchain. Each contract operates autonomously without requiring interaction with external contracts or traits.

## Testing

Comprehensive test suites are included for both contracts, covering:
- Message aging detection and labeling
- Snooze queue management
- Edge cases and error handling
- Gas optimization verification

## Security Considerations

- All contract functions include proper authorization checks
- Input validation prevents malformed data injection
- Read-only functions for safe data queries
- No external dependencies reduce attack surface

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet check`
5. Submit a pull request

## License

This project is open source and available under the MIT License.

## Project Status

Active development. See the `development` branch for latest features.

## Contact

- GitHub: [@abduljamilu250-max](https://github.com/abduljamilu250-max)
- Project Repository: [Inbox-Zero-Through-Selective-Visibility](https://github.com/abduljamilu250-max/Inbox-Zero-Through-Selective-Visibility)

## Acknowledgments

Built with Clarinet and the Stacks blockchain ecosystem. Special thanks to the Clarity community for documentation and support.
