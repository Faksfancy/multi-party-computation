# Secure Multi-Party Computation Coordinator

A decentralized smart contract for coordinating secure multi-party computations (SMPC) on the Stacks blockchain with distributed trust and stake-based participation.

## Overview

This contract enables multiple parties to jointly compute functions over their private inputs without revealing those inputs to each other. The system uses stake-based participation, secret sharing, and coordinator-mediated verification to ensure secure and trustless computation.

## Key Features

- **Distributed Trust**: No single party has complete control over the computation
- **Stake-Based Security**: Participants must stake STX tokens to participate
- **Secret Sharing**: Contributors submit encrypted shares that are verified before revelation
- **Coordinator Role**: Designated coordinator manages participant registration and share validation
- **Phase-Based Execution**: Time-bound phases for contribution and verification
- **Complete Audit Trail**: All operations are logged on-chain for transparency
- **Coordinator Rotation**: Ability to change coordinators mid-computation

## Core Concepts

### Computation
A computation session where multiple participants contribute secret shares to jointly compute a result while maintaining privacy.

### Secret Shares
Encrypted data contributions from participants that are committed first, then revealed only after coordinator approval.

### Stake Pool
Aggregated stakes from all participants, held in escrow and distributed based on share verification.

### Quorum Threshold
Minimum number of participants required for a valid computation.

## Contract Functions

### System Management

#### `activate-system`
```clarity
(activate-system)
```
Activates the SMPC coordination system.
- **Access**: Orchestrator (contract deployer) only
- **Returns**: `(ok true)` on success

### Computation Lifecycle

#### `initialize-computation`
```clarity
(initialize-computation (computation-name (string-ascii 50))
                       (required-stake uint)
                       (quorum-threshold uint)
                       (computation-coordinator principal)
                       (phase-duration uint))
```
Creates a new multi-party computation session.
- **Parameters**:
  - `computation-name`: Descriptive name (max 50 characters)
  - `required-stake`: STX amount each participant must stake
  - `quorum-threshold`: Minimum number of participants
  - `computation-coordinator`: Principal who will manage the computation
  - `phase-duration`: Duration in blocks for each phase
- **Returns**: Computation ID
- **Note**: Initiator cannot be the coordinator

#### `commit-stake`
```clarity
(commit-stake (computation-id uint))
```
Participant commits required stake to join computation.
- **Parameters**: `computation-id` - ID of computation to join
- **Action**: Transfers `required-stake` amount to contract escrow
- **Returns**: `(ok true)` on successful stake

#### `register-participant`
```clarity
(register-participant (computation-id uint) (participant principal))
```
Coordinator registers a participant after they've committed stake.
- **Parameters**:
  - `computation-id`: Target computation
  - `participant`: Principal to register
- **Access**: Computation coordinator only
- **Action**: Adds participant to list and increments stake pool
- **Note**: Coordinator cannot register themselves

### Secret Sharing

#### `contribute-share`
```clarity
(contribute-share (computation-id uint) (share-value uint))
```
Registered participant contributes their secret share.
- **Parameters**:
  - `computation-id`: Computation to contribute to
  - `share-value`: Encrypted/hashed secret share
- **Access**: Registered participants only
- **Deadline**: Within phase duration from computation initiation
- **Returns**: Share ID
- **Status**: Share marked as "committed"

#### `finalize-share`
```clarity
(finalize-share (share-id uint) (approve bool))
```
Coordinator verifies and finalizes a contributed share.
- **Parameters**:
  - `share-id`: ID of share to finalize
  - `approve`: `true` to reveal and pay, `false` to reject
- **Access**: Computation coordinator only
- **Deadline**: Within phase duration from share contribution
- **Action**: If approved, transfers share value from stake pool to contributor
- **Status**: Updates share to "revealed" or "rejected"

### Administrative

#### `rotate-coordinator`
```clarity
(rotate-coordinator (computation-id uint) (new-coordinator principal))
```
Transfers coordinator role to a new principal.
- **Parameters**:
  - `computation-id`: Computation to update
  - `new-coordinator`: New coordinator principal
- **Access**: Current coordinator only
- **Note**: Cannot rotate to self

### Read-Only Functions

#### `get-computation`
Retrieves computation details by ID.

