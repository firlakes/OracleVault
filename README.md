# OracleVault

**OracleVault** is a DeFi lending smart contract built on the Stacks blockchain utilizing advanced price oracles for accurate asset valuation and risk assessment. The protocol enables users to deposit assets as collateral, borrow against them with oracle-based pricing, and participate in a decentralized lending ecosystem.

## Features

- **Collateralized Lending**: Deposit STX as collateral and borrow against it
- **Oracle-Based Pricing**: Accurate asset valuation using external price oracles
- **Interest Accrual**: Dynamic interest calculation on borrowed amounts
- **Liquidation Protection**: Automated liquidation of undercollateralized positions
- **Multi-Asset Support**: Extensible architecture supporting multiple asset types
- **Vault Tokens**: Fungible tokens representing borrowed positions
- **Risk Management**: Configurable liquidation thresholds and interest rates

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity v2
- **Epoch**: 2.5
- **Liquidation Threshold**: 75% LTV (Loan-to-Value)
- **Interest Rate**: 5% APR
- **Minimum Collateralization**: 133.33% (75% max LTV)

### Key Constants

```clarity
LIQUIDATION_THRESHOLD: 7500 basis points (75%)
INTEREST_RATE: 500 basis points (5% annual)
BASIS_POINTS: 10000 (100%)
```

## Installation

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet) (latest version)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. **Clone the repository:**
   ```bash
   git clone <your-repo-url>
   cd OracleVault
   ```

2. **Navigate to the contract directory:**
   ```bash
   cd OracleVault_contract
   ```

3. **Install dependencies:**
   ```bash
   npm install
   ```

4. **Run tests:**
   ```bash
   npm test
   ```

5. **Start Clarinet console:**
   ```bash
   clarinet console
   ```

## Usage Examples

### Deposit Collateral

```clarity
;; Deposit 1000 microSTX as collateral
(contract-call? .OracleVault deposit-collateral u1000000)
```

### Borrow Against Collateral

```clarity
;; Borrow 500 USD worth of assets (asset-id 1)
(contract-call? .OracleVault borrow u500000000 u1)
```

### Repay Loan

```clarity
;; Repay 100 USD worth of the loan
(contract-call? .OracleVault repay u100000000)
```

### Withdraw Collateral

```clarity
;; Withdraw 500 microSTX collateral (if overcollateralized)
(contract-call? .OracleVault withdraw-collateral u500000)
```

## Contract Functions Documentation

### Public Functions

#### `initialize-asset (asset-id uint) (oracle principal)`
Initializes a new supported asset with its oracle contract.
- **Access**: Contract owner only
- **Parameters**: 
  - `asset-id`: Unique identifier for the asset
  - `oracle`: Principal address of the oracle contract
- **Returns**: `(ok true)` on success

#### `update-price (asset-id uint) (price uint)`
Updates the price for a supported asset.
- **Access**: Contract owner only
- **Parameters**:
  - `asset-id`: Asset identifier
  - `price`: New price in USD (6 decimals)
- **Returns**: `(ok true)` on success

#### `deposit-collateral (amount uint)`
Deposits STX as collateral into the vault.
- **Parameters**: `amount` - Amount of STX to deposit (in microSTX)
- **Returns**: `(ok amount)` on success
- **Effects**: Transfers STX to contract, updates user collateral balance

#### `withdraw-collateral (amount uint)`
Withdraws collateral from the vault.
- **Parameters**: `amount` - Amount of STX to withdraw (in microSTX)
- **Returns**: `(ok amount)` on success
- **Requirements**: Must maintain minimum collateralization ratio if loans exist

#### `borrow (amount uint) (asset-id uint)`
Borrows against deposited collateral.
- **Parameters**:
  - `amount` - Amount to borrow (in asset units)
  - `asset-id` - Identifier of the asset to borrow
- **Returns**: `(ok amount)` on success
- **Effects**: Mints vault tokens, updates borrow position
- **Requirements**: Must maintain 75% LTV ratio

#### `repay (amount uint)`
Repays outstanding loan amount.
- **Parameters**: `amount` - Amount to repay (in asset units)
- **Returns**: `(ok repay-amount)` on success
- **Effects**: Burns vault tokens, reduces borrow balance

#### `liquidate (user principal)`
Liquidates an undercollateralized position.
- **Parameters**: `user` - Principal of the user to liquidate
- **Returns**: `(ok liquidation-amount)` on success
- **Requirements**: Position must be below 75% collateralization threshold

### Read-Only Functions

#### `get-user-collateral (user principal)`
Returns the collateral balance for a user.

#### `get-user-borrow (user principal)`
Returns the borrow balance for a user.

#### `get-borrow-position (user principal)`
Returns detailed borrow position information.

#### `get-asset-price (asset-id uint)`
Returns the current price for an asset.

#### `calculate-interest (user principal)`
Calculates accrued interest for a user's position.

#### `get-collateralization-ratio (user principal)`
Returns the current collateralization ratio in basis points.

#### `get-contract-stats ()`
Returns overall contract statistics including total deposits, borrows, and utilization rate.

## Deployment Guide

### Local Development

1. **Start Clarinet devnet:**
   ```bash
   clarinet integrate
   ```

2. **Deploy to devnet:**
   ```bash
   clarinet deploy --devnet
   ```

### Testnet Deployment

1. **Configure testnet settings:**
   Edit `settings/Testnet.toml` with your testnet configuration.

2. **Deploy to testnet:**
   ```bash
   clarinet deploy --testnet
   ```

### Mainnet Deployment

1. **Configure mainnet settings:**
   Edit `settings/Mainnet.toml` with production parameters.

2. **Deploy to mainnet:**
   ```bash
   clarinet deploy --mainnet
   ```

## Security Notes

### Risk Factors

- **Oracle Dependency**: The contract relies on external oracles for price feeds
- **Liquidation Risk**: Positions below 75% collateralization can be liquidated
- **Interest Accrual**: Borrowed amounts accrue interest over time
- **Smart Contract Risk**: Standard smart contract vulnerabilities apply

### Security Features

- **Access Control**: Critical functions restricted to contract owner
- **Collateralization Checks**: Automatic validation of loan-to-value ratios
- **Interest Calculation**: Time-based interest accrual with block height tracking
- **Position Monitoring**: Continuous tracking of user positions and health

### Best Practices

1. **Monitor Collateralization**: Keep positions well above the 75% liquidation threshold
2. **Oracle Reliability**: Ensure oracle contracts are trusted and regularly updated
3. **Interest Management**: Account for interest accrual when planning repayments
4. **Testing**: Thoroughly test all functions before mainnet deployment

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | ERR_UNAUTHORIZED | Caller not authorized |
| 101 | ERR_INSUFFICIENT_BALANCE | Insufficient balance for operation |
| 102 | ERR_INSUFFICIENT_COLLATERAL | Insufficient collateral for loan |
| 103 | ERR_INVALID_AMOUNT | Invalid amount provided |
| 104 | ERR_ORACLE_ERROR | Oracle-related error |
| 105 | ERR_POSITION_NOT_FOUND | Borrow position not found |
| 106 | ERR_LIQUIDATION_THRESHOLD_NOT_MET | Position not eligible for liquidation |
| 107 | ERR_INVALID_ORACLE | Invalid or unsupported oracle |

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add comprehensive tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is licensed under the ISC License - see the package.json file for details.

---

**⚠️ Disclaimer**: This is experimental DeFi software. Use at your own risk. Always conduct thorough testing and audits before deploying to mainnet.