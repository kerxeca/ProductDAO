# ProductDAO

Customer-driven governance protocol for software feature prioritization and development roadmap decisions using stake-weighted voting and token-incentivized participation.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

ProductDAO is a decentralized autonomous organization (DAO) built on the Stacks blockchain using Clarity smart contracts. It enables communities to collectively govern software development priorities through a transparent, stake-weighted voting mechanism. Token holders can stake their governance tokens to gain voting power, create feature proposals, vote on roadmap decisions, and earn rewards for participation.

## Features

### Governance Token System
- Native fungible token (`product-governance-token`) for voting power and rewards
- Transferable tokens with full SIP-010 compatibility
- Token minting capability for contract owner

### Stake-Weighted Voting
- Voting power proportional to staked tokens
- Reputation bonus system (up to 50% additional voting power based on participation history)
- Minimum stake requirements to prevent spam proposals and votes

### Proposal Management
- Three proposal types supported:
  - **Feature Proposals** (Type 1): New functionality requests
  - **Roadmap Proposals** (Type 2): Development timeline decisions
  - **Parameter Proposals** (Type 3): DAO configuration changes
- Priority scoring based on vote margins and participation rates
- Automatic status tracking: active, passed, rejected, executed

### Staking Rewards
- Time-based staking rewards (1% per ~7 days of staking)
- Vote participation rewards (1,000 tokens per vote)
- Treasury-funded reward distribution

### Reputation System
- Automatic reputation building through participation
- Reputation points: +5 for voting, +10 for creating proposals
- Reputation-boosted voting power (capped at 50% bonus)

### Security Features
- Emergency pause functionality for admins
- Cooldown period for unstaking (144 blocks / ~1 day)
- Quorum requirements for proposal validity (20% of staked tokens)
- Multi-admin support for emergency actions

## Technical Specifications

| Parameter | Value | Description |
|-----------|-------|-------------|
| Blockchain | Stacks | Bitcoin Layer 2 |
| Language | Clarity | Smart contract language |
| Voting Period | 1,440 blocks | Approximately 10 days |
| Min Stake to Propose | 1,000,000 tokens | 1M microunits |
| Min Stake to Vote | 100,000 tokens | 100K microunits |
| Quorum Percentage | 20% | Of total staked tokens |
| Unstake Cooldown | 144 blocks | Approximately 1 day |
| Stake Reward Rate | 10 per 1000 blocks | ~1% per week |
| Vote Reward | 1,000 tokens | Per vote cast |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-PROPOSAL-NOT-FOUND | Proposal ID does not exist |
| u102 | ERR-PROPOSAL-EXPIRED | Voting period has ended |
| u103 | ERR-PROPOSAL-NOT-ACTIVE | Proposal is not in active status |
| u104 | ERR-ALREADY-VOTED | User has already voted on this proposal |
| u105 | ERR-INSUFFICIENT-STAKE | Stake amount below minimum requirement |
| u106 | ERR-PROPOSAL-STILL-ACTIVE | Cannot finalize before voting period ends |
| u107 | ERR-INVALID-AMOUNT | Amount must be greater than zero |
| u108 | ERR-INSUFFICIENT-BALANCE | Not enough tokens available |
| u109 | ERR-COOLDOWN-NOT-PASSED | Unstake cooldown period not complete |
| u110 | ERR-NO-STAKE-FOUND | No stake record exists for user |
| u111 | ERR-INVALID-PROPOSAL-TYPE | Proposal type must be 1, 2, or 3 |
| u112 | ERR-QUORUM-NOT-MET | Insufficient participation for quorum |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16.0.0 or higher
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ProductDAO.git
cd ProductDAO
```

2. Install dependencies:
```bash
cd ProductDAO_contract
npm install
```

3. Verify Clarinet configuration:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
# or
npm test
```

## Usage Examples

### Staking Tokens

```clarity
;; Stake 500,000 tokens to gain voting power
(contract-call? .ProductDAO stake-tokens u500000)
```

### Creating a Feature Proposal

```clarity
;; Create a new feature proposal (requires minimum 1M staked tokens)
(contract-call? .ProductDAO create-proposal
    "Add Dark Mode Support"
    "Implement a dark mode theme option for the application to reduce eye strain and improve accessibility for users who prefer darker interfaces."
    u1) ;; PROPOSAL-TYPE-FEATURE
```

### Voting on a Proposal

```clarity
;; Vote in favor of proposal #1
(contract-call? .ProductDAO vote u1 true)

;; Vote against proposal #2
(contract-call? .ProductDAO vote u2 false)
```

### Claiming Rewards

```clarity
;; Claim accumulated staking rewards
(contract-call? .ProductDAO claim-rewards)
```

### Unstaking Tokens

```clarity
;; Step 1: Initiate unstaking (starts cooldown)
(contract-call? .ProductDAO initiate-unstake u250000)

;; Step 2: Complete unstaking (after 144 blocks)
(contract-call? .ProductDAO complete-unstake)
```

### Querying Data

```clarity
;; Get proposal details
(contract-call? .ProductDAO get-proposal u1)

;; Get user's voting power
(contract-call? .ProductDAO get-voting-power tx-sender)

;; Get pending rewards
(contract-call? .ProductDAO get-pending-rewards tx-sender)

;; Check if proposal met quorum
(contract-call? .ProductDAO proposal-met-quorum u1)
```