#### `get-share`
Retrieves secret share details by ID.

#### `get-trace`
Retrieves execution trace record by ID.

#### `total-traces`
Returns total number of trace records.

## Workflow Example

### Standard SMPC Protocol Flow

1. **System Activation**: Orchestrator calls `activate-system`

2. **Initialize Computation**: Initiator creates computation session
   ```clarity
   (initialize-computation "Private Voting" u1000000 u3 'SP2...COORD u144)
   ```

3. **Participant Onboarding**:
   - Participant A calls `commit-stake` to lock their stake
   - Coordinator calls `register-participant` to activate Participant A
   - Repeat for all participants

4. **Share Contribution Phase**:
   - Each participant calls `contribute-share` with their encrypted input
   - Shares are marked as "committed" (not yet revealed)

5. **Verification & Reveal Phase**:
   - Coordinator verifies each share off-chain
   - Coordinator calls `finalize-share(share-id, true)` for valid shares
   - Valid contributors receive their share value from stake pool
   - Invalid shares are rejected with `finalize-share(share-id, false)`

6. **Result Computation**: Off-chain computation using revealed shares

## Security Model

### Stake-Based Incentives
- Participants must stake tokens to participate
- Stakes are held in escrow during computation
- Approved shares return value to contributors
- Rejected shares result in forfeited stakes

### Coordinator Trust
- Coordinator cannot participate as a regular member
- Coordinator validates shares but doesn't see raw inputs
- Coordinator role can be rotated if needed
- All coordinator actions are logged on-chain

### Time-Based Protection
- Phase durations prevent indefinite holding of stakes
- Contribution deadline protects against late manipulation
- Finalization deadline ensures timely verification

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u700 | `err-orchestrator-only` | Not the orchestrator |
| u701 | `err-inactive` | System not activated |
| u702 | `err-active` | System already active |
| u703 | `err-computation-missing` | Computation does not exist |
| u704 | `err-stake-low` | Insufficient stake |
| u705 | `err-participant-missing` | Not a registered participant |
| u706 | `err-share-invalid` | Invalid share reference |
| u707 | `err-name-empty` | Empty computation name |
| u708 | `err-stake-zero` | Stake cannot be zero |
| u709 | `err-quorum-invalid` | Invalid quorum threshold |
| u710 | `err-ref-invalid` | Invalid reference ID |
| u711 | `err-reveal-failed` | Share reveal failed |
| u712 | `err-coordinator-match` | Coordinator conflict |
| u713 | `err-phase-ended` | Phase deadline expired |

## Data Structures

### Computations Map
Stores computation metadata including name, stake requirements, quorum threshold, participant list, coordinator, and timing information.

### Secret Shares Map
Records each contributed share with computation reference, contributor identity, share value, reveal status, and timestamp.

### Execution Trace Map
Comprehensive audit log of all system operations with associated computation IDs, share IDs, agents, and data values.

## Use Cases

### Private Voting
Multiple parties vote without revealing individual choices, only the final tally.

### Threshold Cryptography
Generate distributed cryptographic keys where no single party knows the complete key.

### Confidential Auctions
Bidders submit sealed bids, winner determined without revealing losing bids.

### Privacy-Preserving Analytics
Aggregate statistics computed over private datasets without exposing individual records.

### Distributed Random Number Generation
Generate verifiable random numbers with contributions from multiple untrusted parties.

## Limitations

- Maximum 200 participants per computation
- Coordinator is trusted for share validation (though accountable via on-chain logs)
- Off-chain computation required for actual SMPC protocols
- No built-in dispute resolution for rejected shares

## Security Considerations

- Always verify coordinator reputation before participating
- Set appropriate phase durations based on expected participant count
- Consider coordinator rotation for long-running computations
- Monitor execution traces for suspicious activity
- Use proper cryptographic protocols off-chain for share generation

## Development & Testing

Deploy to Stacks testnet first to validate:
- Stake commit and registration flow
- Phase duration timing
- Share contribution and finalization
- Coordinator rotation functionality
- Error handling for all edge cases

## Integration Notes

This contract handles on-chain coordination only. Off-chain components needed:
- Cryptographic share generation (e.g., Shamir's Secret Sharing)
- Secure communication channels between participants
- Share verification algorithms
- Result reconstruction from revealed shares
