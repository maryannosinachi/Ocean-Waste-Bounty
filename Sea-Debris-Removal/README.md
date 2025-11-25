# Ocean Cleanup Rewards Contract

## Overview

The Ocean Cleanup Rewards Contract is a blockchain-based incentive program that distributes cryptocurrency rewards to participants who collect marine plastic waste and submit verified cleanup activities with photographic evidence. Built on the Stacks blockchain using Clarity smart contract language.

## Features

- Submit cleanup activities with location and photographic proof
- Verifier system with stake-based authorization
- Automated reward calculation and distribution
- User reputation system
- Location-based cleanup analytics
- Emergency admin controls

## Contract Parameters

### Reward Structure
- Base reward: 100 tokens per kilogram of plastic collected
- Verification bonus: 150% of base reward for verified submissions
- Minimum collection: 1 kg
- Maximum collection: 10,000 kg per submission

### Verification
- Verification window: 144 blocks from submission
- Verifier stake requirement: 10,000 tokens
- Initial reward pool: 1,000,000 tokens

### Validation Requirements
- Location string: 1-100 ASCII characters
- Photo hash: 32-64 ASCII characters
- Must provide valid kilogram amount within allowed range

## Core Functions

### For Cleanup Participants

#### submit-cleanup
Submit a new cleanup activity for verification.

**Parameters:**
- `location` (string-ascii 100): Location where cleanup occurred
- `kilograms` (uint): Amount of plastic collected in kilograms
- `photo-hash` (string-ascii 64): Hash of photographic evidence

**Returns:** Submission ID

**Example:**
```clarity
(contract-call? .ocean-cleanup submit-cleanup "Beach-Lagos-Nigeria" u25 "a3f5d8c2b1e9f4...")
```

#### get-balance
Check your token balance.

**Parameters:**
- `user` (principal): User address to check

**Returns:** Token balance

### For Verifiers

#### register-verifier
Register as a verifier by staking tokens.

**Parameters:**
- `stake-amount` (uint): Amount of tokens to stake (minimum 10,000)

**Returns:** Success boolean

#### verify-submission
Verify a cleanup submission and trigger reward distribution.

**Parameters:**
- `submission-id` (uint): ID of submission to verify
- `approved` (bool): Whether to approve the submission

**Returns:** Success boolean

**Notes:**
- Must be completed within 144 blocks of submission
- Approved submissions automatically receive rewards
- Verifiers earn reputation points for each verification

#### withdraw-stake
Deactivate as verifier and withdraw staked tokens.

**Returns:** Amount withdrawn

### Read-Only Functions

#### get-submission
Retrieve details of a specific submission.

**Parameters:**
- `submission-id` (uint): Submission ID to query

**Returns:** Submission details including submitter, location, kilograms, verification status, and reward amount

#### get-user-stats
View statistics for a specific user.

**Parameters:**
- `user` (principal): User address

**Returns:** User statistics including submission count, total kilograms collected, total rewards, and reputation score

#### get-verifier
View verifier information.

**Parameters:**
- `verifier` (principal): Verifier address

**Returns:** Verifier details including stake amount, verifications completed, reputation, and active status

#### get-location-stats
View cleanup statistics for a specific location.

**Parameters:**
- `location` (string-ascii 100): Location name

**Returns:** Location statistics including cleanup count, total kilograms, and last cleanup block

#### get-contract-stats
View overall contract statistics.

**Returns:** Total plastic collected, total rewards issued, remaining reward pool, contract status, and next submission ID

#### estimate-reward
Calculate potential reward for a cleanup submission.

**Parameters:**
- `kilograms` (uint): Amount of plastic
- `verified` (bool): Whether submission would be verified

**Returns:** Estimated reward amount

### Admin Functions

#### set-contract-status
Pause or resume contract operations.

**Parameters:**
- `new-status` (bool): true to activate, false to pause

**Access:** Admin only

#### update-reward-pool
Update the available reward pool.

**Parameters:**
- `amount` (uint): New reward pool amount

**Access:** Admin only

#### emergency-withdraw
Emergency withdrawal of entire reward pool.

**Returns:** Amount withdrawn

**Access:** Admin only

## Reputation System

### User Reputation
User reputation is calculated based on:
- 10 points per submission
- 1 point per 10 kilograms collected
- Maximum reputation: 1,000 points

### Verifier Reputation
Verifiers earn:
- 5 points per verification completed
- Maximum reputation: 1,000 points

## Error Codes

- `u100`: Not authorized
- `u101`: Invalid amount
- `u102`: Insufficient funds
- `u103`: User not found
- `u104`: Submission not found
- `u105`: Already verified
- `u106`: Invalid location
- `u107`: Reward distribution failed
- `u108`: Transfer failed
- `u109`: Invalid verifier
- `u110`: Verification deadline passed

## Workflow

1. **Participant collects plastic waste** at a specific location
2. **Participant submits cleanup** with location, weight, and photo hash
3. **System records submission** and updates global statistics
4. **Verifier reviews submission** within 144 blocks
5. **If approved**, rewards are automatically calculated and distributed
6. **User statistics and reputation** are updated
7. **Location statistics** are tracked for analytics

## Security Considerations

- Only admin can pause contract or withdraw emergency funds
- Verifiers must stake tokens before participating
- Submissions must be verified within time window
- Photo hash required for evidence tracking
- Double verification prevented
- Balance checks before all transfers