## Contract Functions

### Public Functions

#### Token Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `initialize` | `initial-supply: uint` | Initialize contract with token supply (owner only) |
| `transfer` | `amount: uint, recipient: principal` | Transfer governance tokens |
| `mint-tokens` | `amount: uint, recipient: principal` | Mint new tokens (owner only) |

#### Staking Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `stake-tokens` | `amount: uint` | Stake tokens to gain voting power |
| `initiate-unstake` | `amount: uint` | Begin unstaking process (starts cooldown) |
| `complete-unstake` | - | Complete unstaking after cooldown period |
| `claim-rewards` | - | Claim accumulated staking rewards |

#### Governance Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-proposal` | `title: string-ascii, description: string-ascii, proposal-type: uint` | Create a new proposal |
| `vote` | `proposal-id: uint, vote-for: bool` | Cast vote on a proposal |
| `finalize-proposal` | `proposal-id: uint` | Finalize proposal after voting ends |

#### Admin Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `add-admin` | `new-admin: principal` | Add new admin (owner only) |
| `remove-admin` | `admin: principal` | Remove admin (owner only) |
| `pause-contract` | - | Pause contract operations (admin/owner) |
| `unpause-contract` | - | Resume contract operations (owner only) |
| `fund-treasury` | `amount: uint` | Add tokens to reward treasury |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-proposal` | `proposal-id: uint` | Proposal details or none |
| `get-stake` | `staker: principal` | Stake information or none |
| `get-vote` | `proposal-id: uint, voter: principal` | Vote details or none |
| `get-user-stats` | `user: principal` | User participation statistics |
| `get-voting-power` | `staker: principal` | Calculated voting power |
| `get-pending-rewards` | `staker: principal` | Unclaimed staking rewards |
| `get-total-staked` | - | Total tokens staked in system |
| `get-treasury-balance` | - | Current treasury balance |
| `get-proposal-count` | - | Total number of proposals |
| `get-balance` | `account: principal` | Token balance of account |
| `get-total-supply` | - | Total token supply |
| `is-paused` | - | Contract pause status |
| `check-is-admin` | `address: principal` | Admin status check |
| `get-quorum-threshold` | - | Current quorum requirement |
| `proposal-met-quorum` | `proposal-id: uint` | Whether proposal reached quorum |

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet development environment:
```bash
cd ProductDAO_contract
clarinet integrate
```

2. In a new terminal, deploy and test:
```bash
clarinet console
```

3. Initialize the contract:
```clarity
(contract-call? .ProductDAO initialize u1000000000000) ;; 1 trillion tokens
```

### Testnet Deployment

1. Configure your wallet in `settings/Devnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply deployment:
```bash
clarinet deployments apply --testnet
```

4. Verify deployment on [Stacks Explorer](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Ensure thorough testing has been completed
2. Update `settings/Mainnet.toml` with production wallet
3. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply deployment (requires STX for transaction fees):
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Initialize the contract with token supply
2. Fund the treasury for staking rewards
3. Add trusted admins for emergency operations
4. Announce contract address to community

## Security Notes

### Access Control
- Contract owner has exclusive rights to initialize, mint tokens, manage admins, and unpause
- Admins can only pause the contract (not unpause) for emergency situations
- All critical operations require stake-based authorization

### Voting Security
- One vote per address per proposal prevents double voting
- Minimum stake requirements prevent Sybil attacks
- Quorum ensures sufficient participation for legitimate decisions

### Token Security
- Unstaking cooldown period (144 blocks) prevents flash loan attacks
- Tokens are locked during active votes
- Treasury balance checks prevent reward over-distribution

### Known Limitations
- String lengths are limited (100 chars for titles, 500 for descriptions)
- Proposal cannot be edited after creation
- Votes cannot be changed once cast
- Reputation score has no decay mechanism

### Audit Recommendations
- Conduct formal security audit before mainnet deployment
- Implement time-locked upgrades for parameter changes
- Consider adding proposal deposit that is returned upon finalization
- Monitor for governance attacks and implement circuit breakers if needed

### Emergency Procedures
1. If suspicious activity is detected, admins should immediately call `pause-contract`
2. Only the contract owner can unpause after investigation
3. Consider implementing a multi-sig requirement for critical operations

## Data Structures

### Proposal Structure
```clarity
{
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: uint,
    created-at: uint,
    ends-at: uint,
    votes-for: uint,
    votes-against: uint,
    total-vote-weight: uint,
    status: (string-ascii 20),
    priority-score: uint
}
```

### Stake Structure
```clarity
{
    amount: uint,
    staked-at: uint,
    last-reward-claim: uint,
    pending-unstake: uint,
    unstake-initiated-at: uint
}
```

### Vote Structure
```clarity
{
    vote-weight: uint,
    vote-for: bool,
    voted-at: uint
}
```

### User Stats Structure
```clarity
{
    proposals-created: uint,
    votes-cast: uint,
    rewards-earned: uint,
    reputation-score: uint
}
```

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

Built with Clarity on Stacks | Powered by Bitcoin
