# StratumLend

> Multi-Layer Collateralized Lending Protocol on Stacks

StratumLend is a sophisticated decentralized lending protocol that enables users to borrow against their STX collateral on the Stacks blockchain. Built with security and capital efficiency in mind, StratumLend provides a trustless framework for accessing liquidity while maintaining exposure to Bitcoin-secured assets.

## Overview

StratumLend implements a collateral-based lending system where users can:
- Lock STX tokens as collateral
- Borrow against their collateralized positions
- Earn from liquidating undercollateralized positions
- Manage debt obligations with flexible repayment options

## Protocol Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Minimum Collateral Ratio | 200% | Required overcollateralization for borrowing |
| Liquidation Threshold | 150% | Ratio below which positions become liquidatable |
| Liquidation Penalty | 110% | Bonus awarded to liquidators (10% premium) |
| Annual Interest Rate | 5% | Interest accrued on borrowed principal |

## Core Features

### Position Management

**Initialize Position**
```clarity
(initialize-position (collateral-amount uint))
```
Creates a new lending position by locking STX collateral. Returns the maximum borrowable amount based on the minimum collateral ratio.

**Execute Borrow**
```clarity
(execute-borrow (borrow-amount uint))
```
Borrows against existing collateral. The protocol ensures the position maintains the minimum 200% collateralization ratio.

**Execute Repayment**
```clarity
(execute-repayment (repayment-amount uint))
```
Repays outstanding debt including accrued interest. Partial and full repayments are supported.

**Withdraw Collateral**
```clarity
(withdraw-collateral (withdrawal-amount uint))
```
Withdraws unlocked collateral. Only available when all debt has been fully repaid.

### Liquidation Mechanism

**Execute Liquidation**
```clarity
(execute-liquidation (account-holder principal))
```
Liquidates undercollateralized positions. Liquidators repay the debt and receive 110% of the debt value in collateral.

### Read-Only Functions

- `get-lending-position`: Retrieve position details for an account
- `get-collateralization-ratio`: Calculate current collateralization ratio
- `calculate-accrued-interest`: Determine outstanding interest
- `get-protocol-metrics`: View aggregate protocol statistics

## Security Model

StratumLend employs multiple layers of security:

1. **Overcollateralization**: 200% minimum ratio protects the protocol from volatility
2. **Liquidation Incentives**: 10% penalty rewards liquidators for maintaining system health
3. **Interest Accrual**: Time-based interest calculation prevents indefinite borrowing
4. **Atomic Operations**: All state changes occur within single transactions

## Getting Started

### Prerequisites

- Clarity CLI or Clarinet for local development
- STX tokens for testing
- Understanding of Stacks blockchain fundamentals

### Deployment

```bash
# Using Clarinet
clarinet check
clarinet test
clarinet deploy
```

### Example Usage

```clarity
;; 1. Initialize a position with 10,000 STX
(contract-call? .stratum-lend initialize-position u10000000000)

;; 2. Borrow 50% of maximum (2,500 STX equivalent)
(contract-call? .stratum-lend execute-borrow u2500000000)

;; 3. Check your collateralization ratio
(contract-call? .stratum-lend get-collateralization-ratio tx-sender)

;; 4. Repay debt
(contract-call? .stratum-lend execute-repayment u2500000000)

;; 5. Withdraw collateral after full repayment
(contract-call? .stratum-lend withdraw-collateral u10000000000)
```

## Protocol Metrics

Monitor protocol health with `get-protocol-metrics`:

```clarity
{
  aggregate-borrowed: uint,      ;; Total borrowed across all positions
  aggregate-collateral: uint,    ;; Total collateral locked
  treasury-reserves: uint,       ;; Accumulated interest fees
  liquidation-threshold: u150,
  minimum-collateral-ratio: u200,
  annual-interest-rate: u500
}
```

## Risk Considerations

- **Liquidation Risk**: Positions below 150% collateralization can be liquidated
- **Interest Accrual**: Debt increases over time with 5% annual interest
- **Market Volatility**: STX price fluctuations affect collateralization ratios
- **Smart Contract Risk**: Protocol is non-custodial but relies on code correctness

## Development Roadmap

- [ ] Multi-collateral support (BTC, other SIP-010 tokens)
- [ ] Dynamic interest rates based on utilization
- [ ] Governance token for protocol parameter adjustments
- [ ] Integration with decentralized price oracles
- [ ] Cross-chain collateral bridging