
A blockchain-based escrow system that secures agricultural transactions between farmers and buyers. Payment remains locked in the contract until produce delivery is confirmed, protecting both parties through transparent, trustless verification.

## Overview

This platform addresses trust issues in agricultural commerce by holding buyer payments in escrow until farmers fulfill delivery obligations. The system supports inspection periods, dispute resolution, and quality verification workflows.

## Core Features

### Escrow Management
- Buyers create escrow agreements specifying produce type, quantity, price, and delivery deadlines
- Funds lock automatically when agreement is accepted by farmer
- Multi-stage verification process before fund release

### Delivery Verification
- Farmers mark deliveries as completed
- Buyers have inspection window to verify quality and quantity
- Automatic release after successful inspection period

### Dispute Handling
- Either party can raise concerns during inspection
- Platform operator arbitrates disagreements
- Partial refunds supported for quality issues

### Transaction Tracking
- Complete history of all escrow agreements
- Status monitoring for active deals
- Transparent fee structure

## Contract Functions

### Public Functions

**create-escrow**
- Buyer initiates new agreement
- Specifies produce details and payment amount
- Sets delivery deadline

**accept-escrow**
- Farmer commits to fulfilling order
- Locks buyer's payment in contract

**mark-delivered**
- Farmer confirms produce delivery
- Starts buyer inspection countdown

**confirm-receipt**
- Buyer validates delivery quality
- Releases payment to farmer

**raise-dispute**
- Either party challenges transaction
- Triggers operator review process

**resolve-dispute**
- Platform operator settles disagreement
- Distributes funds according to resolution

**cancel-escrow**
- Buyer cancels unfulfilled agreement
- Returns locked funds automatically

### Read-Only Functions

**get-escrow**
- Retrieves specific agreement details

**get-user-escrows**
- Lists all agreements for a participant

**get-platform-stats**
- Returns overall platform metrics

## Data Structure

Each escrow contains:
- Unique identifier
- Buyer and farmer addresses
- Produce description
- Quantity and pricing
- Delivery deadline
- Current status
- Timestamps
- Dispute information

## Security Features

- Funds remain locked until verified delivery
- Time-based automatic actions prevent indefinite holds
- Only authorized parties can modify agreements
- Platform operator has limited arbitration powers
- Fee collection transparent and predictable

## Status Workflow

1. **pending** - Created, awaiting farmer acceptance
2. **active** - Farmer accepted, awaiting delivery
3. **delivered** - Marked complete, inspection period active
4. **completed** - Payment released to farmer
5. **disputed** - Under review by operator
6. **cancelled** - Terminated before completion

## Platform Fees

- Small percentage collected on successful transactions
- Transparent fee structure visible to all users
- Operator-adjustable within reasonable limits

## Getting Started

Deploy the contract to Stacks blockchain and interact through:
- Direct contract calls
- Web3 application interface
- Command-line tools

## Testing

Run verification:
```bash
clarinet check
```

## License

Open source implementation for decentralized agricultural commerce.
