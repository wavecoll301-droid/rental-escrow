A blockchain-based escrow system for managing rental security deposits with automated dispute resolution and arbitration on the Stacks blockchain using Clarity smart contracts.

## Overview

This smart contract provides a trustless escrow service for rental property security deposits. Landlords and tenants can lock deposits on-chain, and disputes are resolved through an arbitration mechanism that ensures fair outcomes without requiring manual intervention from centralized parties.

## Core Features

### Deposit Management
- Landlords create escrow agreements with specified deposit amounts
- Tenants lock funds into the contract upon lease commencement
- Deposits remain secured until lease completion or dispute resolution

### Automated Release
- Landlords can release deposits back to tenants when lease terms are satisfied
- Tenants can request deposit return after lease period ends
- Both parties can mutually agree to close escrow early

### Dispute Resolution
- Either party can initiate a dispute if there's disagreement on deposit return
- Neutral arbitrators can be assigned to review cases
- Arbitrators make binding decisions on deposit distribution
- Support for partial refunds based on damage assessment

### Security Features
- Time-locked agreements prevent premature withdrawals
- Role-based access control for landlords, tenants, and arbitrators
- Immutable audit trail of all transactions and decisions
- Protection against double-spending and unauthorized access

## Technical Architecture

The contract uses Clarity's native data structures:
- Maps to store escrow agreements and user roles
- Variables to track contract state and metrics
- Public functions for user interactions
- Read-only functions for querying state
- Error handling with descriptive response codes

## Use Cases

1. **Standard Rental Deposit**: Landlord creates escrow, tenant deposits funds, landlord releases upon move-out
2. **Dispute Scenario**: Tenant requests return, landlord disputes, arbitrator reviews evidence and decides split
3. **Early Termination**: Both parties agree to end lease early, deposit released per mutual agreement
4. **Damage Claims**: Landlord withholds portion for damages, arbitrator validates claim amount

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm for testing
- Basic understanding of Clarity smart contracts

### Installation

```bash
cd rental-escrow
clarinet check
```

### Running Tests

```bash
npm test
```

## Contract Functions

### For Landlords
- `create-escrow`: Initialize new rental agreement
- `release-deposit`: Return deposit to tenant
- `raise-dispute`: Challenge tenant's refund request
- `accept-mutual-close`: Agree to early termination

### For Tenants
- `deposit-funds`: Lock security deposit into escrow
- `request-refund`: Ask for deposit return after lease ends
- `raise-dispute`: Challenge landlord's withholding
- `accept-mutual-close`: Agree to early termination

### For Arbitrators
- `accept-arbitration`: Take on dispute case
- `resolve-dispute`: Make binding decision on fund distribution
- `assign-arbitrator`: (Admin) Designate qualified arbitrators

### Public Queries
- `get-escrow-details`: View agreement information
- `get-escrow-status`: Check current state
- `get-arbitration-info`: Review dispute details
- `is-arbitrator`: Verify arbitrator status

## Security Considerations

- All monetary transactions are atomic
- No external contract dependencies
- Time-based validations prevent rush decisions
- Multi-signature patterns for sensitive operations
- Comprehensive input validation on all functions

## Development

Built with Clarinet development tools for the Stacks blockchain. The contract follows best practices for Clarity development including:
- Clear error handling with named constants
- Gas-efficient data structures
- Comprehensive input validation
- Detailed inline documentation

## License

MIT License - See LICENSE file for details

## Support

For questions or issues, please open an issue in the repository.
